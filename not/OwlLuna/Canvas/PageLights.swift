import UIKit
import PencilKit
import os

/// What lies solid on a dark page: sticky notes, cards, photos. A dark page shows its ink, its type and its lines light,
/// and on a yellow note they would be lost, so there they are shown as on light paper. Nothing of it is stored: this only
/// says how a stroke or an item is shown. Ink has one colour from end to end, the one for where most of it lies.
struct PageLights: Equatable, Sendable {
    private struct Ground: Equatable, Sendable {
        let center: CGPoint, size: CGSize, rotation: CGFloat
        /// The upright rectangle round it.
        let box: CGRect
        let isLight: Bool

        func contains(_ point: CGPoint) -> Bool {
            guard box.contains(point) else { return false }
            let dx = point.x - center.x, dy = point.y - center.y
            let x = dx * cos(rotation) + dy * sin(rotation), y = dy * cos(rotation) - dx * sin(rotation)
            return abs(x) <= size.width / 2 && abs(y) <= size.height / 2
        }
    }

    /// Back to front.
    private var grounds: [Ground] = []
    /// How many of them lie below each item.
    private var below: [UUID: Int] = [:]
    /// Where the page's items begin in the ink's points, for a piece of a whiteboard.
    private var origin = CGPoint.zero

    /// Nothing light lies on the page.
    init() {}

    /// Reads every picture among `items` that hasn't been looked at yet, so it is for a background thread.
    init(_ items: [PageItem], assets: URL, origin: CGPoint = .zero) {
        self.init(items, origin: origin) { ItemTone.of($0, assets: assets) }
    }

    /// The same with the pictures looked at so far. Another is taken for something see-through.
    init(known items: [PageItem], assets: URL) {
        self.init(items, origin: .zero) { ItemTone.known($0, assets: assets) ?? .clear }
    }

    /// What lies light under a page's ink, where the page shows its ink light. Charcoal is dark, and shows it as it is.
    init(underInkOf page: NotebookPage, night: Bool = false, paper: Bool = true, assets: URL) {
        let isShownLight = page.hasItems && page.hasPaper(paper) && page.inkAppearance(night: night) == .dark
        self.init(isShownLight ? page.items : [], assets: assets, origin: page.inkRect.origin)
    }

    private init(_ items: [PageItem], origin: CGPoint, tone: (PageItem) -> ItemTone) {
        for item in items where !item.isOverInk {
            below[item.id] = grounds.count
            let seen = tone(item)
            guard seen != .clear else { continue }
            grounds.append(Ground(center: item.center, size: item.size, rotation: item.rotation, box: item.boundingBox, isLight: seen == .light))
        }
        guard grounds.contains(where: \.isLight) else {
            grounds = []
            below = [:]
            return
        }
        self.origin = origin
    }

    var isEmpty: Bool { grounds.isEmpty }

    /// Whether ink is shown alike over both, whatever items that are no ground to write on came or went.
    func showsInkAlike(_ other: PageLights) -> Bool { grounds == other.grounds && origin == other.origin }

    /// Whether the topmost thing at a point of the ink is light.
    func isLight(at point: CGPoint) -> Bool { isLight(CGPoint(x: point.x - origin.x, y: point.y - origin.y), under: grounds.count) }

    private func isLight(_ point: CGPoint, under count: Int) -> Bool {
        grounds[..<count].last { $0.contains(point) }?.isLight ?? false
    }

    /// Whether most of an item lies on something light. One that isn't on the page yet goes on top of the rest.
    func isUnder(_ item: PageItem) -> Bool {
        let count = min(below[item.id] ?? grounds.count, grounds.count)
        guard count > 0 else { return false }
        let turn = CGAffineTransform(translationX: item.center.x, y: item.center.y).rotated(by: item.rotation)
        let steps: [CGFloat] = [-0.35, 0, 0.35]
        var lit = 0
        for row in steps {
            for column in steps {
                let spot = CGPoint(x: column * item.size.width, y: row * item.size.height).applying(turn)
                if isLight(spot, under: count) { lit += 1 }
            }
        }
        return lit >= 5
    }

    // MARK: Ink

    /// Whether most of a stroke lies on something light. The highlighter's never counts: it goes over things as it is.
    func takes(_ stroke: PKStroke) -> Bool {
        // PencilKit stops the app when a stroke with no points is asked for its line.
        guard !isEmpty, stroke.ink.inkType != .marker, !stroke.path.isEmpty else { return false }
        let bounds = stroke.renderBounds.offsetBy(dx: -origin.x, dy: -origin.y)
        guard !bounds.isNull, grounds.contains(where: { $0.isLight && $0.box.intersects(bounds) }) else { return false }
        let spots = Self.spots(along: stroke)
        return spots.count { isLight(at: $0) } * 2 > spots.count
    }

    /// Some points along what an eraser has left of a stroke.
    private static func spots(along stroke: PKStroke) -> [CGPoint] {
        let path = stroke.path, last = path.count - 1
        var spots: [CGPoint] = []
        if stroke.mask != nil {
            let ranges = stroke.maskedPathRanges, each = max(1, 9 / max(ranges.count, 1))
            for range in ranges {
                let length = range.upperBound - range.lowerBound
                for step in 0..<each {
                    let along = (CGFloat(step) + 0.5) / CGFloat(each)
                    spots.append(path.interpolatedLocation(at: range.lowerBound + length * along))
                }
            }
        }
        if spots.isEmpty {
            let steps = min(last, 8)
            spots = steps > 0 ? (0...steps).map { path[last * $0 / steps].location } : [path[0].location]
        }
        return spots.map { $0.applying(stroke.transform) }
    }

    /// Ink as it is given to what shows ink light: what lies on something light in turned ink.
    func shown(_ ink: PKDrawing) -> PKDrawing {
        guard !isEmpty else { return ink }
        let strokes = ink.strokes, lit = strokes.map(takes)
        return lit.contains(true) ? PKDrawing(strokes: zip(strokes, lit).map { $1 ? TurnedInk.turned($0) : $0 }) : ink
    }
}

/// How an item looks as a ground to write on: solid and light, solid and dark, or too see-through to be one.
enum ItemTone: Sendable {
    case light, dark, clear

    private static let looked = LRUCache<ItemTone>(capacity: 600)
    private static let side = 48

    /// What can be said without reading a file. Nil for a picture that hasn't been looked at.
    static func known(_ item: PageItem, assets: URL) -> ItemTone? {
        switch item.content {
        case .sticker:
            return item.art.map(tone) ?? .clear
        case .image(let file):
            // Ink on nothing, which goes light or dark itself with what it lies on.
            return item.nightFile == nil ? looked.value(key(file, item.crop, assets: assets)) { nil } : .clear
        default:
            return .clear
        }
    }

    /// Reads the picture if it has to. One whose file isn't there is asked for again the next time.
    static func of(_ item: PageItem, assets: URL) -> ItemTone {
        if let known = known(item, assets: assets) { return known }
        guard case .image(let file) = item.content else { return .clear }
        return looked.value(key(file, item.crop, assets: assets)) {
            PageItemRenderer.image(file, assets: assets, crop: item.crop).map { picture in
                measured { $0.draw(picture, in: $1) }
            }
        } ?? .clear
    }

    private static func key(_ file: String, _ crop: CGRect?, assets: URL) -> String {
        assets.appending(path: file).path(percentEncoded: false) + (crop.map { "|\($0.minX),\($0.minY),\($0.width),\($0.height)" } ?? "")
    }

    private static func tone(of art: PlacedArt) -> ItemTone {
        switch art {
        case .ready(.rule(let card)):
            return CardSheet(named: card.sheet)?.isDark == true ? .dark : .light
        case .ready:
            // Lines drawn on the page itself.
            return .clear
        case .sticker(let sticker):
            return looked.value("sticker|\(sticker.rawValue)") { measured { sticker.draw(in: $0, rect: $1) } } ?? .clear
        }
    }

    /// Looks at a drawing made small. A ground covers at least three fifths of its box: a note does, and so does a speech bubble.
    private static func measured(_ draw: (CGContext, CGRect) -> Void) -> ItemTone {
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            draw(ctx, CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard isDrawn else { return .clear }
        var cover = 0, light = 0
        for pixel in stride(from: 0, to: bytes.count, by: 4) {
            let red = Int(bytes[pixel]), green = Int(bytes[pixel + 1]), blue = Int(bytes[pixel + 2])
            light += (red * 30 + green * 59 + blue * 11) / 100
            cover += Int(bytes[pixel + 3])
        }
        guard cover * 5 >= side * side * 255 * 3 else { return .clear }
        return light * 2 > cover ? .light : .dark
    }
}

/// Ink in the colour that PencilKit shows as the stroke's own where it shows ink light, as on dark paper. It is only ever
/// on a canvas or in a picture being drawn, never in a notebook. Every such colour is set a hair off the 8 bits that a
/// colour is chosen in, by which it is known again, and its stroke gets back the very colour it was written in.
enum TurnedInk {
    /// Red, green, blue and alpha.
    private typealias Parts = SIMD4<Double>
    private typealias Key = SIMD4<Int32>

    private struct Table: Sendable {
        var turned: [UIColor: UIColor] = [:]
        var plain: [Key: UIColor] = [:]
        /// Colours PencilKit gave back otherwise than the pen had them.
        var learned: [UIColor: UIColor] = [:]
    }

    private static let steps = 4096.0
    private static let table = OSAllocatedUnfairLock(initialState: Table())

    static func isTurned(_ stroke: PKStroke) -> Bool { stroke.ink.inkType != .marker && plain(stroke.ink.color) != nil }

    static func turned(_ stroke: PKStroke) -> PKStroke {
        guard stroke.ink.inkType != .marker, plain(stroke.ink.color) == nil else { return stroke }
        return inked(stroke, turned(stroke.ink.color))
    }

    static func turned(_ tool: PKInkingTool) -> PKInkingTool {
        var tool = tool
        tool.color = turned(tool.color)
        return tool
    }

    /// The stroke in its own ink again, whatever became of it on the canvas.
    static func plain(_ stroke: PKStroke) -> PKStroke {
        guard stroke.ink.inkType != .marker, let color = plain(stroke.ink.color) else { return stroke }
        return inked(stroke, color)
    }

    /// A drawing with every stroke in its own ink. One that holds no turned ink is given back as it is.
    static func plain(_ drawing: PKDrawing) -> PKDrawing {
        let strokes = drawing.strokes
        return strokes.contains(where: isTurned) ? PKDrawing(strokes: strokes.map(plain)) : drawing
    }

    /// Takes note of a stroke that `tool`, in turned ink, has just drawn, in case PencilKit gives its colour back a shade off the tool's.
    static func learn(_ stroke: PKStroke, drawnBy tool: PKInkingTool) {
        guard stroke.ink.inkType == tool.inkType, let own = plain(tool.color), plain(stroke.ink.color) == nil,
              let drawn = parts(of: stroke.ink.color), let meant = parts(of: tool.color) else { return }
        let off = drawn - meant, seen = stroke.ink.color
        guard max(abs(off.x), abs(off.y), abs(off.z), abs(off.w)) < 0.01 else { return }
        table.withLock { $0.learned[seen] = own }
    }

    /// The colour a turned one stands for. Nil for any other.
    static func plain(_ color: UIColor) -> UIColor? {
        guard let parts = parts(of: color) else { return nil }
        let scaled = parts * steps, key = Key(scaled, rounding: .toNearestOrAwayFromZero)
        let off = scaled - Parts(key)
        let isMarked = max(abs(off.x), abs(off.y), abs(off.z)) < 0.02
        return table.withLock { (isMarked ? $0.plain[key] : nil) ?? ($0.learned.isEmpty ? nil : $0.learned[color]) }
    }

    static func turned(_ color: UIColor) -> UIColor {
        if let known = table.withLock({ $0.turned[color] }) { return known }
        guard let own = parts(of: color) else { return color }
        let base = source(of: own), alpha = Int32((own.w * steps).rounded(.toNearestOrAwayFromZero))
        return table.withLock { table in
            // Two colours that PencilKit turns into one are told apart by how far each is set off.
            for off in 5...24 {
                let key = Key(mark(base.x, off: off), mark(base.y, off: off), mark(base.z, off: off), alpha)
                if let taken = table.plain[key], taken != color { continue }
                let marked = Parts(key) / steps
                let made = Self.color(Parts(marked.x, marked.y, marked.z, own.w))
                table.plain[key] = color
                table.turned[color] = made
                return made
            }
            return color
        }
    }

    /// The nearest colour of 8 bits, and then off it towards the middle.
    private static func mark(_ part: Double, off: Int) -> Int32 {
        let whole = Int32(((part * 255).rounded() / 255 * steps).rounded())
        return whole < 2048 ? whole + Int32(off) : whole - Int32(off)
    }

    /// What PencilKit shows as `own` where it shows ink light. Its own way from dark to light comes near, and is bettered from there in ever smaller steps.
    private static func source(of own: Parts) -> Parts {
        func miss(_ parts: Parts) -> Double {
            guard let shown = Self.parts(of: PKInkingTool.convertColor(color(parts), from: .light, to: .dark)) else { return .infinity }
            let off = shown - own
            return off.x * off.x + off.y * off.y + off.z * off.z
        }
        var best = (Self.parts(of: PKInkingTool.convertColor(color(own), from: .dark, to: .light)) ?? own).clamped(lowerBound: .zero, upperBound: .one)
        var least = miss(best)
        for step in [0.1, 0.05, 0.02, 0.01, 0.005] {
            var isBetter = least > 0.00002, rounds = 0
            while isBetter, rounds < 12 {
                isBetter = false
                rounds += 1
                for channel in 0..<3 {
                    for way in [step, -step] {
                        var next = best
                        next[channel] = min(max(next[channel] + way, 0), 1)
                        let missed = miss(next)
                        if missed < least { (best, least, isBetter) = (next, missed, true) }
                    }
                }
            }
        }
        return best
    }

    private static func parts(of color: UIColor) -> Parts? {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return Parts(Double(red), Double(green), Double(blue), Double(alpha))
    }

    private static func color(_ parts: Parts) -> UIColor {
        UIColor(red: CGFloat(parts.x), green: CGFloat(parts.y), blue: CGFloat(parts.z), alpha: CGFloat(parts.w))
    }

    private static func inked(_ stroke: PKStroke, _ color: UIColor) -> PKStroke {
        var copy = stroke
        copy.ink = PKInk(stroke.ink.inkType, color: color)
        // A new ink takes the stroke out of its render group, which the strokes drawn with it share as one wet layer.
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            copy.renderGroupID = stroke.renderGroupID
            copy.renderState = stroke.renderState
        }
        #endif
        return copy
    }
}
