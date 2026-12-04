import XCTest
import AppKit
@testable import SilverNotes

/// Behaviour guards for the v0.7.3 round (Femi's Nov 28 reports):
/// the Read-more cap math, the gear menu's placement math, and the
/// card's explicit focus path — the fix for "clicked the card
/// several times and nothing happened".
final class NoteCardBehaviourTests: XCTestCase {

    // MARK: Read-more cap (NoteTextCap)

    func testShortNotesAreNeverCapped() {
        XCTAssertFalse(NoteTextCap.isCapped(fullHeight: 120, expanded: false, isEditing: false))
        XCTAssertEqual(NoteTextCap.visibleHeight(fullHeight: 120, expanded: false, isEditing: false), 120)
    }

    func testTallNoteIsCappedAtTheCap() {
        XCTAssertTrue(NoteTextCap.isCapped(fullHeight: 900, expanded: false, isEditing: false))
        XCTAssertEqual(NoteTextCap.visibleHeight(fullHeight: 900, expanded: false, isEditing: false),
                       NoteTextCap.maxVisibleHeight)
    }

    func testExpandedOrEditingReleasesTheCap() {
        XCTAssertFalse(NoteTextCap.isCapped(fullHeight: 900, expanded: true, isEditing: false))
        XCTAssertFalse(NoteTextCap.isCapped(fullHeight: 900, expanded: false, isEditing: true))
        XCTAssertEqual(NoteTextCap.visibleHeight(fullHeight: 900, expanded: true, isEditing: false), 900)
        XCTAssertEqual(NoteTextCap.visibleHeight(fullHeight: 900, expanded: false, isEditing: true), 900)
    }

    func testExactlyAtCapIsNotCapped() {
        XCTAssertFalse(NoteTextCap.isCapped(fullHeight: NoteTextCap.maxVisibleHeight,
                                            expanded: false, isEditing: false))
    }

    // MARK: Gear menu placement (GearMenu.menuOrigin)
    //
    // Screen coordinates (y grows upward). The boundary is the
    // panel's frame: x 1060…1440, y 25…875. The menu is 218×200.

    private let boundary = NSRect(x: 1060, y: 25, width: 380, height: 850)
    private let menuSize = NSSize(width: 218, height: 200)

    func testMenuOpensBelowWhenItFits() {
        // Anchor near the panel's top: plenty of room below.
        let anchor = NSRect(x: 1400, y: 700, width: 23, height: 23)
        let origin = GearMenu.menuOrigin(anchorScreenRect: anchor, boundary: boundary, size: menuSize)
        XCTAssertEqual(origin.y, 700 - 4 - 200)
    }

    func testMenuFlipsAboveNearThePanelBottom() {
        // Anchor near the panel's bottom edge: below would leave the
        // panel (the pre-v0.7.3 bug — it only flipped at the SCREEN's
        // edge, covering the notes below inside the panel).
        let anchor = NSRect(x: 1400, y: 100, width: 23, height: 23)
        let origin = GearMenu.menuOrigin(anchorScreenRect: anchor, boundary: boundary, size: menuSize)
        XCTAssertEqual(origin.y, 100 + 23 + 4)
    }

    func testMenuStaysBelowWhenNeitherSideFits() {
        // A menu taller than the space on both sides keeps the
        // historical below placement rather than jumping.
        let tall = NSSize(width: 218, height: 860)
        let anchor = NSRect(x: 1400, y: 400, width: 23, height: 23)
        let origin = GearMenu.menuOrigin(anchorScreenRect: anchor, boundary: boundary, size: tall)
        XCTAssertEqual(origin.y, 400 - 4 - 860)
    }

    func testMenuShiftsLeftAtTheBoundaryEdge() {
        let anchor = NSRect(x: 1430, y: 700, width: 23, height: 23)
        let origin = GearMenu.menuOrigin(anchorScreenRect: anchor, boundary: boundary, size: menuSize)
        XCTAssertEqual(origin.x, 1440 - 218 - 4)
    }

    // MARK: Card focus

    /// The v0.7.3 focus guarantee: the card can put its own text view
    /// into the window's first-responder slot on demand (the path the
    /// card's click handling and the footer strip now drive), instead
    /// of relying on the click's normal responder delivery.
    func testFocusEditorMakesTheCardTextViewFirstResponder() {
        let note = SNNote(folderID: UUID(), body: "Coffee, my way")
        let card = NoteCardView(note: note)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 600),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = card
        card.focusEditor()
        let responder = window.firstResponder
        XCTAssertTrue(responder is NoteTextView,
                      "expected the card's text view as first responder, got \(String(describing: responder))")
        XCTAssertEqual((responder as? NoteTextView)?.string, "Coffee, my way")
        XCTAssertEqual((responder as? NoteTextView)?.selectedRange(), NSRange(location: 14, length: 0))
    }

    // MARK: v0.7.4 — the panel must be able to become key

    /// The capture round's root failure: keystrokes never reached any
    /// field in the panel. The panel class now guarantees key ability
    /// regardless of its borderless, nonactivating style.
    func testKeyablePanelCanBecomeKey() {
        let panel = KeyablePanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 600),
                                 styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        XCTAssertTrue(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
    }

    // MARK: v0.7.4 — wheel over a note scrolls the list

    /// Scroll events are delivered only to the hit view and do not
    /// travel the responder chain, so the card's scroll views hand
    /// the event directly to the outer list scroll view. Builds the
    /// real nesting (list → document → Passthrough → text view) and
    /// asserts the handoff lands on the outer scroll view (a
    /// recording stand-in — the stock NSScrollView's own scrolling
    /// from there is AppKit's behaviour, not ours to test; the first
    /// version of this test asserted on the clip origin and failed
    /// in CI because a synthetic event in a never-displayed window
    /// moves nothing).
    func testWheelOverNoteTextScrollsTheOuterList() {
        let outer = RecordingScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        let document = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 1000))
        outer.documentView = document
        outer.hasVerticalScroller = true
        let passthrough = PassthroughScrollView(frame: NSRect(x: 0, y: 800, width: 300, height: 100))
        let textView = NoteTextView()
        textView.frame = NSRect(x: 0, y: 0, width: 300, height: 100)
        passthrough.documentView = textView
        document.addSubview(passthrough)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = outer

        // The ancestor walk names the right targets.
        XCTAssertTrue(textView.enclosingScrollView(skipping: 1) === outer)
        XCTAssertTrue(passthrough.enclosingScrollView() === outer)

        let cgEvent = CGEvent(scrollWheelEvent2Source: nil, units: .line,
                              wheelCount: 1, wheel1: -3, wheel2: 0, wheel3: 0)!
        let event = NSEvent(cgEvent: cgEvent)!

        textView.scrollWheel(with: event)
        XCTAssertEqual(outer.receivedWheelEvents, 1,
                       "wheel over the note text must be handed to the outer list")
        passthrough.scrollWheel(with: event)
        XCTAssertEqual(outer.receivedWheelEvents, 2,
                       "wheel over the card's scroll view must be handed to the outer list")
    }

    // MARK: v0.7.8 — inline formatting strip (Variation 2)

    func testFormattingStripTogglesInsideTheCard() {
        let card = NoteCardView(note: SNNote(folderID: UUID(), body: "Some text"))
        XCTAssertFalse(card.isFormattingStripOpen)
        card.toggleFormattingStrip()
        XCTAssertTrue(card.isFormattingStripOpen)
        card.toggleFormattingStrip()
        XCTAssertFalse(card.isFormattingStripOpen)
    }

    // MARK: v0.7.9 — folded cards collapse their body height

    func testFoldedCardCollapsesBodyHeightAndUnfoldRestoresIt() {
        let body = (1...6).map { "Line number \($0) of a fairly ordinary note" }.joined(separator: "\n")
        let note = SNNote(folderID: UUID(), body: body)
        let card = NoteCardView(note: note)
        card.frame = NSRect(x: 0, y: 0, width: 340, height: 10)
        card.configure(with: note)
        card.layoutSubtreeIfNeeded()
        let expandedHeight = card.fittingSize.height
        XCTAssertGreaterThan(expandedHeight, 120, "a six-line note should stand tall when expanded")

        var foldedNote = note
        foldedNote.isFolded = true
        card.configure(with: foldedNote)
        card.layoutSubtreeIfNeeded()
        let foldedHeight = card.fittingSize.height
        XCTAssertLessThan(foldedHeight, expandedHeight - 60,
                          "a folded card collapses to title + footer, not a tall empty shell")

        card.configure(with: note)
        card.layoutSubtreeIfNeeded()
        XCTAssertEqual(card.fittingSize.height, expandedHeight, accuracy: 2,
                       "unfolding restores the measured body height")
    }

    /// #42 (found on v0.7.9): a folded CHECKLIST's progress bar
    /// struck through the title — the row stayed anchored under
    /// the zero-height body and slid into the title label pinned
    /// at the card's top. Type 2 (Stacked Summary) re-anchors the
    /// row under the title when folded. Frames must not intersect,
    /// and the folded checklist stands taller than a folded plain
    /// note by roughly the progress row's height.
    func testFoldedChecklistProgressSitsBelowTheTitle() {
        let body = "- [] Buy milk\n- [x] Eggs\n- [] Bread\n"
        var note = SNNote(folderID: UUID(), body: body)
        let card = NoteCardView(note: note)
        card.frame = NSRect(x: 0, y: 0, width: 340, height: 10)

        note.isFolded = true
        card.configure(with: note)
        card.layoutSubtreeIfNeeded()
        XCTAssertFalse(card.progressBar.frame.intersects(card.foldedLabel.frame),
                       "folded progress bar must not overlap the title (bar \(card.progressBar.frame), title \(card.foldedLabel.frame))")
        XCTAssertGreaterThan(card.progressBar.frame.height, 0,
                             "a folded checklist keeps its progress bar (Stacked Summary)")
        let foldedChecklistHeight = card.fittingSize.height

        var plain = SNNote(folderID: UUID(), body: "Just a plain note")
        plain.isFolded = true
        let plainCard = NoteCardView(note: plain)
        plainCard.frame = NSRect(x: 0, y: 0, width: 340, height: 10)
        plainCard.configure(with: plain)
        plainCard.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(foldedChecklistHeight, plainCard.fittingSize.height + 12,
                             "the stacked progress row adds its height under the title")

        // Expanded again: the bar returns under the body and the
        // title label hides — no intersection either way.
        note.isFolded = false
        card.configure(with: note)
        card.layoutSubtreeIfNeeded()
        XCTAssertTrue(card.foldedLabel.isHidden)
    }

    func testOnlyOneFormattingStripOpenAtATime() {
        let first = NoteCardView(note: SNNote(folderID: UUID(), body: "One"))
        let second = NoteCardView(note: SNNote(folderID: UUID(), body: "Two"))
        first.toggleFormattingStrip()
        XCTAssertTrue(first.isFormattingStripOpen)
        second.toggleFormattingStrip()
        XCTAssertFalse(first.isFormattingStripOpen, "opening a second card's strip closes the first")
        XCTAssertTrue(second.isFormattingStripOpen)
        second.toggleFormattingStrip()
    }

    // MARK: v0.7.4 — appearance override (Preferences)

    func testAppearanceOverrideMapping() {
        XCTAssertNil(AppAppearanceOverride.system.nsAppearance)
        XCTAssertEqual(AppAppearanceOverride.light.nsAppearance?.name, .aqua)
        XCTAssertEqual(AppAppearanceOverride.dark.nsAppearance?.name, .darkAqua)
    }

    func testAppearanceOverrideRoundTrips() {
        let original = Preferences.appearanceOverride
        Preferences.appearanceOverride = .dark
        XCTAssertEqual(Preferences.appearanceOverride, .dark)
        Preferences.appearanceOverride = .light
        XCTAssertEqual(Preferences.appearanceOverride, .light)
        Preferences.appearanceOverride = original
    }

    // MARK: Header action mapping (v0.7.5)

    func testHeaderActionMapping() {
        XCTAssertEqual(HeaderAction.action(for: .folders), .newFolder)
        XCTAssertEqual(HeaderAction.action(for: .trash), .emptyTrash)
        XCTAssertEqual(HeaderAction.action(for: .notes(folderID: UUID())), .newNoteMenu)
        XCTAssertEqual(HeaderAction.action(for: .allNotes), .newNoteMenu)
        XCTAssertEqual(HeaderAction.action(for: .pinnedNotes), .newNoteMenu)
        XCTAssertEqual(HeaderAction.action(for: .search(query: "x")), .newNoteMenu)
    }

    func testHeaderSublineMapping() {
        XCTAssertEqual(HeaderSubline.subline(for: .folders), .folders)
        XCTAssertEqual(HeaderSubline.subline(for: .trash), .none)
        XCTAssertEqual(HeaderSubline.subline(for: .notes(folderID: UUID())), .localOnly)
        XCTAssertEqual(HeaderSubline.subline(for: .allNotes), .localOnly)
        XCTAssertEqual(HeaderSubline.subline(for: .pinnedNotes), .localOnly)
        XCTAssertEqual(HeaderSubline.subline(for: .search(query: "x")), .localOnly)
    }

    func testHeaderActionGlyphsAndChevron() {
        XCTAssertEqual(HeaderAction.newFolder.symbolName, "folder.badge.plus")
        XCTAssertEqual(HeaderAction.newNoteMenu.symbolName, "plus")
        XCTAssertEqual(HeaderAction.emptyTrash.symbolName, "trash")
        XCTAssertEqual(HeaderAction.newFolder.toolTip, "New folder")
        XCTAssertEqual(HeaderAction.newNoteMenu.toolTip, "New note")
        XCTAssertEqual(HeaderAction.emptyTrash.toolTip, "Empty Trash")
        XCTAssertTrue(HeaderAction.newNoteMenu.showsMenuChevron)
        XCTAssertFalse(HeaderAction.newFolder.showsMenuChevron)
        XCTAssertFalse(HeaderAction.emptyTrash.showsMenuChevron)
    }

    // MARK: v0.7.8 — checklist checkbox hit test (#34)

    /// A laid-out editor exactly as the card builds one: the text
    /// view sized, its string set, rendering refreshed (which
    /// installs the layout-manager delegate that draws the tick).
    private func laidOutEditor(body: String) -> NoteTextView {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        let editor = NoteTextView()
        editor.frame = NSRect(x: 0, y: 0, width: 320, height: 200)
        window.contentView?.addSubview(editor)
        editor.string = body
        editor.refreshRendering()
        editor.layoutManager?.ensureLayout(for: editor.textContainer!)
        return editor
    }

    /// The centre of the drawn tick for the task at `taskIndex`,
    /// computed exactly as SNLayoutManager draws it (the checkbox
    /// glyph's midX, the line fragment's midY), converted to the
    /// text view's coordinates — where a user's click lands.
    private func tickCentre(in editor: NoteTextView, taskIndex: Int) -> NSPoint {
        // A missing marker must fail the assertion, not crash the
        // suite: return an off-view point (taskMarker reads it as
        // "not on a tick") when the render produced no such task.
        guard editor.taskMarkers.indices.contains(taskIndex) else {
            return NSPoint(x: -999, y: -999)
        }
        let marker = editor.taskMarkers[taskIndex]
        // The layout manager's own computation, so the click lands
        // exactly where the circle is drawn (since the optical-centre
        // fix, that is no longer the fragment's midY).
        if let lm = editor.layoutManager as? SNLayoutManager,
           let drawn = lm.tickCentre(marker: marker, container: editor.textContainer!) {
            return NSPoint(x: drawn.x + editor.textContainerInset.width,
                           y: drawn.y + editor.textContainerInset.height)
        }
        let glyphRange = editor.layoutManager!.glyphRange(forCharacterRange: marker.checkboxCharRange,
                                                           actualCharacterRange: nil)
        let bounds = editor.layoutManager!.boundingRect(forGlyphRange: glyphRange, in: editor.textContainer!)
        let fragment = editor.layoutManager!.lineFragmentRect(forGlyphAt: glyphRange.location, effectiveRange: nil)
        return NSPoint(x: bounds.midX + editor.textContainerInset.width,
                       y: fragment.midY + editor.textContainerInset.height)
    }

    /// The drawn tick sits on the text's optical centre — BELOW the
    /// line fragment's geometric middle (flipped coordinates:
    /// larger y is lower on screen), because the glyph mass sits
    /// between the baseline and the x-height line, not in the
    /// middle of the full line-height box — plus the extra 1 pt
    /// drop Femi asked for after the first preview. Pins the
    /// direction and the rough size of the total nudge (~1.6 pt at
    /// the default body font) so the alignment can't silently
    /// regress to the middle.
    func testDrawnTickSitsOnTheTextOpticalCentre() {
        let editor = laidOutEditor(body: "- [ ] Buy milk")
        let lm = editor.layoutManager as! SNLayoutManager
        let marker = editor.taskMarkers[0]
        let centre = lm.tickCentre(marker: marker, container: editor.textContainer!)!
        let glyphRange = lm.glyphRange(forCharacterRange: marker.checkboxCharRange,
                                       actualCharacterRange: nil)
        let fragment = lm.lineFragmentRect(forGlyphAt: glyphRange.location,
                                           effectiveRange: nil)
        let nudge = centre.y - fragment.midY
        XCTAssertGreaterThan(nudge, 1.2,
                             "the tick should sit below the fragment middle "
                             + "(nudge \(nudge))")
        XCTAssertLessThan(nudge, 3.5,
                          "the tick should sit only slightly below the "
                          + "fragment middle (nudge \(nudge))")
    }

    func testCheckboxClickOnTheDrawnTickToggles() {
        let editor = laidOutEditor(body: "- [ ] Buy milk\n- [x] Done thing")
        let first = editor.taskMarker(forClickAt: tickCentre(in: editor, taskIndex: 0))
        XCTAssertEqual(first?.isChecked, false)
        let second = editor.taskMarker(forClickAt: tickCentre(in: editor, taskIndex: 1))
        XCTAssertEqual(second?.isChecked, true)
    }

    func testCheckboxClickOnTaskTextDoesNotToggle() {
        let editor = laidOutEditor(body: "- [ ] Buy milk")
        let glyphIndex = editor.layoutManager!.glyphIndexForCharacter(at: 11)
        let fragment = editor.layoutManager!.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        let glyphRect = editor.layoutManager!.boundingRect(forGlyphRange: NSRange(location: glyphIndex, length: 1),
                                                            in: editor.textContainer!)
        XCTAssertNil(editor.taskMarker(forClickAt: NSPoint(x: glyphRect.minX + 2, y: fragment.midY)))
    }

    func testCheckboxClickOnEmptyTaskLine() {
        let editor = laidOutEditor(body: "- [ ] Buy milk\n- [ ] ")
        // The empty task's tick still toggles…
        let marker = editor.taskMarker(forClickAt: tickCentre(in: editor, taskIndex: 1))
        XCTAssertEqual(marker?.isChecked, false)
        // …but the rest of the empty line is for typing, not toggling.
        let centre = tickCentre(in: editor, taskIndex: 1)
        XCTAssertNil(editor.taskMarker(forClickAt: NSPoint(x: 200, y: centre.y)))
    }

    // MARK: v0.7.11 — the real click path (#34, reopened)

    /// The v0.7.8 hit-test tests above passed while clicking a
    /// checklist circle on device did nothing at all (Dec 2: "Not
    /// able to click any of the circle… it gets a lot of clicks").
    /// Those tests call the helper directly on a bare editor. The
    /// tests below walk the REAL click path — a configured card in
    /// a window, hit-testing, a synthetic mouse event — and they
    /// caught the break the helper tests missed: the editor's frame
    /// never covered its text, so clicks hit-tested to the scroll
    /// view's clip view and NoteTextView.mouseDown never ran. The
    /// card now keeps the editor's frame covering its clip view
    /// (layout()) and runs the checkbox test itself for clicks that
    /// still arrive at the card (mouseDown).

    /// The card's editor, reached by walking the real subview tree
    /// (card → its text scroll view → the document view), exactly
    /// as a click's hit test would find it.
    private func cardTextView(_ card: NoteCardView) -> NoteTextView? {
        for sub in card.subviews {
            if let scroll = sub as? NSScrollView,
               let textView = scroll.documentView as? NoteTextView {
                return textView
            }
        }
        return nil
    }

    private func cardInWindow(body: String) -> (NSWindow, NoteTextView) {
        let note = SNNote(folderID: UUID(), body: body)
        let card = NoteCardView(note: note)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 600),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = card
        card.layoutSubtreeIfNeeded()
        let textView = cardTextView(card)
        XCTAssertNotNil(textView, "the card's editor must be reachable through its scroll view")
        textView?.layoutManager?.ensureLayout(for: textView!.textContainer!)
        return (window, textView!)
    }

    private func mouseDownEvent(atWindowPoint point: NSPoint, window: NSWindow) -> NSEvent {
        NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
                           timestamp: 0, windowNumber: window.windowNumber, context: nil,
                           eventNumber: 1, clickCount: 1, pressure: 1)!
    }

    /// Delivery: a click at the drawn tick must hit-test to the
    /// card's text view — the assertion that failed before the
    /// layout() frame fix (the hit view was the NSClipView).
    func testTickClickHitTestsToTheTextView() {
        let (window, textView) = cardInWindow(body: "- [ ] Buy milk\n- [ ] Eggs")
        let tick = tickCentre(in: textView, taskIndex: 0)
        let windowPoint = textView.convert(tick, to: nil)
        let hit = window.contentView?.hitTest(windowPoint)
        XCTAssertTrue(hit is NoteTextView,
                      "click at the drawn tick hit \(String(describing: hit)), not the text view")
    }

    /// Handling: a real mouseDown delivered straight to the text
    /// view at the tick must flip the task in the source.
    func testDirectMouseDownOnTextViewTogglesTheTask() {
        let (window, textView) = cardInWindow(body: "- [ ] Buy milk\n- [ ] Eggs")
        let tick = tickCentre(in: textView, taskIndex: 0)
        let windowPoint = textView.convert(tick, to: nil)
        textView.mouseDown(with: mouseDownEvent(atWindowPoint: windowPoint, window: window))
        XCTAssertTrue(textView.string.contains("- [x] Buy milk"),
                      "after mouseDown on the text view the body is: \(textView.string)")
    }

    /// End to end: the click goes to whichever view the hit test
    /// returns, exactly as AppKit would deliver it.
    func testClickAtTheTickThroughHitTestingTogglesTheTask() {
        let (window, textView) = cardInWindow(body: "- [ ] Buy milk\n- [ ] Eggs")
        let tick = tickCentre(in: textView, taskIndex: 0)
        let windowPoint = textView.convert(tick, to: nil)
        let hit = window.contentView?.hitTest(windowPoint)
        hit?.mouseDown(with: mouseDownEvent(atWindowPoint: windowPoint, window: window))
        XCTAssertTrue(textView.string.contains("- [x] Buy milk"),
                      "hit view was \(String(describing: hit)); body is now: \(textView.string)")
    }

    /// The card's own click path: clicks over the text that arrive
    /// at the card (the device failure's actual route) must toggle
    /// when they land on a tick…
    func testCardMouseDownAtTheTickTogglesTheTask() {
        let (window, textView) = cardInWindow(body: "- [ ] Buy milk\n- [ ] Eggs")
        guard let card = window.contentView as? NoteCardView else {
            XCTFail("the window's content view is the card")
            return
        }
        let tick = tickCentre(in: textView, taskIndex: 0)
        let windowPoint = textView.convert(tick, to: nil)
        card.mouseDown(with: mouseDownEvent(atWindowPoint: windowPoint, window: window))
        XCTAssertTrue(textView.string.contains("- [x] Buy milk"),
                      "after mouseDown on the card the body is: \(textView.string)")
    }

    /// …and must NOT toggle when they land on the task's text —
    /// those keep the click-to-focus behaviour.
    func testCardMouseDownOnTaskTextDoesNotToggle() {
        let (window, textView) = cardInWindow(body: "- [ ] Buy milk\n- [ ] Eggs")
        guard let card = window.contentView as? NoteCardView else {
            XCTFail("the window's content view is the card")
            return
        }
        let glyphIndex = textView.layoutManager!.glyphIndexForCharacter(at: 11)
        let fragment = textView.layoutManager!.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        let glyphRect = textView.layoutManager!.boundingRect(forGlyphRange: NSRange(location: glyphIndex, length: 1),
                                                              in: textView.textContainer!)
        let textPoint = NSPoint(x: glyphRect.minX + 2 + textView.textContainerInset.width,
                                y: fragment.midY + textView.textContainerInset.height)
        let windowPoint = textView.convert(textPoint, to: nil)
        card.mouseDown(with: mouseDownEvent(atWindowPoint: windowPoint, window: window))
        XCTAssertTrue(textView.string.contains("- [ ] Buy milk"),
                      "a click on the task text must not toggle; body is: \(textView.string)")
    }

    /// Height fit (v0.7.13): the seeded "SilverNotes build checklist"
    /// card rendered in the CI probe with its LAST task line clipped —
    /// only the top arc of the 5th circle showed, in every capture,
    /// light and dark. The editor's frame must be tall enough for the
    /// full laid-out content at the width the text renders at (350 pt
    /// window = the probe panel's width, where the "Tune the edge
    /// trigger" line wraps). The failure message carries the measured
    /// numbers so a red run is itself the diagnosis.
    func testChecklistCardHeightFitsEveryLine() {
        let body = """
        SilverNotes build checklist
        - [x] Panel slides in from the right edge
        - [x] Notes save themselves as you type
        - [ ] Test the panel over a full-screen app
        - [ ] Tune the edge trigger until it stops surprising me
        - [ ] Show it to someone and watch where they get stuck
        """
        let note = SNNote(folderID: UUID(), body: body)
        let card = NoteCardView(note: note)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 350, height: 700),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = card
        card.layoutSubtreeIfNeeded()
        guard let textView = cardTextView(card),
              let layoutManager = textView.layoutManager,
              let container = textView.textContainer else {
            XCTFail("the card's editor must be reachable with a layout manager")
            return
        }
        layoutManager.ensureLayout(for: container)
        let glyphRange = layoutManager.glyphRange(for: container)
        XCTAssertGreaterThan(glyphRange.length, 0, "the editor laid out no glyphs")
        let lastFragment = layoutManager.lineFragmentRect(
            forGlyphAt: glyphRange.location + glyphRange.length - 1, effectiveRange: nil)
        let needed = lastFragment.maxY + textView.textContainerInset.height
        XCTAssertGreaterThanOrEqual(
            textView.frame.height, needed,
            "editor frame is \(textView.frame.height) pt but the last line ends at "
            + "\(needed) pt — container width \(container.containerSize.width), "
            + "used rect \(layoutManager.usedRect(for: container)), "
            + "last fragment \(lastFragment)")
    }

    /// Line-bounded cap (v0.7.14): a capped card stops on a line
    /// boundary — no fragment is sliced by the visible bottom edge —
    /// the cap fade shows, and the Read-more title counts the lines
    /// hidden below the cap.
    func testCappedCardStopsOnALineBoundary() {
        let body = (1...40).map { "Line \($0) of a long note" }.joined(separator: "\n")
        let note = SNNote(folderID: UUID(), body: body)
        let card = NoteCardView(note: note)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 350, height: 700),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = card
        card.layoutSubtreeIfNeeded()
        guard let textView = cardTextView(card),
              let layoutManager = textView.layoutManager,
              let container = textView.textContainer else {
            XCTFail("the card's editor must be reachable with a layout manager")
            return
        }
        layoutManager.ensureLayout(for: container)
        XCTAssertLessThanOrEqual(
            textView.frame.height, NoteTextCap.maxVisibleHeight + 1,
            "the long note should be capped near \(NoteTextCap.maxVisibleHeight) pt, "
            + "got \(textView.frame.height)")
        // Container-space boundary of the visible region: a fragment
        // renders at container y + the top inset, so the boundary is
        // the frame height minus ONE inset (v0.7.14 geometry).
        let visibleBottom = textView.frame.height - textView.textContainerInset.height
        var glyphIndex = 0
        var straddled: CGFloat?
        var hidden = 0
        while glyphIndex < layoutManager.numberOfGlyphs {
            var range = NSRange(location: 0, length: 0)
            let rect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex,
                                                      effectiveRange: &range)
            if rect.minY < visibleBottom - 0.5, rect.maxY > visibleBottom + 0.5 {
                straddled = rect.maxY
            }
            if rect.minY >= visibleBottom - 0.5 { hidden += 1 }
            if range.length == 0 { break }
            glyphIndex = NSMaxRange(range)
        }
        XCTAssertNil(straddled,
                     "a line fragment is sliced by the cap (fragment bottom "
                     + "\(straddled ?? -1) vs visible bottom \(visibleBottom))")
        XCTAssertGreaterThan(hidden, 0, "the long note must hide lines below the cap")
        XCTAssertFalse(card.capFadeView.isHidden,
                       "the cap fade shows while the note is capped")
        XCTAssertEqual(card.readMoreButton.title,
                       "Read more · \(hidden) more lines ⌄",
                       "the title counts the lines hidden below the cap")
    }

    /// Read-more toggle (v0.7.14): clicking the chip expands the
    /// card to its full height (fade gone, title flips to Show less)
    /// and clicking again restores the capped height and the fade.
    /// The toggle's height change is animated in the app; the test
    /// asserts the landed state.
    func testReadMoreToggleExpandsToFullHeightAndBack() {
        let body = (1...40).map { "Line \($0) of a long note" }.joined(separator: "\n")
        let note = SNNote(folderID: UUID(), body: body)
        let card = NoteCardView(note: note)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 350, height: 700),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = card
        card.layoutSubtreeIfNeeded()
        guard let textView = cardTextView(card) else {
            XCTFail("the card's editor must be reachable")
            return
        }
        let cappedHeight = textView.frame.height
        XCTAssertLessThanOrEqual(cappedHeight, NoteTextCap.maxVisibleHeight + 1)

        // The toggle animates the height over 0.25 s in the app; the
        // test spins the run loop so the animation lands, then reads
        // the settled state.
        card.readMoreButton.performClick(nil)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
        card.layoutSubtreeIfNeeded()
        XCTAssertEqual(card.readMoreButton.title, "Show less ⌃")
        XCTAssertTrue(card.capFadeView.isHidden,
                      "the fade hides once the note is expanded")
        XCTAssertGreaterThan(textView.frame.height, cappedHeight + 100,
                             "expanded height \(textView.frame.height) should far exceed "
                             + "the capped \(cappedHeight)")

        card.readMoreButton.performClick(nil)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
        card.layoutSubtreeIfNeeded()
        XCTAssertEqual(textView.frame.height, cappedHeight, accuracy: 1,
                       "collapsing restores the capped height")
        XCTAssertFalse(card.capFadeView.isHidden,
                       "the fade returns when the note is capped again")
    }
}

/// An outer list scroll view that records wheel events handed to it,
/// for the v0.7.4 redirect test.
private final class RecordingScrollView: NSScrollView {
    private(set) var receivedWheelEvents = 0
    override func scrollWheel(with event: NSEvent) {
        receivedWheelEvents += 1
    }
}
