import AppKit
import Carbon
import XCTest
@testable import SilverNotes

/// The v0.9.1 themed Settings controls: the segmented control's
/// selection API (the pane handlers read nothing else), the themed
/// checkbox's toggle semantics (state flips, then the action fires
/// with the new state — the contract the pane handlers rely on),
/// the key-cap tokeniser, and the new palette tokens.
final class ThemedControlsTests: XCTestCase {

    private final class ActionRecorder: NSObject {
        var fireCount = 0
        var lastSenderState: NSControl.StateValue?
        @objc func fired(_ sender: NSButton) {
            fireCount += 1
            lastSenderState = sender.state
        }
        @objc func firedControl(_ sender: NSControl) {
            fireCount += 1
        }
    }

    // MARK: ShortcutFormatter tokens (key caps)

    func testTokensSplitModifiersAndKey() {
        let shortcut = KeyShortcut(keyCode: 45, modifiers: KeyShortcut.ctrlOptCmd) // N
        XCTAssertEqual(ShortcutFormatter.tokens(for: shortcut), ["⌃", "⌥", "⌘", "N"])
        XCTAssertEqual(ShortcutFormatter.tokens(for: shortcut).joined(),
                       ShortcutFormatter.string(for: shortcut))
    }

    func testTokensIncludeShiftInMacOrder() {
        let all = UInt32(controlKey | optionKey | shiftKey | cmdKey)
        let shortcut = KeyShortcut(keyCode: 49, modifiers: all) // Space
        XCTAssertEqual(ShortcutFormatter.tokens(for: shortcut), ["⌃", "⌥", "⇧", "⌘", "Space"])
    }

    func testTokensWithoutModifiersAreJustTheKey() {
        let shortcut = KeyShortcut(keyCode: 36, modifiers: 0) // ⏎
        XCTAssertEqual(ShortcutFormatter.tokens(for: shortcut), ["⏎"])
    }

    // MARK: Themed segmented control

    func testSegmentedControlSelectionIsReadableAndSettable() {
        let recorder = ActionRecorder()
        let control = ThemedSegmentedControl(labels: ["Left", "Right"],
                                             target: recorder,
                                             action: #selector(ActionRecorder.firedControl(_:)))
        XCTAssertEqual(control.selectedSegment, 0)
        control.selectedSegment = 1
        XCTAssertEqual(control.selectedSegment, 1)
    }

    // MARK: Themed checkbox

    func testCheckboxClickTogglesStateThenFires() {
        let recorder = ActionRecorder()
        let checkbox = ThemedCheckboxButton(title: "Pin panel open",
                                            target: recorder,
                                            action: #selector(ActionRecorder.fired(_:)))
        checkbox.state = .off
        checkbox.performClick(nil)
        XCTAssertEqual(checkbox.state, .on)
        XCTAssertEqual(recorder.fireCount, 1)
        XCTAssertEqual(recorder.lastSenderState, .on)
        checkbox.performClick(nil)
        XCTAssertEqual(checkbox.state, .off)
        XCTAssertEqual(recorder.fireCount, 2)
    }

    // MARK: New palette tokens

    func testSegmentedSelectionTokensDifferAcrossPalettes() {
        let ember = ThemePalette.paperEmber
        let silver = ThemePalette.silverRefined
        XCTAssertNotEqual(ember.segmentedSelectionFill.light, silver.segmentedSelectionFill.light)
        XCTAssertNotEqual(ember.segmentedSelectionText.light, silver.segmentedSelectionText.light)
        XCTAssertNotEqual(ember.onAccentText.light, silver.onAccentText.light)
    }
}
