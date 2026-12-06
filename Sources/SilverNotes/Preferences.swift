import Foundation
import AppKit

/// UserDefaults keys + typed accessors for SilverNotes preferences.
enum Preferences {
    static let panelSideKey = "panelSide"          // "right" | "left" (global fallback)
    static let panelSidesByDisplayKey = "panelSidesByDisplay" // [displayID: "right"|"left"]
    static let panelPinnedKey = "panelPinned"      // Bool: disable auto-hide
    static let hotSideEnabledKey = "hotSideEnabled" // Bool
    static let showMarkupKey = "showMarkup"        // Bool: reveal Markdown markers
    static let didOnboardKey = "didOnboard"        // Bool
    static let panelWidthKey = "panelWidth"        // "standard" | "wide"
    static let densityKey = "density"              // "standard" | "compact"
    static let bodyFontSizeKey = "bodyFontSize"    // Double, default 12.5
    static let colorStyleKey = "colorStyle"        // "fullCard" | "leftBar"
    static let sortModeKey = "sortMode"            // "manual" | "newest" | "title"
    static let appearanceOverrideKey = "appearanceOverride" // "system" | "light" | "dark"
    static let captureShortcutsKey = "captureShortcuts" // [actionRaw: [keyCode, modifiers]]; keyCode -1 = none
    static let showColorSwatchesKey = "showColorSwatches" // Bool: draw #rrggbb swatches
    static let colorCopyFormatKey = "colorCopyFormat"     // ColorCopyFormat raw value
    static let themeIDKey = "themeID"                     // ThemePalette id (v0.9.0)
    static let recentMoveFoldersKey = "recentMoveFolders" // [folder UUID strings], most recent first

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            panelSideKey: "right",
            panelPinnedKey: false,
            hotSideEnabledKey: true,
            showMarkupKey: false,
            panelWidthKey: "standard",
            densityKey: "standard",
            bodyFontSizeKey: 12.5,
            colorStyleKey: "fullCard",
            sortModeKey: "manual",
            appearanceOverrideKey: "system",
            showColorSwatchesKey: true,
            colorCopyFormatKey: ColorCopyFormat.hex.rawValue,
            themeIDKey: "paperEmber",
        ])
    }

    // MARK: Panel side — global fallback + per-display memory (audit 6.13)

    /// The global fallback side, used for displays with no remembered side.
    static var panelSide: PanelSide {
        get {
            // Legacy call sites (Settings, status menu) mean "the main
            // display's side": a remembered side for it wins.
            if let main = NSScreen.main, let remembered = panelSide(for: main) {
                return remembered
            }
            return PanelSide(rawValue: UserDefaults.standard.string(forKey: panelSideKey) ?? "right") ?? .right
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: panelSideKey)
            if let main = NSScreen.main {
                setPanelSide(newValue, for: main)
            }
        }
    }

    /// The remembered side for a specific display, if one was ever set.
    static func panelSide(for screen: NSScreen) -> PanelSide? {
        guard let id = screen.displayID else { return nil }
        let map = UserDefaults.standard.dictionary(forKey: panelSidesByDisplayKey) as? [String: String] ?? [:]
        guard let raw = map[id] else { return nil }
        return PanelSide(rawValue: raw)
    }

    /// The effective side for a display: remembered, else the global fallback.
    static func effectivePanelSide(for screen: NSScreen) -> PanelSide {
        if let remembered = panelSide(for: screen) { return remembered }
        return PanelSide(rawValue: UserDefaults.standard.string(forKey: panelSideKey) ?? "right") ?? .right
    }

    static func setPanelSide(_ side: PanelSide, for screen: NSScreen) {
        guard let id = screen.displayID else {
            UserDefaults.standard.set(side.rawValue, forKey: panelSideKey)
            return
        }
        var map = UserDefaults.standard.dictionary(forKey: panelSidesByDisplayKey) as? [String: String] ?? [:]
        map[id] = side.rawValue
        UserDefaults.standard.set(map, forKey: panelSidesByDisplayKey)
    }

    static var panelPinned: Bool {
        get { UserDefaults.standard.bool(forKey: panelPinnedKey) }
        set { UserDefaults.standard.set(newValue, forKey: panelPinnedKey) }
    }

    static var hotSideEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: hotSideEnabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: hotSideEnabledKey) }
    }

    // MARK: v0.4.0 preferences

    static var panelWidth: PanelWidth {
        get { PanelWidth(rawValue: UserDefaults.standard.string(forKey: panelWidthKey) ?? "standard") ?? .standard }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: panelWidthKey) }
    }

    static var density: PanelDensity {
        get { PanelDensity(rawValue: UserDefaults.standard.string(forKey: densityKey) ?? "standard") ?? .standard }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: densityKey) }
    }

    /// Body text size in points (audit 3.14): ⌘+ / ⌘− adjust it in the
    /// panel; default 12.5, step 0.5, clamped 11–16.
    static var bodyFontSize: Double {
        get {
            let stored = UserDefaults.standard.double(forKey: bodyFontSizeKey)
            return stored == 0 ? 12.5 : min(max(stored, 11), 16)
        }
        set { UserDefaults.standard.set(min(max(newValue, 11), 16), forKey: bodyFontSizeKey) }
    }

    static var colorStyle: NoteColorStyle {
        get { NoteColorStyle(rawValue: UserDefaults.standard.string(forKey: colorStyleKey) ?? "fullCard") ?? .fullCard }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: colorStyleKey) }
    }

    static var sortMode: NoteSortMode {
        get { NoteSortMode(rawValue: UserDefaults.standard.string(forKey: sortModeKey) ?? "manual") ?? .manual }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: sortModeKey) }
    }

    // MARK: Appearance override (v0.7.4)

    /// The in-app appearance choice (Femi's request, Nov 28 — he went
    /// looking for this toggle in Settings during the v0.7.3 capture
    /// instead of flipping macOS). "System" (the default) follows
    /// macOS exactly as every earlier version did; Light / Dark pin
    /// the whole app — panel, Settings, menus, popovers — via
    /// NSApp.appearance, which every window inherits and SNTheme's
    /// dynamic colours resolve against.
    static var appearanceOverride: AppAppearanceOverride {
        get { AppAppearanceOverride(rawValue: UserDefaults.standard.string(forKey: appearanceOverrideKey) ?? "system") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: appearanceOverrideKey) }
    }

    /// Installs the stored override as the app-wide appearance.
    /// Called at launch and whenever the Settings control changes it.
    static func applyAppearanceOverride() {
        NSApp.appearance = appearanceOverride.nsAppearance
    }

    // MARK: Capture shortcuts (v0.8.0)

    /// The effective global shortcut for an action: the user's
    /// recorded override when one exists, the shipping default
    /// otherwise, and nil when the user cleared the action's pill in
    /// Settings (stored as keyCode -1).
    static func captureShortcut(for action: CaptureAction) -> KeyShortcut? {
        let stored = UserDefaults.standard.dictionary(forKey: captureShortcutsKey) as? [String: [Int]] ?? [:]
        if let pair = stored[String(action.rawValue)], pair.count == 2 {
            if pair[0] < 0 { return nil }
            return KeyShortcut(keyCode: UInt32(pair[0]), modifiers: UInt32(pair[1]))
        }
        return action.defaultShortcut
    }

    /// Records a new shortcut for an action; nil clears it (the
    /// action then has no global key until a new one is recorded).
    static func setCaptureShortcut(_ shortcut: KeyShortcut?, for action: CaptureAction) {
        var stored = UserDefaults.standard.dictionary(forKey: captureShortcutsKey) as? [String: [Int]] ?? [:]
        if let shortcut = shortcut {
            stored[String(action.rawValue)] = [Int(shortcut.keyCode), Int(shortcut.modifiers)]
        } else {
            stored[String(action.rawValue)] = [-1, 0]
        }
        UserDefaults.standard.set(stored, forKey: captureShortcutsKey)
    }

    // MARK: Colour codes (v0.8.0)

    static var showColorSwatches: Bool {
        get { UserDefaults.standard.bool(forKey: showColorSwatchesKey) }
        set { UserDefaults.standard.set(newValue, forKey: showColorSwatchesKey) }
    }

    static var colorCopyFormat: ColorCopyFormat {
        get { ColorCopyFormat(rawValue: UserDefaults.standard.string(forKey: colorCopyFormatKey) ?? ColorCopyFormat.hex.rawValue) ?? .hex }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: colorCopyFormatKey) }
    }

    /// The selected theme's palette id (v0.9.0). Paper & Ember is the
    /// default; unknown ids fall back to it in ThemePalette.named.
    static var themeID: String {
        get { UserDefaults.standard.string(forKey: themeIDKey) ?? "paperEmber" }
        set { UserDefaults.standard.set(newValue, forKey: themeIDKey) }
    }

    // MARK: Move-to-folder recents (v0.8.0)

    /// Folders the user most recently moved a note INTO, newest
    /// first — the gear menu's Move to Folder page leads with these.
    static var recentMoveFolderIDs: [UUID] {
        let raw = UserDefaults.standard.stringArray(forKey: recentMoveFoldersKey) ?? []
        return raw.compactMap { UUID(uuidString: $0) }
    }

    static func recordMove(to folderID: UUID) {
        var ids = recentMoveFolderIDs.filter { $0 != folderID }
        ids.insert(folderID, at: 0)
        UserDefaults.standard.set(Array(ids.prefix(5)).map { $0.uuidString },
                                  forKey: recentMoveFoldersKey)
    }
}

enum AppAppearanceOverride: String {
    case system
    case light
    case dark

    /// The NSAppearance to pin app-wide; nil means "follow the system".
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

enum PanelSide: String {
    case left
    case right
}

enum PanelWidth: String {
    case standard
    case wide
}

enum PanelDensity: String {
    case standard
    case compact
}

enum NoteColorStyle: String {
    case fullCard
    case leftBar
}

enum NoteSortMode: String {
    case manual
    case newest
    case title
}

extension NSScreen {
    /// Stable per-display key for the side-memory map (CGDirectDisplayID).
    var displayID: String? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        return number.stringValue
    }
}
