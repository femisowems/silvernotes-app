import AppKit

extension NSView {
    /// The nearest ancestor scroll view, walking up from this view's
    /// superview and skipping `skipping` nearer scroll views first.
    /// Wheel redirection must NAME its target like this: AppKit
    /// delivers scrollWheel ONLY to the hit view — unlike key events
    /// it does not travel the responder chain on its own, and a plain
    /// view's default scrollWheel does nothing and forwards nothing.
    /// The v0.7.3 one-hop `nextResponder` forwarding therefore died at
    /// the first clip view and the list never scrolled (confirmed on
    /// camera in the v0.7.3 capture round, Nov 28).
    func enclosingScrollView(skipping: Int = 0) -> NSScrollView? {
        var remaining = skipping
        var view = superview
        while let candidate = view {
            if let scroll = candidate as? NSScrollView {
                if remaining == 0 { return scroll }
                remaining -= 1
            }
            view = candidate.superview
        }
        return nil
    }
}

/// A scroll view that never scrolls itself: wheel events are handed
/// directly to the panel's outer list scroll view. A note card's text
/// lives in one of these (the card sizes to its content; the list
/// does the scrolling) — a stock NSScrollView here swallows every
/// wheel event over a card, which is why scrolling felt broken
/// whenever the pointer was over a note (Femi, Nov 28).
final class PassthroughScrollView: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        enclosingScrollView()?.scrollWheel(with: event)
    }
}

/// A view that never takes a click: the Read-more cap fade
/// (v0.7.14) overlays the bottom of a capped card's text area, and
/// clicks there must reach the editor beneath it exactly as if the
/// fade were not drawn.
final class CapFadeView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The in-card editor for SilverNotes v0.1.0. The card IS the editor:
/// this text view holds the note's source text and renders hidden Markdown
/// by applying attributes only (see MarkdownEngine). Characters are never
/// added, removed, or rewritten by rendering, so:
/// - undo/redo only ever contains the user's own edits, never parser work;
/// - mode switches (Standard/Plain/Code) cannot mutate the source;
/// - IME composition is safe: rendering is suspended while marked text is
///   active and re-applied on commit (register §3.8, non-negotiable).
final class NoteTextView: NSTextView {

    var noteID: UUID?
    var mode: NoteMode = .standard {
        didSet {
            applyModeSettings()
            if !suppressesRenderOnPropertyChange { refreshRendering() }
        }
    }
    var showMarkup: Bool = false {
        didSet { if !suppressesRenderOnPropertyChange { refreshRendering() } }
    }

    /// While true, the `mode` / `showMarkup` observers above do NOT trigger
    /// a render. NoteCardView sets this during `configure(with:)` so a
    /// configuration pass renders exactly once (its own explicit call)
    /// instead of once per property assignment plus once more explicitly.
    var suppressesRenderOnPropertyChange = false
    private(set) var taskMarkers: [TaskMarker] = []
    /// Colour swatches from the latest render (v0.8.0), kept in step
    /// with what the layout manager is drawing.
    private(set) var colorSwatches: [ColorSwatch] = []

    /// Called when the user toggles a task checkbox by clicking it.
    var onTaskToggled: (() -> Void)?

    /// Called on ⌘⏎ — the keyboard twin of the checkbox click.
    /// Returns true when a task was toggled and the key is consumed.
    /// ⌥⌘⏎ is the panel's fold shortcut and is deliberately excluded.
    var onCommandReturn: (() -> Bool)?

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), !event.modifierFlags.contains(.option),
           (event.keyCode == 36 || event.keyCode == 76),
           onCommandReturn?() == true {
            return
        }
        // ⌘K — link the selection (v0.8.0). keyCode 40 is K on ANSI.
        if event.modifierFlags.contains(.command), !event.modifierFlags.contains(.option),
           !event.modifierFlags.contains(.shift), event.keyCode == 40 {
            EditorActions.insertLinkSmart(self)
            return
        }
        super.keyDown(with: event)
    }

    /// Plain initializer used by NoteCardView; NSTextView does not inherit
    /// a no-argument initializer once init(frame:textContainer:) is overridden.
    /// Builds the text stack by hand so the layout manager is the custom
    /// SNLayoutManager (marker-band highlights + drawn checklist ticks).
    init() {
        let storage = NSTextStorage()
        let layoutManager = SNLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)
        super.init(frame: .zero, textContainer: container)
        commonSetup()
    }

    /// The custom layout manager, when this view was built with one.
    var snLayoutManager: SNLayoutManager? { layoutManager as? SNLayoutManager }

    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        commonSetup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonSetup()
    }

    private func commonSetup() {
        isRichText = false               // source is plain text; styling is ours
        allowsUndo = true
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = true
        drawsBackground = false
        // Selection wash per the package (rubric §1.5):
        // rgba(63,110,165,0.32) instead of the system selection colour.
        selectedTextAttributes = [.backgroundColor: SNTheme.selectionBackground]
        defaultParagraphStyle = SNTheme.bodyParagraphStyle
        textContainerInset = NSSize(width: 6, height: 6)
        isVerticallyResizable = true
        isHorizontallyResizable = false
        textContainer?.widthTracksTextView = true
        textContainer?.heightTracksTextView = false
        textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        applyModeSettings()
    }

    private func applyModeSettings() {
        switch mode {
        case .standard, .plain:
            font = SNTheme.bodyFont
            // Typing attributes mirror the render pass (1.5 line height
            // included) so freshly typed text doesn't jump when the
            // debounced re-render lands.
            typingAttributes = [.font: SNTheme.bodyFont,
                                .foregroundColor: SNTheme.bodyText,
                                .paragraphStyle: SNTheme.bodyParagraphStyle]
            isAutomaticQuoteSubstitutionEnabled = false
            isAutomaticDashSubstitutionEnabled = false
            isContinuousSpellCheckingEnabled = true
        case .code:
            font = SNTheme.codeFont
            typingAttributes = [.font: SNTheme.codeFont,
                                .foregroundColor: SNTheme.primaryText]
            isAutomaticQuoteSubstitutionEnabled = false
            isAutomaticDashSubstitutionEnabled = false
            isAutomaticTextReplacementEnabled = false
            isContinuousSpellCheckingEnabled = false
        }
    }

    // MARK: Rendering

    /// Recomputes attributes from the current source. Skipped entirely while
    /// IME marked text is active; `unmarkText` triggers it on commit.
    func refreshRendering() {
        guard !hasMarkedText(), let storage = textStorage else { return }
        let result = MarkdownEngine.render(source: string, mode: mode, showMarkup: showMarkup)
        taskMarkers = result.tasks
        colorSwatches = result.colorSwatches
        // Hand the draw-pass data to the layout manager: drawn ticks only
        // in Standard mode with markup hidden (with markup shown the
        // marker stays literal); highlight bands in Standard mode.
        // Colour swatches follow the ticks' rule, plus the user's
        // Settings → Editor toggle (v0.8.0).
        if let layoutManager = snLayoutManager {
            layoutManager.tickMarkers = (mode == .standard && !showMarkup) ? result.tasks : []
            layoutManager.highlightRanges = mode == .standard ? result.highlightRanges : []
            layoutManager.colorSwatches = (mode == .standard && !showMarkup && Preferences.showColorSwatches)
                ? result.colorSwatches : []
            layoutManager.invalidateDisplay(forCharacterRange: NSRange(location: 0, length: storage.length))
        }
        let selection = selectedRange()
        storage.beginEditing()
        // Copy attributes run-by-run from the rendered copy onto our storage.
        // Characters are identical, so this is a pure attribute pass.
        let full = NSRange(location: 0, length: storage.length)
        storage.setAttributes([.font: SNTheme.bodyFont, .foregroundColor: SNTheme.bodyText], range: full)
        result.attributed.enumerateAttributes(in: full, options: []) { attrs, range, _ in
            storage.addAttributes(attrs, range: range)
        }
        storage.endEditing()
        if selection.location + selection.length <= storage.length {
            setSelectedRange(selection)
        }
    }

    override func unmarkText() {
        super.unmarkText()
        refreshRendering()
    }

    // MARK: Scrolling

    /// The card is sized to its full content, so this view never
    /// scrolls itself — the panel's list scroll view does. NSTextView's
    /// own scrollWheel would target the card's inner (non-scrolling)
    /// scroll view and eat the event; hand the event directly to the
    /// list scroll view (the second scroll view up — the first is this
    /// text view's own PassthroughScrollView), so the wheel works the
    /// same over a note as over the gaps between notes (Femi, Nov 28:
    /// "tough scrolling within a note").
    override func scrollWheel(with event: NSEvent) {
        enclosingScrollView(skipping: 1)?.scrollWheel(with: event)
    }

    // MARK: Task checkbox clicks

    override func mouseDown(with event: NSEvent) {
        // Make the WINDOW key first (v0.7.4): a first responder in a
        // non-key window still receives no keystrokes, which is
        // exactly the failure the v0.7.3 capture round recorded. The
        // text view's own mouseDown then handles first responder and
        // selection tracking natively. The v0.7.4 version of this
        // method ALSO forced first responder before super — and in
        // the Part 5 re-test (Nov 30) mouse drag-selection never
        // engaged while keyboard selection worked; forcing responder
        // mid-event is the one drag-specific disturbance in this
        // path, so it goes. The card-chrome click path
        // (NoteCardView.focusEditor) still forces focus explicitly,
        // where no drag tracking is at stake.
        if let window = window, !window.isKeyWindow { window.makeKey() }
        if event.clickCount == 1 {
            let point = convert(event.locationInWindow, from: nil)
            // ⌘-click Quick Copy (v0.8.0): copy the construct under
            // the click instead of placing the caret. Falls through
            // to normal clicking when the click is on plain text.
            if event.modifierFlags.contains(.command), quickCopy(at: point) {
                return
            }
            // A click on a drawn colour swatch copies the code in
            // the user's chosen format (v0.8.0).
            if swatchCopy(at: point) {
                return
            }
            if let marker = taskMarker(forClickAt: point) {
                toggleTask(marker)
                return
            }
        }
        super.mouseDown(with: event)
    }

    /// The character index a click at `point` (text-view coordinates)
    /// lands on — the same container-space mapping the task hit test
    /// uses.
    private func characterIndex(forClickAt point: NSPoint) -> Int? {
        guard let layoutManager = layoutManager, let container = textContainer else { return nil }
        var pointInContainer = point
        pointInContainer.x -= textContainerInset.width
        pointInContainer.y -= textContainerInset.height
        layoutManager.ensureLayout(for: container)
        var fraction: CGFloat = 0
        let index = layoutManager.characterIndex(for: pointInContainer, in: container,
                                                 fractionOfDistanceBetweenInsertionPoints: &fraction)
        return min(index, (string as NSString).length)
    }

    /// ⌘-click Quick Copy: true when a construct was copied.
    private func quickCopy(at point: NSPoint) -> Bool {
        guard mode == .standard, let index = characterIndex(forClickAt: point),
              let target = QuickCopyScanner.target(in: string, at: index) else { return false }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(target.text, forType: .string)
        return true
    }

    /// Swatch click: true when the click landed on a drawn swatch
    /// and its code was copied.
    private func swatchCopy(at point: NSPoint) -> Bool {
        guard let layoutManager = snLayoutManager, let container = textContainer,
              !layoutManager.colorSwatches.isEmpty else { return false }
        var pointInContainer = point
        pointInContainer.x -= textContainerInset.width
        pointInContainer.y -= textContainerInset.height
        layoutManager.ensureLayout(for: container)
        for swatch in layoutManager.colorSwatches {
            guard let centre = layoutManager.swatchCentre(for: swatch, container: container) else { continue }
            if hypot(pointInContainer.x - centre.x, pointInContainer.y - centre.y) <= 10 {
                let sourceText = (string as NSString).substring(with: swatch.range)
                let text = Preferences.colorCopyFormat.string(red: swatch.red, green: swatch.green,
                                                              blue: swatch.blue, sourceText: sourceText)
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
                return true
            }
        }
        return false
    }

    /// The task marker a click at `point` (text-view coordinates)
    /// toggles, if any (v0.7.8). Line-based, mirroring the
    /// hover-delete hit test that has worked since v0.7.2: the
    /// click's character index names the LINE, the marker on that
    /// line is the candidate, and the click must land in the marker
    /// zone — the part of the line left of the task's text (for an
    /// empty task, a fixed 24 pt from the fragment's left edge: the
    /// tick plus its kern gap, leaving the rest of the empty line
    /// clickable for typing). The pre-v0.7.8 test required the
    /// character index to fall inside the 5-character marker range,
    /// but four of those characters are concealed at 0.01 pt, so the
    /// drawn 15 pt tick straddles glyph boundaries and clicks on it
    /// mapped outside the range (Femi, Nov 30: "not able to actually
    /// check any of the checklist buttons", issue #34).
    func taskMarker(forClickAt point: NSPoint) -> TaskMarker? {
        guard mode == .standard, let layoutManager = layoutManager, let container = textContainer else { return nil }
        var pointInContainer = point
        pointInContainer.x -= textContainerInset.width
        pointInContainer.y -= textContainerInset.height
        layoutManager.ensureLayout(for: container)
        var fraction: CGFloat = 0
        let charIndex = layoutManager.characterIndex(for: pointInContainer, in: container,
                                                     fractionOfDistanceBetweenInsertionPoints: &fraction)
        let ns = string as NSString
        guard charIndex <= ns.length else { return nil }
        let lineRange = ns.lineRange(for: NSRange(location: charIndex, length: 0))
        guard let marker = taskMarkers.first(where: {
            NSLocationInRange($0.markerRange.location, lineRange)
        }) else { return nil }
        // Where the task's text begins: past the 5-char marker and
        // its one separating space.
        var contentIndex = marker.markerRange.location + marker.markerRange.length
        if contentIndex < ns.length, ns.character(at: contentIndex) == 0x20 { contentIndex += 1 }
        var contentEnd = lineRange.location + lineRange.length
        if contentEnd > contentIndex, contentEnd > 0, ns.character(at: contentEnd - 1) == 0x0A { contentEnd -= 1 }
        let zoneRight: CGFloat
        if contentEnd > contentIndex {
            // Text present: the zone runs up to the text's first glyph.
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: contentIndex)
            zoneRight = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyphIndex, length: 1),
                                                   in: container).minX - 2
        } else {
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: marker.markerRange.location)
            let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
            zoneRight = fragment.minX + 24
        }
        return pointInContainer.x < zoneRight ? marker : nil
    }

    private func toggleTask(_ marker: TaskMarker) {
        let replacement = marker.isChecked ? " " : "x"
        // Route through insertText so the toggle is a normal undoable edit.
        if shouldChangeText(in: marker.checkboxCharRange, replacementString: replacement) {
            insertText(replacement, replacementRange: marker.checkboxCharRange)
            didChangeText()
        }
        onTaskToggled?()
    }

    // MARK: Paste

    /// Paste always lands as plain text. Rich HTML from browsers therefore
    /// degrades to its text (links/formatting in the HTML are not converted
    /// in this build — documented in the README deferred list), and pasted
    /// tables arrive as plain-text rows (Decision 7). "Paste and Match
    /// Style" behaves identically, which is correct for a source-based editor.
    override func paste(_ sender: Any?) {
        pasteAsPlainText(sender)
    }
}

// MARK: - Formatting actions on a selection

/// Implements the Aa popover and the floating selection toolbar by editing
/// the SOURCE (wrapping the selection in markers) — never by applying
/// attributes directly, which the next render pass would erase.
enum EditorActions {

    static func wrapSelection(_ textView: NoteTextView, prefix: String, suffix: String) {
        let range = textView.selectedRange()
        guard range.length > 0 else { return }
        let selected = (textView.string as NSString).substring(with: range)
        let replacement = prefix + selected + suffix
        if textView.shouldChangeText(in: range, replacementString: replacement) {
            textView.insertText(replacement, replacementRange: range)
            textView.didChangeText()
            textView.setSelectedRange(NSRange(location: range.location + (prefix as NSString).length,
                                              length: (selected as NSString).length))
        }
    }

    static func bold(_ tv: NoteTextView) { wrapSelection(tv, prefix: "**", suffix: "**") }
    static func italic(_ tv: NoteTextView) { wrapSelection(tv, prefix: "*", suffix: "*") }
    static func underline(_ tv: NoteTextView) { wrapSelection(tv, prefix: "==", suffix: "==") }
    static func strikethrough(_ tv: NoteTextView) { wrapSelection(tv, prefix: "~~", suffix: "~~") }
    static func highlight(_ tv: NoteTextView) { wrapSelection(tv, prefix: "::", suffix: "::") }
    static func inlineCode(_ tv: NoteTextView) { wrapSelection(tv, prefix: "`", suffix: "`") }

    /// ⌘K (v0.8.0): the fast paths pair the selection with the
    /// clipboard — selected text + a URL on the clipboard wraps
    /// immediately; a selected URL + plain clipboard text labels the
    /// link with it. Anything else falls back to the URL prompt.
    static func insertLinkSmart(_ tv: NoteTextView) {
        let range = tv.selectedRange()
        let selected = range.length > 0 ? (tv.string as NSString).substring(with: range) : ""
        let clip = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        func isURL(_ s: String) -> Bool {
            s.hasPrefix("http://") || s.hasPrefix("https://") || s.hasPrefix("www.")
        }
        if !selected.isEmpty, isURL(clip) {
            replace(tv, range: range, with: "[\(selected)](\(clip))")
            return
        }
        if isURL(selected), !clip.isEmpty, !isURL(clip) {
            replace(tv, range: range, with: "[\(clip)](\(selected))")
            return
        }
        insertLink(tv)
    }

    private static func replace(_ tv: NoteTextView, range: NSRange, with replacement: String) {
        if tv.shouldChangeText(in: range, replacementString: replacement) {
            tv.insertText(replacement, replacementRange: range)
            tv.didChangeText()
        }
    }

    static func insertLink(_ tv: NoteTextView) {
        let range = tv.selectedRange()
        let selected = range.length > 0 ? (tv.string as NSString).substring(with: range) : ""
        let alert = NSAlert()
        alert.messageText = "Insert Link"
        alert.informativeText = "Enter the URL for the selected text."
        alert.addButton(withTitle: "Insert")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.placeholderString = "https://example.com"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let url = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { return }
        let label = selected.isEmpty ? url : selected
        let replacement = "[\(label)](\(url))"
        let targetRange = range.length > 0 ? range : NSRange(location: range.location, length: 0)
        if tv.shouldChangeText(in: targetRange, replacementString: replacement) {
            tv.insertText(replacement, replacementRange: targetRange)
            tv.didChangeText()
        }
    }

    static func makeTaskList(_ tv: NoteTextView) {
        // Prefix the line containing the cursor (or selection start) with "- [ ] ".
        let ns = tv.string as NSString
        let cursor = tv.selectedRange().location
        let lineRange = ns.lineRange(for: NSRange(location: min(cursor, ns.length), length: 0))
        let line = ns.substring(with: lineRange)
        if line.trimmingCharacters(in: .whitespaces).hasPrefix("- [") { return }
        let insertion = NSRange(location: lineRange.location, length: 0)
        if tv.shouldChangeText(in: insertion, replacementString: "- [ ] ") {
            tv.insertText("- [ ] ", replacementRange: insertion)
            tv.didChangeText()
        }
    }
}
