import AppKit
import AVFoundation
import ImageIO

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
    private static var plainNoteID: UUID?
    private static var emptyFolderID: UUID?
    private static var expandedCardHeight: CGFloat = 0
    private static var filmFrames: [Data] = []
    private static var filmError: String?
    private static var filmBytes = 0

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
        let plain = store.createNote(in: folder.id,
                                     body: "Probe plain note\nA short ordinary note.\nBrand colour: #3F6EA5 steel")
        plainNoteID = plain.id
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
            // Capture bundle (v0.8.0): the plain note's seeded hex
            // code must reach the layout manager as a drawn swatch,
            // in the app's own steel.
            let plainCard = plainNoteID.flatMap { id in
                allCards(in: root).first(where: { $0.noteID == id })
            }
            var swatchFound = false
            if let plainCard = plainCard {
                for sub in plainCard.subviews {
                    if let scroll = sub as? NSScrollView,
                       let textView = scroll.documentView as? NoteTextView,
                       let swatches = textView.snLayoutManager?.colorSwatches {
                        swatchFound = swatches.contains {
                            abs($0.red - 63.0 / 255) < 0.01
                                && abs($0.green - 110.0 / 255) < 0.01
                                && abs($0.blue - 165.0 / 255) < 0.01
                        }
                    }
                }
            }
            check("colour swatch renders for the seeded hex code", swatchFound,
                  "plain card found: \(plainCard != nil)")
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
                        stepFilm()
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
                        stepFilm()
                    }
                }
            }
        }
    }

    // MARK: Probe film (Dec 4, 2026)
    //
    // The ClipKeep probe film, ported: the stills come from
    // rendering the panel's own views (cacheDisplay), so a
    // recording is the same trick on a timer — play scripted
    // beats, grab a frame at each, encode panel.mp4 with
    // AVAssetWriter, and write a film-sheet.png contact sheet.
    // The beats are chosen for motion the stills cannot grade:
    // above all the Read more expand/collapse animation
    // (v0.7.14, 0.25 s), plus the checklist tick toggle. The
    // film is evidence, never a gate: a failure lands in the
    // report and every check still runs. Frames are drawn
    // into the encoder UNFLIPPED — the ClipKeep film came out
    // upside down with a flip in the draw; settled there by
    // extracting frames and testing transforms.

    /// H.264 needs even frame dimensions.
    static func evenDimension(_ v: Int) -> Int { v & ~1 }

    private static func stepFilm() {
        guard let panelWindow = panelWindow() else { stepFold(); return }
        let root = PanelController.shared.contentController.view
        let longCard = longNoteID.flatMap { id in
            allCards(in: root).first(where: { $0.noteID == id })
        }
        var beats: [(action: () -> Void, frames: Int, interval: Double)] = []
        beats.append(({}, 5, 0.09))
        if let longCard {
            beats.append(({ _ = longCard.scrollToVisible(longCard.bounds) }, 3, 0.09))
            // Expand, then collapse — 14 frames at 50 ms spans
            // the 0.25 s animation and its settle.
            beats.append(({ longCard.readMoreButton.performClick(nil) }, 14, 0.05))
            beats.append(({ longCard.readMoreButton.performClick(nil) }, 14, 0.05))
        }
        beats.append(({
            if let (card, _) = checklistCardAndEditor() {
                card.scrollToVisible(card.bounds)
            }
        }, 3, 0.09))
        // Tick the first task and untick it (net zero — the
        // probe's own click checks already ran). The editor is
        // re-fetched inside each beat: a state change can
        // rebuild the card's text view.
        for _ in 0..<2 {
            beats.append(({
                if let (_, editor) = checklistCardAndEditor(),
                   tickCentre(in: editor, taskIndex: 0) != nil {
                    clickTick(in: editor, window: panelWindow, taskIndex: 0)
                }
            }, 5, 0.09))
        }
        runFilmBeats(beats, index: 0)
    }

    private static func runFilmBeats(_ beats: [(action: () -> Void, frames: Int, interval: Double)], index: Int) {
        guard index < beats.count else { finishFilm(); return }
        let beat = beats[index]
        beat.action()
        captureFilmBurst(remaining: beat.frames, interval: beat.interval) {
            runFilmBeats(beats, index: index + 1)
        }
    }

    private static func captureFilmBurst(remaining: Int, interval: Double, then: @escaping () -> Void) {
        captureFilmFrame()
        guard remaining > 1 else { then(); return }
        after(interval) {
            captureFilmBurst(remaining: remaining - 1, interval: interval, then: then)
        }
    }

    private static func captureFilmFrame() {
        guard let view = panelWindow()?.contentView else { return }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        // Frames ride as PNG data so the encoder and the
        // contact sheet decode the same standard image type.
        if let data = rep.representation(using: .png, properties: [:]) {
            filmFrames.append(data)
        }
    }

    private static func finishFilm() {
        writeFilmSheet()
        if filmFrames.isEmpty {
            filmError = "no frames captured"
        } else if let error = encodeFilm() {
            filmError = error
        } else {
            let url = outputDirectory.appendingPathComponent("panel.mp4")
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            filmBytes = (attrs?[.size] as? Int) ?? 0
        }
        stepFold()
    }

    private static func filmImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// Encode the frames as an H.264 MP4 at a fixed 12 fps.
    /// Returns nil on success, an error string on failure.
    private static func encodeFilm(fps: Int32 = 12) -> String? {
        guard let firstData = filmFrames.first,
              let first = filmImage(from: firstData) else { return "no frames" }
        let w = evenDimension(first.width)
        let h = evenDimension(first.height)
        guard w > 0, h > 0 else { return "bad frame size \(first.width)x\(first.height)" }
        let url = outputDirectory.appendingPathComponent("panel.mp4")
        try? FileManager.default.removeItem(at: url)
        let writer: AVAssetWriter
        do {
            writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        } catch { return "writer init: \(error.localizedDescription)" }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: w,
            AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 2_500_000]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w,
            kCVPixelBufferHeightKey as String: h
        ])
        guard writer.canAdd(input) else { return "writer refused the input" }
        writer.add(input)
        guard writer.startWriting() else {
            return "start: \(writer.error?.localizedDescription ?? "unknown")"
        }
        writer.startSession(atSourceTime: .zero)
        var index: Int64 = 0
        for frameData in filmFrames {
            guard let frame = filmImage(from: frameData) else {
                return "a frame failed to decode"
            }
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
            guard let pool = adaptor.pixelBufferPool else { return "no pixel buffer pool" }
            var raw: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &raw) == kCVReturnSuccess,
                  let buffer = raw else { return "pixel buffer allocation failed" }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer),
               let ctx = CGContext(data: base, width: w, height: h, bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                ctx.draw(frame, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            if !adaptor.append(buffer, withPresentationTime: CMTime(value: index, timescale: fps)) {
                return "append: \(writer.error?.localizedDescription ?? "unknown")"
            }
            index += 1
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        guard writer.status == .completed else {
            return "finish: \(writer.error?.localizedDescription ?? "status \(writer.status.rawValue)")"
        }
        return nil
    }

    /// A 3×2 contact sheet of evenly-spread film frames — the
    /// film's contents at a glance, without playing the video.
    private static func writeFilmSheet() {
        guard filmFrames.count > 1,
              let firstData = filmFrames.first,
              let first = filmImage(from: firstData) else { return }
        let picks = [0, filmFrames.count / 5, 2 * filmFrames.count / 5,
                     3 * filmFrames.count / 5, 4 * filmFrames.count / 5,
                     filmFrames.count - 1]
        let cellW = first.width / 2, cellH = first.height / 2
        guard cellW > 0, cellH > 0,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cellW * 3, pixelsHigh: cellH * 2,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                         isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        for (i, pick) in picks.enumerated() {
            guard let frame = filmImage(from: filmFrames[min(pick, filmFrames.count - 1)]) else { continue }
            let x = CGFloat(i % 3) * CGFloat(cellW)
            let y = CGFloat(1 - i / 3) * CGFloat(cellH)
            ctx.cgContext.draw(frame, in: CGRect(x: x, y: y, width: CGFloat(cellW), height: CGFloat(cellH)))
        }
        NSGraphicsContext.restoreGraphicsState()
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: outputDirectory.appendingPathComponent("film-sheet.png"))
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
                stepTheme()
            }
        }
    }

    /// v0.9.0: the theme switch must recolour the panel — capture it
    /// in Silver, Refined and byte-compare against the Ember capture
    /// (01), then restore Ember, the default.
    private static func stepTheme() {
        Preferences.themeID = ThemePalette.silverRefined.id
        NotificationCenter.default.post(name: .snThemeDidChange, object: nil)
        after(1.1) {
            if let panelWindow = panelWindow() {
                snapshot(panelWindow.contentView, name: "12-theme-silver.png")
            }
            let ember = try? Data(contentsOf: outputDirectory.appendingPathComponent("01-all-notes.png"))
            let silver = try? Data(contentsOf: outputDirectory.appendingPathComponent("12-theme-silver.png"))
            check("theme switch recolours the panel",
                  ember != nil && silver != nil && ember != silver,
                  "ember \(ember?.count ?? 0) bytes, silver \(silver?.count ?? 0) bytes")
            Preferences.themeID = ThemePalette.paperEmber.id
            NotificationCenter.default.post(name: .snThemeDidChange, object: nil)
            finish()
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
        if let filmError {
            lines.append("Film: FAILED — \(filmError)")
        } else if filmBytes > 0 {
            lines.append("Film: panel.mp4, \(filmFrames.count) frames at 12 fps, \(filmBytes) bytes")
        } else {
            lines.append("Film: not recorded")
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
