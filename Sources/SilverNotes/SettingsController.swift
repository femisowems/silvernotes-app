import AppKit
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
    /// Variation B (v0.7.8): the 3 pt accent bar marking the
    /// selected sidebar row (one per row, hidden unless selected).
    private var sidebarBars: [ThemedBackgroundView] = []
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
        // (rubric §1.16). Variation B (v0.7.8): the sidebar sits
        // FLAT on the window surface — the panel's own language —
        // separated only by the hairline border; the selected row
        // is marked by a 3 pt accent bar at its left edge, a
        // semibold label, and an accent icon (no filled pill).
        let sidebar = ThemedBackgroundView(frame: NSRect(x: 0, y: 0, width: 236, height: 470))
        sidebar.surfaceColor = SNTheme.settingsWindowBackground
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
            sidebar.addSubview(button)
            sidebarButtons.append(button)
            let bar = ThemedBackgroundView(frame: NSRect(x: 0, y: 470 - 18 - 26 - index * 26 + 4,
                                                         width: 3, height: 18))
            bar.surfaceColor = SNTheme.accent
            bar.wantsLayer = true
            bar.layer?.cornerRadius = 1.5
            bar.isHidden = true
            sidebar.addSubview(bar)
            sidebarBars.append(bar)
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
            // Hairline buttons (v0.7.9): re-bake the border colour
            // for the current appearance.
            if let button = sub as? NSButton, button.wantsLayer,
               let layer = button.layer, layer.borderWidth > 0 {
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
            // Variation B (v0.7.8): no filled pill. The accent bar
            // marks the row; the label goes semibold; the icon takes
            // the accent. Everything else stays flat.
            button.layer?.backgroundColor = NSColor.clear.cgColor
            button.contentTintColor = selected ? SNTheme.accent : SNTheme.primaryText
            button.attributedTitle = NSAttributedString(
                string: "  \(paneNames[i])",
                attributes: [.font: NSFont.systemFont(ofSize: 12, weight: selected ? .semibold : .medium),
                             .foregroundColor: SNTheme.primaryText])
            if i < sidebarBars.count { sidebarBars[i].isHidden = !selected }
        }
        if index == 3 { refreshBackupsPane() }
    }

    // MARK: Pane builders

    /// Vertical space helpers for the frame-based panes (y measured
    /// from the pane's bottom, as in AppKit).
    private func paneLabel(_ text: String, in pane: NSView, y: CGFloat, bold: Bool = false, size: CGFloat = 12) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = bold ? NSFont.systemFont(ofSize: size, weight: .semibold) : NSFont.systemFont(ofSize: size)
        field.textColor = SNTheme.primaryText
        field.frame = NSRect(x: 14, y: y, width: 336, height: 18)
        pane.addSubview(field)
        return field
    }

    private func paneCheckbox(_ title: String, in pane: NSView, y: CGFloat, action: Selector) -> NSButton {
        // Variation B drawn checkbox (v0.7.8) — see SNCheckboxButton.
        let button = SNCheckboxButton(frame: NSRect(x: 14, y: y, width: 336, height: 20))
        button.title = title
        button.font = NSFont.systemFont(ofSize: 12)
        button.target = self
        button.action = action
        pane.addSubview(button)
        checkboxButtons.append(button)
        return button
    }

    /// Variation B action button (v0.7.9): a hairline-border button,
    /// per the mockup — the stock .rounded bezel drew a filled grey
    /// pill that belongs to neither the panel nor the mockup. The
    /// border colour is re-baked on appearance changes in
    /// retintControls (a CGColor cannot re-resolve itself).
    private func hairlineButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .inline
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 6
        button.layer?.borderWidth = 1
        button.layer?.borderColor = SNTheme.hairline.cgColor
        button.attributedTitle = NSAttributedString(
            string: title,
            attributes: [.font: NSFont.systemFont(ofSize: 12),
                         .foregroundColor: SNTheme.primaryText])
        return button
    }

    /// Variation B section header (v0.7.8): a small-caps label with
    /// a hairline under it, grouping a pane's controls the way the
    /// panel groups its own content.
    private func paneSectionLabel(_ text: String, in pane: NSView, y: CGFloat) {
        // A label field, not a bare NSTextField() (v0.7.9): the
        // editable-field construction could paint its background
        // behind the first label in a pane (the grey box behind
        // STARTUP in Femi's Dec 1 v0.7.8 screenshot).
        let field = NSTextField(labelWithString: "")
        field.attributedStringValue = NSAttributedString(
            string: text.uppercased(),
            attributes: [.font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
                         .foregroundColor: SNTheme.secondaryText,
                         .kern: 0.8])
        field.isBordered = false
        field.drawsBackground = false
        field.frame = NSRect(x: 14, y: y, width: 336, height: 14)
        pane.addSubview(field)
        let rule = ThemedBackgroundView(frame: NSRect(x: 14, y: y - 7, width: 336, height: 1))
        rule.surfaceColor = SNTheme.hairline
        pane.addSubview(rule)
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

        // Variation B layout (v0.7.8): three hairline sections —
        // Startup / Panel / Updates — flowing down the pane with no
        // dead gap; the version caption sits directly under the
        // Updates section instead of floating at the pane's foot.
        // v0.7.9 spacing rhythm (all panes): section label → hairline
        // 7, hairline → first control 10, label → its control 4,
        // rows 8–10 apart, 28 between sections.
        paneSectionLabel("Startup", in: pane, y: 404)

        // Created before refreshLaunchAtLoginState() can ever run —
        // the refresh writes this label in every branch (v0.2.1 fix).
        statusLabel = NSTextField(labelWithString: "")
        statusLabel.font = NSFont.systemFont(ofSize: 12)
        statusLabel.textColor = SNTheme.secondaryText
        statusLabel.frame = NSRect(x: 14, y: 341, width: 336, height: 18)
        pane.addSubview(statusLabel)

        launchAtLoginCheckbox = paneCheckbox("Launch at login (starts hidden, panel closed)",
                                             in: pane, y: 367, action: #selector(launchAtLoginChanged(_:)))

        paneSectionLabel("Panel", in: pane, y: 299)

        // Title shortened in v0.6.0 so it fits the narrower pane the
        // package's 38% sidebar leaves — same meaning, fewer words.
        let hotSide = paneCheckbox("Hot Side — hold the pointer at the screen edge to open",
                                   in: pane, y: 262, action: #selector(hotSideChanged(_:)))
        hotSide.state = Preferences.hotSideEnabled ? .on : .off

        _ = paneLabel("Dock panel to (remembered per display):", in: pane, y: 234)
        // No display at all (headless transition) falls back to the
        // global preference — this chain used to end in screens[0],
        // which traps on an empty screens array (v0.7.7).
        let currentSide = (NSScreen.main ?? NSScreen.screens.first)
            .map { Preferences.effectivePanelSide(for: $0) } ?? Preferences.panelSide
        let sideControl = SNSegmentedView(frame: NSRect(x: 14, y: 204, width: 160, height: 26))
        sideControl.labels = ["Left", "Right"]
        sideControl.selectedSegment = currentSide == .right ? 1 : 0
        sideControl.onSelect = { [weak self] segment in self?.sideChanged(segment: segment) }
        pane.addSubview(sideControl)

        let pin = paneCheckbox("Pin panel open (disables click-outside hide)",
                               in: pane, y: 174, action: #selector(pinChanged(_:)))
        pin.state = Preferences.panelPinned ? .on : .off

        _ = paneLabel("Panel width:", in: pane, y: 146)
        let widthControl = SNSegmentedView(frame: NSRect(x: 14, y: 116, width: 160, height: 26))
        widthControl.labels = ["Standard", "Wide"]
        widthControl.selectedSegment = Preferences.panelWidth == .wide ? 1 : 0
        widthControl.onSelect = { [weak self] segment in self?.widthChanged(segment: segment) }
        pane.addSubview(widthControl)

        paneSectionLabel("Updates", in: pane, y: 74)

        updateButton = hairlineButton("Check for Updates…", action: #selector(updateButtonClicked))
        updateButton.font = NSFont.systemFont(ofSize: 12)
        updateButton.frame = NSRect(x: 14, y: 33, width: 168, height: 24)
        pane.addSubview(updateButton)

        updateStatusLabel = NSTextField(labelWithString: "")
        updateStatusLabel.font = NSFont.systemFont(ofSize: 11)
        updateStatusLabel.textColor = SNTheme.secondaryText
        updateStatusLabel.frame = NSRect(x: 190, y: 36, width: 180, height: 18)
        pane.addSubview(updateStatusLabel)

        // Read from the bundle (v0.7.7): this label used to hard-code
        // a second copy of the version string that had to be bumped
        // in lockstep with build-app.sh on every release.
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
        let version = NSTextField(labelWithString: "SilverNotes v\(appVersion)")
        version.font = NSFont.systemFont(ofSize: 11)
        version.textColor = SNTheme.secondaryText
        version.frame = NSRect(x: 14, y: 9, width: 336, height: 16)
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
        // Variation B sections (v0.7.8): Appearance / Note colour /
        // Density, each under its small-caps label + hairline.
        paneSectionLabel("Appearance", in: pane, y: 404)
        let appearanceControl = SNSegmentedView(frame: NSRect(x: 14, y: 361, width: 220, height: 26))
        appearanceControl.labels = ["System", "Light", "Dark"]
        appearanceControl.selectedSegment = Preferences.appearanceOverride == .light ? 1
            : Preferences.appearanceOverride == .dark ? 2 : 0
        appearanceControl.onSelect = { [weak self] segment in self?.appearanceChanged(segment: segment) }
        pane.addSubview(appearanceControl)
        let appearanceNote = paneLabel("System follows macOS. Light or Dark keeps SilverNotes in that appearance regardless of the system.", in: pane, y: 321)
        appearanceNote.textColor = SNTheme.secondaryText
        appearanceNote.maximumNumberOfLines = 2
        appearanceNote.lineBreakMode = .byWordWrapping
        appearanceNote.frame = NSRect(x: 14, y: 321, width: 336, height: 32)

        paneSectionLabel("Note colour", in: pane, y: 279)
        let colorControl = SNSegmentedView(frame: NSRect(x: 14, y: 236, width: 200, height: 26))
        colorControl.labels = ["Full card", "Left bar"]
        colorControl.selectedSegment = Preferences.colorStyle == .leftBar ? 1 : 0
        colorControl.onSelect = { [weak self] segment in self?.colorStyleChanged(segment: segment) }
        pane.addSubview(colorControl)
        // Note copy shortened in v0.6.0 to fit the narrower pane at
        // two lines (same information, fewer words).
        let colorNote = paneLabel("Full card tints the whole note; Left bar draws the colour as a strip on the card's left edge.", in: pane, y: 196)
        colorNote.textColor = SNTheme.secondaryText
        colorNote.maximumNumberOfLines = 2
        colorNote.lineBreakMode = .byWordWrapping
        colorNote.frame = NSRect(x: 14, y: 196, width: 336, height: 32)

        paneSectionLabel("Density", in: pane, y: 154)
        let densityControl = SNSegmentedView(frame: NSRect(x: 14, y: 111, width: 200, height: 26))
        densityControl.labels = ["Standard", "Compact"]
        densityControl.selectedSegment = Preferences.density == .compact ? 1 : 0
        densityControl.onSelect = { [weak self] segment in self?.densityChanged(segment: segment) }
        pane.addSubview(densityControl)
        let densityNote = paneLabel("Compact turns note lists into one-line rows with a capture field and keyboard hints — a triage view.", in: pane, y: 71)
        densityNote.textColor = SNTheme.secondaryText
        densityNote.maximumNumberOfLines = 2
        densityNote.lineBreakMode = .byWordWrapping
        densityNote.frame = NSRect(x: 14, y: 71, width: 336, height: 32)
        return pane
    }

    private func buildEditorPane(frame: NSRect) -> NSView {
        let pane = NSView(frame: frame)
        paneTitle("Editor", in: pane)

        paneSectionLabel("Editing", in: pane, y: 404)
        let markup = paneCheckbox("Show Markdown markup (reveal **, ::, # while editing)",
                                  in: pane, y: 367, action: #selector(markupChanged(_:)))
        markup.state = UserDefaults.standard.bool(forKey: Preferences.showMarkupKey) ? .on : .off

        _ = paneLabel("Body text size:", in: pane, y: 339)
        fontSizeStepper = NSStepper()
        fontSizeStepper.minValue = 11
        fontSizeStepper.maxValue = 16
        fontSizeStepper.increment = 0.5
        fontSizeStepper.doubleValue = Preferences.bodyFontSize
        fontSizeStepper.target = self
        fontSizeStepper.action = #selector(fontSizeChanged(_:))
        fontSizeStepper.frame = NSRect(x: 14, y: 311, width: 20, height: 24)
        pane.addSubview(fontSizeStepper)
        fontSizeLabel = NSTextField(labelWithString: "")
        fontSizeLabel.font = NSFont.systemFont(ofSize: 12)
        fontSizeLabel.textColor = SNTheme.primaryText
        fontSizeLabel.frame = NSRect(x: 42, y: 313, width: 200, height: 18)
        pane.addSubview(fontSizeLabel)
        let note = paneLabel("Also adjustable in the panel with ⌘+ and ⌘−.", in: pane, y: 285)
        note.textColor = SNTheme.secondaryText
        return pane
    }

    private func buildBackupsPane(frame: NSRect) -> NSView {
        let pane = NSView(frame: frame)
        paneTitle("Backups", in: pane)

        paneSectionLabel("Snapshots", in: pane, y: 404)
        _ = paneLabel("SilverNotes snapshots its store as you work and keeps the 7 newest copies.", in: pane, y: 369)
        backupsCountLabel = NSTextField(labelWithString: "")
        backupsCountLabel.font = NSFont.systemFont(ofSize: 12)
        backupsCountLabel.textColor = SNTheme.primaryText
        backupsCountLabel.frame = NSRect(x: 14, y: 343, width: 336, height: 18)
        pane.addSubview(backupsCountLabel)
        backupsRecentLabel = NSTextField(labelWithString: "")
        backupsRecentLabel.font = NSFont.systemFont(ofSize: 12)
        backupsRecentLabel.textColor = SNTheme.primaryText
        backupsRecentLabel.frame = NSRect(x: 14, y: 317, width: 336, height: 18)
        pane.addSubview(backupsRecentLabel)

        let openButton = hairlineButton("Open Backups Folder", action: #selector(openBackupsFolder))
        openButton.font = NSFont.systemFont(ofSize: 12)
        openButton.frame = NSRect(x: 14, y: 283, width: 180, height: 24)
        pane.addSubview(openButton)
        return pane
    }

    private func buildShortcutsPane(frame: NSRect) -> NSView {
        let pane = NSView(frame: frame)
        paneTitle("Shortcuts", in: pane)

        paneSectionLabel("Reference", in: pane, y: 404)
        let lines = """
        Control + Option + Command + Space — show / hide the panel
        Esc — close the toolbar, then the panel
        ⌘+ / ⌘− — body text size up / down
        ⌘F — search
        ⌘N — new note

        On the active note card:
        ⌥⌘P — pin / unpin the note
        ⌥⌘⏎ — fold / unfold the note
        ⌥⌘1 / ⌥⌘2 / ⌥⌘3 — Standard / Plain Text / Code mode
        Double-click a card's bottom strip — fold / unfold
        Press and hold a card's bottom strip, then drag — reorder

        In Compact density:
        ↑ / ↓ — move between rows
        ⏎ — open the selected row into its card
        Return in the capture field — file the note
        """
        let field = NSTextField(labelWithString: lines)
        field.font = NSFont.systemFont(ofSize: 12)
        field.textColor = SNTheme.primaryText
        field.maximumNumberOfLines = 0
        field.lineBreakMode = .byWordWrapping
        field.frame = NSRect(x: 14, y: 24, width: 336, height: 363)
        pane.addSubview(field)
        return pane
    }

    // MARK: Actions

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

/// Variation B checkbox (v0.7.8): an 18 pt rounded square drawn in
/// the app's own language — hairline border and no fill when off,
/// the steel accent fill with a white check when on — with the
/// title beside it in the primary text colour. The stock switch
/// drew a near-black box when checked and a placeholder-grey one
/// when not, clashing with everything around it (Femi's Nov 30
/// Settings screenshot). Toggle behaviour (state flips, then the
/// action fires) is AppKit's, via the .toggle button type.
private final class SNCheckboxButton: NSButton {

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setButtonType(.toggle)
        bezelStyle = .inline
        isBordered = false
        imagePosition = .noImage
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func draw(_ dirtyRect: NSRect) {
        let boxSize: CGFloat = 18
        let box = NSRect(x: 0, y: (bounds.height - boxSize) / 2, width: boxSize, height: boxSize)
        let path = NSBezierPath(roundedRect: box, xRadius: 5, yRadius: 5)
        if state == .on {
            SNTheme.accentFill.setFill()
            path.fill()
            let check = NSBezierPath()
            check.move(to: NSPoint(x: box.minX + 4, y: box.midY + 0.5))
            check.line(to: NSPoint(x: box.minX + 7.5, y: box.midY - 3))
            check.line(to: NSPoint(x: box.minX + 14, y: box.midY + 4.5))
            check.lineWidth = 2
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            NSColor.white.setStroke()
            check.stroke()
        } else {
            SNTheme.hairline.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
        let titleFont = font ?? NSFont.systemFont(ofSize: 12)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: SNTheme.primaryText
        ]
        let titleSize = (title as NSString).size(withAttributes: attrs)
        (title as NSString).draw(at: NSPoint(x: box.maxX + 8,
                                             y: (bounds.height - titleSize.height) / 2),
                                 withAttributes: attrs)
    }
}

/// Variation B segmented control (v0.7.8): a muted track (radius
/// 8); the selected segment wears the accent tint with accent
/// semibold text, the rest sit in secondary text. The stock
/// control's system-blue selection was a second, brighter blue
/// that fought the sidebar's steel, and it cannot be retinted.
private final class SNSegmentedView: NSView {

    var labels: [String] = [] { didSet { needsDisplay = true } }
    var selectedSegment: Int = 0 { didSet { needsDisplay = true } }
    var onSelect: ((Int) -> Void)?

    override func draw(_ dirtyRect: NSRect) {
        let track = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
        SNTheme.segmentedTrack.setFill()
        track.fill()
        guard !labels.isEmpty else { return }
        let segmentWidth = bounds.width / CGFloat(labels.count)
        if selectedSegment >= 0, selectedSegment < labels.count {
            let selected = NSRect(x: segmentWidth * CGFloat(selectedSegment) + 2, y: 2,
                                  width: segmentWidth - 4, height: bounds.height - 4)
            let path = NSBezierPath(roundedRect: selected, xRadius: 6, yRadius: 6)
            SNTheme.accentTint.setFill()
            path.fill()
        }
        for (index, label) in labels.enumerated() {
            let isSelected = index == selectedSegment
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: isSelected ? .semibold : .regular),
                .foregroundColor: isSelected ? SNTheme.accent : SNTheme.secondaryText
            ]
            let size = (label as NSString).size(withAttributes: attrs)
            (label as NSString).draw(at: NSPoint(x: segmentWidth * CGFloat(index) + (segmentWidth - size.width) / 2,
                                                 y: (bounds.height - size.height) / 2),
                                     withAttributes: attrs)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !labels.isEmpty else { return }
        let point = convert(event.locationInWindow, from: nil)
        let segmentWidth = bounds.width / CGFloat(labels.count)
        let index = min(max(Int(point.x / segmentWidth), 0), labels.count - 1)
        if index != selectedSegment {
            selectedSegment = index
            onSelect?(index)
        }
    }
}
