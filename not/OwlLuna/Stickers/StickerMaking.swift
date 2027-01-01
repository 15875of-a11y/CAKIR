import UIKit
import PencilKit

/// Draws a sticker from the user's own ink or from a picture, with whatever it is to be stuck on. Thread-safe.
enum StickerMaking {
    /// How a new sticker looks. Raw values are stored in the sticker book.
    enum Look: String, CaseIterable, Identifiable, Sendable {
        /// The ink with nothing behind it; on a card, a yellow note or a dark card; or the piece of the page it is on, as it looks there.
        case clear, card, note, night, page
        /// A picture as it is, with a white edge, or only what it shows.
        case whole, framed, subject

        var id: String { rawValue }

        var title: String {
            switch self {
            case .clear: String(localized: "sticker.look.clear", defaultValue: "Clear")
            case .card: String(localized: "sticker.look.card", defaultValue: "Card")
            case .note: String(localized: "sticker.look.note", defaultValue: "Note")
            case .night: String(localized: "sticker.look.night", defaultValue: "Dark")
            case .page: String(localized: "sticker.look.page", defaultValue: "As on Page")
            case .whole: String(localized: "sticker.look.whole", defaultValue: "As It Is")
            case .framed: String(localized: "sticker.look.framed", defaultValue: "Framed")
            case .subject: String(localized: "sticker.look.subject", defaultValue: "No Background")
            }
        }

        /// What the ink is laid on, for the looks that have something.
        var sheet: CardSheet? {
            switch self {
            case .card: .white
            case .note: .yellow
            case .night: .night
            case .clear, .page, .whole, .framed, .subject: nil
            }
        }
    }

    /// A sticker ready to be put on the shelf.
    struct Made: Sendable {
        var png: Data
        /// The ink it was drawn from, to draw it again for dark paper or to put back on a page as ink.
        var ink: Data?
        /// How wide to place it, in page points.
        var width: CGFloat?
        var look: Look
        /// Light, with nothing behind it.
        var isLight = false
    }

    /// A sticker's picture is at most this many pixels on its long side.
    static let longSide: CGFloat = 2000
    private static let photoLongSide: CGFloat = 1600
    /// A placed photo is this wide, unless it was cut from a page at a width of its own.
    private static let photoWidth: CGFloat = 260

    // MARK: Ink

    /// The ink on what `look` lays it on. Ink with nothing behind it is drawn for light paper, or for dark with `onDark`.
    /// Dark ink is turned light on a dark ground and light ink dark on a light one, as PencilKit does in Dark Mode.
    static func image(of ink: PKDrawing, look: Look, onDark: Bool = false, longSide: CGFloat = longSide) -> UIImage? {
        let bounds = ink.bounds.insetBy(dx: -2, dy: -2)
        guard !ink.strokes.isEmpty, bounds.width.isFinite, bounds.height.isFinite, bounds.width > 0, bounds.height > 0 else { return nil }
        let margin = look.sheet?.margin ?? 0
        let size = CGSize(width: (bounds.width + margin * 2).rounded(.up), height: (bounds.height + margin * 2).rounded(.up))
        let scale = min(6, longSide / max(size.width, size.height))
        let ground = look.sheet?.isDark ?? onDark
        let turns = isWrittenLight(ink) != ground
        let format = UIGraphicsImageRendererFormat(scale: scale)
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let ctx = context.cgContext
            look.sheet?.draw(in: ctx, rect: CGRect(origin: .zero, size: size))
            ctx.translateBy(x: (size.width - bounds.width) / 2, y: (size.height - bounds.height) / 2)
            PageRenderer.drawInk(ink, within: bounds, in: ctx, size: bounds.size, scale: scale, appearance: UITraitCollection(userInterfaceStyle: turns ? .dark : .light),
                                 onDark: ground, even: EvenHighlights.isOn, seeThrough: look.sheet == nil)
        }
    }

    static func make(from ink: PKDrawing, look: Look) throws -> Made {
        guard let image = image(of: ink, look: look), let png = image.pngData() else { throw StickerCutout.Failure.unreadable }
        let bounds = ink.bounds
        let kept = ink.transformed(using: CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY))
        return Made(png: png, ink: kept.dataRepresentation(), width: image.size.width, look: look)
    }

    /// Whether the pens wrote in a light colour, as they do on dark paper. Highlights say nothing of it.
    static func isWrittenLight(_ ink: PKDrawing) -> Bool {
        var light: CGFloat = 0, length: CGFloat = 0
        for stroke in ink.strokes where stroke.ink.inkType != .marker {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            guard stroke.ink.color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { continue }
            let points = CGFloat(stroke.path.count)
            light += (red * 0.3 + green * 0.59 + blue * 0.11) * points
            length += points
        }
        return length > 0 && light / length > 0.7
    }

    /// What a notebook keeps of a sticker it is given: the picture and, for ink with nothing behind it, the same drawn for dark paper.
    static func copy(of sticker: CustomSticker, clearInk: Bool) throws -> (png: Data, night: Data?, size: CGSize) {
        let png = try Data(contentsOf: sticker.url)
        guard let image = UIImage(data: png), image.size.width > 0, image.size.height > 0 else { throw StickerCutout.Failure.unreadable }
        let ink = clearInk ? ink(of: sticker) : nil
        return (png, ink.flatMap { Self.image(of: $0, look: .clear, onDark: true)?.pngData() }, image.size)
    }

    /// The ink a sticker was made from. Nil for one made from a picture.
    static func ink(of sticker: CustomSticker) -> PKDrawing? {
        guard let data = try? Data(contentsOf: sticker.inkURL), let ink = try? PKDrawing(data: data), !ink.strokes.isEmpty else { return nil }
        return ink
    }

    // MARK: Pictures

    /// A picture with `look`. `width` is how wide the piece was on the page it was cut from.
    static func make(from picture: UIImage, look: Look, width: CGFloat? = nil) throws -> Made {
        let png: Data
        switch look {
        case .subject: png = try StickerCutout.sticker(from: picture)
        case .framed: png = try framed(picture)
        case .whole, .page, .clear, .card, .note, .night: png = try fitted(picture, longSide: photoLongSide)
        }
        guard let image = UIImage(data: png) else { throw StickerCutout.Failure.unreadable }
        return Made(png: png, width: width ?? min(photoWidth, image.size.width / 2).rounded(), look: look, isLight: isLight(image))
    }

    private static func fitted(_ picture: UIImage, longSide: CGFloat) throws -> Data {
        let pixels = CGSize(width: picture.size.width * picture.scale, height: picture.size.height * picture.scale)
        guard pixels.width >= 1, pixels.height >= 1 else { throw StickerCutout.Failure.unreadable }
        let shrink = min(1, longSide / max(pixels.width, pixels.height))
        let size = CGSize(width: max((pixels.width * shrink).rounded(), 1), height: max((pixels.height * shrink).rounded(), 1))
        let alpha = picture.cgImage?.alphaInfo ?? .none
        let format = UIGraphicsImageRendererFormat(scale: 1, opaque: [.none, .noneSkipFirst, .noneSkipLast].contains(alpha))
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).pngData { _ in picture.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// With round corners and a white edge.
    private static func framed(_ picture: UIImage) throws -> Data {
        guard let inner = UIImage(data: try fitted(picture, longSide: photoLongSide)) else { throw StickerCutout.Failure.unreadable }
        let edge = max((max(inner.size.width, inner.size.height) * 0.018).rounded(), 4)
        let size = CGSize(width: inner.size.width + edge * 2, height: inner.size.height + edge * 2)
        let format = UIGraphicsImageRendererFormat(scale: 1)
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            let whole = CGRect(origin: .zero, size: size)
            UIColor.white.setFill()
            UIBezierPath(roundedRect: whole, cornerRadius: edge * 2).fill()
            context.cgContext.saveGState()
            UIBezierPath(roundedRect: whole.insetBy(dx: edge, dy: edge), cornerRadius: edge).addClip()
            inner.draw(in: whole.insetBy(dx: edge, dy: edge))
            context.cgContext.restoreGState()
            UIColor(hex: 0xD5DBE6).setStroke()
            let line = UIBezierPath(roundedRect: whole.insetBy(dx: 0.75, dy: 0.75), cornerRadius: edge * 2)
            line.lineWidth = 1.5
            line.stroke()
        }
    }

    // MARK: Looking at one

    /// Whether what the picture shows is light and much of it see-through, so it would be lost on a light tile.
    static func isLight(_ image: UIImage) -> Bool {
        let side = 48
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        guard let picture = image.cgImage,
              let context = CGContext(data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
        var cover = 0, light = 0
        for pixel in stride(from: 0, to: bytes.count, by: 4) {
            cover += Int(bytes[pixel + 3])
            light += (Int(bytes[pixel]) * 30 + Int(bytes[pixel + 1]) * 59 + Int(bytes[pixel + 2]) * 11) / 100
        }
        let full = side * side * 255
        return cover > 0 && cover < full * 7 / 10 && light > cover * 3 / 4
    }

    /// A sticker's file on white, or on black for light ink, for reading the words on it.
    static func flat(_ url: URL, onDark: Bool) -> UIImage? {
        guard let image = UIImage(contentsOfFile: url.path(percentEncoded: false)) else { return nil }
        let format = UIGraphicsImageRendererFormat(scale: 1, opaque: true)
        let air: CGFloat = 24, size = CGSize(width: image.size.width + air * 2, height: image.size.height + air * 2)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            (onDark ? UIColor.black : .white).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            image.draw(at: CGPoint(x: air, y: air))
        }
    }
}

/// A sticker about to be made: ink the lasso caught, or a picture.
struct StickerDraft: Identifiable, Sendable {
    let id = UUID()
    var ink: PKDrawing?
    /// A picture, or the piece of the page the ink is on, as it looks there.
    var picture: UIImage?
    /// How wide that piece is on its page, in page points.
    var width: CGFloat?

    /// The looks it can take, the usual one first.
    var looks: [StickerMaking.Look] {
        guard ink != nil else { return [.whole, .framed, .subject] }
        return [.clear, .card, .note, .night] + (picture == nil ? [] : [.page])
    }

    /// How it would look, small enough to draw quickly.
    func preview(_ look: StickerMaking.Look) throws -> UIImage {
        switch look {
        case .clear, .card, .note, .night:
            guard let image = ink.flatMap({ StickerMaking.image(of: $0, look: look, longSide: 1000) }) else { throw StickerCutout.Failure.unreadable }
            return image
        case .page, .whole:
            guard let picture else { throw StickerCutout.Failure.unreadable }
            return picture
        case .framed, .subject:
            guard let image = UIImage(data: try made(look).png) else { throw StickerCutout.Failure.unreadable }
            return image
        }
    }

    func made(_ look: StickerMaking.Look) throws -> StickerMaking.Made {
        if look != .page, let ink { return try StickerMaking.make(from: ink, look: look) }
        guard let picture else { throw StickerCutout.Failure.unreadable }
        return try StickerMaking.make(from: picture, look: look, width: width)
    }
}
