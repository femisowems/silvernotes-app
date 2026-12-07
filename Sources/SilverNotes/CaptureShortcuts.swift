import AppKit
import Carbon

/// One global keyboard shortcut in Carbon terms (key code + Carbon
/// modifier mask), the currency of `RegisterEventHotKey` and of the
/// Settings → Shortcuts recorder pills (v0.8.0).
struct KeyShortcut: Equatable {
    let keyCode: UInt32
    let modifiers: UInt32

    /// Control + Option + Command — the app's global-shortcut family,
    /// inherited from the original show/hide hotkey.
    static let ctrlOptCmd = UInt32(cmdKey | optionKey | controlKey)
}

/// The actions a global shortcut can fire (v0.8.0, the capture
/// bundle). Raw values double as the Carbon `EventHotKeyID` ids, so
/// they must stay stable and unique; the show/hide action keeps id 1
/// from the original single-hotkey build.
enum CaptureAction: Int, CaseIterable {
    case togglePanel = 1
    case newNote = 2
    case fromClipboard = 3
    case search = 4
    case pinPanel = 5
    case changeSide = 6

    var title: String {
        switch self {
        case .togglePanel: return "Show / Hide Panel"
        case .newNote: return "New Note"
        case .fromClipboard: return "New Note from Clipboard"
        case .search: return "Search Notes"
        case .pinPanel: return "Pin Panel Open"
        case .changeSide: return "Change Side"
        }
    }

    /// The shipping defaults: ⌃⌥⌘N for a new note matches the
    /// benchmark's fixed global; the rest extend the same family.
    var defaultShortcut: KeyShortcut {
        switch self {
        case .togglePanel: return KeyShortcut(keyCode: 49, modifiers: KeyShortcut.ctrlOptCmd) // Space
        case .newNote: return KeyShortcut(keyCode: 45, modifiers: KeyShortcut.ctrlOptCmd) // N
        case .fromClipboard: return KeyShortcut(keyCode: 9, modifiers: KeyShortcut.ctrlOptCmd) // V
        case .search: return KeyShortcut(keyCode: 3, modifiers: KeyShortcut.ctrlOptCmd) // F
        case .pinPanel: return KeyShortcut(keyCode: 35, modifiers: KeyShortcut.ctrlOptCmd) // P
        case .changeSide: return KeyShortcut(keyCode: 123, modifiers: KeyShortcut.ctrlOptCmd) // ←
        }
    }
}

/// Renders a shortcut the way macOS does: ⌃⌥⇧⌘ in that order, then
/// the key's glyph. Pure and table-driven so the recorder pills, the
/// Settings reference text, and the tests all agree.
enum ShortcutFormatter {

    static func string(for shortcut: KeyShortcut) -> String {
        tokens(for: shortcut).joined()
    }

    /// The same rendering as `string(for:)`, one token per key —
    /// the Settings recorder draws each token as its own key cap
    /// (v0.9.1).
    static func tokens(for shortcut: KeyShortcut) -> [String] {
        var out: [String] = []
        if shortcut.modifiers & UInt32(controlKey) != 0 { out.append("⌃") }
        if shortcut.modifiers & UInt32(optionKey) != 0 { out.append("⌥") }
        if shortcut.modifiers & UInt32(shiftKey) != 0 { out.append("⇧") }
        if shortcut.modifiers & UInt32(cmdKey) != 0 { out.append("⌘") }
        out.append(glyph(forKeyCode: shortcut.keyCode))
        return out
    }

    static func glyph(forKeyCode keyCode: UInt32) -> String {
        if let letter = ansiLetters[keyCode] { return letter }
        if let special = specialKeys[keyCode] { return special }
        return "Key \(keyCode)"
    }

    /// ANSI letter/digit key codes → their unshifted characters.
    private static let ansiLetters: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
        8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
        16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
        23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
        30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 37: "L",
        38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/",
        45: "N", 46: "M", 47: ".", 50: "`",
    ]

    private static let specialKeys: [UInt32: String] = [
        36: "⏎", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 117: "⌦",
        123: "←", 124: "→", 125: "↓", 126: "↑",
    ]
}

/// How a clicked colour swatch's code is written to the pasteboard
/// (v0.8.0). The hex format copies the code exactly as typed in the
/// note; the other two are computed from the colour.
enum ColorCopyFormat: String, CaseIterable {
    case hex
    case cssRGB
    case nsColor

    func string(red: CGFloat, green: CGFloat, blue: CGFloat, sourceText: String) -> String {
        switch self {
        case .hex:
            return sourceText
        case .cssRGB:
            return "rgb(\(Int((red * 255).rounded())), \(Int((green * 255).rounded())), \(Int((blue * 255).rounded())))"
        case .nsColor:
            return String(format: "NSColor(red: %.2f, green: %.2f, blue: %.2f, alpha: 1.00)", red, green, blue)
        }
    }
}
