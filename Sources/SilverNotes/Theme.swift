import AppKit

/// Token-based colours for SilverNotes. Everything in the UI reads colours
/// from here (never hard-coded at the call site) so the palette can be
/// remapped without touching views. Light/dark variants follow the system
/// appearance automatically via dynamic providers.
///
/// v0.9.0: the token table became a THEME system, rebuilt from the ground
/// up for the Paper & Ember redesign (Femi's pick from the Dec 6, 2026
/// design variations). A `ThemePalette` carries every token as a
/// light/dark pair; `SNTheme` resolves each token through the palette the
/// user selected in Settings → Appearance. The dynamic providers read the
/// CURRENT palette at draw time, so a theme switch recolours everything
/// that resolves at draw; layer-baked surfaces refresh through the
/// `.snThemeDidChange` notification (PanelController reloads, Settings
/// rebuilds its panes). Two built-ins ship: Paper & Ember (the default —
/// warm ivory/ember) and Silver, Refined (the classic steel look,
/// perfected). The 7 note colours are shared by both themes by design.
extension NSView {
    /// Runs `body` with this view's OWN effective appearance installed
    /// as the current drawing appearance. Layer bakes
    /// (`layer.backgroundColor = themeColor.cgColor`) resolve a
    /// dynamic NSColor against the *ambient* drawing appearance at
    /// the instant of the call — which inside
    /// viewDidChangeEffectiveAppearance (or any other callback) is
    /// not reliably the view's new appearance, so a bake can land on
    /// the wrong variant and stick (the Nov 28 folder-home and
    /// Settings screenshots: surfaces frozen in one appearance, text
    /// — resolved at draw time — correct in the other). Baking inside
    /// the view's own appearance makes the resolution deterministic.
    func bakeWithOwnAppearance(_ body: () -> Void) {
        effectiveAppearance.performAsCurrentDrawingAppearance(body)
    }
}

extension Notification.Name {
    /// Posted when the user picks a different theme in Settings.
    /// Observers re-bake their layer-backed surfaces; colours that
    /// resolve at draw time need no help.
    static let snThemeDidChange = Notification.Name("SNThemeDidChange")
}

/// One full token table: every colour the app uses, as a light/dark
/// pair of concrete colours. Palettes are data — adding a theme is
/// adding a table, not touching views.
struct ThemePalette {
    let id: String
    let displayName: String

    let panelBackground: (light: NSColor, dark: NSColor)
    let cardBackground: (light: NSColor, dark: NSColor)
    let cardFocusedBackground: (light: NSColor, dark: NSColor)
    let cardBorder: (light: NSColor, dark: NSColor)
    let hairline: (light: NSColor, dark: NSColor)
    let panelBottomBorder: (light: NSColor, dark: NSColor)
    let panelEdgeBorder: (light: NSColor, dark: NSColor)
    let selectionBackground: (light: NSColor, dark: NSColor)
    let fileThumbBorder: (light: NSColor, dark: NSColor)
    let swatchBorder: (light: NSColor, dark: NSColor)
    let rowChevron: (light: NSColor, dark: NSColor)
    let dropTargetBackground: (light: NSColor, dark: NSColor)
    let settingsWindowBackground: (light: NSColor, dark: NSColor)
    let settingsSidebarBackground: (light: NSColor, dark: NSColor)
    let settingsSidebarBorder: (light: NSColor, dark: NSColor)
    let settingsGroupFill: (light: NSColor, dark: NSColor)
    let settingsSidebarSelection: (light: NSColor, dark: NSColor)
    let segmentedTrack: (light: NSColor, dark: NSColor)
    let segmentedSelectionFill: (light: NSColor, dark: NSColor)
    let segmentedSelectionText: (light: NSColor, dark: NSColor)
    let onAccentText: (light: NSColor, dark: NSColor)
    let accentTint: (light: NSColor, dark: NSColor)
    let hoverBackground: (light: NSColor, dark: NSColor)
    let primaryText: (light: NSColor, dark: NSColor)
    let secondaryText: (light: NSColor, dark: NSColor)
    let bodyText: (light: NSColor, dark: NSColor)
    let tertiaryText: (light: NSColor, dark: NSColor)
    let footerText: (light: NSColor, dark: NSColor)
    let link: (light: NSColor, dark: NSColor)
    let sliverIcon: (light: NSColor, dark: NSColor)
    let gearMenuBackground: (light: NSColor, dark: NSColor)
    let gearMenuBorder: (light: NSColor, dark: NSColor)
    let gearMenuText: (light: NSColor, dark: NSColor)
    let gearMenuHover: (light: NSColor, dark: NSColor)
    let gearMenuSeparator: (light: NSColor, dark: NSColor)
    let taskRing: (light: NSColor, dark: NSColor)
    let progressTrack: (light: NSColor, dark: NSColor)
    let emptyTileBackground: (light: NSColor, dark: NSColor)
    let accentFill: (light: NSColor, dark: NSColor)
    let accent: (light: NSColor, dark: NSColor)
    let accentRing: (light: NSColor, dark: NSColor)
    let accentSoftBackground: (light: NSColor, dark: NSColor)
    let pinnedActive: (light: NSColor, dark: NSColor)
    let highlightBackground: (light: NSColor, dark: NSColor)
    let codeBackground: (light: NSColor, dark: NSColor)
    let taskDone: (light: NSColor, dark: NSColor)
    let sliverBackground: (light: NSColor, dark: NSColor)
    let sliverBorder: (light: NSColor, dark: NSColor)

    static let all: [ThemePalette] = [.paperEmber, .silverRefined]

    static func named(_ id: String) -> ThemePalette {
        all.first(where: { $0.id == id }) ?? .paperEmber
    }
}

enum SNTheme {

    /// Exact sRGB colour from a 0xRRGGBB design-package hex value.
    fileprivate static func hex(_ value: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255.0,
                green: CGFloat((value >> 8) & 0xFF) / 255.0,
                blue: CGFloat(value & 0xFF) / 255.0,
                alpha: alpha)
    }

    fileprivate static func cal(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> NSColor {
        NSColor(calibratedRed: r, green: g, blue: b, alpha: a)
    }

    fileprivate static func white(_ w: CGFloat, _ a: CGFloat) -> NSColor {
        NSColor(calibratedWhite: w, alpha: a)
    }

    fileprivate static func pair(_ light: NSColor, _ dark: NSColor) -> (light: NSColor, dark: NSColor) {
        (light: light, dark: dark)
    }

    fileprivate static func both(_ color: NSColor) -> (light: NSColor, dark: NSColor) {
        (light: color, dark: color)
    }

    /// The palette every token resolves through — the user's pick in
    /// Settings → Appearance (default Paper & Ember).
    static var currentPalette: ThemePalette { ThemePalette.named(Preferences.themeID) }

    /// A dynamic colour that resolves the token's pair for the drawing
    /// appearance AND the current palette, both read at draw time.
    private static func themed(_ key: KeyPath<ThemePalette, (light: NSColor, dark: NSColor)>) -> NSColor {
        NSColor(name: nil) { appearance in
            let pair = SNTheme.currentPalette[keyPath: key]
            return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? pair.dark : pair.light
        }
    }

    private static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }

    static var panelBackground: NSColor { themed(\.panelBackground) }
    static var cardBackground: NSColor { themed(\.cardBackground) }
    static var cardFocusedBackground: NSColor { themed(\.cardFocusedBackground) }
    static var cardBorder: NSColor { themed(\.cardBorder) }
    static var hairline: NSColor { themed(\.hairline) }
    static var panelBottomBorder: NSColor { themed(\.panelBottomBorder) }
    static var panelEdgeBorder: NSColor { themed(\.panelEdgeBorder) }
    static var selectionBackground: NSColor { themed(\.selectionBackground) }
    static var fileThumbBorder: NSColor { themed(\.fileThumbBorder) }
    static var swatchBorder: NSColor { themed(\.swatchBorder) }
    static var rowChevron: NSColor { themed(\.rowChevron) }
    static var dropTargetBackground: NSColor { themed(\.dropTargetBackground) }
    static var settingsWindowBackground: NSColor { themed(\.settingsWindowBackground) }
    static var settingsSidebarBackground: NSColor { themed(\.settingsSidebarBackground) }
    static var settingsSidebarBorder: NSColor { themed(\.settingsSidebarBorder) }
    static var settingsGroupFill: NSColor { themed(\.settingsGroupFill) }
    static var settingsSidebarSelection: NSColor { themed(\.settingsSidebarSelection) }
    static var segmentedTrack: NSColor { themed(\.segmentedTrack) }
    static var segmentedSelectionFill: NSColor { themed(\.segmentedSelectionFill) }
    static var segmentedSelectionText: NSColor { themed(\.segmentedSelectionText) }
    static var onAccentText: NSColor { themed(\.onAccentText) }
    static var accentTint: NSColor { themed(\.accentTint) }
    static var hoverBackground: NSColor { themed(\.hoverBackground) }
    static var primaryText: NSColor { themed(\.primaryText) }
    static var secondaryText: NSColor { themed(\.secondaryText) }
    static var bodyText: NSColor { themed(\.bodyText) }
    static var tertiaryText: NSColor { themed(\.tertiaryText) }
    static var footerText: NSColor { themed(\.footerText) }
    static var link: NSColor { themed(\.link) }
    static var sliverIcon: NSColor { themed(\.sliverIcon) }
    static var gearMenuBackground: NSColor { themed(\.gearMenuBackground) }
    static var gearMenuBorder: NSColor { themed(\.gearMenuBorder) }
    static var gearMenuText: NSColor { themed(\.gearMenuText) }
    static var gearMenuHover: NSColor { themed(\.gearMenuHover) }
    static var gearMenuSeparator: NSColor { themed(\.gearMenuSeparator) }
    static var taskRing: NSColor { themed(\.taskRing) }
    static var progressTrack: NSColor { themed(\.progressTrack) }
    static var emptyTileBackground: NSColor { themed(\.emptyTileBackground) }
    static var accentFill: NSColor { themed(\.accentFill) }
    static var accent: NSColor { themed(\.accent) }
    static var accentRing: NSColor { themed(\.accentRing) }
    static var accentSoftBackground: NSColor { themed(\.accentSoftBackground) }
    static var pinnedActive: NSColor { themed(\.pinnedActive) }
    static var highlightBackground: NSColor { themed(\.highlightBackground) }
    static var codeBackground: NSColor { themed(\.codeBackground) }
    static var taskDone: NSColor { themed(\.taskDone) }
    static var sliverBackground: NSColor { themed(\.sliverBackground) }
    static var sliverBorder: NSColor { themed(\.sliverBorder) }

    /// Full card background for a note colour token (v0.2.0: colours are
    /// the whole card, not a soft tint). Shared by every theme — the
    /// design variations keep the note colours identical.
    static func tint(for token: NoteColorToken) -> NSColor {
        switch token {
        case .none:
            return cardBackground
        case .yellow:
            return dynamic(light: hex(0xFFE9A8),
                           dark: hex(0x3D3A28))
        case .orange:
            return dynamic(light: hex(0xFFD9B0),
                           dark: hex(0x453723))
        case .pink:
            return dynamic(light: hex(0xFFC9C2),
                           dark: hex(0x453034))
        case .purple:
            return dynamic(light: hex(0xE3CDF5),
                           dark: hex(0x3A2E4A))
        case .blue:
            return dynamic(light: hex(0xBCD7F5),
                           dark: hex(0x2A3648))
        case .green:
            return dynamic(light: hex(0xCDEAC0),
                           dark: hex(0x2C3E2A))
        case .gray:
            // Dark lifted a step in v0.7.1: at #333338 a grey note
            // was nearly indistinguishable from a default card
            // (#2E2E33); #3F3F46 keeps it visibly a colour.
            return dynamic(light: hex(0xE3E3E8),
                           dark: hex(0x3F3F46))
        }
    }

    /// Solid swatch colour shown in the gear menu's colour row: the LIGHT
    /// card colours in both appearances, per the design package.
    static func swatch(for token: NoteColorToken) -> NSColor {
        switch token {
        case .none: return hex(0xFFFFFF)
        case .yellow: return hex(0xFFE9A8)
        case .orange: return hex(0xFFD9B0)
        case .pink: return hex(0xFFC9C2)
        case .purple: return hex(0xE3CDF5)
        case .blue: return hex(0xBCD7F5)
        case .green: return hex(0xCDEAC0)
        case .gray: return hex(0xE3E3E8)
        }
    }

    // MARK: Fonts

    // The body size is a user preference (audit 3.14: ⌘+ / ⌘−, default
    // 12.5 per the rendered package, audit 3.1), so the body-derived
    // fonts are computed from it rather than fixed lets.
    static var bodyFont: NSFont { NSFont.systemFont(ofSize: CGFloat(Preferences.bodyFontSize)) }
    /// First line of a note — its title (also the folded card's label):
    /// body + 1 pt at weight 700 (audit 3.3, 3.4).
    static var titleFont: NSFont { NSFont.systemFont(ofSize: CGFloat(Preferences.bodyFontSize) + 1, weight: .bold) }
    static var boldBodyFont: NSFont { NSFont.systemFont(ofSize: CGFloat(Preferences.bodyFontSize), weight: .bold) }
    static let codeFont: NSFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    /// Inline `code` chips render a step smaller than block code (3.12).
    static let inlineCodeFont: NSFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    private static let headingFonts: [NSFont] = [
        NSFont.systemFont(ofSize: 17, weight: .bold),
        NSFont.systemFont(ofSize: 15, weight: .semibold),
        NSFont.systemFont(ofSize: 14, weight: .semibold),
    ]
    static func headingFont(level: Int) -> NSFont {
        headingFonts[min(max(level, 1), 3) - 1]
    }

    /// Body copy runs at 1.5 line height, in the render pass and in the
    /// editor's typing attributes alike, so text never jumps as it renders.
    static let bodyParagraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = 1.5
        return style
    }()

    /// The title line runs tighter than the body: 1.3 (audit 3.5).
    static let titleParagraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = 1.3
        return style
    }()
}

// MARK: - Built-in palettes

extension ThemePalette {

    /// Paper & Ember — the Dec 6, 2026 design pick and the default.
    /// Warm ivory surfaces, warm brown ink, ember accent (the brand
    /// orange #E4572E deepened to #C2501E for text contrast in light;
    /// #F0834C in dark). Dark is "Ember Dark": deep espresso.
    static let paperEmber: ThemePalette = {
        return ThemePalette(
            id: "paperEmber",
            displayName: "Paper & Ember",
            panelBackground: SNTheme.pair(SNTheme.hex(0xF2EBDF, alpha: 0.92), SNTheme.hex(0x221A15, alpha: 0.92)),
            cardBackground: SNTheme.pair(SNTheme.hex(0xFDFBF6), SNTheme.hex(0x2E241C)),
            cardFocusedBackground: SNTheme.pair(SNTheme.hex(0xFFFFFF), SNTheme.hex(0x3A2D22)),
            cardBorder: SNTheme.pair(SNTheme.cal(90.0/255, 64.0/255, 40.0/255, 0.10), SNTheme.white(1, 0.09)),
            hairline: SNTheme.pair(SNTheme.cal(120.0/255, 95.0/255, 70.0/255, 0.16), SNTheme.white(1, 0.08)),
            panelBottomBorder: SNTheme.pair(SNTheme.cal(120.0/255, 95.0/255, 70.0/255, 0.20), SNTheme.white(1, 0.08)),
            panelEdgeBorder: SNTheme.pair(SNTheme.cal(90.0/255, 64.0/255, 40.0/255, 0.18), SNTheme.white(1, 0.10)),
            selectionBackground: SNTheme.pair(SNTheme.hex(0xC2501E, alpha: 0.28), SNTheme.hex(0xF0834C, alpha: 0.32)),
            fileThumbBorder: SNTheme.both(SNTheme.cal(90.0/255, 64.0/255, 40.0/255, 0.14)),
            swatchBorder: SNTheme.both(SNTheme.cal(60.0/255, 40.0/255, 20.0/255, 0.18)),
            rowChevron: SNTheme.pair(SNTheme.hex(0xC4B096), SNTheme.hex(0x8A7660)),
            dropTargetBackground: SNTheme.pair(SNTheme.hex(0xFDFBF6, alpha: 0.6), SNTheme.hex(0x2E241C, alpha: 0.6)),
            settingsWindowBackground: SNTheme.pair(SNTheme.hex(0xF7F2E9), SNTheme.hex(0x1E1712)),
            settingsSidebarBackground: SNTheme.pair(SNTheme.hex(0xEFE7D8), SNTheme.hex(0x2A211A)),
            settingsSidebarBorder: SNTheme.pair(SNTheme.hex(0xE0D5C0), SNTheme.white(1, 0.09)),
            settingsGroupFill: SNTheme.pair(SNTheme.hex(0xFDFBF6), SNTheme.hex(0x2C231B)),
            settingsSidebarSelection: SNTheme.pair(SNTheme.hex(0xE7DCC8), SNTheme.hex(0x453626)),
            segmentedTrack: SNTheme.pair(SNTheme.hex(0xEFE7D8), SNTheme.hex(0x2A211A)),
            segmentedSelectionFill: SNTheme.pair(SNTheme.hex(0x33261B), SNTheme.hex(0xC9B79C)),
            segmentedSelectionText: SNTheme.pair(SNTheme.hex(0xF7EDDC), SNTheme.hex(0x2B2118)),
            onAccentText: SNTheme.pair(SNTheme.hex(0xFFF6EA), SNTheme.hex(0x2B2118)),
            accentTint: SNTheme.pair(SNTheme.hex(0xC2501E, alpha: 0.12), SNTheme.hex(0xF0834C, alpha: 0.20)),
            hoverBackground: SNTheme.both(SNTheme.cal(120.0/255, 95.0/255, 70.0/255, 0.14)),
            primaryText: SNTheme.pair(SNTheme.hex(0x2B2118), SNTheme.hex(0xF5EDE3)),
            secondaryText: SNTheme.pair(SNTheme.hex(0x857463), SNTheme.hex(0xB39F88)),
            bodyText: SNTheme.pair(SNTheme.hex(0x453729), SNTheme.hex(0xE3D5C2)),
            tertiaryText: SNTheme.pair(SNTheme.hex(0xA08E7A), SNTheme.hex(0x8A7660)),
            footerText: SNTheme.pair(SNTheme.hex(0x97836A), SNTheme.hex(0xA68F73)),
            link: SNTheme.pair(SNTheme.hex(0xB34A1F), SNTheme.hex(0xF59E6C)),
            sliverIcon: SNTheme.pair(SNTheme.hex(0x6B5638), SNTheme.hex(0xD9C6A8)),
            gearMenuBackground: SNTheme.pair(NSColor(srgbRed: 253.0/255, green: 251.0/255, blue: 246.0/255, alpha: 0.97),
                                     NSColor(srgbRed: 46.0/255, green: 36.0/255, blue: 28.0/255, alpha: 0.97)),
            gearMenuBorder: SNTheme.pair(SNTheme.cal(90.0/255, 64.0/255, 40.0/255, 0.16), SNTheme.white(1, 0.11)),
            gearMenuText: SNTheme.pair(SNTheme.hex(0x332619), SNTheme.hex(0xF3E9DA)),
            gearMenuHover: SNTheme.pair(SNTheme.hex(0xC2501E, alpha: 0.12), SNTheme.hex(0xF0834C, alpha: 0.16)),
            gearMenuSeparator: SNTheme.both(SNTheme.cal(120.0/255, 95.0/255, 70.0/255, 0.22)),
            taskRing: SNTheme.pair(SNTheme.hex(0xC9B79C), SNTheme.hex(0x8A7660)),
            progressTrack: SNTheme.both(SNTheme.cal(120.0/255, 95.0/255, 70.0/255, 0.20)),
            emptyTileBackground: SNTheme.both(SNTheme.cal(120.0/255, 95.0/255, 70.0/255, 0.13)),
            accentFill: SNTheme.both(SNTheme.hex(0xE4572E)),
            accent: SNTheme.pair(SNTheme.hex(0xC2501E), SNTheme.hex(0xF0834C)),
            accentRing: SNTheme.pair(SNTheme.hex(0xC2501E, alpha: 0.55), SNTheme.hex(0xF0834C, alpha: 0.55)),
            accentSoftBackground: SNTheme.pair(SNTheme.hex(0xC2501E, alpha: 0.10), SNTheme.hex(0xF0834C, alpha: 0.16)),
            pinnedActive: SNTheme.both(SNTheme.hex(0xB8860B)),
            highlightBackground: SNTheme.pair(SNTheme.hex(0xFFDF8E), SNTheme.hex(0xFFCC00, alpha: 0.5)),
            codeBackground: SNTheme.both(SNTheme.cal(120.0/255, 95.0/255, 70.0/255, 0.14)),
            taskDone: SNTheme.pair(SNTheme.hex(0x4E9A51), SNTheme.hex(0x7FB069)),
            sliverBackground: SNTheme.pair(SNTheme.hex(0xF5EFE3, alpha: 0.80), SNTheme.hex(0x2A211A, alpha: 0.85)),
            sliverBorder: SNTheme.pair(SNTheme.cal(90.0/255, 64.0/255, 40.0/255, 0.20), SNTheme.white(1, 0.12))
        )
    }()

    /// Silver, Refined — the classic look, perfected: the pre-v0.9.0
    /// Variation A values with the design pass's tweaks (cooler panel,
    /// calmer dark steps, softer hairlines). Steel accent throughout.
    static let silverRefined: ThemePalette = {
        return ThemePalette(
            id: "silverRefined",
            displayName: "Silver, Refined",
            panelBackground: SNTheme.pair(SNTheme.hex(0xECEEF2, alpha: 0.88), SNTheme.hex(0x202024, alpha: 0.90)),
            cardBackground: SNTheme.pair(SNTheme.hex(0xFFFFFF), SNTheme.hex(0x2C2C31)),
            cardFocusedBackground: SNTheme.pair(SNTheme.hex(0xFFFFFF), SNTheme.hex(0x38383F)),
            cardBorder: SNTheme.pair(SNTheme.white(0, 0.08), SNTheme.white(1, 0.10)),
            hairline: SNTheme.pair(SNTheme.cal(0.47, 0.47, 0.53, 0.14), SNTheme.white(1, 0.09)),
            panelBottomBorder: SNTheme.pair(SNTheme.cal(0.47, 0.47, 0.53, 0.18), SNTheme.white(1, 0.09)),
            panelEdgeBorder: SNTheme.pair(NSColor(srgbRed: 60.0/255, green: 60.0/255, blue: 70.0/255, alpha: 0.16), SNTheme.white(1, 0.11)),
            selectionBackground: SNTheme.both(SNTheme.hex(0x3F6EA5, alpha: 0.32)),
            fileThumbBorder: SNTheme.both(NSColor(srgbRed: 60.0/255, green: 60.0/255, blue: 70.0/255, alpha: 0.12)),
            swatchBorder: SNTheme.both(NSColor(srgbRed: 60.0/255, green: 60.0/255, blue: 70.0/255, alpha: 0.15)),
            rowChevron: SNTheme.both(SNTheme.hex(0xB9B9C2)),
            dropTargetBackground: SNTheme.pair(SNTheme.white(1, 0.6), SNTheme.hex(0x2C2C31, alpha: 0.6)),
            settingsWindowBackground: SNTheme.pair(SNTheme.hex(0xF5F5F7), SNTheme.hex(0x1B1B1F)),
            settingsSidebarBackground: SNTheme.pair(SNTheme.hex(0xECECF1), SNTheme.hex(0x242428)),
            settingsSidebarBorder: SNTheme.pair(SNTheme.hex(0xDDDDE3), SNTheme.white(1, 0.10)),
            settingsGroupFill: SNTheme.pair(SNTheme.hex(0xFFFFFF), SNTheme.hex(0x212126)),
            settingsSidebarSelection: SNTheme.pair(SNTheme.hex(0xDFDFE5), SNTheme.hex(0x38383F)),
            segmentedTrack: SNTheme.pair(SNTheme.hex(0xECECF1), SNTheme.hex(0x242428)),
            segmentedSelectionFill: SNTheme.pair(SNTheme.hex(0x26262B), SNTheme.hex(0xD7D7DD)),
            segmentedSelectionText: SNTheme.pair(SNTheme.hex(0xF2F2F5), SNTheme.hex(0x1B1B1E)),
            onAccentText: SNTheme.pair(SNTheme.hex(0xFFFFFF), SNTheme.hex(0x1B1B1E)),
            accentTint: SNTheme.pair(SNTheme.hex(0x3F6EA5, alpha: 0.16), SNTheme.hex(0x7AA7D9, alpha: 0.22)),
            hoverBackground: SNTheme.both(SNTheme.cal(0.47, 0.47, 0.53, 0.15)),
            primaryText: SNTheme.pair(SNTheme.hex(0x1B1B1E), SNTheme.hex(0xF2F2F5)),
            secondaryText: SNTheme.pair(SNTheme.hex(0x6C6C72), SNTheme.hex(0x9C9CA5)),
            bodyText: SNTheme.pair(SNTheme.hex(0x333338), SNTheme.hex(0xD7D7DD)),
            tertiaryText: SNTheme.both(SNTheme.hex(0x8E8E96)),
            footerText: SNTheme.pair(SNTheme.hex(0x7A7A83), SNTheme.hex(0x9D9DA7)),
            link: SNTheme.both(SNTheme.hex(0x2C6FBB)),
            sliverIcon: SNTheme.pair(SNTheme.hex(0x55565E), SNTheme.hex(0xC9C9D1)),
            gearMenuBackground: SNTheme.pair(NSColor(srgbRed: 250.0/255, green: 250.0/255, blue: 252.0/255, alpha: 0.96),
                                     NSColor(srgbRed: 42.0/255, green: 42.0/255, blue: 48.0/255, alpha: 0.97)),
            gearMenuBorder: SNTheme.pair(SNTheme.cal(0.24, 0.24, 0.27, 0.14), SNTheme.white(1, 0.12)),
            gearMenuText: SNTheme.pair(SNTheme.hex(0x26262B), SNTheme.hex(0xEEEEF2)),
            gearMenuHover: SNTheme.both(SNTheme.hex(0x3F6EA5, alpha: 0.14)),
            gearMenuSeparator: SNTheme.both(SNTheme.cal(0.47, 0.47, 0.53, 0.22)),
            taskRing: SNTheme.both(SNTheme.hex(0xB9B9C2)),
            progressTrack: SNTheme.both(SNTheme.cal(0.47, 0.47, 0.53, 0.20)),
            emptyTileBackground: SNTheme.both(SNTheme.cal(0.47, 0.47, 0.53, 0.13)),
            accentFill: SNTheme.both(SNTheme.hex(0x3F6EA5)),
            accent: SNTheme.pair(SNTheme.hex(0x3F6EA5), SNTheme.hex(0x7AA7D9)),
            accentRing: SNTheme.both(SNTheme.hex(0x3F6EA5, alpha: 0.55)),
            accentSoftBackground: SNTheme.pair(SNTheme.hex(0x3F6EA5, alpha: 0.13), SNTheme.hex(0x7AA7D9, alpha: 0.18)),
            pinnedActive: SNTheme.both(SNTheme.hex(0xB8860B)),
            highlightBackground: SNTheme.pair(SNTheme.hex(0xFFE58A), SNTheme.hex(0xFFCC00, alpha: 0.5)),
            codeBackground: SNTheme.both(SNTheme.cal(0.47, 0.47, 0.53, 0.16)),
            taskDone: SNTheme.both(SNTheme.hex(0x34C759)),
            sliverBackground: SNTheme.pair(SNTheme.hex(0xF0F0F4, alpha: 0.75), SNTheme.hex(0x26262B, alpha: 0.80)),
            sliverBorder: SNTheme.pair(SNTheme.cal(0.24, 0.24, 0.27, 0.20), SNTheme.white(1, 0.14))
        )
    }()
}
