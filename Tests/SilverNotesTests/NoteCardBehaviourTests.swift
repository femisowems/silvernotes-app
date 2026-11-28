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
}
