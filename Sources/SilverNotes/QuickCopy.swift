import Foundation

/// ⌘-click Quick Copy (v0.8.0): finds the copyable construct under a
/// click in a note's source and says what text it puts on the
/// pasteboard. Line-scoped and purely textual — the same constructs
/// the Markdown engine styles (inline code, links, ::highlight::,
/// quote lines), resolved with deliberately simple scanning: a
/// mismatch can only ever copy a slightly different span than the
/// styled one, never corrupt text.
///
/// Priority when constructs nest: inline code, then link, then
/// highlight, then the quote line.
enum QuickCopyScanner {

    /// The construct covering `index` (a UTF-16 offset in `source`),
    /// or nil when the click is on ordinary text.
    static func target(in source: String, at index: Int) -> (range: NSRange, text: String)? {
        let ns = source as NSString
        guard index >= 0, index <= ns.length else { return nil }
        let lineRange = ns.lineRange(for: NSRange(location: min(index, max(ns.length - 1, 0)), length: 0))
        let line = ns.substring(with: lineRange)
        let local = index - lineRange.location
        let lineNS = line as NSString

        // 1. Inline code: `...` pairs on this line.
        if let span = enclosingPair(in: lineNS, localIndex: local, marker: "`"),
           span.length > 2 {
            let inner = NSRange(location: span.location + 1, length: span.length - 2)
            return (NSRange(location: lineRange.location + span.location, length: span.length),
                    lineNS.substring(with: inner))
        }

        // 2. Link: [label](url) — copies the URL.
        if let link = linkSpan(in: lineNS, localIndex: local) {
            return (NSRange(location: lineRange.location + link.range.location, length: link.range.length),
                    link.url)
        }

        // 3. Highlight: ::...:: pairs.
        if let span = enclosingPair(in: lineNS, localIndex: local, marker: "::"),
           span.length > 4 {
            let inner = NSRange(location: span.location + 2, length: span.length - 4)
            return (NSRange(location: lineRange.location + span.location, length: span.length),
                    lineNS.substring(with: inner))
        }

        // 4. Quote line: the whole line is the construct.
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix(">") {
            var text = trimmed.dropFirst()
            if text.hasPrefix(" ") { text = text.dropFirst() }
            let textRange = NSRange(location: lineRange.location, length: lineRange.length)
            return (textRange, String(text).trimmingCharacters(in: .whitespacesAndNewlines))
        }

        return nil
    }

    /// The full span (markers included) of the marker pair enclosing
    /// `localIndex`, scanning pairs left to right on the line.
    private static func enclosingPair(in line: NSString, localIndex: Int, marker: String) -> NSRange? {
        let markerLength = (marker as NSString).length
        var searchFrom = 0
        while searchFrom < line.length {
            let open = line.range(of: marker, options: [], range: NSRange(location: searchFrom, length: line.length - searchFrom))
            guard open.location != NSNotFound else { return nil }
            let closeStart = open.location + markerLength
            guard closeStart < line.length else { return nil }
            let close = line.range(of: marker, options: [], range: NSRange(location: closeStart, length: line.length - closeStart))
            guard close.location != NSNotFound else { return nil }
            let span = NSRange(location: open.location, length: close.location + markerLength - open.location)
            if localIndex >= span.location, localIndex <= NSMaxRange(span) { return span }
            searchFrom = close.location + markerLength
        }
        return nil
    }

    /// The [label](url) span enclosing `localIndex`, if any.
    private static func linkSpan(in line: NSString, localIndex: Int) -> (range: NSRange, url: String)? {
        var i = 0
        while i < line.length {
            guard line.character(at: i) == 0x5B else { i += 1; continue } // [
            let labelEnd = find(line, char: 0x5D, from: i + 1) // ]
            guard let labelEnd = labelEnd, labelEnd + 1 < line.length,
                  line.character(at: labelEnd + 1) == 0x28 else { i += 1; continue } // (
            guard let urlEnd = find(line, char: 0x29, from: labelEnd + 2) else { return nil } // )
            let span = NSRange(location: i, length: urlEnd + 1 - i)
            if localIndex >= span.location, localIndex <= NSMaxRange(span) {
                let urlRange = NSRange(location: labelEnd + 2, length: urlEnd - (labelEnd + 2))
                return (span, line.substring(with: urlRange))
            }
            i = urlEnd + 1
        }
        return nil
    }

    private static func find(_ line: NSString, char: unichar, from: Int) -> Int? {
        var i = from
        while i < line.length {
            if line.character(at: i) == char { return i }
            i += 1
        }
        return nil
    }
}
