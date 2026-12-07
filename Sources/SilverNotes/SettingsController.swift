import AppKit
import Carbon
import ServiceManagement

/// Settings window for SilverNotes (audit 4.45): a sidebar window with
/// five panes — General / Appearance / Editor / Backups / Shortcuts.
///
/// General carries launch at login (real, via SMAppService on macOS
/// 13+), Hot Side, panel side (per-display, audit 6.13), the
/// Standard/Wide width step (7.2), pin panel open (4.50), Check for
/// Updates (GitHub Releases, via UpdateChecker), and the version
/// footer. Appearance carries the note-colour style
/// (2.19) and the Compact density (7.1). Editor carries Show Markdown
/// markup and the body font size (3.14). Backups surfaces the store's
/// backup rotation read-only (4.52). Shortcuts is a read-only list.
///
/// HARD DISCIPLINE (the v0.2.1 crash): buildWindow creates EVERY
/// control in EVERY pane first, and only then runs any refresh —
/// refreshLaunchAtLoginState() writes statusLabel in every branch, and
/// refreshing before the label exists trapped on first open in
/// v0.1.0–v0.2.0.
final class SettingsController: NSObject, NSWindowDelegate {

    static let shared = SettingsController()

    private var window: NSWindow?
    private var paneViews: [NSView] = []
    private var sidebarButtons: [NSButton] = []
    /// The accent bar layer inside each sidebar row (v0.9.1):
    /// visible on the selected row only — the Accent Bar sidebar
    /// treatment. A layer, not a subview, so it never eats clicks.
    private var sidebarBars: [CALayer] = []
    private let paneNames = ["General", "Appearance", "Editor", "Backups", "Shortcuts"]
    private var currentPaneIndex = 0
    /// Every checkbox in every pane, registered by paneCheckbox (the
    /// single factory) so refreshControlColors can re-tint them all.
    private var checkboxButtons: [NSButton] = []

    // General pane
    private var launchAtLoginCheckbox: NSButton!
    private var statusLabel: NSTextField!
    private var updateButton: NSButton!
    private var updateStatusLabel: NSTextField!
    /// Non-nil while the update button means "install this version"
    /// rather than "check"; set by a check that found a newer release.
    private var pendingInstallVersion: String?

    // Editor pane
    private var fontSizeLabel: NSTextField!
    private var fontSizeStepper: NSStepper!

    // Backups pane
    private var backupsCountLabel: NSTextField!
    private var backupsRecentLabel: NSTextField!

    private override init() { super.init() }

    func show() {
        if window == nil { buildWindow() }
        PanelController.shared.beginChildInteraction()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        // The window is long-lived: if the system appearance flipped
        // since it was built (or last shown), its standard controls
        // can be holding the old appearance's title colours (Nov 28).
        refreshControlColors()
    }

    /// The status menu's "Check for Updates…" path: open Settings and
    /// start the same check the button runs.
    func showAndCheckForUpdates() {
        show()
        selectPane(0)
        runUpdateCheck()
    }

    func windowWillClose(_ notification: Notification) {
        PanelController.shared.endChildInteraction()
    }

    // MARK: Window construction

    private func buildWindow() {
        // Window grew 430 → 470 tall in v0.7.9: the Variation B
        // panes could only fit 430 by crowding their section
        // hairlines (controls sat 1 pt — on Appearance, −1 pt —
        // under the rule). The taller window buys the mockup's
        // even rhythm: hairline → control 10, rows 8–10 apart,
        // 28 between sections.
        let content = ThemedBackgroundView(frame: NSRect(x: 0, y: 0, width: 620, height: 470))
        content.surfaceColor = SNTheme.settingsWindowBackground
        content.onAppearanceChange = { [weak self] in self?.refreshControlColors() }

        // Sidebar: five rows at the package's 38% window width
        // (rubric §1.16). Variation A (v0.7.10): a source-list
        // sidebar on its own surface step; the selected row is a
        // filled rounded rect with a semibold label (System
        // Settings style).
        let sidebar = ThemedBackgroundView(frame: NSRect(x: 0, y: 0, width: 236, height: 470))
        sidebar.surfaceColor = SNTheme.settingsSidebarBackground
        content.addSubview(sidebar)
        let paneSpecs: [(String, String)] = [
            ("gearshape", "General"),
            ("paintpalette", "Appearance"),
            ("list.bullet", "Editor"),
            ("clock.arrow.circlepath", "Backups"),
            ("command", "Shortcuts"),
        ]
        for (index, spec) in paneSpecs.enumerated() {
            let symbol = NSImage(systemSymbolName: spec.0, accessibilityDescription: spec.1) ?? NSImage()
            let button = NSButton(title: "  \(spec.1)",
                                  image: symbol,
                                  target: self, action: #selector(paneButtonClicked(_:)))
            button.tag = index
            button.bezelStyle = .inline
            button.isBordered = false
            button.alignment = .left
            button.imagePosition = .imageLeading
            button.font = NSFont.systemFont(ofSize: 12, weight: .medium)
            button.wantsLayer = true
            button.layer?.cornerRadius = 6
            // First row's top aligns with the pane title's top
            // (v0.7.9; the rows used to start 16 pt lower).
            button.frame = NSRect(x: 8, y: 470 - 18 - 26 - index * 26, width: 220, height: 26)
            // Accent bar (v0.9.1): a 3 pt accent rule at the row's
            // left edge, shown while the row is selected. Its
            // colour is baked in selectPane alongside the row fill.
            let bar = CALayer()
            bar.frame = CGRect(x: 0, y: 5, width: 3, height: 16)
            bar.cornerRadius = 1.5
            bar.isHidden = true
            button.layer?.addSublayer(bar)
            sidebarBars.append(bar)
            sidebar.addSubview(button)
            sidebarButtons.append(button)
        }
        let sidebarBorder = ThemedBackgroundView(frame: NSRect(x: 235, y: 0, width: 1, height: 470))
        sidebarBorder.surfaceColor = SNTheme.settingsSidebarBorder
        content.addSubview(sidebarBorder)

        // Panes — ALL built before any refresh runs (see header note).
        let paneFrame = NSRect(x: 236, y: 0, width: 384, height: 470)
        paneViews = [buildGeneralPane(frame: paneFrame),
                     buildAppearancePane(frame: paneFrame),
                     buildEditorPane(frame: paneFrame),
                     buildBackupsPane(frame: paneFrame),
                     buildShortcutsPane(frame: paneFrame)]
        for pane in paneViews {
            pane.isHidden = true
            content.addSubview(pane)
        }

        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 470),
                           styleMask: [.titled, .closable], backing: .buffered, defer: false)
        win.title = "SilverNotes Settings"
        win.contentView = content
        win.delegate = self
        win.isReleasedWhenClosed = false
        window = win

        selectPane(0)
        // Refreshes run LAST, once every control they can touch exists.
        refreshLaunchAtLoginState()
        refreshBackupsPane()
        refreshFontSizeLabel()
        refreshControlColors()
    }

    /// Re-asserts the colours of every standard control in the
    /// window, resolved inside the window's CURRENT appearance
    /// (v0.7.3). The surfaces got their flip fix in v0.7.1, but the
    /// controls did not: sidebar titles, checkbox titles and
    /// segmented-control labels are drawn by their cells in colours
    /// settled when the long-lived window was built, so after a
    /// system flip they rendered dark-on-dark (Femi's Nov 28 Settings
    /// screenshot) while the dynamic-colour text fields beside them
    /// read fine. Runs on every appearance change and every show.
    private func refreshControlColors() {
        guard let content = window?.contentView else { return }
        content.bakeWithOwnAppearance {
            selectPane(currentPaneIndex)
            retintControls(in: content)
        }
    }

    private func retintControls(in view: NSView) {
        // Checkboxes: re-assert each title as an attributed string in
        // the DYNAMIC primary text colour — a dynamic colour inside
        // the string re-resolves at draw time, so the title can never
        // freeze in the wrong appearance again.
        for button in checkboxButtons {
            let font = button.font ?? NSFont.systemFont(ofSize: 12)
            button.attributedTitle = NSAttributedString(
                string: button.title,
                attributes: [.font: font, .foregroundColor: SNTheme.primaryText])
            button.contentTintColor = SNTheme.primaryText
        }
        for sub in view.subviews {
            if let control = sub as? NSControl {
                control.needsDisplay = true
            }
            // Layer-bordered views (the Variation A group boxes):
            // re-bake the border colour for the current appearance
            // — a CGColor cannot re-resolve itself after a flip.
            if sub.wantsLayer, let layer = sub.layer, layer.borderWidth > 0 {
                layer.borderColor = SNTheme.hairline.cgColor
            }
            retintControls(in: sub)
        }
    }

    @objc private func paneButtonClicked(_ sender: NSButton) {
        selectPane(sender.tag)
    }

    private func selectPane(_ index: Int) {
        currentPaneIndex = index
        for (i, pane) in paneViews.enumerated() {
            pane.isHidden = i != index
        }
        for (i, button) in sidebarButtons.enumerated() {
            let selected = i == index
            // Accent Bar sidebar (v0.9.1, Femi's pick): the selected
            // row lifts on the palette's selection step and gains a
            // 3 pt accent bar at its left edge plus an accent-tinted
            // icon; the label stays primary text, semibold. The lift
            // is a CGColor, re-baked on every selectPane — which
            // refreshControlColors re-runs inside the window's own
            // appearance after a flip.
            button.layer?.backgroundColor = selected
                ? SNTheme.settingsSidebarSelection.cgColor : NSColor.clear.cgColor
            button.contentTintColor = selected ? SNTheme.accent : SNTheme.primaryText
            if sidebarBars.indices.contains(i) {
                sidebarBars[i].backgroundColor = SNTheme.accent.cgColor
                sidebarBars[i].isHidden = !selected
            }
            button.attributedTitle = NSAttributedString(
                string: "  \(paneNames[i])",
                attributes: [.font: NSFont.systemFont(ofSize: 12, weight: selected ? .semibold : .medium),
                             .foregroundColor: SNTheme.primaryText])
        }
        if index == 3 { refreshBackupsPane() }
    }

    // MARK: Pane builders

    /// Vertical space helpers for the frame-based panes (y measured
    /// from the pane's bottom, as in AppKit).
    private func paneLabel(_ text: String, in pane: NSView, y: CGFloat, bold: Bool = false, size: CGFloat = 12, x: CGFloat = 14) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = bold ? NSFont.systemFont(ofSize: size, weight: .semibold) : NSFont.systemFont(ofSize: size)
        field.textColor = SNTheme.primaryText
        field.frame = NSRect(x: x, y: y, width: 336 - (x - 14), height: 18)
        pane.addSubview(field)
        return field
    }

    private func paneCheckbox(_ title: String, in pane: NSView, y: CGFloat, action: Selector) -> NSButton {
        // Themed checkbox (v0.9.1, Femi's pick): a custom-drawn box
        // — strong outline when off, accent fill with a light tick
        // when on — replacing the native checkbox, whose unchecked
        // box all but vanished against the group fill.
        let button = ThemedCheckboxButton(title: title, target: self, action: action)
        button.font = NSFont.systemFont(ofSize: 13)
        button.frame = NSRect(x: 26, y: y, width: 332, height: 20)
        pane.addSubview(button)
        checkboxButtons.append(button)
        return button
    }

    /// Themed action button (v0.9.1, Femi's pick): the pane's main
    /// action is accent-filled (.primary); secondary actions carry
    /// an ink outline on the group fill. Replaces the native grey
    /// rounded button.
    private func nativeButton(_ title: String, action: Selector, style: ThemedPushButton.Style = .secondary) -> NSButton {
        let button = ThemedPushButton(title: title, target: self, action: action)
        button.style = style
        return button
    }

    /// Variation A section header (v0.7.10): a plain semibold
    /// label above its group box — no small caps, no hairline.
    private func paneSectionLabel(_ text: String, in pane: NSView, y: CGFloat) {
        let field = NSTextField(labelWithString: text)
        field.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        field.textColor = SNTheme.primaryText
        field.frame = NSRect(x: 14, y: y, width: 336, height: 16)
        pane.addSubview(field)
    }

    /// Variation A group box (v0.7.10): a rounded rect one surface
    /// step above the window, hairline-bordered, holding one
    /// section's controls. Add it BEFORE the section's controls so
    /// it sits behind them. Its border re-bakes in retintControls.
    private func paneGroup(in pane: NSView, y: CGFloat, height: CGFloat) {
        let box = ThemedBackgroundView(frame: NSRect(x: 14, y: y, width: 356, height: height))
        box.surfaceColor = SNTheme.settingsGroupFill
        box.wantsLayer = true
        box.layer?.cornerRadius = 10
        box.layer?.borderWidth = 1
        box.layer?.borderColor = SNTheme.hairline.cgColor
        pane.addSubview(box)
    }

    /// A hairline row separator inside a group box.
    private func paneGroupSeparator(in pane: NSView, y: CGFloat) {
        let rule = ThemedBackgroundView(frame: NSRect(x: 26, y: y, width: 332, height: 1))
        rule.surfaceColor = SNTheme.hairline
        pane.addSubview(rule)
    }

    /// Themed segmented control (v0.9.1, Femi's pick): replaces the
    /// native NSSegmentedControl, whose selected segment wears the
    /// macOS blue accent in every theme. The custom control draws
    /// the palette's track with an ink-filled selected segment
    /// (espresso in Paper & Ember); the @objc wrappers below forward
    /// the selected segment to the existing segment handlers.
    private func paneSegmented(labels: [String], selected: Int, frame: NSRect, action: Selector) -> ThemedSegmentedControl {
        let control = ThemedSegmentedControl(labels: labels, target: self, action: action)
        control.selectedSegment = selected
        control.frame = frame
        return control
    }

    private func paneTitle(_ text: String, in pane: NSView) {
        let field = NSTextField(labelWithString: text)
        field.font = NSFont.systemFont(ofSize: 14, weight: .bold)
        field.textColor = SNTheme.primaryText
        field.frame = NSRect(x: 14, y: 432, width: 336, height: 20)
        pane.addSubview(field)
    }

    private func buildGeneralPane(frame: NSRect) -> NSView {
        let pane = NSView(frame: frame)
        paneTitle("General", in: pane)

        // Variation A layout (v0.7.10): native grouped form —
        // a semibold section label above a rounded group box per
        // section; native rows inside, hairline-separated in the
        // Panel group. The v0.7.9 room (470 pt window, uncrowded
        // panes, aligned sidebar) carries over.
        paneSectionLabel("Startup", in: pane, y: 402)
        paneGroup(in: pane, y: 324, height: 74)

        // Created before refreshLaunchAtLoginState() can ever run —
        // the refresh writes this label in every branch (v0.2.1 fix).
        statusLabel = NSTextField(labelWithString: "")
        statusLabel.font = NSFont.systemFont(ofSize: 12)
        statusLabel.textColor = SNTheme.secondaryText
        statusLabel.frame = NSRect(x: 26, y: 336, width: 332, height: 18)
        pane.addSubview(statusLabel)

        launchAtLoginCheckbox = paneCheckbox("Launch at login (starts hidden, panel closed)",
                                             in: pane, y: 362, action: #selector(launchAtLoginChanged(_:)))

        paneSectionLabel("Panel", in: pane, y: 290)
        paneGroup(in: pane, y: 98, height: 186)

        // Title shortened in v0.6.0 so it fits the narrower pane the
        // package's 38% sidebar leaves — same meaning, fewer words.
        // Shortened again in the Dec 2026 cleanup: the v0.6.0 wording
        // still truncated at the Variation A pane width ("…to…" in
        // the CI probe's Settings screenshot). Same meaning again.
        let hotSide = paneCheckbox("Hot Side — hold at the screen edge to open",
                                   in: pane, y: 250, action: #selector(hotSideChanged(_:)))
        hotSide.state = Preferences.hotSideEnabled ? .on : .off

        paneGroupSeparator(in: pane, y: 238)
        _ = paneLabel("Dock panel to:", in: pane, y: 205, x: 26)
        // No display at all (headless transition) falls back to the
        // global preference — this chain used to end in screens[0],
        // which traps on an empty screens array (v0.7.7).
        let currentSide = (NSScreen.main ?? NSScreen.screens.first)
            .map { Preferences.effectivePanelSide(for: $0) } ?? Preferences.panelSide
        let sideControl = paneSegmented(labels: ["Left", "Right"],
                                        selected: currentSide == .right ? 1 : 0,
                                        frame: NSRect(x: 216, y: 202, width: 142, height: 24),
                                        action: #selector(sideControlChanged(_:)))
        pane.addSubview(sideControl)

        paneGroupSeparator(in: pane, y: 190)
        let pin = paneCheckbox("Pin panel open (disables click-outside hide)",
                               in: pane, y: 158, action: #selector(pinChanged(_:)))
        pin.state = Preferences.panelPinned ? .on : .off

        paneGroupSeparator(in: pane, y: 146)
        _ = paneLabel("Panel width:", in: pane, y: 113, x: 26)
        let widthControl = paneSegmented(labels: ["Standard", "Wide"],
                                         selected: Preferences.panelWidth == .wide ? 1 : 0,
                                         frame: NSRect(x: 216, y: 110, width: 142, height: 24),
                                         action: #selector(widthControlChanged(_:)))
        pane.addSubview(widthControl)

        paneSectionLabel("Updates", in: pane, y: 70)
        paneGroup(in: pane, y: 6, height: 58)

        updateButton = nativeButton("Check for Updates…", action: #selector(updateButtonClicked), style: .primary)
        updateButton.frame = NSRect(x: 26, y: 32, width: 168, height: 24)
        pane.addSubview(updateButton)

        updateStatusLabel = NSTextField(labelWithString: "")
        updateStatusLabel.font = NSFont.systemFont(ofSize: 11)
        updateStatusLabel.textColor = SNTheme.secondaryText
        updateStatusLabel.frame = NSRect(x: 204, y: 35, width: 154, height: 18)
        pane.addSubview(updateStatusLabel)

        // Read from the bundle (v0.7.7): this label used to hard-code
        // a second copy of the version string that had to be bumped
        // in lockstep with build-app.sh on every release. In
        // Variation A it sits inside the Updates group, under the
        // button row.
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
        let version = NSTextField(labelWithString: "SilverNotes v\(appVersion)")
        version.font = NSFont.systemFont(ofSize: 11)
        version.textColor = SNTheme.secondaryText
        version.frame = NSRect(x: 26, y: 12, width: 332, height: 14)
        pane.addSubview(version)
        return pane
    }

    private func buildAppearancePane(frame: NSRect) -> NSView {
        let pane = NSView(frame: frame)
        paneTitle("Appearance", in: pane)

        // App appearance (v0.7.4, Femi's request): System follows
        // macOS; Light / Dark pin the whole app. He went looking for
        // this in Settings during the v0.7.3 capture round instead of
        // flipping the system, so it lives at the top of this pane.
        // Variation A sections (v0.7.10): Appearance / Note colour /
        // Density, each a group box holding the native segmented
        // control and its note.
        paneSectionLabel("Appearance", in: pane, y: 402)
        paneGroup(in: pane, y: 326, height: 70)
        let appearanceControl = paneSegmented(labels: ["System", "Light", "Dark"],
                                              selected: Preferences.appearanceOverride == .light ? 1
                                                  : Preferences.appearanceOverride == .dark ? 2 : 0,
                                              frame: NSRect(x: 26, y: 364, width: 220, height: 24),
                                              action: #selector(appearanceControlChanged(_:)))
        pane.addSubview(appearanceControl)
        let appearanceNote = paneLabel("System follows macOS. Light or Dark keeps SilverNotes in that appearance regardless of the system.", in: pane, y: 334, x: 26)
        appearanceNote.textColor = SNTheme.secondaryText
        appearanceNote.maximumNumberOfLines = 2
        appearanceNote.lineBreakMode = .byWordWrapping
        appearanceNote.frame = NSRect(x: 26, y: 334, width: 332, height: 28)

        paneSectionLabel("Note colour", in: pane, y: 294)
        paneGroup(in: pane, y: 218, height: 70)
        let colorControl = paneSegmented(labels: ["Full card", "Left bar"],
                                         selected: Preferences.colorStyle == .leftBar ? 1 : 0,
                                         frame: NSRect(x: 26, y: 256, width: 200, height: 24),
                                         action: #selector(colorStyleControlChanged(_:)))
        pane.addSubview(colorControl)
        // Note copy shortened in v0.6.0 to fit the narrower pane at
        // two lines (same information, fewer words).
        let colorNote = paneLabel("Full card tints the whole note; Left bar draws the colour as a strip on the card's left edge.", in: pane, y: 226, x: 26)
        colorNote.textColor = SNTheme.secondaryText
        colorNote.maximumNumberOfLines = 2
        colorNote.lineBreakMode = .byWordWrapping
        colorNote.frame = NSRect(x: 26, y: 226, width: 332, height: 28)

        paneSectionLabel("Density", in: pane, y: 186)
        paneGroup(in: pane, y: 108, height: 72)
        let densityControl = paneSegmented(labels: ["Standard", "Compact"],
                                           selected: Preferences.density == .compact ? 1 : 0,
                                           frame: NSRect(x: 26, y: 148, width: 200, height: 24),
                                           action: #selector(densityControlChanged(_:)))
        pane.addSubview(densityControl)
        let densityNote = paneLabel("Compact turns note lists into one-line rows with a capture field and keyboard hints — a triage view.", in: pane, y: 116, x: 26)
        densityNote.textColor = SNTheme.secondaryText
        densityNote.maximumNumberOfLines = 2
        densityNote.lineBreakMode = .byWordWrapping
        densityNote.frame = NSRect(x: 26, y: 116, width: 332, height: 28)

        // Theme (v0.9.0; palette cards v0.9.1, Femi's pick): each
        // theme is a card previewing its own colours — panel,
        // accent, ink — so the choice is visible before it is made.
        // Paper & Ember is the default; Silver, Refined keeps the
        // classic steel look. The switch posts .snThemeDidChange
        // (the panel reloads) and rebuilds these panes, whose
        // surfaces bake at build time.
        paneSectionLabel("Theme", in: pane, y: 92)
        paneGroup(in: pane, y: 8, height: 78)
        for (index, palette) in ThemePalette.all.enumerated() {
            let card = ThemeCardView(palette: palette,
                                     selected: palette.id == SNTheme.currentPalette.id)
            card.frame = NSRect(x: 26 + index * 172, y: 16, width: 160, height: 62)
            card.onPick = { [weak self] in self?.themeCardPicked(palette) }
            pane.addSubview(card)
        }
        return pane
    }

    private func themeCardPicked(_ palette: ThemePalette) {
        guard palette.id != Preferences.themeID else { return }
        Preferences.themeID = palette.id
        NotificationCenter.default.post(name: .snThemeDidChange, object: nil)
        rebuildPanes()
    }

    /// Rebuilds every pane against the current palette (v0.9.0): pane
    /// surfaces are baked at build time, so a theme switch needs fresh
    /// panes — plus a re-bake of the window's own themed surfaces.
    private func rebuildPanes() {
        guard let content = window?.contentView else { return }
        let frame = NSRect(x: 236, y: 0, width: 384, height: 470)
        for pane in paneViews { pane.removeFromSuperview() }
        paneViews = [buildGeneralPane(frame: frame),
                     buildAppearancePane(frame: frame),
                     buildEditorPane(frame: frame),
                     buildBackupsPane(frame: frame),
                     buildShortcutsPane(frame: frame)]
        for pane in paneViews {
            pane.isHidden = true
            content.addSubview(pane)
        }
        selectPane(currentPaneIndex)
        refreshLaunchAtLoginState()
        refreshBackupsPane()
        refreshFontSizeLabel()
        refreshControlColors()
        rebakeThemedSurfaces(in: content)
    }

    private func rebakeThemedSurfaces(in view: NSView) {
        if let themed = view as? ThemedBackgroundView {
            themed.rebakeSurface()
        }
        for sub in view.subviews { rebakeThemedSurfaces(in: sub) }
    }

    private func buildEditorPane(frame: NSRect) -> NSView {
        let pane = NSView(frame: frame)
        paneTitle("Editor", in: pane)

        paneSectionLabel("Editing", in: pane, y: 402)
        paneGroup(in: pane, y: 298, height: 98)
        // Title shortened in the Dec 2026 cleanup: at 322 pt it was
        // the widest Settings checkbox title and truncated in its
        // row — the CI probe's new title-fit check caught it (the
        // General pane's Hot Side title was the first offender).
        let markup = paneCheckbox("Show Markdown markup (**, ::, #) while editing",
                                  in: pane, y: 362, action: #selector(markupChanged(_:)))
        markup.state = UserDefaults.standard.bool(forKey: Preferences.showMarkupKey) ? .on : .off

        _ = paneLabel("Body text size:", in: pane, y: 331, x: 26)
        fontSizeStepper = NSStepper()
        fontSizeStepper.minValue = 11
        fontSizeStepper.maxValue = 16
        fontSizeStepper.increment = 0.5
        fontSizeStepper.doubleValue = Preferences.bodyFontSize
        fontSizeStepper.target = self
        fontSizeStepper.action = #selector(fontSizeChanged(_:))
        fontSizeStepper.frame = NSRect(x: 150, y: 328, width: 20, height: 24)
        pane.addSubview(fontSizeStepper)
        fontSizeLabel = NSTextField(labelWithString: "")
        fontSizeLabel.font = NSFont.systemFont(ofSize: 12)
        fontSizeLabel.textColor = SNTheme.primaryText
        fontSizeLabel.frame = NSRect(x: 178, y: 331, width: 180, height: 18)
        pane.addSubview(fontSizeLabel)
        let note = paneLabel("Also adjustable in the panel with ⌘+ and ⌘−.", in: pane, y: 306, x: 26)
        note.textColor = SNTheme.secondaryText

        // Colour codes (v0.8.0): #rrggbb swatches + the format a
        // swatch click copies in.
        paneSectionLabel("Colour Codes", in: pane, y: 262)
        paneGroup(in: pane, y: 176, height: 80)
        let swatches = paneCheckbox("Show colour swatches for #rrggbb codes",
                                    in: pane, y: 218, action: #selector(colorSwatchesChanged(_:)))
        swatches.state = Preferences.showColorSwatches ? .on : .off
        _ = paneLabel("Copy format:", in: pane, y: 190, x: 26)
        let format = paneSegmented(labels: ["#rrggbb", "rgb()", "NSColor"],
                                   selected: ColorCopyFormat.allCases.firstIndex(of: Preferences.colorCopyFormat) ?? 0,
                                   frame: NSRect(x: 120, y: 186, width: 220, height: 24),
                                   action: #selector(colorFormatChanged(_:)))
        pane.addSubview(format)
        return pane
    }

    private func buildBackupsPane(frame: NSRect) -> NSView {
        let pane = NSView(frame: frame)
        paneTitle("Backups", in: pane)

        paneSectionLabel("Snapshots", in: pane, y: 402)
        paneGroup(in: pane, y: 254, height: 142)
        let intro = paneLabel("SilverNotes snapshots its store as you work and keeps the 7 newest copies.", in: pane, y: 358, x: 26)
        intro.maximumNumberOfLines = 2
        intro.lineBreakMode = .byWordWrapping
        intro.frame = NSRect(x: 26, y: 358, width: 332, height: 30)
        backupsCountLabel = NSTextField(labelWithString: "")
        backupsCountLabel.font = NSFont.systemFont(ofSize: 12)
        backupsCountLabel.textColor = SNTheme.primaryText
        backupsCountLabel.frame = NSRect(x: 26, y: 328, width: 332, height: 18)
        pane.addSubview(backupsCountLabel)
        backupsRecentLabel = NSTextField(labelWithString: "")
        backupsRecentLabel.font = NSFont.systemFont(ofSize: 12)
        backupsRecentLabel.textColor = SNTheme.primaryText
        backupsRecentLabel.frame = NSRect(x: 26, y: 302, width: 332, height: 18)
        pane.addSubview(backupsRecentLabel)

        let openButton = nativeButton("Open Backups Folder", action: #selector(openBackupsFolder))
        openButton.frame = NSRect(x: 26, y: 266, width: 180, height: 24)
        pane.addSubview(openButton)
        return pane
    }

    private func buildShortcutsPane(frame: NSRect) -> NSView {
        let pane = NSView(frame: frame)
        paneTitle("Shortcuts", in: pane)

        // Global capture shortcuts (v0.8.0): recorder pills — click
        // one and type a new combo; ⌫ clears it. They fire from any
        // app, panel hidden or not.
        paneSectionLabel("Global Shortcuts", in: pane, y: 402)
        paneGroup(in: pane, y: 258, height: 138)
        for (index, action) in CaptureAction.allCases.enumerated() {
            let y = 366 - CGFloat(index * 19)
            _ = paneLabel(action.title, in: pane, y: y + 2, x: 26)
            let recorder = KeyRecorderButton(action: action)
            recorder.frame = NSRect(x: 238, y: y, width: 120, height: 21)
            pane.addSubview(recorder)
        }

        paneSectionLabel("Reference", in: pane, y: 222)
        paneGroup(in: pane, y: 16, height: 198)
        let lines = """
        ⌘F — search · ⌘N — new note (in the panel)
        Esc — close the toolbar, then the panel
        ⌘+ / ⌘− — body text size up / down

        On the active note card:
        ⌥⌘P — pin · ⌥⌘⏎ — fold · ⇧⌘M — move to folder
        ⌥⌘1 / ⌥⌘2 / ⌥⌘3 — Standard / Plain Text / Code
        ⌘K — link selected text · ⌘-click — quick copy
        Double-click the bottom strip — fold / unfold
        Hold the bottom strip and drag — reorder notes
        ↑ / ↓ + ⏎ — Compact density navigation
        """
        let field = NSTextField(labelWithString: lines)
        field.font = NSFont.systemFont(ofSize: 12)
        field.textColor = SNTheme.primaryText
        field.maximumNumberOfLines = 0
        field.lineBreakMode = .byWordWrapping
        field.frame = NSRect(x: 26, y: 24, width: 332, height: 182)
        pane.addSubview(field)
        return pane
    }

    // MARK: Actions

    // The themed segmented controls forward to the segment
    // handlers below (v0.9.1; native controls until v0.9.0).
    @objc private func sideControlChanged(_ sender: ThemedSegmentedControl) {
        sideChanged(segment: sender.selectedSegment)
    }

    @objc private func widthControlChanged(_ sender: ThemedSegmentedControl) {
        widthChanged(segment: sender.selectedSegment)
    }

    @objc private func appearanceControlChanged(_ sender: ThemedSegmentedControl) {
        appearanceChanged(segment: sender.selectedSegment)
    }

    @objc private func colorStyleControlChanged(_ sender: ThemedSegmentedControl) {
        colorStyleChanged(segment: sender.selectedSegment)
    }

    @objc private func densityControlChanged(_ sender: ThemedSegmentedControl) {
        densityChanged(segment: sender.selectedSegment)
    }

    private func sideChanged(segment: Int) {
        let side: PanelSide = segment == 1 ? .right : .left
        // Per-display memory (audit 6.13): the segmented control sets
        // the side for the display the panel lives on (the main
        // display here); other displays keep their remembered side.
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            Preferences.setPanelSide(side, for: screen)
        } else {
            // No display to key the per-display memory to (headless
            // transition): set the global fallback side instead.
            // This chain used to end in screens[0], which traps on
            // an empty screens array (v0.7.7).
            Preferences.panelSide = side
        }
        PanelController.shared.sideDidChange()
    }

    @objc private func hotSideChanged(_ sender: NSButton) {
        Preferences.hotSideEnabled = sender.state == .on
        PanelController.shared.hotSidePreferenceDidChange()
    }

    @objc private func pinChanged(_ sender: NSButton) {
        Preferences.panelPinned = sender.state == .on
    }

    private func widthChanged(segment: Int) {
        Preferences.panelWidth = segment == 1 ? .wide : .standard
        PanelController.shared.panelWidthPreferenceDidChange()
    }

    private func appearanceChanged(segment: Int) {
        Preferences.appearanceOverride = segment == 1 ? .light
            : segment == 2 ? .dark : .system
        // NSApp.appearance propagates to every window; the Settings
        // controls re-tint through the usual effective-appearance
        // path (refreshControlColors) and the panel re-bakes its
        // surfaces the same way it does for a system flip.
        Preferences.applyAppearanceOverride()
    }

    private func colorStyleChanged(segment: Int) {
        Preferences.colorStyle = segment == 1 ? .leftBar : .fullCard
        PanelController.shared.contentController.reload()
    }

    private func densityChanged(segment: Int) {
        Preferences.density = segment == 1 ? .compact : .standard
        PanelController.shared.panelWidthPreferenceDidChange()
    }

    @objc private func markupChanged(_ sender: NSButton) {
        UserDefaults.standard.set(sender.state == .on, forKey: Preferences.showMarkupKey)
        PanelController.shared.contentController.reload()
    }

    @objc private func colorSwatchesChanged(_ sender: NSButton) {
        Preferences.showColorSwatches = sender.state == .on
        PanelController.shared.contentController.reload()
    }

    @objc private func colorFormatChanged(_ sender: ThemedSegmentedControl) {
        let formats = ColorCopyFormat.allCases
        guard sender.selectedSegment >= 0, sender.selectedSegment < formats.count else { return }
        Preferences.colorCopyFormat = formats[sender.selectedSegment]
    }

    @objc private func fontSizeChanged(_ sender: NSStepper) {
        Preferences.bodyFontSize = sender.doubleValue
        refreshFontSizeLabel()
        PanelController.shared.contentController.reload()
    }

    private func refreshFontSizeLabel() {
        let size = Preferences.bodyFontSize
        fontSizeLabel?.stringValue = size.truncatingRemainder(dividingBy: 1) == 0
            ? "\(Int(size)) pt"
            : String(format: "%.1f pt", size)
    }

    private func refreshBackupsPane() {
        guard backupsCountLabel != nil, backupsRecentLabel != nil else { return }
        let info = NoteStore.shared.backupInfo()
        backupsCountLabel.stringValue = "Snapshots: \(info.count) of 7 kept"
        if let recent = info.mostRecent {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            backupsRecentLabel.stringValue = "Most recent: \(formatter.string(from: recent))"
        } else {
            backupsRecentLabel.stringValue = "Most recent: none yet"
        }
    }

    @objc private func openBackupsFolder() {
        NSWorkspace.shared.open(NoteStore.shared.backupsDirectory)
    }

    private func refreshLaunchAtLoginState() {
        let status = SMAppService.mainApp.status
        launchAtLoginCheckbox.state = (status == .enabled) ? .on : .off
        switch status {
        case .enabled:
            statusLabel.stringValue = "Launch at login is on."
        case .requiresApproval:
            statusLabel.stringValue = "Launch at login needs approval in System Settings → Login Items."
        default:
            statusLabel.stringValue = "Launch at login is off."
        }
    }

    @objc private func launchAtLoginChanged(_ sender: NSButton) {
        do {
            if sender.state == .on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            statusLabel.stringValue = "Could not change launch at login: \(error.localizedDescription)"
        }
        refreshLaunchAtLoginState()
    }

    // MARK: Updates

    @objc private func updateButtonClicked() {
        if let version = pendingInstallVersion {
            installUpdate(version: version)
        } else {
            runUpdateCheck()
        }
    }

    private func runUpdateCheck() {
        updateButton.isEnabled = false
        updateStatusLabel.stringValue = "Checking…"
        UpdateChecker.shared.check { [weak self] result in
            guard let self = self else { return }
            self.updateButton.isEnabled = true
            switch result {
            case .upToDate:
                self.pendingInstallVersion = nil
                self.updateButton.title = "Check for Updates…"
                self.updateStatusLabel.stringValue = "You're up to date (v\(UpdateChecker.shared.currentVersion))."
            case .updateAvailable(let version):
                self.pendingInstallVersion = version
                self.updateButton.title = "Install v\(version)…"
                self.updateStatusLabel.stringValue = "Version \(version) is available."
            case .failed(let message):
                self.pendingInstallVersion = nil
                self.updateButton.title = "Check for Updates…"
                self.updateStatusLabel.stringValue = message
            }
        }
    }

    private func installUpdate(version: String) {
        updateButton.isEnabled = false
        updateStatusLabel.stringValue = "Downloading & installing…"
        UpdateChecker.shared.downloadAndInstall { [weak self] error in
            guard let self = self else { return }
            if let error = error {
                self.updateButton.isEnabled = true
                self.updateButton.title = "Install v\(version)…"
                self.updateStatusLabel.stringValue = error
            } else {
                // The checker is quitting the app so its swap script can
                // replace the bundle; this is the last thing shown.
                self.updateStatusLabel.stringValue = "Restarting to install…"
            }
        }
    }
}

/// A plain surface view whose layer background comes from a dynamic
/// theme color, re-baked when the effective appearance changes. The
/// Settings window's surfaces had the same stale-after-a-flip class
/// as the panel's folder rows (v0.7.1): the CGColor was baked once
/// at window construction and never followed a system flip while
/// the window sat open.
private final class ThemedBackgroundView: NSView {
    var surfaceColor: NSColor? {
        didSet { bakeSurface() }
    }

    /// Fired after the surface re-bake on an appearance change; the
    /// Settings content view uses it to refresh its controls too.
    var onAppearanceChange: (() -> Void)?

    /// Re-bakes against the current palette (v0.9.0): a theme switch
    /// doesn't change the appearance, so the appearance hook never
    /// fires for it — Settings calls this on its themed surfaces.
    func rebakeSurface() { bakeSurface() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        bakeSurface()
        onAppearanceChange?()
    }

    private func bakeSurface() {
        wantsLayer = true
        // Resolve inside this view's own appearance (v0.7.3): during
        // the appearance-change callback the ambient drawing
        // appearance can still be the outgoing one.
        bakeWithOwnAppearance {
            layer?.backgroundColor = surfaceColor?.cgColor
        }
    }
}

/// A segmented control drawn from the theme tokens (v0.9.1,
/// Femi's pick): the palette's track with the selected segment
/// filled with the palette ink — espresso in Paper & Ember,
/// charcoal in Silver — replacing the native control, whose
/// selected segment wore the macOS blue accent in every theme.
/// Equal-width segments; a click selects and fires the action.
final class ThemedSegmentedControl: NSControl {
    private let labels: [String]
    var selectedSegment: Int = 0 {
        didSet { needsDisplay = true }
    }

    init(labels: [String], target: AnyObject?, action: Selector?) {
        self.labels = labels
        super.init(frame: .zero)
        self.target = target
        self.action = action
    }

    required init?(coder: NSCoder) {
        self.labels = []
        super.init(coder: coder)
    }

    override func draw(_ dirtyRect: NSRect) {
        let track = NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7)
        SNTheme.segmentedTrack.setFill()
        track.fill()
        guard !labels.isEmpty else { return }
        let segmentWidth = bounds.width / CGFloat(labels.count)
        for (index, label) in labels.enumerated() {
            let segmentRect = NSRect(x: CGFloat(index) * segmentWidth, y: 0,
                                     width: segmentWidth, height: bounds.height)
            let selected = index == selectedSegment
            if selected {
                let fill = NSBezierPath(roundedRect: segmentRect.insetBy(dx: 2, dy: 2),
                                        xRadius: 6, yRadius: 6)
                SNTheme.segmentedSelectionFill.setFill()
                fill.fill()
            }
            let string = NSAttributedString(string: label, attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: selected ? .semibold : .regular),
                .foregroundColor: selected ? SNTheme.segmentedSelectionText : SNTheme.primaryText,
            ])
            let size = string.size()
            string.draw(at: NSPoint(x: segmentRect.minX + (segmentWidth - size.width) / 2,
                                    y: (bounds.height - size.height) / 2))
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !labels.isEmpty, bounds.width > 0 else { return }
        let point = convert(event.locationInWindow, from: nil)
        let segmentWidth = bounds.width / CGFloat(labels.count)
        let index = min(labels.count - 1, max(0, Int(point.x / segmentWidth)))
        if index != selectedSegment {
            selectedSegment = index
            sendAction(action, to: target)
        }
    }
}

/// A checkbox drawn from the theme tokens (v0.9.1, Femi's pick):
/// a 17 pt box with a strong ring when off and an accent fill
/// with a light tick when on — the native checkbox's unchecked
/// box all but vanished against the group fill. Toggles through
/// the standard .toggle button type, so state and target/action
/// behave exactly as the native checkbox's did.
final class ThemedCheckboxButton: NSButton {
    init(title: String, target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        setButtonType(.toggle)
        isBordered = false
        imagePosition = .noImage
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var state: NSControl.StateValue {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSRect(x: 0, y: (bounds.height - 17) / 2, width: 17, height: 17)
        let path = NSBezierPath(roundedRect: box, xRadius: 5, yRadius: 5)
        if state == .on {
            SNTheme.accent.setFill()
            path.fill()
            let tick = NSBezierPath()
            tick.move(to: NSPoint(x: box.minX + 4.2, y: box.minY + 8.6))
            tick.line(to: NSPoint(x: box.minX + 7.3, y: box.minY + 5.4))
            tick.line(to: NSPoint(x: box.minX + 12.9, y: box.minY + 12.0))
            tick.lineWidth = 2
            tick.lineCapStyle = .round
            tick.lineJoinStyle = .round
            NSColor.white.setStroke()
            tick.stroke()
        } else {
            SNTheme.cardBackground.setFill()
            path.fill()
            path.lineWidth = 2
            SNTheme.taskRing.setStroke()
            path.stroke()
        }
        let titleString = NSAttributedString(string: title, attributes: [
            .font: font ?? NSFont.systemFont(ofSize: 13),
            .foregroundColor: SNTheme.primaryText,
        ])
        let size = titleString.size()
        titleString.draw(at: NSPoint(x: 25, y: (bounds.height - size.height) / 2))
    }
}

/// A push button drawn from the theme tokens (v0.9.1, Femi's
/// pick): .primary is accent-filled with the palette's on-accent
/// text; .secondary carries an ink outline on the group fill.
/// Replaces the native grey bezel, which ignored the theme.
final class ThemedPushButton: NSButton {
    enum Style { case primary, secondary }
    var style: Style = .secondary {
        didSet { needsDisplay = true }
    }

    init(title: String, target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        isBordered = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
        let titleColor: NSColor
        switch style {
        case .primary:
            SNTheme.accent.setFill()
            path.fill()
            titleColor = SNTheme.onAccentText
        case .secondary:
            SNTheme.settingsGroupFill.setFill()
            path.fill()
            path.lineWidth = 1.5
            SNTheme.primaryText.setStroke()
            path.stroke()
            titleColor = SNTheme.primaryText
        }
        if cell?.isHighlighted == true {
            NSColor.black.withAlphaComponent(0.08).setFill()
            path.fill()
        }
        let titleString = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: style == .primary ? .semibold : .regular),
            .foregroundColor: titleColor,
        ])
        let size = titleString.size()
        titleString.draw(at: NSPoint(x: (bounds.width - size.width) / 2,
                                     y: (bounds.height - size.height) / 2))
        if !isEnabled {
            SNTheme.settingsGroupFill.withAlphaComponent(0.55).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7).fill()
        }
    }
}

/// One theme's picker card (v0.9.1, Femi's pick): previews the
/// palette's own panel, accent and ink as three dots over its
/// card colour, its name set in its own text colour. The
/// selected card rings itself in its own accent.
private final class ThemeCardView: NSView {
    private let palette: ThemePalette
    private let selected: Bool
    var onPick: (() -> Void)?

    init(palette: ThemePalette, selected: Bool) {
        self.palette = palette
        self.selected = selected
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        self.palette = .paperEmber
        self.selected = false
        super.init(coder: coder)
    }

    private func resolved(_ pair: (light: NSColor, dark: NSColor)) -> NSColor {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? pair.dark : pair.light
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
        resolved(palette.cardBackground).setFill()
        path.fill()
        if selected {
            path.lineWidth = 2
            resolved(palette.accent).setStroke()
        } else {
            path.lineWidth = 1
            resolved(palette.cardBorder).setStroke()
        }
        path.stroke()
        let dots = [resolved(palette.panelBackground), resolved(palette.accent), resolved(palette.primaryText)]
        for (index, colour) in dots.enumerated() {
            let circle = NSBezierPath(ovalIn: NSRect(x: 12 + CGFloat(index) * 18,
                                                     y: bounds.height - 26, width: 13, height: 13))
            colour.setFill()
            circle.fill()
        }
        let name = NSAttributedString(string: palette.displayName, attributes: [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
            .foregroundColor: resolved(palette.primaryText),
        ])
        name.draw(at: NSPoint(x: 12, y: 20))
        let caption = NSAttributedString(string: palette.id == "paperEmber" ? "Default · warm" : "Classic · cool",
                                         attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: resolved(palette.secondaryText),
        ])
        caption.draw(at: NSPoint(x: 12, y: 6))
    }

    override func mouseDown(with event: NSEvent) {
        if !selected { onPick?() }
    }
}

/// A recorder pill for one global capture shortcut (v0.8.0): shows
/// the current combo; click it and type a new one (⌃, ⌥, or ⌘ must
/// be in it); ⌫ clears the shortcut; ⎋ cancels. Changes register
/// with the HotKeyManager immediately — no restart, no relaunch.
private final class KeyRecorderButton: NSButton {

    private let captureAction: CaptureAction
    private var recording = false

    init(action: CaptureAction) {
        self.captureAction = action
        super.init(frame: .zero)
        isBordered = false
        font = NSFont.systemFont(ofSize: 11.5)
        refreshTitle()
    }

    required init?(coder: NSCoder) {
        // Recorders are only ever built in code.
        self.captureAction = .togglePanel
        super.init(coder: coder)
    }

    private func refreshTitle() {
        // The combo is drawn as key caps (v0.9.1), not a title.
        needsDisplay = true
    }

    /// Key caps (v0.9.1, Femi's pick): each token of the combo —
    /// ⌃, ⌥, ⇧, ⌘, the key — gets its own cap with a base line,
    /// like the physical keyboard. While recording, an accent
    /// prompt replaces the caps; with no shortcut set, a muted
    /// "None". A combo too wide for the pill falls back to the
    /// plain string form.
    override func draw(_ dirtyRect: NSRect) {
        if recording {
            drawCentredText("Type a shortcut…", colour: SNTheme.accent, weight: .semibold)
            return
        }
        guard let shortcut = Preferences.captureShortcut(for: captureAction) else {
            drawCentredText("None", colour: SNTheme.secondaryText, weight: .regular)
            return
        }
        let tokens = ShortcutFormatter.tokens(for: shortcut)
        let font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        let gap: CGFloat = 3
        let capHeight: CGFloat = 16
        let widths: [CGFloat] = tokens.map { token in
            let width = (token as NSString).size(withAttributes: [.font: font]).width
            return max(20, ceil(width) + 11)
        }
        let total = widths.reduce(0, +) + gap * CGFloat(tokens.count - 1)
        guard total <= bounds.width - 4 else {
            drawCentredText(ShortcutFormatter.string(for: shortcut),
                            colour: SNTheme.primaryText, weight: .semibold)
            return
        }
        var x = (bounds.width - total) / 2
        let y = (bounds.height - capHeight) / 2
        for (index, token) in tokens.enumerated() {
            let capRect = NSRect(x: x, y: y, width: widths[index], height: capHeight)
            let path = NSBezierPath(roundedRect: capRect, xRadius: 5, yRadius: 5)
            // The caps sit on the group fill, so they take the
            // panel step — one shade deeper — plus their ring.
            SNTheme.panelBackground.setFill()
            path.fill()
            path.lineWidth = 1
            SNTheme.taskRing.setStroke()
            path.stroke()
            let base = NSBezierPath()
            base.move(to: NSPoint(x: capRect.minX + 4, y: capRect.minY + 1.5))
            base.line(to: NSPoint(x: capRect.maxX - 4, y: capRect.minY + 1.5))
            base.lineWidth = 2
            SNTheme.taskRing.setStroke()
            base.stroke()
            let string = NSAttributedString(string: token, attributes: [
                .font: font, .foregroundColor: SNTheme.primaryText,
            ])
            let size = string.size()
            string.draw(at: NSPoint(x: capRect.minX + (capRect.width - size.width) / 2,
                                    y: capRect.minY + (capHeight - size.height) / 2))
            x += widths[index] + gap
        }
    }

    private func drawCentredText(_ text: String, colour: NSColor, weight: NSFont.Weight) {
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 11.5, weight: weight),
            .foregroundColor: colour,
        ])
        let size = string.size()
        string.draw(at: NSPoint(x: (bounds.width - size.width) / 2,
                                y: (bounds.height - size.height) / 2))
    }

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        recording = true
        refreshTitle()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // ⎋ cancels
            stopRecording()
            return
        }
        if event.keyCode == 51 || event.keyCode == 117 { // ⌫ / ⌦ clears
            Preferences.setCaptureShortcut(nil, for: captureAction)
            HotKeyManager.shared.registerAll()
            stopRecording()
            return
        }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        // A global shortcut needs a real modifier, or it would eat
        // ordinary typing system-wide. Keep listening until one
        // arrives with the key.
        guard flags.contains(.command) || flags.contains(.option) || flags.contains(.control) else { return }
        var carbon: UInt32 = 0
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        Preferences.setCaptureShortcut(KeyShortcut(keyCode: UInt32(event.keyCode), modifiers: carbon),
                                       for: captureAction)
        HotKeyManager.shared.registerAll()
        stopRecording()
    }

    private func stopRecording() {
        recording = false
        refreshTitle()
        window?.makeFirstResponder(nil)
    }

    override func resignFirstResponder() -> Bool {
        recording = false
        refreshTitle()
        return super.resignFirstResponder()
    }
}
