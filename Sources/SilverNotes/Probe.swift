import AppKit

/// CI probe (Dec 2026): the SilverNotes counterpart of the clean-machine
/// check built for ClipKeep. There is no way to run a real Mac app in a
/// browser tab, so the next best thing is a fresh GitHub Mac runner:
/// build-app.sh launches the built app with `--sn-probe` on CI, and this
/// mode drives the REAL app — real panel, real store (redirected to a
/// throwaway directory via SILVERNOTES_STORE_BASE), real hit-testing —
/// through the checks that used to need a person at a Mac:
///
///   1. the panel opens and lands on screen
///   2. a checklist circle click toggles the task (issue #34's path,
///      end to end, through hit-testing — not the helper directly)
///   3. fold collapses a card and unfold restores its body (#30/#40)
///   4. Settings opens
///   5. the wider visual record (Dec 4 extension): Folders home, the
///      gear menu, Trash, an empty folder, and the panel + Settings
///      again under the Dark appearance — so every release ships with
///      pictures of the surfaces a visual audit grades, not just the
///      two the first probe captured.
///
/// It screenshots the panel/Settings along the way and writes a
/// plain-text report (also printed to stdout, so it lands in the CI
/// log) into the directory named by SN_PROBE_OUTPUT. Inert in normal
/// use: nothing here runs unless the launch flag is present, and the
/// probe always exits the process when it finishes.
enum Probe {

    static var isEnabled: Bool {
        CommandLine.arguments.contains("--sn-probe")
    }

    private static var outputDirectory: URL {
        if let raw = ProcessInfo.processInfo.environment["SN_PROBE_OUTPUT"], !raw.isEmpty {
            return URL(fileURLWithPath: raw)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("sn-probe-output", isDirectory: true)
    }

    private static var results: [(name: String, pass: Bool, detail: String)] = []
    private static var checklistID: UUID?
    private static var longNoteID: UUID?
    private static var emptyFolderID: UUID?
    private static var expandedCardHeight: CGFloat = 0

    private static func check(_ name: String, _ pass: Bool, _ detail: String = "") {
        results.append((name, pass, detail))
        print("PROBE \(pass ? "PASS" : "FAIL"): \(name)\(detail.isEmpty ? "" : " — \(detail)")")
    }

    private static func after(_ delay: TimeInterval, _ block: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: block)
    }

    // MARK: Entry

    static func begin() {
        try? FileManager.default.createDirectory(at: outputDirectory,
                                                 withIntermediateDirectories: true)
        // Hard watchdog: whatever happens above, the probe never leaves
        // a CI job hanging on a running app.
        after(90) {
            writeReportAndExit(code: 2, note: "watchdog fired — probe did not finish")
        }
        Preferences.registerDefaults()
        Preferences.applyAppearanceOverride()
        NoteStore.shared.load()
        PanelController.shared.setUp()
        after(0.4) { seedAndShow() }
    }

    private static func seedAndShow() {
        let store = NoteStore.shared
        let folder = store.createFolder(name: "Probe")
        let checklist = store.createNote(in: folder.id,
                                         body: "- [ ] Buy milk\n- [ ] Eggs")
        checklistID = checklist.id
        let longNote = store.createNote(in: folder.id,
                                        body: "Probe long note\n" + (1...30).map { "Line \($0) of the probe long note, here to give the list some scroll." }.joined(separator: "\n"))
        longNoteID = longNote.id
        _ = store.createNote(in: folder.id, body: "Probe plain note\nA short ordinary note.")
        // Fixtures for the wider captures: an empty folder (empty-state
        // shot) and a trashed note (Trash shot).
        let empty = store.createFolder(name: "Probe Empty")
        emptyFolderID = empty.id
        let trashed = store.createNote(in: folder.id,
                                       body: "Probe trashed note\nThis note was deleted on purpose, for the Trash capture.")
        store.moveToTrash(id: trashed.id)
        PanelController.shared.show()
        after(1.6) { stepPanelAndClick() }
    }

    // MARK: Steps

    private static func stepPanelAndClick() {
        check("panel is visible and on screen", PanelController.shared.panelIsVisible)
        // The panel's first presentation is the Folders home — capture
        // it before navigating away (Dec 4 visual-record extension).
        let content = PanelController.shared.contentController
        check("panel opens on the Folders home",
              content.presentation == .folders,
              "presentation: \(content.presentation)")
        if let panelWindow = panelWindow() {
            snapshot(panelWindow.contentView, name: "06-folders.png")
        }
        PanelController.shared.contentController.openAllNotes()
        after(0.7) {
            guard let panelWindow = panelWindow() else {
                check("panel window reachable", false)
                finish()
                return
            }
            guard let (card, _) = checklistCardAndEditor() else {
                check("checklist card present in All Notes", false)
                finish()
                return
            }
            check("checklist card present in All Notes", true)
            // Read-more round (v0.7.14): the capped long note's chip
            // counts its hidden lines and the cap fade is showing.
            let root = PanelController.shared.contentController.view
            let longCard = longNoteID.flatMap { id in
                allCards(in: root).first(where: { $0.noteID == id })
            }
            check("Read more chip counts the hidden lines",
                  longCard?.readMoreButton.title.contains("more line") == true
                    && longCard?.capFadeView.isHidden == false,
                  "title: \(longCard?.readMoreButton.title ?? "long-note card not found")")
            expandedCardHeight = card.frame.height
            // The card can sit below the list's visible viewport (the
            // first probe run clicked at window coordinates that landed
            // on a different card entirely — the checklist was off the
            // bottom). Scroll it into view before aiming, exactly as a
            // user would.
            card.scrollToVisible(card.bounds)
            after(0.5) {
                snapshot(panelWindow.contentView, name: "01-all-notes.png")
                guard let (_, editor) = checklistCardAndEditor() else {
                    check("checklist editor reachable after scroll", false)
                    finish()
                    return
                }
                clickTick(in: editor, window: panelWindow, taskIndex: 0)
                after(0.9) {
                    let body = checklistID.flatMap { NoteStore.shared.note(id: $0)?.body } ?? ""
                    let progress = checklistID.flatMap { NoteStore.shared.note(id: $0)?.taskProgress }
                    let checked = body.contains("- [x] Buy milk") && progress?.done == 1 && progress?.total == 2
                    check("clicking the circle checks the task",
                          checked,
                          "body now: \(body.replacingOccurrences(of: "\n", with: " | "))")
                    snapshot(panelWindow.contentView, name: "02-after-click.png")
                    guard checked else {
                        // Without a checked task the uncheck step can
                        // only pass vacuously — record it honestly.
                        check("clicking the circle again unchecks the task",
                              false, "not attempted — the check step failed")
                        stepFold()
                        return
                    }
                    // Click the same circle again — it must uncheck.
                    if let (_, editor2) = checklistCardAndEditor() {
                        clickTick(in: editor2, window: panelWindow, taskIndex: 0)
                    }
                    after(0.9) {
                        let body2 = checklistID.flatMap { NoteStore.shared.note(id: $0)?.body } ?? ""
                        check("clicking the circle again unchecks the task",
                              body2.contains("- [ ] Buy milk"))
                        stepFold()
                    }
                }
            }
        }
    }

    private static func stepFold() {
        guard let id = checklistID else { finish(); return }
        NoteStore.shared.setNoteFolded(id: id, folded: true)
        after(0.7) {
            let folded = checklistCardAndEditor()
            let foldedHeight = folded?.card.frame.height ?? 0
            check("fold collapses the card",
                  foldedHeight > 0 && foldedHeight < expandedCardHeight - 20,
                  "expanded \(Int(expandedCardHeight)) pt, folded \(Int(foldedHeight)) pt")
            // Keep the card in the viewport so the screenshot shows it.
            if let folded { folded.card.scrollToVisible(folded.card.bounds) }
            after(0.4) {
                if let panelWindow = panelWindow() {
                    snapshot(panelWindow.contentView, name: "03-folded.png")
                }
                NoteStore.shared.setNoteFolded(id: id, folded: false)
                after(0.7) {
                    let restored = checklistCardAndEditor()
                    let restoredHeight = restored?.card.frame.height ?? 0
                    let editorHeight = restored?.editor.frame.height ?? 0
                    check("unfold restores the card body",
                          abs(restoredHeight - expandedCardHeight) <= 2 && editorHeight > 0,
                          "restored \(Int(restoredHeight)) pt, editor \(Int(editorHeight)) pt")
                    if let restored { restored.card.scrollToVisible(restored.card.bounds) }
                    after(0.4) {
                        if let panelWindow = panelWindow() {
                            snapshot(panelWindow.contentView, name: "04-unfolded.png")
                        }
                        stepGearMenu()
                    }
                }
            }
        }
    }

    // MARK: Wider visual record (Dec 4 extension)

    /// Opens the checklist card's gear menu through its real footer
    /// button and captures the menu panel — the menu's render (rows,
    /// colour swatches, surfaces) is otherwise invisible to CI.
    private static func stepGearMenu() {
        guard let (card, _) = checklistCardAndEditor(),
              let panelWindow = panelWindow() else {
            check("gear menu opens from a card", false, "card or panel missing")
            stepTrash()
            return
        }
        card.scrollToVisible(card.bounds)
        after(0.4) {
            guard let gear = findButton(in: card, toolTip: "Note options") else {
                check("gear menu opens from a card", false, "gear button not found")
                stepTrash()
                return
            }
            gear.performClick(nil)
            after(0.8) {
                let menuPanel = NSApp.windows.first {
                    $0.isVisible && $0 !== panelWindow && $0 is NSPanel
                }
                check("gear menu opens from a card", menuPanel != nil)
                if let menuPanel {
                    snapshot(menuPanel.contentView, name: "07-gear-menu.png")
                }
                GearMenu.dismissIfOpen()
                after(0.3) { stepTrash() }
            }
        }
    }

    private static func stepTrash() {
        let content = PanelController.shared.contentController
        content.openTrash()
        after(0.7) {
            check("Trash view opens", content.presentation == .trash,
                  "presentation: \(content.presentation)")
            if let panelWindow = panelWindow() {
                snapshot(panelWindow.contentView, name: "08-trash.png")
            }
            stepEmptyFolder()
        }
    }

    private static func stepEmptyFolder() {
        guard let emptyID = emptyFolderID else { stepSettings(); return }
        let content = PanelController.shared.contentController
        content.openFolder(emptyID)
        after(0.7) {
            check("empty folder opens", content.presentation == .notes(folderID: emptyID),
                  "presentation: \(content.presentation)")
            if let panelWindow = panelWindow() {
                snapshot(panelWindow.contentView, name: "09-empty-folder.png")
            }
            stepSettings()
        }
    }

    /// Second pass under the Dark appearance: the panel back on All
    /// Notes and Settings again. The check compares the dark panel
    /// render against the light one — identical bytes would mean the
    /// appearance flip never reached the views.
    private static func stepDark() {
        Preferences.appearanceOverride = .dark
        Preferences.applyAppearanceOverride()
        let content = PanelController.shared.contentController
        content.openAllNotes()
        after(1.1) {
            if let panelWindow = panelWindow() {
                snapshot(panelWindow.contentView, name: "10-all-notes-dark.png")
            }
            let light = try? Data(contentsOf: outputDirectory.appendingPathComponent("01-all-notes.png"))
            let dark = try? Data(contentsOf: outputDirectory.appendingPathComponent("10-all-notes-dark.png"))
            check("dark appearance changes the panel render",
                  light != nil && dark != nil && light != dark,
                  "light \(light?.count ?? 0) bytes, dark \(dark?.count ?? 0) bytes")
            SettingsController.shared.show()
            after(1.0) {
                let panel = panelWindow()
                let settings = NSApp.windows.first {
                    $0.isVisible && $0 !== panel && $0.frame.width > 100
                }
                check("Settings opens in dark appearance", settings != nil)
                if let settings {
                    snapshot(settings.contentView, name: "11-settings-dark.png")
                    settings.close()
                }
                Preferences.appearanceOverride = .system
                Preferences.applyAppearanceOverride()
                finish()
            }
        }
    }

    private static func findButton(in view: NSView, toolTip: String) -> NSButton? {
        if let button = view as? NSButton, button.toolTip == toolTip { return button }
        for sub in view.subviews {
            if let found = findButton(in: sub, toolTip: toolTip) { return found }
        }
        return nil
    }

    private static func stepSettings() {
        SettingsController.shared.show()
        after(1.0) {
            let panel = panelWindow()
            let settings = NSApp.windows.first {
                $0.isVisible && $0 !== panel && $0.frame.width > 100
            }
            check("Settings window opens", settings != nil)
            if let settings {
                // Every pane checkbox is built at 332×20 by the one
                // factory; a title wider than the row truncates with
                // an ellipsis in the real window (the Hot Side title
                // did exactly this until the Dec 2026 cleanup). The
                // glyph + gap take roughly 28 pt of the row.
                if let content = settings.contentView {
                    let offenders = checkboxTitlesTooWide(in: content)
                    check("Settings checkbox titles fit their rows",
                          offenders.isEmpty,
                          offenders.joined(separator: "; "))
                }
                snapshot(settings.contentView, name: "05-settings.png")
                settings.close()
            }
            stepDark()
        }
    }

    // MARK: Driving helpers (mirrors of the NoteCardBehaviourTests path)

    private static func panelWindow() -> NSWindow? {
        PanelController.shared.contentController.view.window
    }

    /// Every NoteCardView in the panel, found by walking the real view
    /// tree — the same tree a click's hit test walks.
    private static func allCards(in view: NSView) -> [NoteCardView] {
        var found: [NoteCardView] = []
        if let card = view as? NoteCardView { found.append(card) }
        for sub in view.subviews { found.append(contentsOf: allCards(in: sub)) }
        return found
    }

    private static func checklistCardAndEditor() -> (card: NoteCardView, editor: NoteTextView)? {
        guard let id = checklistID else { return nil }
        let root = PanelController.shared.contentController.view
        root.layoutSubtreeIfNeeded()
        guard let card = allCards(in: root).first(where: { $0.noteID == id }) else { return nil }
        for sub in card.subviews {
            if let scroll = sub as? NSScrollView,
               let textView = scroll.documentView as? NoteTextView {
                textView.layoutManager?.ensureLayout(for: textView.textContainer!)
                return (card, textView)
            }
        }
        return nil
    }

    /// The centre of the drawn tick, computed exactly as the layout
    /// manager draws it (same maths as the behaviour tests).
    private static func tickCentre(in editor: NoteTextView, taskIndex: Int) -> NSPoint? {
        guard editor.taskMarkers.indices.contains(taskIndex),
              let layoutManager = editor.layoutManager,
              let container = editor.textContainer else { return nil }
        let marker = editor.taskMarkers[taskIndex]
        let glyphRange = layoutManager.glyphRange(forCharacterRange: marker.checkboxCharRange,
                                                  actualCharacterRange: nil)
        let bounds = layoutManager.boundingRect(forGlyphRange: glyphRange, in: container)
        let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphRange.location,
                                                      effectiveRange: nil)
        return NSPoint(x: bounds.midX + editor.textContainerInset.width,
                       y: fragment.midY + editor.textContainerInset.height)
    }

    /// A real click, delivered the way AppKit delivers it: hit-test the
    /// panel at the tick's window point, then mouseDown on the hit view.
    private static func clickTick(in editor: NoteTextView, window: NSWindow, taskIndex: Int) {
        guard let tick = tickCentre(in: editor, taskIndex: taskIndex) else {
            check("tick point computable for task \(taskIndex)", false)
            return
        }
        let windowPoint = editor.convert(tick, to: nil)
        let hit = window.contentView?.hitTest(windowPoint)
        let event = NSEvent.mouseEvent(with: .leftMouseDown, location: windowPoint,
                                       modifierFlags: [], timestamp: 0,
                                       windowNumber: window.windowNumber, context: nil,
                                       eventNumber: 1, clickCount: 1, pressure: 1)!
        hit?.mouseDown(with: event)
    }

    /// Titles of pane checkboxes (the 332×20 factory geometry) whose
    /// rendered text is wider than the row leaves room for.
    private static func checkboxTitlesTooWide(in root: NSView) -> [String] {
        var offenders: [String] = []
        func walk(_ view: NSView) {
            if let button = view as? NSButton,
               abs(button.frame.width - 332) < 1, abs(button.frame.height - 20) < 1 {
                let font = button.font ?? NSFont.systemFont(ofSize: 13)
                let titleWidth = (button.title as NSString).size(withAttributes: [.font: font]).width
                if titleWidth + 28 > button.frame.width {
                    offenders.append("\(button.title) (\(Int(titleWidth)) pt)")
                }
            }
            for sub in view.subviews { walk(sub) }
        }
        walk(root)
        return offenders
    }

    // MARK: Output

    private static func snapshot(_ view: NSView?, name: String) {
        guard let view else { return }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: outputDirectory.appendingPathComponent(name))
        }
    }

    private static func finish() {
        let allPass = results.allSatisfy { $0.pass }
        writeReportAndExit(code: allPass ? 0 : 1, note: "")
    }

    private static func writeReportAndExit(code: Int32, note: String) {
        var lines = ["SilverNotes CI probe — \(ISO8601DateFormatter().string(from: Date()))",
                     "App version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")"]
        if !note.isEmpty { lines.append("NOTE: \(note)") }
        for result in results {
            lines.append("\(result.pass ? "PASS" : "FAIL"): \(result.name)\(result.detail.isEmpty ? "" : " — \(result.detail)")")
        }
        let passed = results.filter { $0.pass }.count
        lines.append("Summary: \(passed)/\(results.count) checks passed")
        let text = lines.joined(separator: "\n") + "\n"
        try? text.write(to: outputDirectory.appendingPathComponent("probe-report.txt"),
                        atomically: true, encoding: .utf8)
        print(text)
        exit(code)
    }
}
