import AppKit

/// The note gear menu, built to the design package instead of stock
/// NSMenu chrome (audits 1.9, 2.27, 4.18, 5.3): a 218 pt custom panel,
/// radius 10, near-opaque surface, 12.5 pt items, 10.5 pt uppercase
/// section labels in the tertiary grey, accent checkmarks, 11.5 pt
/// shortcut text, an accent hover wash, and a 140 ms appear animation
/// (scale 0.97 → 1 + fade). Items: Pin ⌥⌘P, Fold ⌥⌘⏎, Duplicate
/// (when a handler is supplied), Move to Folder ⇧⌘M (when a handler
/// is supplied; swaps the menu to its folder page), the COLOUR
/// swatch row, MODE Standard/Plain/Code ⌥⌘1/2/3, Clear Completed
/// Tasks, Export Note as Markdown…, Export Note as Image… (when a
/// handler is supplied).
final class GearMenu: NSObject {

    /// One folder as the Move to Folder page lists it.
    struct FolderItem {
        let id: UUID
        let name: String
        let color: NoteColorToken
    }

    struct Actions {
        var onPin: () -> Void
        var onFold: () -> Void
        /// Optional: the Duplicate row is only built when a handler is
        /// supplied (cards in the Trash pass nil — a trashed note is
        /// restored or deleted, not duplicated).
        var onDuplicate: (() -> Void)? = nil
        var onColor: (NoteColorToken) -> Void
        var onMode: (NoteMode) -> Void
        var onClearCompletedTasks: () -> Void
        var onExport: () -> Void
        /// Move to Folder (v0.8.0): the folder page is built when
        /// onMove is supplied. `folders` is every folder in store
        /// order; `recentFolderIDs` leads the page.
        var folders: [FolderItem] = []
        var currentFolderID: UUID? = nil
        var recentFolderIDs: [UUID] = []
        var onMove: ((UUID) -> Void)? = nil
        var onNewFolder: (() -> Void)? = nil
        /// Export Note as Image… (v0.8.0): row shown when supplied.
        var onExportImage: (() -> Void)? = nil
        /// Called on EVERY dismissal (action chosen, click-away, Esc,
        /// replaced by another menu) — the card uses it to drop the
        /// owner highlight it shows while its menu is open.
        var onDismiss: (() -> Void)? = nil
    }

    private static let shared = GearMenu()
    private var panel: NSPanel?
    private var actions: Actions?
    private var dismissCallback: (() -> Void)?
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var isOpen = false

    // Page-swap state (v0.8.0): the menu's two pages are rebuilt into
    // the same stack, and the panel refits around whichever is shown.
    private weak var anchorView: NSView?
    private var menuContent: NSView?
    private var menuStack: NSStackView?
    private var shownIsPinned = false
    private var shownIsFolded = false
    private var shownColor: NoteColorToken = .none
    private var shownMode: NoteMode = .standard

    static func show(relativeTo anchor: NSView,
                     isPinned: Bool, isFolded: Bool,
                     color: NoteColorToken, mode: NoteMode,
                     actions: Actions) {
        shared.present(relativeTo: anchor, isPinned: isPinned, isFolded: isFolded,
                       color: color, mode: mode, actions: actions)
    }

    static func dismissIfOpen() {
        if shared.isOpen { shared.dismiss(runAction: nil) }
    }

    // MARK: Build

    private func present(relativeTo anchor: NSView,
                         isPinned: Bool, isFolded: Bool,
                         color: NoteColorToken, mode: NoteMode,
                         actions: Actions) {
        dismiss(runAction: nil)
        self.actions = actions
        self.dismissCallback = actions.onDismiss
        self.anchorView = anchor
        self.shownIsPinned = isPinned
        self.shownIsFolded = isFolded
        self.shownColor = color
        self.shownMode = mode

        let content = NSView()
        content.wantsLayer = true
        content.layer?.backgroundColor = SNTheme.gearMenuBackground.cgColor
        content.layer?.cornerRadius = 10
        content.layer?.borderWidth = 1
        content.layer?.borderColor = SNTheme.gearMenuBorder.cgColor
        content.layer?.shadowColor = NSColor(srgbRed: 15/255, green: 20/255, blue: 35/255, alpha: 1).cgColor
        content.layer?.shadowOpacity = 0.28
        content.layer?.shadowRadius = 20
        content.layer?.shadowOffset = NSSize(width: 0, height: -14)

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 5),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -5),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 5),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -5),
            stack.widthAnchor.constraint(equalToConstant: 208),
        ])
        self.menuContent = content
        self.menuStack = stack

        buildMainPage()
        content.layoutSubtreeIfNeeded()
        let size = NSSize(width: 218, height: content.fittingSize.height)

        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = content
        panel.isReleasedWhenClosed = false
        self.panel = panel

        position(panel, size: size, relativeTo: anchor)
        PanelController.shared.beginChildInteraction()
        isOpen = true

        // Appear: 140 ms, scale 0.97 → 1 + fade (audit 5.3).
        panel.alphaValue = 0
        content.layer?.transform = CATransform3DMakeScale(0.97, 0.97, 1)
        panel.orderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            content.layer?.transform = CATransform3DIdentity
        }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, let panel = self.panel else { return }
            if !panel.frame.contains(NSEvent.mouseLocation) {
                self.dismiss(runAction: nil)
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self = self, self.isOpen else { return event }
            if event.keyCode == 53 { // Esc dismisses the menu first
                self.dismiss(runAction: nil)
                return nil
            }
            return event
        }
        // The global monitor above only sees clicks delivered to OTHER
        // apps; clicks inside the app (elsewhere in the panel, say)
        // reach this app's own windows and never touch it, so the menu
        // used to survive them. This local twin dismisses on any
        // in-app click outside the menu and consumes it, so the click
        // that closes the menu doesn't also trigger whatever it hit.
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self = self, self.isOpen, let panel = self.panel else { return event }
            if !panel.frame.contains(NSEvent.mouseLocation) {
                self.dismiss(runAction: nil)
                return nil
            }
            return event
        }
    }

    // MARK: Page builders

    private func clearStack() {
        guard let stack = menuStack else { return }
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
    }

    private func addRow(_ title: String, checked: Bool, shortcut: String?,
                        dotColor: NoteColorToken? = nil,
                        action: @escaping () -> Void) {
        guard let stack = menuStack else { return }
        let item = GearMenuRowView(title: title, checked: checked, shortcut: shortcut, dotColor: dotColor)
        item.onClick = { [weak self] in self?.dismiss(runAction: action) }
        stack.addArrangedSubview(item)
        item.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    /// A row that does NOT dismiss the menu (the Move to Folder row,
    /// which swaps the page instead of choosing an action).
    private func addPageRow(_ title: String, shortcut: String?, action: @escaping () -> Void) {
        guard let stack = menuStack else { return }
        let item = GearMenuRowView(title: title, checked: false, shortcut: shortcut)
        item.onClick = action
        stack.addArrangedSubview(item)
        item.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func addSeparator() {
        guard let stack = menuStack else { return }
        // The package's separator carries its 5 pt margin on both
        // sides (rubric §1.11). NSStackView only sets custom
        // spacing AFTER a view, so the top margin is applied to
        // the preceding row here; the bottom one is set after the
        // line itself, below.
        if let previous = stack.arrangedSubviews.last {
            stack.setCustomSpacing(5, after: previous)
        }
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = SNTheme.gearMenuSeparator.cgColor
        line.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(line)
        NSLayoutConstraint.activate([
            line.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -16),
            line.heightAnchor.constraint(equalToConstant: 1),
        ])
        // Separators carry the package's vertical rhythm via the
        // stack's custom spacing after them. (The stack left-aligns
        // the line; its width above insets the right side to match.)
        stack.setCustomSpacing(5, after: line)
    }

    private func addSectionLabel(_ title: String) {
        guard let stack = menuStack else { return }
        let label = NSTextField(labelWithString: "")
        label.attributedStringValue = NSAttributedString(
            string: title.uppercased(),
            attributes: [.font: NSFont.systemFont(ofSize: 10.5, weight: .bold),
                         .foregroundColor: SNTheme.tertiaryText,
                         .kern: 0.63])
        label.translatesAutoresizingMaskIntoConstraints = false
        let padded = NSView()
        padded.translatesAutoresizingMaskIntoConstraints = false
        padded.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: padded.leadingAnchor, constant: 8),
            label.topAnchor.constraint(equalTo: padded.topAnchor, constant: 4),
            label.bottomAnchor.constraint(equalTo: padded.bottomAnchor, constant: -2),
        ])
        stack.addArrangedSubview(padded)
        padded.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func buildMainPage() {
        guard let stack = menuStack else { return }
        clearStack()
        addRow("Pin", checked: shownIsPinned, shortcut: "⌥⌘P") { [weak self] in self?.actions?.onPin() }
        addRow("Fold", checked: shownIsFolded, shortcut: "⌥⌘⏎") { [weak self] in self?.actions?.onFold() }
        if actions?.onDuplicate != nil {
            addRow("Duplicate", checked: false, shortcut: nil) { [weak self] in self?.actions?.onDuplicate?() }
        }
        if actions?.onMove != nil {
            addPageRow("Move to Folder", shortcut: "⇧⌘M") { [weak self] in self?.buildFoldersPage() }
        }
        addSeparator()
        addSectionLabel("Colour")
        stack.addArrangedSubview(swatchRow(active: shownColor))
        addSeparator()
        addSectionLabel("Mode")
        let modeTitles: [NoteMode: String] = [.standard: "Standard", .plain: "Plain Text", .code: "Code"]
        for (index, noteMode) in NoteMode.allCases.enumerated() {
            addRow(modeTitles[noteMode] ?? noteMode.displayName,
                   checked: shownMode == noteMode,
                   shortcut: "⌥⌘\(index + 1)") { [weak self] in self?.actions?.onMode(noteMode) }
        }
        addSeparator()
        addRow("Clear Completed Tasks", checked: false, shortcut: nil) { [weak self] in self?.actions?.onClearCompletedTasks() }
        addRow("Export Note as Markdown…", checked: false, shortcut: nil) { [weak self] in self?.actions?.onExport() }
        if actions?.onExportImage != nil {
            addRow("Export Note as Image…", checked: false, shortcut: nil) { [weak self] in self?.actions?.onExportImage?() }
        }
        refitPanel()
    }

    /// The Move to Folder page (v0.8.0): recent folders first, then
    /// every folder in store order, the current one checked, and a
    /// New Folder… escape at the bottom.
    private func buildFoldersPage() {
        guard let actions = actions else { return }
        clearStack()
        addPageRow("‹  Move to Folder", shortcut: nil) { [weak self] in self?.buildMainPage() }
        addSeparator()
        let byID = Dictionary(uniqueKeysWithValues: actions.folders.map { ($0.id, $0) })
        let recents = actions.recentFolderIDs
            .filter { $0 != actions.currentFolderID }
            .compactMap { byID[$0] }
            .prefix(3)
        if !recents.isEmpty {
            addSectionLabel("Recent")
            for folder in recents { addFolderRow(folder) }
            addSectionLabel("All Folders")
        }
        for folder in actions.folders { addFolderRow(folder) }
        if actions.onNewFolder != nil {
            addSeparator()
            addRow("New Folder…", checked: false, shortcut: nil) { [weak self] in self?.actions?.onNewFolder?() }
        }
        refitPanel()
    }

    private func addFolderRow(_ folder: FolderItem) {
        let isCurrent = folder.id == actions?.currentFolderID
        addRow(folder.name, checked: isCurrent, shortcut: nil, dotColor: folder.color) { [weak self] in
            self?.actions?.onMove?(folder.id)
        }
    }

    /// Recomputes the panel's frame around a swapped page, keeping
    /// the same anchor-relative placement the menu opened with.
    private func refitPanel() {
        guard let panel = panel, let content = menuContent, let anchor = anchorView else { return }
        content.layoutSubtreeIfNeeded()
        let size = NSSize(width: 218, height: content.fittingSize.height)
        position(panel, size: size, relativeTo: anchor)
    }

    /// Below the anchor button, flipped above it when the PANEL's
    /// bottom edge is too close (v0.7.3: the boundary used to be the
    /// screen's, so near the panel's bottom the menu opened downward
    /// over the notes below and read as belonging to them); shifted
    /// left if it would run off the edge.
    private func position(_ panel: NSPanel, size: NSSize, relativeTo anchor: NSView) {
        guard let window = anchor.window else { return }
        let anchorScreen = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? anchorScreen
        let panelBounds = visible.intersection(window.frame)
        let boundary = panelBounds.isNull || panelBounds.isEmpty ? visible : panelBounds
        let origin = GearMenu.menuOrigin(anchorScreenRect: anchorScreen, boundary: boundary, size: size)
        panel.setFrame(NSRect(origin: origin, size: size), display: false)
    }

    /// Where the menu's frame origin goes: below the anchor when it
    /// fits inside the boundary, above it when below doesn't fit but
    /// above does, below again (overflowing) when neither fits.
    /// Shifted left when it would run past the boundary's right edge.
    /// Pure frame math, unit-tested.
    static func menuOrigin(anchorScreenRect: NSRect, boundary: NSRect, size: NSSize) -> NSPoint {
        var x = anchorScreenRect.minX
        if x + size.width > boundary.maxX - 4 { x = boundary.maxX - size.width - 4 }
        let belowY = anchorScreenRect.minY - 4 - size.height
        if belowY >= boundary.minY + 4 { return NSPoint(x: x, y: belowY) }
        let aboveY = anchorScreenRect.maxY + 4
        if aboveY + size.height <= boundary.maxY - 4 { return NSPoint(x: x, y: aboveY) }
        return NSPoint(x: x, y: belowY)
    }

    private func swatchRow(active: NoteColorToken) -> NSView {
        let rowView = NSView()
        rowView.translatesAutoresizingMaskIntoConstraints = false
        let tokens = NoteColorToken.gearMenuOrder
        var x: CGFloat = 8
        for token in tokens {
            let frame = NSRect(x: x, y: 2, width: 19, height: 19)
            let button = NSButton(frame: frame)
            button.title = ""
            button.isBordered = false
            button.wantsLayer = true
            button.layer?.cornerRadius = 9.5
            button.layer?.backgroundColor = SNTheme.swatch(for: token).cgColor
            button.layer?.borderWidth = 1
            button.layer?.borderColor = SNTheme.swatchBorder.cgColor
            button.toolTip = token.displayName
            button.target = self
            button.action = #selector(swatchClicked(_:))
            button.identifier = NSUserInterfaceItemIdentifier(token.rawValue)
            rowView.addSubview(button)
            if token == active {
                // Selected: 2 pt accent ring outset 4 pt (audit 4.14) —
                // an overlay ring, so the swatch itself stays 19×19.
                let ring = NSView(frame: frame.insetBy(dx: -4, dy: -4))
                ring.wantsLayer = true
                ring.layer?.cornerRadius = 13.5
                ring.layer?.borderWidth = 2
                ring.layer?.borderColor = SNTheme.accent.cgColor
                rowView.addSubview(ring)
            }
            x += 19 + 6
        }
        rowView.heightAnchor.constraint(equalToConstant: 27).isActive = true
        return rowView
    }

    @objc private func swatchClicked(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let token = NoteColorToken(rawValue: raw) else { return }
        dismiss(runAction: { [weak self] in self?.actions?.onColor(token) })
    }

    private func dismiss(runAction: (() -> Void)?) {
        guard isOpen else { return }
        isOpen = false
        if let monitor = globalClickMonitor { NSEvent.removeMonitor(monitor); globalClickMonitor = nil }
        if let monitor = localClickMonitor { NSEvent.removeMonitor(monitor); localClickMonitor = nil }
        if let monitor = localKeyMonitor { NSEvent.removeMonitor(monitor); localKeyMonitor = nil }
        panel?.orderOut(nil)
        panel = nil
        menuContent = nil
        menuStack = nil
        anchorView = nil
        let onDismiss = dismissCallback
        dismissCallback = nil
        onDismiss?()
        // Keep the panel's auto-hide suspended a beat past dismissal so
        // the click that closed the menu doesn't also close the panel.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            PanelController.shared.endChildInteraction()
        }
        runAction?()
        if runAction != nil { actions = nil }
    }
}

/// One clickable row of the custom gear menu: accent check slot (or
/// a folder colour dot, on the Move to Folder page), title,
/// right-aligned shortcut, accent hover wash.
private final class GearMenuRowView: NSView {
    var onClick: (() -> Void)?

    init(title: String, checked: Bool, shortcut: String?, dotColor: NoteColorToken? = nil) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        translatesAutoresizingMaskIntoConstraints = false

        let leading: NSView
        if let dotColor = dotColor {
            // Folder row (v0.8.0): the folder's colour as a 10 pt dot
            // centred in the check slot; the current folder's title
            // goes semibold (set below).
            let slot = NSView()
            slot.translatesAutoresizingMaskIntoConstraints = false
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 5
            dot.layer?.backgroundColor = SNTheme.swatch(for: dotColor).cgColor
            dot.layer?.borderWidth = 1
            dot.layer?.borderColor = SNTheme.swatchBorder.cgColor
            dot.translatesAutoresizingMaskIntoConstraints = false
            slot.addSubview(dot)
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 10),
                dot.heightAnchor.constraint(equalToConstant: 10),
                dot.centerXAnchor.constraint(equalTo: slot.centerXAnchor),
                dot.centerYAnchor.constraint(equalTo: slot.centerYAnchor),
            ])
            leading = slot
        } else {
            let check = NSTextField(labelWithString: checked ? "✓" : "")
            check.font = NSFont.systemFont(ofSize: 12.5, weight: .heavy)
            check.textColor = SNTheme.accent
            check.translatesAutoresizingMaskIntoConstraints = false
            leading = check
        }

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = NSFont.systemFont(ofSize: 12.5, weight: dotColor != nil && checked ? .semibold : .regular)
        titleLabel.textColor = SNTheme.gearMenuText
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(leading)
        addSubview(titleLabel)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),
            leading.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            leading.centerYAnchor.constraint(equalTo: centerYAnchor),
            leading.widthAnchor.constraint(equalToConstant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: leading.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        if let shortcut = shortcut {
            let label = NSTextField(labelWithString: shortcut)
            label.font = NSFont.systemFont(ofSize: 11.5)
            label.textColor = SNTheme.tertiaryText
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
            NSLayoutConstraint.activate([
                label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
                label.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
        }
    }

    required init?(coder: NSCoder) {
        // Rows are only ever built in code; this exists to satisfy NSCoding.
        super.init(coder: coder)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        layer?.backgroundColor = SNTheme.gearMenuHover.cgColor
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}
