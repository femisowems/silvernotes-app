import AppKit
import XCTest
@testable import SilverNotes

/// The v0.9.0 theme system: palettes resolve through SNTheme for both
/// appearances, the brand values are pinned, and the preference
/// round-trips. Resolution happens the way AppKit does it — inside
/// the target appearance as the current drawing appearance.
final class ThemeTests: XCTestCase {

    private var savedThemeID: String?

    override func setUp() {
        super.setUp()
        savedThemeID = UserDefaults.standard.string(forKey: Preferences.themeIDKey)
    }

    override func tearDown() {
        if let savedThemeID = savedThemeID {
            UserDefaults.standard.set(savedThemeID, forKey: Preferences.themeIDKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Preferences.themeIDKey)
        }
        savedThemeID = nil
        super.tearDown()
    }

    private func resolved(_ color: NSColor, dark: Bool) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        var out: NSColor?
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
        appearance.performAsCurrentDrawingAppearance {
            out = color.usingColorSpace(.sRGB)
        }
        let c = try! XCTUnwrap(out)
        return (c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent)
    }

    private func assertColor(_ color: NSColor, dark: Bool, hex: UInt32, alpha: CGFloat = 1,
                             file: StaticString = #filePath, line: UInt = #line) {
        let c = resolved(color, dark: dark)
        XCTAssertEqual(c.r, CGFloat((hex >> 16) & 0xFF) / 255, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(c.g, CGFloat((hex >> 8) & 0xFF) / 255, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(c.b, CGFloat(hex & 0xFF) / 255, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(c.a, alpha, accuracy: 0.01, file: file, line: line)
    }

    func testEmberIsTheDefaultPalette() {
        UserDefaults.standard.removeObject(forKey: Preferences.themeIDKey)
        XCTAssertEqual(Preferences.themeID, "paperEmber")
        XCTAssertEqual(SNTheme.currentPalette.id, "paperEmber")
    }

    func testThemeIDRoundTrips() {
        Preferences.themeID = "silverRefined"
        XCTAssertEqual(SNTheme.currentPalette.id, "silverRefined")
        Preferences.themeID = "paperEmber"
        XCTAssertEqual(SNTheme.currentPalette.id, "paperEmber")
        Preferences.themeID = "no-such-theme"
        XCTAssertEqual(SNTheme.currentPalette.id, "paperEmber", "unknown ids fall back to Ember")
    }

    func testEmberAccentMatchesTheDesign() {
        Preferences.themeID = "paperEmber"
        assertColor(SNTheme.accent, dark: false, hex: 0xC2501E)
        assertColor(SNTheme.accent, dark: true, hex: 0xF0834C)
        assertColor(SNTheme.panelBackground, dark: false, hex: 0xF2EBDF, alpha: 0.92)
        assertColor(SNTheme.panelBackground, dark: true, hex: 0x221A15, alpha: 0.92)
        assertColor(SNTheme.taskDone, dark: false, hex: 0x4E9A51)
        assertColor(SNTheme.taskDone, dark: true, hex: 0x7FB069)
    }

    func testSilverAccentIsTheClassicSteel() {
        Preferences.themeID = "silverRefined"
        assertColor(SNTheme.accent, dark: false, hex: 0x3F6EA5)
        assertColor(SNTheme.accent, dark: true, hex: 0x7AA7D9)
        assertColor(SNTheme.panelBackground, dark: false, hex: 0xECEEF2, alpha: 0.88)
        assertColor(SNTheme.taskDone, dark: false, hex: 0x34C759)
    }

    func testPalettesActuallyDiffer() {
        Preferences.themeID = "paperEmber"
        let emberPanel = resolved(SNTheme.panelBackground, dark: false)
        Preferences.themeID = "silverRefined"
        let silverPanel = resolved(SNTheme.panelBackground, dark: false)
        XCTAssertGreaterThan(abs(emberPanel.r - silverPanel.r) + abs(emberPanel.b - silverPanel.b), 0.05,
                             "the two palettes must render visibly different panels")
    }

    func testEveryTokenResolvesInBothPalettesAndAppearances() {
        let tokens: [NSColor] = [
            SNTheme.panelBackground, SNTheme.cardBackground, SNTheme.cardFocusedBackground,
            SNTheme.cardBorder, SNTheme.hairline, SNTheme.panelBottomBorder, SNTheme.panelEdgeBorder,
            SNTheme.selectionBackground, SNTheme.fileThumbBorder, SNTheme.swatchBorder,
            SNTheme.rowChevron, SNTheme.dropTargetBackground, SNTheme.settingsWindowBackground,
            SNTheme.settingsSidebarBackground, SNTheme.settingsSidebarBorder, SNTheme.settingsGroupFill,
            SNTheme.settingsSidebarSelection, SNTheme.segmentedTrack, SNTheme.accentTint,
            SNTheme.hoverBackground, SNTheme.primaryText, SNTheme.secondaryText, SNTheme.bodyText,
            SNTheme.tertiaryText, SNTheme.footerText, SNTheme.link, SNTheme.sliverIcon,
            SNTheme.gearMenuBackground, SNTheme.gearMenuBorder, SNTheme.gearMenuText,
            SNTheme.gearMenuHover, SNTheme.gearMenuSeparator, SNTheme.taskRing, SNTheme.progressTrack,
            SNTheme.emptyTileBackground, SNTheme.accentFill, SNTheme.accent, SNTheme.accentRing,
            SNTheme.accentSoftBackground, SNTheme.pinnedActive, SNTheme.highlightBackground,
            SNTheme.codeBackground, SNTheme.taskDone, SNTheme.sliverBackground, SNTheme.sliverBorder,
        ]
        XCTAssertEqual(tokens.count, 45)
        for id in ["paperEmber", "silverRefined"] {
            Preferences.themeID = id
            for token in tokens {
                for dark in [false, true] {
                    let c = resolved(token, dark: dark)
                    for component in [c.r, c.g, c.b, c.a] {
                        XCTAssertTrue((0...1).contains(component), "\(id) dark=\(dark) resolved out of range")
                    }
                }
            }
        }
    }
}
