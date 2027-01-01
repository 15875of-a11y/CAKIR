import SwiftUI
import CoreText

/// A line of display type as outlines one em tall, so the splash can size it to a width and move each letter alone.
struct SplashType: Sendable {
    struct Letter: Sendable {
        /// Drawn from the baseline, y down, in ems.
        let outline: Path
        let x: CGFloat
    }

    let letters: [Letter]
    let width: CGFloat
    let capHeight: CGFloat
    /// Whether there is a line to set and the font has every character of it; one it lacks is set as the font's empty box.
    let isWhole: Bool

    init(_ text: String, font: CTFont, tracking: CGFloat = 0) {
        let size = CTFontGetSize(font)
        let characters = Array(text.precomposedStringWithCanonicalMapping.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        isWhole = CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count) && !characters.isEmpty
        var advances = [CGSize](repeating: .zero, count: glyphs.count)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, glyphs.count)
        var flip = CGAffineTransform(scaleX: 1 / size, y: -1 / size)
        var x: CGFloat = 0
        var letters: [Letter] = []
        for (glyph, advance) in zip(glyphs, advances) {
            let outline = CTFontCreatePathForGlyph(font, glyph, &flip).map { Path($0) } ?? Path()
            letters.append(Letter(outline: outline, x: x))
            x += advance.width / size + tracking
        }
        self.letters = letters
        width = max(0, x - tracking)
        capHeight = CTFontGetCapHeight(font) / size
    }
}
