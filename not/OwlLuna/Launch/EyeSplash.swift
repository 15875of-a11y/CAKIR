import SwiftUI

/// The splash's colours, on the paper the system shows while the app is being loaded.
struct SplashPalette: Sendable {
    let ground: Color
    let grid: Color
    let line: [Color]
    let iris: [Color]
    let pupil: Color
    let star: Color
    let name: Color
    let nameAccent: Color

    static let light = SplashPalette(ground: .paper, grid: Color(hex: 0x2563EB).opacity(0.09), line: [Color(hex: 0x2563EB), Color(hex: 0x14B8A6)],
                                     iris: [Color(hex: 0x5FA8FF), Color(hex: 0x2456DE)], pupil: Color(hex: 0x0B1020), star: Color(hex: 0xF5B83D),
                                     name: Color(hex: 0x0E1222), nameAccent: Color(hex: 0x2563EB))
    static let dark = SplashPalette(ground: .paper, grid: Color(hex: 0x5B8CFF).opacity(0.1), line: [Color(hex: 0x9CC2FF), Color(hex: 0x5EEAD4)],
                                    iris: [Color(hex: 0x5FA8FF), Color(hex: 0x2F62F0)], pupil: Color(hex: 0x04070F), star: Color(hex: 0xF4F7FF),
                                    name: Color(hex: 0xF1F4FC), nameAccent: Color(hex: 0x5EEAD4))
}

/// The launch splash: a pencil draws the eye of the icon, the name rises under it, and the window goes in through the pupil to the library.
struct EyeSplash: View {
    /// Everything is drawn: the moment Reduce Motion shows as a still.
    nonisolated static let still = 1600.0
    /// When the window may go in, once the app is ready; a hurried splash goes sooner.
    nonisolated static let handOver = 1600.0
    /// How long going in takes, the library's settling included.
    nonisolated static let leaveDuration = 480.0

    let clock: SplashClock
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = colorScheme == .dark ? SplashPalette.dark : .light
        Canvas { context, size in
            EyeScene(clock: clock, size: size).draw(context, palette: palette)
        }
        .ignoresSafeArea()
    }
}

/// One moment of the splash in one window. It is drawn in the icon's units, about the middle of the eye.
struct EyeScene {
    let clock: SplashClock
    let size: CGSize

    static let grid = SplashBeat(delay: 60, duration: 500, curve: .easeOut)
    static let pencil = SplashBeat(delay: 60, duration: 320)
    static let line = SplashBeat(delay: 260, duration: 760, curve: .easeInOut)
    static let iris = SplashBeat(delay: 760, duration: 560, curve: .spring(damping: 0.62, settle: 6.4))
    static let glint = SplashBeat(delay: 1040, duration: 280, curve: .bounce)
    static let star = SplashBeat(delay: 1060, duration: 460, curve: .spring(damping: 0.55, settle: 6))
    static let dive = SplashBeat(delay: 30, duration: 420, curve: .bezier(0.45, 0, 0.85, 0.6))
    static func letter(_ index: Int) -> SplashBeat { SplashBeat(delay: 600 + 36 * Double(index), duration: 520) }
    /// While the app is still getting ready the eye looks about.
    private static let glance = SplashTrack(delay: EyeSplash.handOver, duration: 2800, stops: [
        .init(at: 0, value: 0), .init(at: 0.14, value: 0, curve: .easeInOut), .init(at: 0.24, value: -1), .init(at: 0.48, value: -1, curve: .easeInOut),
        .init(at: 0.6, value: 1), .init(at: 0.84, value: 1, curve: .easeInOut), .init(at: 0.94, value: 0), .init(at: 1, value: 0),
    ])

    static let pupil: CGFloat = 27
    static let name = SplashType("ÇAKIR Not", font: OwlLunaFonts.splashTitle(size: 1000, width: 100), tracking: 0.012)

    /// What is played stops where it is once the window goes in.
    private var played: Double { clock.time - (clock.leaving ?? 0) }
    private var look: CGFloat { 20 * Self.glance.value(played, repeating: true) }

    /// Points to one unit of the icon.
    var unit: CGFloat { min(size.width / 680, size.height / 700) }

    /// The middle of the pupil, in the window.
    var centre: CGPoint { CGPoint(x: size.width / 2 + look * unit, y: size.height / 2 - 70 * unit) }

    /// How many times larger everything is drawn about the pupil: 1 until the window goes in, and at the end enough for the pupil to hold the whole window.
    var zoom: CGFloat {
        let middle = centre
        let farthest = hypot(max(middle.x, size.width - middle.x), max(middle.y, size.height - middle.y))
        return pow(max(1, farthest * 1.05 / (Self.pupil * unit)), Self.dive.progress(clock.exit))
    }

    /// The part of the window the library shows through, nothing until the window goes in.
    var opening: CGRect {
        guard clock.leaving != nil else { return .null }
        let radius = Self.pupil * unit * zoom
        return CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius)
    }

    func draw(_ whole: GraphicsContext, palette: SplashPalette) {
        guard unit > 0 else { return }
        var context = whole
        let middle = centre, zoom = zoom
        if clock.leaving != nil { context.clip(to: Path(ellipseIn: opening), options: .inverse) }
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.ground))
        context.translateBy(x: middle.x, y: middle.y)
        context.scaleBy(x: unit * zoom, y: unit * zoom)
        context.translateBy(x: -look, y: 0)

        drawGrid(context, palette: palette)
        drawEye(context, palette: palette)
        drawStar(context, palette: palette)
        drawName(context, palette: palette)
        drawPencil(context, casts: clock.leaving == nil)
    }

    private func drawGrid(_ context: GraphicsContext, palette: SplashPalette) {
        let shown = Self.grid.progress(played)
        guard shown > 0 else { return }
        let reach = max(size.width, size.height) / unit, step: CGFloat = 64, count = Int((reach / step).rounded(.up))
        var lines = Path()
        for index in -count...count {
            let at = (CGFloat(index) + 0.5) * step
            lines.move(to: CGPoint(x: at, y: -reach))
            lines.addLine(to: CGPoint(x: at, y: reach))
            lines.move(to: CGPoint(x: -reach, y: at))
            lines.addLine(to: CGPoint(x: reach, y: at))
        }
        var layer = context
        layer.opacity = shown
        layer.stroke(lines, with: .color(palette.grid), lineWidth: 1.4)
    }

    private func drawEye(_ context: GraphicsContext, palette: SplashPalette) {
        let drawn = Self.line.progress(played)
        if drawn > 0 {
            let colours = GraphicsContext.Shading.linearGradient(Gradient(colors: palette.line), startPoint: CGPoint(x: -EyeOutline.half.width, y: 0),
                                                                 endPoint: CGPoint(x: EyeOutline.half.width, y: 0))
            context.stroke(EyeOutline.path(upTo: drawn), with: colours, style: StrokeStyle(lineWidth: 27, lineCap: .round, lineJoin: .round))
        }
        let grown = max(0, Self.iris.progress(played))
        guard grown > 0 else { return }
        func disc(_ radius: CGFloat, at middle: CGPoint) -> Path {
            Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius))
        }
        let middle = CGPoint(x: look, y: 0)
        context.fill(disc(62 * grown, at: middle),
                     with: .radialGradient(Gradient(colors: palette.iris), center: middle, startRadius: 24 * grown, endRadius: 62 * grown))
        context.fill(disc(Self.pupil * grown, at: middle), with: .color(palette.pupil))
        let glint = max(0, Self.glint.progress(played))
        if glint > 0 { context.fill(disc(11.5 * glint, at: CGPoint(x: middle.x + 19, y: -21)), with: .color(.white)) }
    }

    private func drawStar(_ context: GraphicsContext, palette: SplashPalette) {
        let shown = max(0, Self.star.progress(played))
        guard shown > 0 else { return }
        var layer = context
        layer.translateBy(x: 182, y: -122)
        layer.rotate(by: .degrees(-50 * (1 - shown)))
        layer.scaleBy(x: shown, y: shown)
        layer.fill(Self.sparkle, with: .color(palette.star))
    }

    /// A star of four long points, 34 from its middle to each.
    private static let sparkle: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: -34))
        for turn in 0..<4 {
            let quarter = CGAffineTransform(rotationAngle: CGFloat(turn) * .pi / 2)
            path.addCurve(to: CGPoint(x: 34, y: 0).applying(quarter), control1: CGPoint(x: 4.8, y: -10.2).applying(quarter),
                          control2: CGPoint(x: 10.2, y: -4.8).applying(quarter))
        }
        path.closeSubpath()
        return path
    }()

    private func drawName(_ context: GraphicsContext, palette: SplashPalette) {
        let type = Self.name, width: CGFloat = 330
        guard type.width > 0 else { return }
        let em = width / type.width
        for (index, letter) in type.letters.enumerated() {
            let shown = Self.letter(index).progress(played)
            guard shown > 0 else { continue }
            var layer = context
            layer.opacity = min(1, shown * 1.3)
            layer.translateBy(x: letter.x * em - width / 2, y: 240 + 42 * (1 - shown))
            layer.scaleBy(x: em, y: em)
            layer.fill(letter.outline, with: .color(index < 5 ? palette.name : palette.nameAccent))
        }
    }

    private func drawPencil(_ context: GraphicsContext, casts: Bool) {
        let arrived = Self.pencil.progress(played)
        guard arrived > 0 else { return }
        let drawn = Self.line.progress(played), tip = EyeOutline.point(at: drawn)
        var layer = context
        layer.opacity = min(1, arrived * 1.5)
        layer.translateBy(x: tip.x + 150 * (1 - arrived), y: tip.y + 135 * (1 - arrived))
        layer.rotate(by: .degrees(42 + 4 * sin(drawn * 5 * .pi)))
        if casts { layer.addFilter(.shadow(color: .black.opacity(0.26), radius: 8, x: 3, y: 9)) }
        layer.drawLayer { SplashPencil.draw($0) }
    }
}

/// The two lids of the icon's eye, as a pencil draws them in one go.
enum EyeOutline {
    /// Half its width and half its height, in the icon's units.
    static let half = CGSize(width: 160, height: 76)
    /// How far along the lower lid the pencil rests, from the left corner to the right one.
    private static let rest = 0.74

    private static func lid(_ along: Double, upper: Bool) -> CGPoint {
        let height = 4 * half.height * along * (1 - along)
        return CGPoint(x: half.width * (2 * along - 1), y: upper ? -height : height)
    }

    /// From where the pencil rests to the right corner, over the top to the left one, and back along the lower lid.
    private static let points: [CGPoint] = {
        func run(_ from: Double, _ to: Double, upper: Bool) -> [CGPoint] {
            (0...60).map { lid(from + (to - from) * Double($0) / 60, upper: upper) }
        }
        return run(rest, 1, upper: false) + run(1, 0, upper: true) + run(0, rest, upper: false)
    }()

    /// How far the pencil has travelled at each point, from 0 to 1.
    private static let travelled: [Double] = {
        var sum = 0.0
        let lengths = [0] + zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        let sums = lengths.map { length -> Double in
            sum += length
            return sum
        }
        return sums.map { $0 / sum }
    }()

    static func point(at share: Double) -> CGPoint {
        guard let next = travelled.firstIndex(where: { $0 >= share }), next > 0 else { return share > 0 ? points[points.count - 1] : points[0] }
        let step = travelled[next] - travelled[next - 1], from = points[next - 1], to = points[next]
        let part = step > 0 ? (share - travelled[next - 1]) / step : 0
        return CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part)
    }

    static func path(upTo share: Double) -> Path {
        var path = Path()
        guard share < 1 else {
            path.addLines(points)
            path.closeSubpath()
            return path
        }
        path.addLines(zip(points, travelled).filter { $0.1 <= share }.map(\.0) + [point(at: share)])
        return path
    }
}

/// The pencil of the icon, its tip at the origin and its body along x.
private enum SplashPencil {
    private static let wood = Color(hex: 0xF4DDB4), lead = Color(hex: 0x1A2238)
    private static let paint = [Color(hex: 0xFFD56B), Color(hex: 0xF5B83D), Color(hex: 0xD9942A)]
    private static let end: CGFloat = 236

    /// One of the three sides that show of its six, the light one on top: from `top` to `foot`, its paint ending in a
    /// scallop between `upper` and `lower`.
    private struct Side {
        let top, foot, upper, lower: CGFloat
    }
    private static let sides = [Side(top: -33, foot: -12, upper: 64, lower: 58), Side(top: -12, foot: 12, upper: 58, lower: 58),
                                Side(top: 12, foot: 33, upper: 58, lower: 64)]

    static func draw(_ context: GraphicsContext) {
        context.fill(Path { path in
            path.addLines([.zero, CGPoint(x: 70, y: -33), CGPoint(x: 70, y: 33)])
            path.closeSubpath()
        }, with: .color(wood))
        context.fill(Path { path in
            path.addLines([.zero, CGPoint(x: 24, y: -12.4)])
            path.addCurve(to: CGPoint(x: 24, y: 12.4), control1: CGPoint(x: 28, y: -6), control2: CGPoint(x: 28, y: 6))
            path.closeSubpath()
        }, with: .color(lead))
        for (side, paint) in zip(sides, paint) {
            context.fill(Path { path in
                path.move(to: CGPoint(x: side.upper, y: side.top))
                path.addLine(to: CGPoint(x: end, y: side.top))
                path.addLine(to: CGPoint(x: end, y: side.foot))
                path.addLine(to: CGPoint(x: side.lower, y: side.foot))
                path.addQuadCurve(to: CGPoint(x: side.upper, y: side.top), control: CGPoint(x: 51, y: (side.top + side.foot) / 2))
                path.closeSubpath()
            }, with: .color(paint))
        }
        context.fill(Path(CGRect(x: end - 1, y: -33, width: 27, height: 66)), with: .color(Color(hex: 0xC7D0E4)))
        context.fill(Path(CGRect(x: end + 7, y: -33, width: 4, height: 66)), with: .color(Color(hex: 0x93A0BD)))
        context.fill(Path(CGRect(x: end + 16, y: -33, width: 4, height: 66)), with: .color(Color(hex: 0x93A0BD)))
        context.fill(Path(roundedRect: CGRect(x: end + 25, y: -32, width: 38, height: 64), cornerSize: CGSize(width: 13, height: 13)),
                     with: .color(Color(hex: 0xFF8FA3)))
        context.fill(Path(CGRect(x: end + 25, y: -32, width: 16, height: 64)), with: .color(Color(hex: 0xFF8FA3)))
    }
}
