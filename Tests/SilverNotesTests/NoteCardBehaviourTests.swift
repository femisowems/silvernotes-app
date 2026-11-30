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

    // MARK: v0.7.4 — Aa popover placement (FormattingPopoverPlacement)

    func testPopoverOpensBelowWhenThereIsRoom() {
        XCTAssertEqual(FormattingPopoverPlacement.preferredEdge(
            anchorBottomY: 500, anchorTopY: 700, panelHeight: 900, popoverHeight: 40), .minY)
    }

    func testPopoverFlipsAboveNearThePanelBottom() {
        XCTAssertEqual(FormattingPopoverPlacement.preferredEdge(
            anchorBottomY: 20, anchorTopY: 220, panelHeight: 900, popoverHeight: 40), .maxY)
    }

    func testPopoverPicksTheRoomierSideWhenNeitherFits() {
        XCTAssertEqual(FormattingPopoverPlacement.preferredEdge(
            anchorBottomY: 10, anchorTopY: 860, panelHeight: 900, popoverHeight: 40), .maxY)
        XCTAssertEqual(FormattingPopoverPlacement.preferredEdge(
            anchorBottomY: 44, anchorTopY: 880, panelHeight: 900, popoverHeight: 40), .minY)
    }

    func testPopoverDoesNotSqueezeBelowABottomCard() {
        // The Part 5 field case (Nov 30, issue #19): ~50 pt below the
        // card satisfied the old height + 8 rule, and the popover sat
        // on the panel's bottom edge covering the note count. The
        // comfortable-below rule sends it above instead.
        XCTAssertEqual(FormattingPopoverPlacement.preferredEdge(
            anchorBottomY: 50, anchorTopY: 200, panelHeight: 900, popoverHeight: 40), .maxY)
    }

    // MARK: v0.7.8 — checklist checkbox hit test (NoteTextView.taskMarker)

    /// A laid-out editor holding `body`, in a window so the layout
    /// manager produces real glyph geometry.
    private func laidOutEditor(body: String) -> NoteTextView {
        let textView = NoteTextView()
        textView.frame = NSRect(x: 0, y: 0, width: 320, height: 200)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 200),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = textView
        textView.string = body
        textView.refreshRendering()
        textView.layoutManager?.ensureLayout(for: textView.textContainer!)
        return textView
    }

    /// The centre of the drawn tick for the checkbox character at
    /// `charIndex`, in text-view coordinates (the layout manager
    /// centres the tick on that character's glyph cell).
    private func tickCentre(in textView: NoteTextView, charIndex: Int) -> NSPoint {
        let layoutManager = textView.layoutManager!
        let container = textView.textContainer!
        let glyphRange = layoutManager.glyphRange(forCharacterRange: NSRange(location: charIndex, length: 1),
                                                  actualCharacterRange: nil)
        let rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: container)
        return NSPoint(x: rect.midX + textView.textContainerInset.width,
                       y: rect.midY + textView.textContainerInset.height)
    }

    func testCheckboxClickOnTheDrawnTickToggles() {
        let textView = laidOutEditor(body: "- [ ] Buy milk\n- [x] Done thing")
        let marker = textView.taskMarker(forClickAt: tickCentre(in: textView, charIndex: 3))
        XCTAssertEqual(marker?.checkboxCharRange.location, 3)
        XCTAssertEqual(marker?.isChecked, false)
        // The second line's tick, already checked.
        let second = textView.taskMarker(forClickAt: tickCentre(in: textView, charIndex: 18))
        XCTAssertEqual(second?.checkboxCharRange.location, 18)
        XCTAssertEqual(second?.isChecked, true)
    }

    func testCheckboxClickOnTaskTextDoesNotToggle() {
        let textView = laidOutEditor(body: "- [ ] Buy milk")
        // The middle of the word "milk" (character 11) is caret
        // territory, not the checkbox.
        let layoutManager = textView.layoutManager!
        let container = textView.textContainer!
        let glyphRange = layoutManager.glyphRange(forCharacterRange: NSRange(location: 11, length: 1),
                                                  actualCharacterRange: nil)
        let rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: container)
        let point = NSPoint(x: rect.midX + textView.textContainerInset.width,
                            y: rect.midY + textView.textContainerInset.height)
        XCTAssertNil(textView.taskMarker(forClickAt: point))
    }

    func testCheckboxClickOnEmptyTaskLine() {
        let textView = laidOutEditor(body: "- [ ] Buy milk\n- [ ] ")
        // The empty second line's tick zone toggles…
        let marker = textView.taskMarker(forClickAt: tickCentre(in: textView, charIndex: 18))
        XCTAssertEqual(marker?.checkboxCharRange.location, 18)
        // …but a click further right on the empty line is for typing.
        let layoutManager = textView.layoutManager!
        let container = textView.textContainer!
        let glyphIndex = layoutManager.glyphIndexForCharacter(at: 15)
        let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        let farPoint = NSPoint(x: 200 + textView.textContainerInset.width,
                               y: fragment.midY + textView.textContainerInset.height)
        XCTAssertNil(textView.taskMarker(forClickAt: farPoint))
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
}

/// An outer list scroll view that records wheel events handed to it,
/// for the v0.7.4 redirect test.
private final class RecordingScrollView: NSScrollView {
    private(set) var receivedWheelEvents = 0
    override func scrollWheel(with event: NSEvent) {
        receivedWheelEvents += 1
    }
}
