import AppKit

/// One clickable task checkbox found during rendering. Ranges are in SOURCE
/// coordinates — rendering is attribute-only, so the displayed string is
/// always identical to the stored source and ranges line up 1:1.
struct TaskMarker {
    /// Range of the whole "- [ ]" marker.
    let markerRange: NSRange
    /// Range of the single character between the brackets (" " or "x").
    let checkboxCharRange: NSRange
    let isChecked: Bool
}

struct MarkdownRenderResult {
    let attributed: NSAttributedString
    let tasks: [TaskMarker]
    /// Source ranges wrapped in ::highlight:: — drawn as a marker band
    /// by the layout manager (audit 2.13), not as a background attribute.
    let highlightRanges: [NSRange]
    /// #rrggbb / #rgb colour codes found in the text (v0.8.0) — drawn
    /// as swatches by the layout manager, never as attributes.
    let colorSwatches: [ColorSwatch]
}

/// One colour code in a note's source: its range and its colour as
/// sRGB components in 0...1 (v0.8.0).
struct ColorSwatch {
    let range: NSRange
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat

    var color: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
}

/// Finds #rrggbb (and short #rgb) colour codes in note source.
/// Deliberately conservative, like the rest of the engine: a code
/// counts only with a non-alphanumeric character (or the line start)
/// before the #, a hard boundary after the digits, and never inside
/// inline code spans or fenced code blocks — a code sample is about
/// code, not colour. Pure text scanning, unit-tested.
enum ColorSwatchScanner {

    static func scan(source: String) -> [ColorSwatch] {
        var results: [ColorSwatch] = []
        var inFence = false
        var lineStart = 0
        for line in source.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                inFence.toggle()
            } else if !inFence {
                scanLine(line, lineStart: lineStart, into: &results)
            }
            lineStart += (line as NSString).length + 1
        }
        return results
    }

    private static func scanLine(_ line: String, lineStart: Int, into results: inout [ColorSwatch]) {
        let ns = line as NSString
        // Mask inline code spans: text between paired backticks.
        var codeSpans: [NSRange] = []
        var i = 0
        while i < ns.length {
            if ns.character(at: i) == 0x60 { // `
                var j = i + 1
                while j < ns.length, ns.character(at: j) != 0x60 { j += 1 }
                if j < ns.length {
                    codeSpans.append(NSRange(location: i, length: j - i + 1))
                    i = j + 1
                    continue
                }
            }
            i += 1
        }
        func inCode(_ index: Int) -> Bool {
            codeSpans.contains { index >= $0.location && index < NSMaxRange($0) }
        }
        func isHex(_ ch: unichar) -> Bool {
            (ch >= 0x30 && ch <= 0x39) || (ch >= 0x41 && ch <= 0x46) || (ch >= 0x61 && ch <= 0x66)
        }
        func isAlnum(_ ch: unichar) -> Bool {
            (ch >= 0x30 && ch <= 0x39) || (ch >= 0x41 && ch <= 0x5A) || (ch >= 0x61 && ch <= 0x7A)
        }
        func hexValue(_ ch: unichar) -> CGFloat {
            switch ch {
            case 0x30...0x39: return CGFloat(ch - 0x30)
            case 0x41...0x46: return CGFloat(ch - 0x41 + 10)
            default: return CGFloat(ch - 0x61 + 10)
            }
        }

        var k = 0
        while k < ns.length {
            guard ns.character(at: k) == 0x23 else { k += 1; continue } // #
            if k > 0, isAlnum(ns.character(at: k - 1)) { k += 1; continue }
            if inCode(k) { k += 1; continue }
            // Count the hex run after the #.
            var run = 0
            while k + 1 + run < ns.length, isHex(ns.character(at: k + 1 + run)) { run += 1 }
            let after = k + 1 + run
            let boundaryOK = after >= ns.length || !isAlnum(ns.character(at: after))
            if boundaryOK, run == 6 {
                let r = hexValue(ns.character(at: k + 1)) * 16 + hexValue(ns.character(at: k + 2))
                let g = hexValue(ns.character(at: k + 3)) * 16 + hexValue(ns.character(at: k + 4))
                let b = hexValue(ns.character(at: k + 5)) * 16 + hexValue(ns.character(at: k + 6))
                results.append(ColorSwatch(range: NSRange(location: lineStart + k, length: 7),
                                           red: r / 255, green: g / 255, blue: b / 255))
                k += 7
                continue
            }
            if boundaryOK, run == 3 {
                let r = hexValue(ns.character(at: k + 1)) * 17
                let g = hexValue(ns.character(at: k + 2)) * 17
                let b = hexValue(ns.character(at: k + 3)) * 17
                results.append(ColorSwatch(range: NSRange(location: lineStart + k, length: 4),
                                           red: r / 255, green: g / 255, blue: b / 255))
                k += 4
                continue
            }
            k += 1
        }
    }
}

/// Hidden-Markdown renderer for SilverNotes v0.1.0 (Standard mode).
///
/// Design rules (from the Ambiguity Register, all non-negotiable):
/// - Rendering is DERIVED from the source and never rewrites it. This engine
///   only computes attributes over the exact source string; the editor
///   applies those attributes without touching characters, so saving is
///   always byte-identical to what the user typed.
/// - Malformed or unclosed markers render literally — no guessing, no repair.
/// - `::highlight::` requires non-alphanumeric boundaries so real text like
///   `std::vector` or `10:30` can never trigger it.
/// - Tables are NOT part of the subset (Decision 7): pasted table rows are
///   just lines of text and render as plain text.
/// - Supported: headings (#..###), **bold**, *italic* / _italic_,
///   ~~strikethrough~~, ==underline==, ::highlight::, `inline code`,
///   fenced code blocks, [links](url), > quotes, - / 1. lists,
///   - [ ] tasks, --- separators.
enum MarkdownEngine {

    static func render(source: String, mode: NoteMode, showMarkup: Bool) -> MarkdownRenderResult {
        let attr = NSMutableAttributedString(string: source)
        let full = NSRange(location: 0, length: attr.length)

        switch mode {
        case .plain:
            attr.addAttributes([.font: SNTheme.bodyFont, .foregroundColor: SNTheme.bodyText,
                                .paragraphStyle: SNTheme.bodyParagraphStyle], range: full)
            if let titleRange = firstContentLineRange(in: source) {
                attr.addAttributes([.font: SNTheme.titleFont, .foregroundColor: SNTheme.primaryText,
                                    .paragraphStyle: SNTheme.titleParagraphStyle], range: titleRange)
            }
            return MarkdownRenderResult(attributed: attr, tasks: [], highlightRanges: [], colorSwatches: [])
        case .code:
            attr.addAttributes([.font: SNTheme.codeFont, .foregroundColor: SNTheme.primaryText], range: full)
            return MarkdownRenderResult(attributed: attr, tasks: [], highlightRanges: [], colorSwatches: [])
        case .standard:
            break
        }

        // Body copy renders in the package's body colour (audit 2.8);
        // titles and headings keep the primary token.
        attr.addAttributes([.font: SNTheme.bodyFont, .foregroundColor: SNTheme.bodyText,
                            .paragraphStyle: SNTheme.bodyParagraphStyle], range: full)
        var highlights: [NSRange] = []

        // The note's first content line is its title (design package):
        // styled inside this same pass — a heading on that line wins.
        let titleRange = firstContentLineRange(in: source)

        let ns = source as NSString
        var tasks: [TaskMarker] = []
        var inFence = false

        // Walk line by line, tracking each line's range in the source.
        var lineStart = 0
        let totalLength = ns.length
        while lineStart <= totalLength {
            let remaining = NSRange(location: lineStart, length: totalLength - lineStart)
            let newlineRange = ns.range(of: "\n", options: [], range: remaining)
            let lineLength = (newlineRange.location == NSNotFound) ? remaining.length : newlineRange.location - lineStart
            let lineRange = NSRange(location: lineStart, length: lineLength)
            let line = ns.substring(with: lineRange)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let leadingSpaces = line.prefix(while: { $0 == " " }).count

            if trimmed.hasPrefix("```") {
                inFence.toggle()
                conceal(attr, range: lineRange, showMarkup: showMarkup)
            } else if inFence {
                attr.addAttributes([.font: SNTheme.codeFont,
                                    .backgroundColor: SNTheme.codeBackground], range: lineRange)
            } else if trimmed.isEmpty {
                // blank line: nothing to do
            } else if isHorizontalRule(trimmed) {
                attr.addAttributes([.foregroundColor: SNTheme.secondaryText], range: lineRange)
            } else if let heading = headingLevel(trimmed) {
                let markerLength = heading + 1 // '#'s plus the space
                let contentStart = lineStart + leadingSpaces + markerLength
                let contentRange = NSRange(location: contentStart,
                                           length: max(0, lineStart + lineLength - contentStart))
                conceal(attr, range: NSRange(location: lineStart + leadingSpaces, length: markerLength),
                        showMarkup: showMarkup)
                if contentRange.length > 0 {
                    attr.addAttributes([.font: SNTheme.headingFont(level: heading),
                                        .foregroundColor: SNTheme.primaryText], range: contentRange)
                    applyInline(attr, ns: ns, range: contentRange, showMarkup: showMarkup, highlights: &highlights)
                }
            } else if let task = parseTaskLine(line: line, lineRange: lineRange, lineStart: lineStart,
                                                leadingSpaces: leadingSpaces) {
                tasks.append(task.marker)
                styleTaskLine(attr, task: task, showMarkup: showMarkup)
                let contentRange = NSRange(location: task.contentStart,
                                           length: max(0, lineStart + lineLength - task.contentStart))
                if contentRange.length > 0 {
                    if task.marker.isChecked {
                        // Done tasks read tertiary + struck through (4.20).
                        attr.addAttributes([.foregroundColor: SNTheme.tertiaryText,
                                            .strikethroughStyle: NSUnderlineStyle.single.rawValue],
                                           range: contentRange)
                    }
                    applyInline(attr, ns: ns, range: contentRange, showMarkup: showMarkup, highlights: &highlights)
                }
            } else if trimmed.hasPrefix(">") {
                let markerRange = NSRange(location: lineStart + leadingSpaces, length: 1)
                conceal(attr, range: markerRange, showMarkup: showMarkup)
                attr.addAttributes([.foregroundColor: SNTheme.secondaryText,
                                    .font: italicFont()], range: lineRange)
                applyInline(attr, ns: ns, range: lineRange, showMarkup: showMarkup, highlights: &highlights)
            } else if isListLine(trimmed) {
                // Keep the bullet/number visible; inline-format the rest.
                if titleRange?.location == lineStart {
                    attr.addAttributes([.font: SNTheme.titleFont, .foregroundColor: SNTheme.primaryText,
                                        .paragraphStyle: SNTheme.titleParagraphStyle], range: lineRange)
                }
                applyInline(attr, ns: ns, range: lineRange, showMarkup: showMarkup, highlights: &highlights)
            } else {
                if titleRange?.location == lineStart {
                    attr.addAttributes([.font: SNTheme.titleFont, .foregroundColor: SNTheme.primaryText,
                                        .paragraphStyle: SNTheme.titleParagraphStyle], range: lineRange)
                }
                applyInline(attr, ns: ns, range: lineRange, showMarkup: showMarkup, highlights: &highlights)
            }

            if newlineRange.location == NSNotFound { break }
            lineStart = newlineRange.location + 1
            if lineStart > totalLength { break }
        }

        return MarkdownRenderResult(attributed: attr, tasks: tasks, highlightRanges: highlights,
                                    colorSwatches: ColorSwatchScanner.scan(source: source))
    }

    // MARK: Line classification

    private static func headingLevel(_ trimmed: String) -> Int? {
        var level = 0
        for ch in trimmed {
            if ch == "#" { level += 1 } else { break }
        }
        guard level >= 1, level <= 3 else { return nil }
        let after = trimmed.dropFirst(level)
        return after.hasPrefix(" ") ? level : nil
    }

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        trimmed == "---" || trimmed == "***" || trimmed == "___"
    }

    private static func isListLine(_ trimmed: String) -> Bool {
        if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") { return true }
        // Numbered list: digits followed by ". "
        var digits = 0
        for ch in trimmed {
            if ch.isNumber { digits += 1 } else { break }
        }
        if digits > 0 {
            let rest = trimmed.dropFirst(digits)
            return rest.hasPrefix(". ")
        }
        return false
    }

    private struct TaskLineInfo {
        let marker: TaskMarker
        let contentStart: Int
    }

    private static func parseTaskLine(line: String, lineRange: NSRange, lineStart: Int, leadingSpaces: Int) -> TaskLineInfo? {
        let nsLine = line as NSString
        let markerText = "- ["
        let start = lineStart + leadingSpaces
        guard nsLine.substring(from: leadingSpaces).hasPrefix(markerText) else { return nil }
        // Layout: "- [" (3) + checkChar (1) + "]" (1) = 5 chars, then optional space + content.
        let checkIndex = leadingSpaces + 3
        guard nsLine.length > checkIndex + 1 else { return nil }
        let checkChar = nsLine.substring(with: NSRange(location: checkIndex, length: 1))
        guard checkChar == " " || checkChar == "x" || checkChar == "X" else { return nil }
        let closeChar = nsLine.substring(with: NSRange(location: checkIndex + 1, length: 1))
        guard closeChar == "]" else { return nil }
        let marker = TaskMarker(
            markerRange: NSRange(location: start, length: 5),
            checkboxCharRange: NSRange(location: start + 3, length: 1),
            isChecked: checkChar == "x" || checkChar == "X"
        )
        var contentStart = start + 5
        if nsLine.length > checkIndex + 2, nsLine.substring(with: NSRange(location: checkIndex + 2, length: 1)) == " " {
            contentStart += 1
        }
        return TaskLineInfo(marker: marker, contentStart: contentStart)
    }

    private static func styleTaskLine(_ attr: NSMutableAttributedString, task: TaskLineInfo, showMarkup: Bool) {
        // With markup shown, the marker stays literal — the old tinted
        // cell treatment, and the layout manager draws no tick.
        if showMarkup {
            let checked = task.marker.isChecked
            attr.addAttributes([
                .font: SNTheme.boldBodyFont,
                .foregroundColor: checked ? NSColor.white : SNTheme.secondaryText,
                .backgroundColor: checked ? SNTheme.taskDone : SNTheme.codeBackground
            ], range: task.marker.checkboxCharRange)
            return
        }
        // Conceal "- [" and "]", and make the checkbox character itself
        // invisible: the layout manager's draw pass paints the package's
        // round tick (15×15 ring / green fill + white check, audit 4.19)
        // over its cell. The kern after the character leaves room for
        // the drawn circle before the task text starts. Source text and
        // offsets are untouched, as everywhere in this engine.
        let dashRange = NSRange(location: task.marker.markerRange.location, length: 3)
        let closeRange = NSRange(location: task.marker.markerRange.location + 4, length: 1)
        conceal(attr, range: dashRange, showMarkup: false)
        conceal(attr, range: closeRange, showMarkup: false)
        attr.addAttributes([
            .font: SNTheme.boldBodyFont,
            .foregroundColor: NSColor.clear,
            .kern: 7.0
        ], range: task.marker.checkboxCharRange)
    }

    // MARK: Inline parsing

    /// Scans `range` for paired inline markers. Only complete pairs are
    /// styled; anything unclosed is left literal. Inline code spans are
    /// consumed first so markers inside them are never interpreted.
    private static func applyInline(_ attr: NSMutableAttributedString, ns: NSString, range: NSRange, showMarkup: Bool, highlights: inout [NSRange]) {
        var i = range.location
        let end = range.location + range.length

        while i < end {
            let ch = ns.character(at: i)

            // Inline code: `...`
            if ch == 0x60 { // backtick
                if let close = findChar(ns, char: 0x60, from: i + 1, to: end) {
                    let inner = NSRange(location: i + 1, length: close - i - 1)
                    if inner.length > 0 {
                        attr.addAttributes([.font: SNTheme.inlineCodeFont,
                                            .backgroundColor: SNTheme.codeBackground], range: inner)
                    }
                    conceal(attr, range: NSRange(location: i, length: 1), showMarkup: showMarkup)
                    conceal(attr, range: NSRange(location: close, length: 1), showMarkup: showMarkup)
                    i = close + 1
                    continue
                }
            }

            // Link: [text](url)
            if ch == 0x5B { // [
                if let parsed = parseLink(ns, at: i, to: end) {
                    // The package draws links in the link colour with
                    // NO underline (rubric §1.5) — colour + the link
                    // attribute only.
                    attr.addAttributes([.foregroundColor: SNTheme.link,
                                        .link: parsed.url], range: parsed.textRange)
                    conceal(attr, range: NSRange(location: i, length: 1), showMarkup: showMarkup)
                    conceal(attr, range: NSRange(location: parsed.textRange.location + parsed.textRange.length,
                                                  length: parsed.totalLength - parsed.textRange.length - 1),
                            showMarkup: showMarkup)
                    i += parsed.totalLength
                    continue
                }
            }

            // Paired markers, longest first.
            if let pair = matchPair(ns, at: i, to: end) {
                stylePair(attr, pair: pair, showMarkup: showMarkup, highlights: &highlights)
                // Recurse into the content so **bold with *italic* inside** works.
                applyInline(attr, ns: ns, range: pair.contentRange, showMarkup: showMarkup, highlights: &highlights)
                i = pair.contentRange.location + pair.contentRange.length + pair.markerLength
                continue
            }

            i += 1
        }
    }

    private struct PairMatch {
        let kind: String // "**", "*", "_", "~~", "==", "::"
        let markerLength: Int
        let contentRange: NSRange
    }

    private static func isAlphanumeric(_ ch: unichar) -> Bool {
        guard let scalar = UnicodeScalar(UInt32(ch)) else { return false }
        return CharacterSet.alphanumerics.contains(scalar)
    }

    private static func matchPair(_ ns: NSString, at i: Int, to end: Int) -> PairMatch? {
        let two = (i + 1 < end) ? ns.substring(with: NSRange(location: i, length: 2)) : ""
        let candidates: [String] = ["**", "~~", "==", "::"]
        if candidates.contains(two) {
            // `::` needs non-alphanumeric boundaries (register §3.2).
            if two == "::" {
                if i > 0, isAlphanumeric(ns.character(at: i - 1)) { return nil }
            }
            if let close = findPair(ns, marker: two, from: i + 2, to: end) {
                // Empty content (e.g. "****") is not a pair.
                guard close > i + 2 else { return nil }
                if two == "::" {
                    let after = close + 2
                    if after < ns.length, isAlphanumeric(ns.character(at: after)) { return nil }
                }
                return PairMatch(kind: two, markerLength: 2,
                                 contentRange: NSRange(location: i + 2, length: close - (i + 2)))
            }
            return nil
        }
        let one = ns.character(at: i)
        if one == 0x2A || one == 0x5F { // * or _
            // Single * must not be part of ** (handled above) and the opener
            // must not be followed by whitespace.
            if i + 1 < end, ns.character(at: i + 1) != 0x20 {
                if let close = findSingle(ns, char: one, from: i + 1, to: end) {
                    guard close > i + 1 else { return nil }
                    return PairMatch(kind: ns.substring(with: NSRange(location: i, length: 1)), markerLength: 1,
                                     contentRange: NSRange(location: i + 1, length: close - (i + 1)))
                }
            }
        }
        return nil
    }

    private static func stylePair(_ attr: NSMutableAttributedString, pair: PairMatch, showMarkup: Bool, highlights: inout [NSRange]) {
        let openRange = NSRange(location: pair.contentRange.location - pair.markerLength, length: pair.markerLength)
        let closeRange = NSRange(location: pair.contentRange.location + pair.contentRange.length, length: pair.markerLength)
        conceal(attr, range: openRange, showMarkup: showMarkup)
        conceal(attr, range: closeRange, showMarkup: showMarkup)
        guard pair.contentRange.length > 0 else { return }
        switch pair.kind {
        case "**":
            attr.addAttributes([.font: SNTheme.boldBodyFont], range: pair.contentRange)
        case "*", "_":
            attr.addAttributes([.font: italicFont()], range: pair.contentRange)
        case "~~":
            attr.addAttributes([.strikethroughStyle: NSUnderlineStyle.single.rawValue], range: pair.contentRange)
        case "==":
            attr.addAttributes([.underlineStyle: NSUnderlineStyle.single.rawValue], range: pair.contentRange)
        case "::":
            // No background attribute: the range is collected and the
            // layout manager draws the marker band behind the text
            // (audit 2.13).
            highlights.append(pair.contentRange)
        default:
            break
        }
    }

    private struct LinkParts {
        let textRange: NSRange
        let url: String
        let totalLength: Int
    }

    private static func parseLink(_ ns: NSString, at i: Int, to end: Int) -> LinkParts? {
        guard let closeBracket = findChar(ns, char: 0x5D, from: i + 1, to: end) else { return nil } // ]
        guard closeBracket + 1 < end, ns.character(at: closeBracket + 1) == 0x28 else { return nil } // (
        guard let closeParen = findChar(ns, char: 0x29, from: closeBracket + 2, to: end) else { return nil } // )
        let urlRange = NSRange(location: closeBracket + 2, length: closeParen - (closeBracket + 2))
        let url = ns.substring(with: urlRange).trimmingCharacters(in: .whitespaces)
        guard !url.isEmpty, url.rangeOfCharacter(from: .whitespaces) == nil else { return nil }
        let textRange = NSRange(location: i + 1, length: closeBracket - (i + 1))
        guard textRange.length > 0 else { return nil }
        return LinkParts(textRange: textRange, url: url, totalLength: closeParen - i + 1)
    }

    // MARK: Helpers

    /// Range of the first line with any non-whitespace content — the
    /// note's title line. Nil for an empty note.
    private static func firstContentLineRange(in source: String) -> NSRange? {
        let ns = source as NSString
        var lineStart = 0
        while lineStart < ns.length {
            let remaining = NSRange(location: lineStart, length: ns.length - lineStart)
            let newlineRange = ns.range(of: "\n", options: [], range: remaining)
            let lineLength = (newlineRange.location == NSNotFound) ? remaining.length : newlineRange.location - lineStart
            let line = ns.substring(with: NSRange(location: lineStart, length: lineLength))
            if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                return NSRange(location: lineStart, length: lineLength)
            }
            if newlineRange.location == NSNotFound { break }
            lineStart = newlineRange.location + 1
        }
        return nil
    }

    /// Hides a marker range visually (tiny, transparent) without removing the
    /// characters — the source stays intact and editable. When the user has
    /// "show markup" on, markers stay visible in a muted colour instead.
    private static func conceal(_ attr: NSMutableAttributedString, range: NSRange, showMarkup: Bool) {
        guard range.location != NSNotFound, range.length > 0,
              range.location + range.length <= attr.length else { return }
        if showMarkup {
            attr.addAttributes([.foregroundColor: SNTheme.secondaryText,
                                .font: NSFont.systemFont(ofSize: 11)], range: range)
        } else {
            attr.addAttributes([.foregroundColor: NSColor.clear,
                                .font: NSFont.systemFont(ofSize: 0.01)], range: range)
        }
    }

    /// Resolved once: the NSFontManager family/traits query is far too
    /// expensive to run for every italic run of every render.
    private static let italicFontCached: NSFont = {
        let base = SNTheme.bodyFont
        if let italic = NSFontManager.shared.font(withFamily: base.familyName ?? ".AppleSystemUIFont",
                                                  traits: .italicFontMask, weight: 5, size: base.pointSize) {
            return italic
        }
        return base
    }()

    private static func italicFont() -> NSFont { italicFontCached }

    private static func findChar(_ ns: NSString, char: unichar, from: Int, to end: Int) -> Int? {
        var i = from
        while i < end {
            if ns.character(at: i) == char { return i }
            i += 1
        }
        return nil
    }

    private static func findPair(_ ns: NSString, marker: String, from: Int, to end: Int) -> Int? {
        let first = (marker as NSString).character(at: 0)
        let second = (marker as NSString).character(at: 1)
        var i = from
        while i + 1 < end {
            if ns.character(at: i) == first && ns.character(at: i + 1) == second { return i }
            i += 1
        }
        return nil
    }

    private static func findSingle(_ ns: NSString, char: unichar, from: Int, to end: Int) -> Int? {
        var i = from
        while i < end {
            if ns.character(at: i) == char {
                // Closer must not be preceded by whitespace.
                if i > from, ns.character(at: i - 1) == 0x20 { i += 1; continue }
                return i
            }
            i += 1
        }
        return nil
    }
}

// MARK: - Task line editing

/// One source edit produced by the task-line helpers below: replace
/// `range` of the old source with `replacement`. `source` is the full
/// resulting text and `cursor` the natural caret position in it, so
/// tests can assert on plain strings while the editor applies just
/// the ranged change through its own undoable editing path. All
/// offsets are UTF-16, matching NSString / NSTextView coordinates.
struct TaskLineEdit {
    let source: String
    let cursor: Int
    let range: NSRange
    let replacement: String
}

/// Pure checklist line edits (v0.7.2): the keystroke-level behaviour
/// of checklist items — Enter continuing the list, Backspace lifting
/// an item back to plain text, indent/outdent, and toggling — with no
/// view involvement, so XCTest covers them directly. A "task line" is
/// parsed exactly as the renderer parses it (see parseTaskLine):
/// optional leading spaces, then "- [", a check character, "]", and
/// an optional single space before the content.
enum TaskLineEditing {

    /// The parsed shape of one source line, when it is a task line.
    private struct TaskLine {
        /// Offset of the line's first character in the source.
        let lineStart: Int
        /// Length of the line, excluding any line terminator.
        let lineLength: Int
        /// Count of leading space characters.
        let indent: Int
        /// Offset of the task's content (after marker + one space).
        let contentStart: Int
        /// Offset of the checkbox character (" ", "x" or "X").
        let checkboxStart: Int
        let isChecked: Bool
        /// The task's content text ("" for an untouched task).
        var content: String
    }

    /// Parses the line at `lineStart` in `ns`. Nil when the line is
    /// not a task line.
    private static func parseTask(lineStart: Int, in ns: NSString) -> TaskLine? {
        let lineRange = ns.lineRange(for: NSRange(location: lineStart, length: 0))
        var lineLength = lineRange.length
        // lineRange includes the line terminator; the line itself doesn't.
        if lineLength > 0, ns.character(at: lineStart + lineLength - 1) == 0x0A { lineLength -= 1 }
        if lineLength > 0, ns.character(at: lineStart + lineLength - 1) == 0x0D { lineLength -= 1 }
        guard lineLength >= 5 else { return nil }
        var indent = 0
        while indent < lineLength, ns.character(at: lineStart + indent) == 0x20 { indent += 1 }
        guard lineLength - indent >= 5 else { return nil }
        let marker = ns.substring(with: NSRange(location: lineStart + indent, length: 3))
        guard marker == "- [" else { return nil }
        let checkChar = ns.substring(with: NSRange(location: lineStart + indent + 3, length: 1))
        guard checkChar == " " || checkChar == "x" || checkChar == "X" else { return nil }
        guard ns.substring(with: NSRange(location: lineStart + indent + 4, length: 1)) == "]" else { return nil }
        var contentStart = lineStart + indent + 5
        if lineLength - indent > 5,
           ns.substring(with: NSRange(location: lineStart + indent + 5, length: 1)) == " " {
            contentStart += 1
        }
        let content = ns.substring(with: NSRange(location: contentStart,
                                                 length: lineStart + lineLength - contentStart))
        return TaskLine(lineStart: lineStart, lineLength: lineLength, indent: indent,
                        contentStart: contentStart, checkboxStart: lineStart + indent + 3,
                        isChecked: checkChar == "x" || checkChar == "X", content: content)
    }

    /// Start offset of the line containing `offset`.
    private static func lineStart(of offset: Int, in ns: NSString) -> Int {
        ns.lineRange(for: NSRange(location: min(max(offset, 0), ns.length), length: 0)).location
    }

    /// The 0-based index of the line containing `offset`.
    static func lineIndex(at offset: Int, in source: String) -> Int {
        let ns = source as NSString
        let clamped = min(max(offset, 0), ns.length)
        return ns.substring(with: NSRange(location: 0, length: clamped))
            .components(separatedBy: "\n").count - 1
    }

    /// Start offset of the line with 0-based index `lineIndex`, or nil
    /// when the source has fewer lines.
    private static func lineStart(ofLine lineIndex: Int, in ns: NSString) -> Int? {
        guard lineIndex >= 0 else { return nil }
        var start = 0
        var index = 0
        while index < lineIndex {
            let range = ns.range(of: "\n", options: [], range: NSRange(location: start, length: ns.length - start))
            guard range.location != NSNotFound else { return nil }
            start = range.location + 1
            index += 1
        }
        return start
    }

    private static func applying(range: NSRange, replacement: String, cursor: Int, to source: String) -> TaskLineEdit {
        let ns = source as NSString
        let newSource = ns.replacingCharacters(in: range, with: replacement)
        return TaskLineEdit(source: newSource, cursor: cursor, range: range, replacement: replacement)
    }

    /// Enter pressed with the caret on a task line, at or after the
    /// task's content start. A task with content splits at the caret:
    /// the remainder continues as a fresh task on the next line, at
    /// the same indentation. An empty task ends the list instead —
    /// its marker is stripped, leaving a plain empty line and no new
    /// line is inserted. Nil when the caret is not on a task line (or
    /// sits inside the marker): the caller falls back to a plain
    /// newline.
    static func enterOnTask(source: String, cursor: Int) -> TaskLineEdit? {
        let ns = source as NSString
        let clamped = min(max(cursor, 0), ns.length)
        let start = lineStart(of: clamped, in: ns)
        guard let task = parseTask(lineStart: start, in: ns), clamped >= task.contentStart else { return nil }
        if task.content.trimmingCharacters(in: .whitespaces).isEmpty {
            // End the list: the whole line's text goes, caret to its start.
            let range = NSRange(location: task.lineStart, length: task.lineLength)
            return applying(range: range, replacement: "", cursor: task.lineStart, to: source)
        }
        let indent = String(repeating: " ", count: task.indent)
        let insertion = "\n" + indent + "- [ ] "
        return applying(range: NSRange(location: clamped, length: 0),
                        replacement: insertion,
                        cursor: clamped + (insertion as NSString).length,
                        to: source)
    }

    /// Backspace with the caret exactly at a task's content start:
    /// lifts the item back to plain text by removing the indentation
    /// and the marker, leaving the content where it was. Nil anywhere
    /// else — ordinary character deletion applies.
    static func backspaceAtTaskStart(source: String, cursor: Int) -> TaskLineEdit? {
        let ns = source as NSString
        let clamped = min(max(cursor, 0), ns.length)
        let start = lineStart(of: clamped, in: ns)
        guard let task = parseTask(lineStart: start, in: ns), clamped == task.contentStart else { return nil }
        let range = NSRange(location: task.lineStart, length: task.contentStart - task.lineStart)
        return applying(range: range, replacement: "", cursor: task.lineStart, to: source)
    }

    /// Flips the checkbox of the task on the given 0-based line.
    /// Nil when that line is not a task line (or doesn't exist).
    static func toggleTask(atLine lineIndex: Int, in source: String) -> TaskLineEdit? {
        let ns = source as NSString
        guard let start = lineStart(ofLine: lineIndex, in: ns),
              let task = parseTask(lineStart: start, in: ns) else { return nil }
        let range = NSRange(location: task.checkboxStart, length: 1)
        return applying(range: range, replacement: task.isChecked ? " " : "x",
                        cursor: task.checkboxStart, to: source)
    }

    /// Indents the task on the given line by two spaces — the
    /// renderer's parser tolerates leading spaces, so the line stays
    /// a task, one level deeper. Nil for non-task lines.
    static func indentTask(atLine lineIndex: Int, in source: String) -> TaskLineEdit? {
        let ns = source as NSString
        guard let start = lineStart(ofLine: lineIndex, in: ns),
              let task = parseTask(lineStart: start, in: ns) else { return nil }
        return applying(range: NSRange(location: task.lineStart, length: 0),
                        replacement: "  ",
                        cursor: task.contentStart + 2,
                        to: source)
    }

    /// Removes up to two leading spaces from the task on the given
    /// line. Nil for non-task lines and for tasks already flush left.
    static func outdentTask(atLine lineIndex: Int, in source: String) -> TaskLineEdit? {
        let ns = source as NSString
        guard let start = lineStart(ofLine: lineIndex, in: ns),
              let task = parseTask(lineStart: start, in: ns), task.indent > 0 else { return nil }
        let removed = min(2, task.indent)
        return applying(range: NSRange(location: task.lineStart, length: removed),
                        replacement: "",
                        cursor: task.contentStart - removed,
                        to: source)
    }
}
