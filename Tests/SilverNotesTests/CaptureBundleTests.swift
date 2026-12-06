import Carbon
import XCTest
@testable import SilverNotes

/// The v0.8.0 capture bundle's pure pieces: the colour-code
/// scanner, the ⌘-click Quick Copy scanner, the shortcut formatter,
/// the swatch copy formats, and the store's move-to-folder mutation.
final class CaptureBundleTests: XCTestCase {

    // MARK: Colour swatches

    func testScannerFindsSixDigitCodeWithItsColour() {
        let found = ColorSwatchScanner.scan(source: "Brand: #3F6EA5 steel")
        XCTAssertEqual(found.count, 1)
        let swatch = found[0]
        XCTAssertEqual(swatch.range, NSRange(location: 7, length: 7))
        XCTAssertEqual(swatch.red, 63.0 / 255, accuracy: 0.001)
        XCTAssertEqual(swatch.green, 110.0 / 255, accuracy: 0.001)
        XCTAssertEqual(swatch.blue, 165.0 / 255, accuracy: 0.001)
    }

    func testScannerExpandsThreeDigitCode() {
        let found = ColorSwatchScanner.scan(source: "white #fff end")
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found[0].red, 1, accuracy: 0.001)
        XCTAssertEqual(found[0].green, 1, accuracy: 0.001)
        XCTAssertEqual(found[0].blue, 1, accuracy: 0.001)
        XCTAssertEqual(found[0].range.length, 4)
    }

    func testScannerFindsTwoCodesOnOneLine() {
        let found = ColorSwatchScanner.scan(source: "#000000 and #FFFFFF")
        XCTAssertEqual(found.count, 2)
    }

    func testScannerSkipsCodeSpansAndFences() {
        XCTAssertEqual(ColorSwatchScanner.scan(source: "use `#3F6EA5` here").count, 0)
        XCTAssertEqual(ColorSwatchScanner.scan(source: "```\n#3F6EA5\n```").count, 0)
        // …but a code after the fence closes counts again.
        XCTAssertEqual(ColorSwatchScanner.scan(source: "```\nx\n```\n#3F6EA5").count, 1)
    }

    func testScannerRejectsNonCodes() {
        XCTAssertEqual(ColorSwatchScanner.scan(source: "# Title heading").count, 0)
        XCTAssertEqual(ColorSwatchScanner.scan(source: "#1234567 seven digits").count, 0)
        XCTAssertEqual(ColorSwatchScanner.scan(source: "#12345 five digits").count, 0)
        XCTAssertEqual(ColorSwatchScanner.scan(source: "a#123456 glued").count, 0)
        XCTAssertEqual(ColorSwatchScanner.scan(source: "10:30 and std::vector").count, 0)
    }

    // MARK: Quick Copy

    func testQuickCopyInlineCode() {
        let source = "run `npm test` now"
        let target = QuickCopyScanner.target(in: source, at: 8)
        XCTAssertEqual(target?.text, "npm test")
    }

    func testQuickCopyLinkCopiesTheURL() {
        let source = "see [docs](https://example.com) here"
        let target = QuickCopyScanner.target(in: source, at: 8)
        XCTAssertEqual(target?.text, "https://example.com")
    }

    func testQuickCopyHighlight() {
        let source = "a ::marked text:: b"
        let target = QuickCopyScanner.target(in: source, at: 8)
        XCTAssertEqual(target?.text, "marked text")
    }

    func testQuickCopyQuoteLine() {
        let source = "first line\n> quoted words\nthird"
        let target = QuickCopyScanner.target(in: source, at: 15)
        XCTAssertEqual(target?.text, "quoted words")
    }

    func testQuickCopyPlainTextIsNil() {
        XCTAssertNil(QuickCopyScanner.target(in: "just ordinary words", at: 5))
        XCTAssertNil(QuickCopyScanner.target(in: "just ordinary words", at: 0))
    }

    // MARK: Shortcut formatter

    func testFormatterRendersTheCaptureFamily() {
        let mods = KeyShortcut.ctrlOptCmd
        XCTAssertEqual(ShortcutFormatter.string(for: KeyShortcut(keyCode: 49, modifiers: mods)), "⌃⌥⌘Space")
        XCTAssertEqual(ShortcutFormatter.string(for: KeyShortcut(keyCode: 45, modifiers: mods)), "⌃⌥⌘N")
        XCTAssertEqual(ShortcutFormatter.string(for: KeyShortcut(keyCode: 123, modifiers: mods)), "⌃⌥⌘←")
    }

    func testFormatterOrdersShiftBeforeCommand() {
        let mods = KeyShortcut.ctrlOptCmd | UInt32(shiftKey)
        XCTAssertEqual(ShortcutFormatter.string(for: KeyShortcut(keyCode: 3, modifiers: mods)), "⌃⌥⇧⌘F")
    }

    // MARK: Copy formats

    func testCopyFormats() {
        let r: CGFloat = 63.0 / 255, g: CGFloat = 110.0 / 255, b: CGFloat = 165.0 / 255
        XCTAssertEqual(ColorCopyFormat.hex.string(red: r, green: g, blue: b, sourceText: "#3f6ea5"), "#3f6ea5")
        XCTAssertEqual(ColorCopyFormat.cssRGB.string(red: r, green: g, blue: b, sourceText: "#3F6EA5"), "rgb(63, 110, 165)")
        XCTAssertEqual(ColorCopyFormat.nsColor.string(red: r, green: g, blue: b, sourceText: "#3F6EA5"),
                       "NSColor(red: 0.25, green: 0.43, blue: 0.65, alpha: 1.00)")
    }

    // MARK: Move to folder

    private var baseDirectory: URL!
    private var store: NoteStore!

    override func setUp() {
        super.setUp()
        baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SilverNotesTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        store = NoteStore(baseDirectory: baseDirectory)
    }

    override func tearDown() {
        store = nil
        if let baseDirectory = baseDirectory {
            try? FileManager.default.removeItem(at: baseDirectory)
        }
        baseDirectory = nil
        super.tearDown()
    }

    func testMoveNoteFilesItAtTheEndOfTheTargetFolder() {
        let a = store.createFolder(name: "A")
        let b = store.createFolder(name: "B")
        let existing = store.createNote(in: b.id, body: "already here")
        let moving = store.createNote(in: a.id, body: "moving")

        store.moveNote(id: moving.id, to: b.id)

        XCTAssertEqual(store.note(id: moving.id)?.folderID, b.id)
        XCTAssertEqual(store.notes(in: a.id).count, 0)
        // The moved note lands after the note already in B.
        XCTAssertEqual(store.notes(in: b.id).map { $0.id }, [existing.id, moving.id])
    }

    func testMoveNoteNoOpsForSameOrMissingFolder() {
        let a = store.createFolder(name: "A")
        let note = store.createNote(in: a.id, body: "staying")
        store.moveNote(id: note.id, to: a.id)
        XCTAssertEqual(store.note(id: note.id)?.folderID, a.id)
        store.moveNote(id: note.id, to: UUID())
        XCTAssertEqual(store.note(id: note.id)?.folderID, a.id)
    }
}
