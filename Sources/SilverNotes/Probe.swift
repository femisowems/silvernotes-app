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
        _ = store.createNote(in: folder.id,
                             body: "Probe long note\n" + (1...30).map { "Line \($0) of the probe long note, here to give the list some scroll." }.joined(separator: "\n"))
        _ = store.createNote(in: folder.id, body: "Probe plain note\nA short ordinary note.")
        PanelController.shared.show()
        after(1.6) { stepPanelAndClick() }
    }

    // MARK: Steps

    private static func stepPanelAndClick() {
        check("panel is visible and on screen", PanelController.shared.panelIsVisible)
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
                        stepSettings()
                    }
                }
            }
        }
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
            finish()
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
