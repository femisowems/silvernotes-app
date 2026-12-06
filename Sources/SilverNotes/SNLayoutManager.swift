import AppKit

/// Layout manager with two custom background passes, both driven by
/// ranges the MarkdownEngine collected during its attribute-only render
/// — the source string and every offset in it stay exactly as typed:
///
/// - Highlight bands (audit 2.13): ::highlight:: ranges are drawn as a
///   marker band — a SOLID band with hard stops covering 55%→96% of
///   the line height, 1 pt of horizontal padding, 2 pt corners
///   (rubric §1.5; v0.6.0 replaced the earlier soft gradient, which
///   the mockup does not draw) — instead of a full-line-height wash.
/// - Checklist ticks (audit 4.19): each task's checkbox character (made
///   invisible by the render) gets a drawn 15×15 circle over its cell:
///   a 1.5 pt #B9B9C2 ring when open, a #34C759 fill with a white check
///   when done.
final class SNLayoutManager: NSLayoutManager {

    /// Task markers from the latest render (empty unless ticks show).
    var tickMarkers: [TaskMarker] = []
    /// ::highlight:: ranges from the latest render.
    var highlightRanges: [NSRange] = []
    /// #rrggbb colour codes from the latest render (v0.8.0), drawn as
    /// swatch dots after the code text.
    var colorSwatches: [ColorSwatch] = []

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let container = textContainers.first else { return }
        let charsToShow = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)

        // MARK: Highlight marker bands
        let highlight = SNTheme.highlightBackground
        for range in highlightRanges {
            let intersection = NSIntersectionRange(range, charsToShow)
            guard intersection.length > 0 else { continue }
            let glyphRange = glyphRange(forCharacterRange: intersection, actualCharacterRange: nil)
            enumerateLineFragments(forGlyphRange: glyphRange) { rect, _, _, fragmentGlyphs, _ in
                let overlap = NSIntersectionRange(fragmentGlyphs, glyphRange)
                guard overlap.length > 0 else { return }
                let bounds = self.boundingRect(forGlyphRange: overlap, in: container)
                // Solid band, hard stops (rubric §1.5): the mockup's
                // marker is a flat fill from 55% to 96% of the line
                // height, widened 1 pt each side, corners at 2 pt.
                let band = NSRect(x: bounds.minX + origin.x - 1,
                                  y: rect.minY + origin.y + rect.height * 0.55,
                                  width: bounds.width + 2,
                                  height: rect.height * 0.41)
                highlight.setFill()
                NSBezierPath(roundedRect: band, xRadius: 2, yRadius: 2).fill()
            }
        }

        // MARK: Checklist ticks
        for marker in tickMarkers {
            let intersection = NSIntersectionRange(marker.checkboxCharRange, charsToShow)
            guard intersection.length > 0 else { continue }
            guard let drawn = tickCentre(marker: marker, container: container) else { continue }
            let centre = NSPoint(x: drawn.x + origin.x, y: drawn.y + origin.y)
            let circle = NSRect(x: centre.x - 7.5, y: centre.y - 7.5, width: 15, height: 15)
            let path = NSBezierPath(ovalIn: circle)
            if marker.isChecked {
                SNTheme.taskDone.setFill()
                path.fill()
                // White check, drawn in the text view's flipped space:
                // mid-left → dip → top-right.
                let check = NSBezierPath()
                check.move(to: NSPoint(x: centre.x - 4.2, y: centre.y + 0.4))
                check.line(to: NSPoint(x: centre.x - 1.3, y: centre.y + 3.1))
                check.line(to: NSPoint(x: centre.x + 4.6, y: centre.y - 3.4))
                check.lineWidth = 1.8
                check.lineCapStyle = .round
                check.lineJoinStyle = .round
                NSColor.white.setStroke()
                check.stroke()
            } else {
                SNTheme.taskRing.setStroke()
                path.lineWidth = 1.5
                path.stroke()
            }
        }

        // MARK: Colour swatches (v0.8.0)
        for swatch in colorSwatches {
            let intersection = NSIntersectionRange(swatch.range, charsToShow)
            guard intersection.length > 0 else { continue }
            guard let drawn = swatchCentre(for: swatch, container: container) else { continue }
            let centre = NSPoint(x: drawn.x + origin.x, y: drawn.y + origin.y)
            let circle = NSRect(x: centre.x - 4.5, y: centre.y - 4.5, width: 9, height: 9)
            let path = NSBezierPath(ovalIn: circle)
            swatch.color.setFill()
            path.fill()
            NSColor(calibratedWhite: 0, alpha: 0.18).setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }

    /// The centre the draw pass paints a colour swatch at, in
    /// container coordinates: just after the code's last character,
    /// on the line's optical centre (the tick's model, without the
    /// tick's extra drop — a 9 pt dot reads centred without it).
    /// Shared by the draw pass and the editor's click test.
    func swatchCentre(for swatch: ColorSwatch, container: NSTextContainer) -> NSPoint? {
        let lastChar = NSRange(location: NSMaxRange(swatch.range) - 1, length: 1)
        let glyphRange = glyphRange(forCharacterRange: lastChar, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }
        let bounds = boundingRect(forGlyphRange: glyphRange, in: container)
        let fragment = lineFragmentRect(forGlyphAt: glyphRange.location, effectiveRange: nil)
        let font = (textStorage?.attribute(.font, at: lastChar.location, effectiveRange: nil) as? NSFont)
            ?? SNTheme.bodyFont
        let y = Self.opticalCentreY(fragment: fragment, font: font,
                                    lineHeight: defaultLineHeight(for: font), drop: 0)
        return NSPoint(x: bounds.maxX + 7, y: y)
    }

    // MARK: Tick placement

    /// The centre the draw pass paints a task's tick at, in
    /// container coordinates. Horizontally it stays on the checkbox
    /// glyph's cell; vertically it sits on the task TEXT's optical
    /// centre — the baseline minus half the x-height — not the line
    /// fragment's geometric middle. The fragment is a full
    /// line-height box (ascent + descent + leading), so a circle
    /// centred in it rides visibly high against the glyphs, whose
    /// mass sits between the baseline and the x-height line (Femi's
    /// note, Dec 4, 2026: "the text and checkbox are a bit
    /// misaligned"). At the default 12.5 pt body font the optical
    /// centre lands about a point below the fragment middle.
    func tickCentre(marker: TaskMarker, container: NSTextContainer) -> NSPoint? {
        let glyphRange = glyphRange(forCharacterRange: marker.checkboxCharRange,
                                    actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }
        let fragment = lineFragmentRect(forGlyphAt: glyphRange.location,
                                        effectiveRange: nil)
        let bounds = boundingRect(forGlyphRange: glyphRange, in: container)
        let font = taskFont(after: marker)
        return NSPoint(x: bounds.midX,
                       y: Self.opticalCentreY(fragment: fragment, font: font,
                                              lineHeight: defaultLineHeight(for: font)))
    }

    /// Extra downward bias on top of the optical centre: the pure
    /// optical centre still read a touch high to Femi's eye in the
    /// first preview (Dec 4, 2026), so the tick sits this much lower
    /// again — about 1.6 pt below the fragment middle in total at
    /// the default body size.
    static let tickDrop: CGFloat = 1.0

    /// Baseline (with any extra line height split evenly above and
    /// below, the typesetter's half-leading model) minus half the
    /// x-height: where the eye reads the middle of a line of text.
    /// `drop` defaults to the tick's extra bias; the colour swatches
    /// pass 0.
    static func opticalCentreY(fragment: NSRect, font: NSFont, lineHeight: CGFloat, drop: CGFloat = tickDrop) -> CGFloat {
        let baseline = fragment.minY + (fragment.height - lineHeight) / 2 + font.ascender
        return baseline - font.xHeight / 2 + drop
    }

    /// The font the task's text is set in: the first real-sized font
    /// at or after the checkbox character (the concealed "]" and
    /// the space carry the marker's 0.01 pt / body fonts; the scan
    /// skips anything under 1 pt). Falls back to the body font.
    private func taskFont(after marker: TaskMarker) -> NSFont {
        guard let storage = textStorage, storage.length > 0 else { return SNTheme.bodyFont }
        var index = min(NSMaxRange(marker.checkboxCharRange), storage.length - 1)
        let limit = min(index + 6, storage.length)
        while index < limit {
            if let font = storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont,
               font.pointSize > 1 {
                return font
            }
            index += 1
        }
        return SNTheme.bodyFont
    }
}
