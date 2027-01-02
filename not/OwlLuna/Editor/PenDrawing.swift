import SwiftUI
import PencilKit

/// What is printed on a pen's barrel: a pencil's grade, or a dot as large as the line is broad.
enum PenMark: Equatable {
    case grade(String)
    /// From 0 to 1.
    case dot(Double)

    init(_ pen: ToolPreset) {
        if let grade = PencilGrade(pen) { self = .grade(grade.rawValue) } else { self = .dot(pen.widthTravel) }
    }
}

/// A pen drawn tip up in a box a pocket wide, lit from the left: its tip at the top, its barrel running off the foot.
/// Its measures are points at a scale of 1.
struct PenDrawing {
    let kind: PKInkingTool.InkType
    let ink: Color
    let edge: Color
    /// At night a white barrel is greyer, so it doesn't glare.
    var night = false
    var scale: CGFloat = 1.35
    var mark: PenMark?
    /// How far down the barrel its mark is.
    var markAt: CGFloat = 29.6

    typealias Shade = [Gradient.Stop]

    private static func stops(_ colors: [(CGFloat, UInt32)]) -> Shade {
        colors.map { (stop: (CGFloat, UInt32)) -> Gradient.Stop in Gradient.Stop(color: Color(hex: stop.1), location: stop.0) }
    }

    private static func veil(_ shades: [(CGFloat, Color, Double)]) -> Shade {
        shades.map { (stop: (CGFloat, Color, Double)) -> Gradient.Stop in Gradient.Stop(color: stop.1.opacity(stop.2), location: stop.0) }
    }

    private static let metal = stops([(0, 0x6E7684), (0.2, 0xF4F6FA), (0.46, 0xC6CBD5), (0.74, 0x8B92A0), (1, 0x5C6371)])
    private static let gold = stops([(0, 0x8C6213), (0.22, 0xFFEBB0), (0.48, 0xE3B03C), (0.76, 0xB3801C), (1, 0x7C5610)])
    private static let wood = stops([(0, 0xC79A62), (0.26, 0xF6DDB3), (0.6, 0xE5C08A), (1, 0xB78750)])
    private static let dark = stops([(0, 0x0D1017), (0.22, 0x5E6676), (0.5, 0x2C323E), (1, 0x0B0D13)])
    private static let bamboo = stops([(0, 0xA67C3C), (0.24, 0xF2DDA6), (0.55, 0xDDBB74), (1, 0x94692C)])
    private static let white = stops([(0, 0xC9CCD6), (0.24, 0xFFFFFF), (0.6, 0xEEF0F5), (1, 0xBFC3CF)])
    private static let whiteAtNight = stops([(0, 0x9AA3B8), (0.24, 0xFFFFFF), (0.6, 0xDCE2EF), (1, 0x8D96AC)])
    private static let rubber = stops([(0, 0xE9A3AE), (0.25, 0xFFE1E6), (0.6, 0xF8C3CC), (1, 0xD98795)])
    private static let sleeve = stops([(0, 0x153E9E), (0.24, 0x6E9BFF), (0.55, 0x2563EB), (1, 0x173F9C)])
    /// Light along the left of a round barrel and shade at its sides, over whatever colour it has.
    private static let gloss = veil([(0, .black, 0.32), (0.13, .black, 0.08), (0.25, .white, 0.46), (0.38, .white, 0.1),
                                     (0.56, .black, 0), (0.82, .black, 0.15), (1, .black, 0.34)])
    private static let leadGloss = veil([(0, .black, 0.1), (0.35, .white, 0.4), (0.6, .white, 0.05), (1, .black, 0.3)])
    private static let feltGloss = veil([(0, .black, 0.08), (0.3, .white, 0.3), (1, .black, 0.18)])
    private static let hair = Color(hex: 0x8A6B4B)
    private static let slit = Color(hex: 0x3A2402)

    /// The line round a pen: dark by day, and a light one at night, when a dark pen would be lost in the tray.
    static func edge(night: Bool, contrast: ColorSchemeContrast) -> Color {
        let increased = contrast == .increased
        return night ? Color.white.opacity(increased ? 0.8 : 0.34) : Color.labelInk.opacity(increased ? 0.8 : 0.42)
    }

    func draw(in context: inout GraphicsContext, size: CGSize) {
        var art = Art(context: context, mid: size.width / 2 / scale, foot: size.height / scale + 4, ink: ink, edge: edge)
        art.context.scaleBy(x: scale, y: scale)
        switch kind {
        case .pen: ballpoint(&art)
        case .monoline: fineliner(&art)
        case .fountainPen: fountainPen(&art)
        case .pencil: pencil(&art)
        case .marker: highlighter(&art)
        case .crayon: crayon(&art)
        case .watercolor: brush(&art)
        default: reed(&art)
        }
        if let mark { print(mark, on: &art) }
    }

    /// An eraser standing among the pens.
    static func drawEraser(in context: inout GraphicsContext, size: CGSize, scale: CGFloat, edge: Color) {
        var art = Art(context: context, mid: size.width / 2 / scale, foot: size.height / scale + 4, ink: .white, edge: edge)
        art.context.scaleBy(x: scale, y: scale)
        art.solid(art.span(18, 2, art.foot, radius: 4.5), rubber, 18)
        art.solid(art.span(19.4, 15, art.foot, radius: 1), sleeve, 19.4)
        art.band(19.4, 19, 2, .white.opacity(0.85))
    }

    // MARK: Kinds

    /// Six-sided, painted in its colour down to the scallops the sharpener left, with the grain in the wood.
    private func pencil(_ art: inout Art) {
        let mid = art.mid, foot = art.foot, half: CGFloat = 7, facet: CGFloat = 3.1, top: CGFloat = 17.5, low: CGFloat = 21.5
        let cone = art.outline([(-1.7, 6.2), (1.7, 6.2), (half, low), (half, 22), (-half, 22), (-half, low)])
        art.solid(cone, Self.wood, 13)
        var grain = art.context
        grain.clip(to: cone)
        for (near, far) in [(-0.6, -3.4), (0.5, 1.6), (1.0, 4.4)] as [(CGFloat, CGFloat)] {
            var line = Path()
            line.move(to: CGPoint(x: mid + near, y: 7))
            line.addQuadCurve(to: CGPoint(x: mid + far, y: 22), control: CGPoint(x: mid + (near + far) / 2 + 0.5, y: 14))
            grain.stroke(line, with: .color(Color(hex: 0x784E22).opacity(0.28)), lineWidth: 0.5)
        }
        var barrel = Path()
        let side = (half + facet) / 2
        barrel.move(to: CGPoint(x: mid - half, y: low))
        barrel.addQuadCurve(to: CGPoint(x: mid - facet, y: low), control: CGPoint(x: mid - side, y: top - 0.6))
        barrel.addQuadCurve(to: CGPoint(x: mid + facet, y: low), control: CGPoint(x: mid, y: top - 3.4))
        barrel.addQuadCurve(to: CGPoint(x: mid + half, y: low), control: CGPoint(x: mid + side, y: top - 0.6))
        barrel.addLine(to: CGPoint(x: mid + half, y: foot))
        barrel.addLine(to: CGPoint(x: mid - half, y: foot))
        barrel.closeSubpath()
        art.context.fill(barrel, with: .color(ink))
        var faces = art.context
        faces.clip(to: barrel)
        faces.fill(Path(CGRect(x: mid - half, y: 0, width: half - facet, height: foot)), with: .color(.white.opacity(0.22)))
        faces.fill(Path(CGRect(x: mid + facet, y: 0, width: half - facet, height: foot)), with: .color(.black.opacity(0.28)))
        let front = Self.veil([(0, .white, 0.34), (0.5, .white, 0.06), (1, .black, 0.1)])
        faces.fill(Path(CGRect(x: mid - facet, y: 0, width: facet * 2, height: foot)), with: art.across(front, facet * 2))
        faces.fill(Path(CGRect(x: mid - facet - 0.25, y: 0, width: 0.5, height: foot)), with: .color(.white.opacity(0.35)))
        art.trace(barrel)
        var lead = Path()
        lead.move(to: CGPoint(x: mid - 0.5, y: 1.2))
        lead.addQuadCurve(to: CGPoint(x: mid + 0.5, y: 1.2), control: CGPoint(x: mid, y: 0.5))
        lead.addLine(to: CGPoint(x: mid + 2, y: 6.9))
        lead.addQuadCurve(to: CGPoint(x: mid - 2, y: 6.9), control: CGPoint(x: mid, y: 8))
        lead.closeSubpath()
        art.inked(lead, 4, Self.leadGloss)
    }

    private func ballpoint(_ art: inout Art) {
        art.inked(art.circle(at: 1.9, 1.3), 2.6)
        art.solid(art.taper(2.2, 2.4, 6.6, 10.5), Self.metal, 6)
        art.solid(art.span(8.6, 10.5, 12.6, radius: 0.6), Self.gold, 8.6)
        art.inked(art.taper(9, 12.6, 14, 19), 13)
        art.inked(art.span(14, 19, art.foot, radius: 1), 14)
        for y in [21.5, 24, 26.5] as [CGFloat] { art.band(14, y, 0.8, .black.opacity(0.24)) }
    }

    private func fineliner(_ art: inout Art) {
        art.context.fill(art.span(1.7, 0.8, 4, radius: 0.8), with: .color(ink))
        art.solid(art.span(2.3, 3, 7, radius: 0.4), Self.metal, 2.3)
        art.inked(art.taper(4, 7, 10.4, 16), 9)
        art.solid(art.span(11.4, 16, 18.2, radius: 0.5), Self.metal, 11.4)
        art.solid(art.span(12, 18.2, art.foot, radius: 1), night ? Self.whiteAtNight : Self.white, 12)
        art.inked(art.span(12, 21.5, 24.5), 12)
    }

    private func fountainPen(_ art: inout Art) {
        let mid = art.mid
        var nib = Path()
        nib.move(to: CGPoint(x: mid, y: 0.8))
        nib.addCurve(to: CGPoint(x: mid + 5, y: 11.5), control1: CGPoint(x: mid + 1.4, y: 4.4), control2: CGPoint(x: mid + 5.4, y: 7))
        nib.addQuadCurve(to: CGPoint(x: mid + 3.5, y: 16), control: CGPoint(x: mid + 4.6, y: 14.6))
        nib.addLine(to: CGPoint(x: mid - 3.5, y: 16))
        nib.addQuadCurve(to: CGPoint(x: mid - 5, y: 11.5), control: CGPoint(x: mid - 4.6, y: 14.6))
        nib.addCurve(to: CGPoint(x: mid, y: 0.8), control1: CGPoint(x: mid - 5.4, y: 7), control2: CGPoint(x: mid - 1.4, y: 4.4))
        nib.closeSubpath()
        art.solid(nib, Self.gold, 10)
        art.line(from: 2, to: 10, Self.slit.opacity(0.85), 0.7)
        art.context.fill(art.circle(at: 10.6, 1.15), with: .color(Self.slit.opacity(0.9)))
        art.context.fill(art.circle(at: 1.5, 0.95), with: .color(ink))
        art.solid(art.taper(7.8, 15.4, 11.4, 22), Self.dark, 11)
        art.solid(art.span(13, 22, 24, radius: 0.5), Self.gold, 13)
        art.inked(art.span(14, 24, art.foot, radius: 1), 14)
    }

    private func highlighter(_ art: inout Art) {
        art.inked(art.outline([(-3.8, 1.4), (3.8, 5.2), (3.8, 10.5), (-3.8, 10.5)]), 8, Self.feltGloss)
        art.solid(art.span(10, 9.6, 13, radius: 0.8), Self.dark, 10)
        art.solid(art.taper(11, 13, 19, 20), Self.dark, 18)
        art.inked(art.span(19, 20, art.foot, radius: 1), 19)
        art.band(19, 22.4, 1.2, .white.opacity(0.5))
    }

    /// Wax in a paper sleeve, with two wavy lines round it.
    private func crayon(_ art: inout Art) {
        let mid = art.mid
        var wax = Path()
        wax.move(to: CGPoint(x: mid - 2.3, y: 3))
        wax.addQuadCurve(to: CGPoint(x: mid + 2.3, y: 3), control: CGPoint(x: mid, y: 0.4))
        for (x, y) in [(5.3, 12.5), (6.4, 13), (6.4, 18), (-6.4, 18), (-6.4, 13), (-5.3, 12.5)] as [(CGFloat, CGFloat)] {
            wax.addLine(to: CGPoint(x: mid + x, y: y))
        }
        wax.closeSubpath()
        art.inked(wax, 12)
        art.inked(art.span(14, 16, art.foot, radius: 0.6), 14)
        art.context.fill(Path(CGRect(x: mid - 7, y: 16, width: 14, height: art.foot - 16)), with: .color(.white.opacity(0.2)))
        for y in [20, 23] as [CGFloat] {
            var wave = Path()
            wave.move(to: CGPoint(x: mid - 7, y: y))
            for bend in 0..<4 {
                let start = mid - 7 + 3.5 * CGFloat(bend)
                wave.addQuadCurve(to: CGPoint(x: start + 3.5, y: y), control: CGPoint(x: start + 1.75, y: y + (bend % 2 == 0 ? -2 : 2)))
            }
            art.context.stroke(wave, with: .color(.black.opacity(0.42)), lineWidth: 1)
        }
    }

    /// Hair dipped in the colour, in a crimped ferrule.
    private func brush(_ art: inout Art) {
        let mid = art.mid
        var hair = Path()
        hair.move(to: CGPoint(x: mid, y: 0.6))
        hair.addCurve(to: CGPoint(x: mid + 4.6, y: 11), control1: CGPoint(x: mid + 1, y: 4.5), control2: CGPoint(x: mid + 5.2, y: 6.5))
        hair.addQuadCurve(to: CGPoint(x: mid + 3.6, y: 16), control: CGPoint(x: mid + 4.2, y: 14))
        hair.addLine(to: CGPoint(x: mid - 3.6, y: 16))
        hair.addQuadCurve(to: CGPoint(x: mid - 4.6, y: 11), control: CGPoint(x: mid - 4.2, y: 14))
        hair.addCurve(to: CGPoint(x: mid, y: 0.6), control1: CGPoint(x: mid - 5.2, y: 6.5), control2: CGPoint(x: mid - 1, y: 4.5))
        hair.closeSubpath()
        art.context.fill(hair, with: .color(Self.hair))
        var dipped = art.context
        dipped.clip(to: hair)
        dipped.fill(Path(CGRect(x: mid - 6, y: 0, width: 12, height: 11.4)), with: .color(ink))
        for x in [-2.4, -0.8, 0.9, 2.5] as [CGFloat] {
            var strand = Path()
            strand.move(to: CGPoint(x: mid + x * 0.3, y: 2))
            strand.addQuadCurve(to: CGPoint(x: mid + x, y: 16), control: CGPoint(x: mid + x * 1.4, y: 8))
            dipped.stroke(strand, with: .color(.white.opacity(0.22)), lineWidth: 0.6)
        }
        art.trace(hair)
        art.solid(art.taper(7.8, 15.4, 7.2, 24), Self.metal, 7.6)
        for y in [17.6, 21] as [CGFloat] { art.band(7.8, y, 0.9, Color(hex: 0x3C4250).opacity(0.6)) }
        art.inked(art.taper(7.4, 24, 9.6, art.foot), 9)
    }

    /// A reed cut on the slant, wet along its edge.
    private func reed(_ art: inout Art) {
        let mid = art.mid, foot = art.foot
        var reed = Path()
        reed.move(to: CGPoint(x: mid - 4.6, y: 1.4))
        reed.addLine(to: CGPoint(x: mid + 4.6, y: 4.4))
        reed.addQuadCurve(to: CGPoint(x: mid + 6, y: 17), control: CGPoint(x: mid + 4.4, y: 11))
        reed.addLine(to: CGPoint(x: mid + 6, y: foot))
        reed.addLine(to: CGPoint(x: mid - 6, y: foot))
        reed.addLine(to: CGPoint(x: mid - 6, y: 17))
        reed.addQuadCurve(to: CGPoint(x: mid - 4.6, y: 1.4), control: CGPoint(x: mid - 4.4, y: 11))
        reed.closeSubpath()
        art.solid(reed, Self.bamboo, 12)
        art.line(from: 3.4, to: 11, Self.slit.opacity(0.7), 0.6)
        art.context.fill(art.outline([(-4.6, 1.4), (4.6, 4.4), (4.55, 7), (-4.6, 4.2)]), with: .color(ink))
        art.inked(art.span(12.4, 20.5, 24), 12.4)
    }

    // MARK: Mark

    /// In white on a dark barrel and dark on a light one; on a barrel that isn't in the ink's colour, in the ink.
    private func print(_ mark: PenMark, on art: inout Art) {
        let colour = !wearsItsInk ? ink : Self.isBright(ink) ? Color(hex: 0x141A2C).opacity(0.86) : .white.opacity(0.96)
        switch mark {
        case .grade(let grade):
            let text: Text = Text(verbatim: grade).font(.system(size: 5.6, weight: .bold)).foregroundStyle(colour)
            art.context.draw(text, at: CGPoint(x: art.mid, y: markAt))
        case .dot(let breadth):
            art.context.fill(art.circle(at: markAt, 0.8 + 2.2 * breadth), with: .color(colour))
        }
    }

    /// A fineliner's barrel is white and a reed is a reed, with a band in the ink's colour round each.
    private var wearsItsInk: Bool {
        switch kind {
        case .pen, .fountainPen, .pencil, .marker, .crayon, .watercolor: true
        default: false
        }
    }

    static func isBright(_ color: Color) -> Bool {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let light: CGFloat = red * 0.299 + green * 0.587 + blue * 0.114
        return light > 0.62
    }

    /// The shapes pens are made of, each centred on the pen's axis.
    private struct Art {
        var context: GraphicsContext
        let mid: CGFloat
        let foot: CGFloat
        let ink: Color
        let edge: Color

        func span(_ width: CGFloat, _ top: CGFloat, _ bottom: CGFloat, radius: CGFloat = 0) -> Path {
            Path(roundedRect: CGRect(x: mid - width / 2, y: top, width: width, height: bottom - top), cornerRadius: radius)
        }

        func taper(_ topWidth: CGFloat, _ top: CGFloat, _ bottomWidth: CGFloat, _ bottom: CGFloat) -> Path {
            outline([(-topWidth / 2, top), (topWidth / 2, top), (bottomWidth / 2, bottom), (-bottomWidth / 2, bottom)])
        }

        func outline(_ corners: [(CGFloat, CGFloat)]) -> Path {
            var path = Path()
            path.addLines(corners.map { (corner: (CGFloat, CGFloat)) -> CGPoint in CGPoint(x: mid + corner.0, y: corner.1) })
            path.closeSubpath()
            return path
        }

        func circle(at y: CGFloat, _ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: mid - radius, y: y - radius, width: radius * 2, height: radius * 2))
        }

        /// A shade that runs from side to side of something `width` broad.
        func across(_ shade: Shade, _ width: CGFloat) -> GraphicsContext.Shading {
            .linearGradient(Gradient(stops: shade), startPoint: CGPoint(x: mid - width / 2, y: 0), endPoint: CGPoint(x: mid + width / 2, y: 0))
        }

        func trace(_ path: Path) { context.stroke(path, with: .color(edge), lineWidth: 0.5) }

        func solid(_ path: Path, _ shade: Shade, _ width: CGFloat) {
            context.fill(path, with: across(shade, width))
            trace(path)
        }

        /// A part in the ink's colour, with a shine.
        func inked(_ path: Path, _ width: CGFloat, _ shine: Shade = PenDrawing.gloss) {
            context.fill(path, with: .color(ink))
            context.fill(path, with: across(shine, width))
            trace(path)
        }

        func band(_ width: CGFloat, _ top: CGFloat, _ height: CGFloat, _ color: Color) {
            context.fill(Path(CGRect(x: mid - width / 2, y: top, width: width, height: height)), with: .color(color))
        }

        func line(from top: CGFloat, to bottom: CGFloat, _ color: Color, _ width: CGFloat) {
            var path = Path()
            path.move(to: CGPoint(x: mid, y: top))
            path.addLine(to: CGPoint(x: mid, y: bottom))
            context.stroke(path, with: .color(color), lineWidth: width)
        }
    }
}
