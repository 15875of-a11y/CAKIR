import UIKit
import os

/// Drawing a rule card: its sheet, its name over a thin line, its figure and its words. Thread-safe.
extension RuleCard {
    private static let width: CGFloat = 236
    private static let sizes = OSAllocatedUnfairLock(initialState: [String: CGSize]())
    private static let figureHeight: CGFloat = 84

    private var paper: CardSheet { CardSheet(named: sheet) ?? .yellow }
    private var margin: CGFloat { paper.margin + 1 }
    private var room: CGFloat { Self.width - 2 * margin }

    private var heading: TextBox {
        var box = TextBox(string: title, fontSize: 15.5)
        box.isBold = true
        return box
    }

    private func words(_ line: String) -> TextBox { TextBox(string: line, fontSize: 13.5) }

    /// As tall as what is written on it.
    var size: CGSize {
        if let known = Self.sizes.withLock({ $0[id] }) { return known }
        let text = lines.reduce(0) { $0 + words($1).height(width: room) + 3.5 }
        let height = margin + heading.height(width: room) + 9 + (figure == nil ? 0 : Self.figureHeight + 7) + text + margin
        let size = CGSize(width: Self.width, height: height.rounded(.up))
        Self.sizes.withLock { $0[id] = size }
        return size
    }

    func draw(in ctx: CGContext, size: CGSize) {
        paper.draw(in: ctx, rect: CGRect(origin: .zero, size: size))
        let pen = FigurePen(ctx: ctx, onDark: paper.isDark)
        var y = margin
        let title = heading, tall = title.height(width: room)
        title.draw(in: ctx, rect: CGRect(x: margin, y: y, width: room, height: tall), onDark: paper.isDark)
        y += tall + 3
        pen.line(CGPoint(x: margin, y: y), CGPoint(x: size.width - margin, y: y), color: pen.ink.withAlphaComponent(0.28), width: 1)
        y += 6
        if let figure {
            ctx.saveGState()
            ctx.translateBy(x: size.width / 2 - 95, y: y)
            figure.draw(with: pen)
            ctx.restoreGState()
            y += Self.figureHeight + 7
        }
        for line in lines {
            let box = words(line), tall = box.height(width: room)
            box.draw(in: ctx, rect: CGRect(x: margin, y: y, width: room, height: tall), onDark: paper.isDark)
            y += tall + 3.5
        }
    }
}

extension CardSheet {
    init?(named name: String) {
        switch name {
        case "white": self = .white
        case "yellow": self = .yellow
        case "night": self = .night
        case "mint": self = .mint
        case "pink": self = .pink
        case "blue": self = .blue
        default: return nil
        }
    }
}

extension RuleFigure {
    /// Draws 190 wide and 84 tall.
    func draw(with pen: FigurePen) {
        switch self {
        case .parabola: parabola(with: pen)
        case .rightTriangle: rightTriangle(with: pen)
        case .zRule, .fRule, .uRule, .mRule, .pencilRule: parallels(with: pen)
        case .exteriorAngle: exteriorAngle(with: pen)
        case .pythagoras: pythagoras(with: pen)
        case .specialTriangles: specialTriangles(with: pen)
        case .euclid: euclid(with: pen)
        case .circleAngles: circleAngles(with: pen)
        case .rotation: rotation(with: pen)
        }
    }

    // MARK: Parallel lines

    private func parallels(with pen: FigurePen) {
        let top: CGFloat = 10, foot: CGFloat = 74
        func ways(from left: CGFloat, to right: CGFloat) {
            for (name, y) in [("d_{1}", top), ("d_{2}", foot)] {
                pen.line(CGPoint(x: left, y: y), CGPoint(x: right, y: y), width: 1.8)
                pen.label(name, at: CGPoint(x: right + 6, y: y), size: 11.5, hold: .left)
            }
        }
        switch self {
        case .zRule:
            ways(from: 24, to: 158)
            let a = CGPoint(x: 126, y: top), b = CGPoint(x: 58, y: foot)
            pen.line(a, b, color: pen.accent, width: 2)
            pen.angle(at: a, CGPoint(x: 24, y: top), b, radius: 19, color: pen.second)
            pen.angle(at: b, CGPoint(x: 158, y: foot), a, radius: 19, color: pen.second)
            pen.label("\\alpha", at: CGPoint(x: 97, y: 20), size: 13, color: pen.second)
            pen.label("\\alpha", at: CGPoint(x: 87, y: 64), size: 13, color: pen.second)
        case .fRule:
            ways(from: 24, to: 158)
            let a = CGPoint(x: 108, y: top), b = CGPoint(x: 66, y: foot)
            pen.line(CGPoint(x: 111.3, y: 5), CGPoint(x: 62.7, y: 79), color: pen.accent, width: 2)
            pen.angle(at: a, CGPoint(x: 158, y: top), b, radius: 15, color: pen.second)
            pen.angle(at: b, CGPoint(x: 158, y: foot), CGPoint(x: 62.7, y: 79), radius: 8, color: pen.second)
            pen.label("\\alpha", at: CGPoint(x: 125, y: 25), size: 13, color: pen.second)
            pen.label("\\alpha", at: CGPoint(x: 83, y: 80), size: 12, color: pen.second)
        case .uRule:
            ways(from: 50, to: 158)
            let a = CGPoint(x: 50, y: top), b = CGPoint(x: 74, y: foot)
            pen.line(a, b, color: pen.accent, width: 2)
            pen.angle(at: a, CGPoint(x: 158, y: top), b, radius: 17, color: pen.second)
            pen.angle(at: b, CGPoint(x: 158, y: foot), a, radius: 15, color: pen.accent)
            pen.label("\\alpha", at: CGPoint(x: 77, y: 24), size: 13, color: pen.second)
            pen.label("\\beta", at: CGPoint(x: 96, y: 59), size: 13, color: pen.accent)
        case .mRule:
            let a = CGPoint(x: 36, y: top), b = CGPoint(x: 92, y: 40), c = CGPoint(x: 40, y: foot)
            pen.line(a, CGPoint(x: 158, y: top), width: 1.8)
            pen.line(c, CGPoint(x: 158, y: foot), width: 1.8)
            pen.label("d_{1}", at: CGPoint(x: 164, y: top), size: 11.5, hold: .left)
            pen.label("d_{2}", at: CGPoint(x: 164, y: foot), size: 11.5, hold: .left)
            pen.line(a, b, c, color: pen.accent, width: 2)
            pen.angle(at: a, CGPoint(x: 158, y: top), b, radius: 26, color: pen.second)
            pen.angle(at: c, CGPoint(x: 158, y: foot), b, radius: 24, color: pen.second)
            pen.angle(at: b, a, c, radius: 13, color: pen.accent)
            pen.label("\\alpha", at: CGPoint(x: 74, y: 19), size: 12.5, color: pen.second)
            pen.label("\\beta", at: CGPoint(x: 75, y: 64), size: 12.5, color: pen.second)
            pen.label("x", at: CGPoint(x: 70, y: 41), size: 13, color: pen.accent)
        default:
            let a = CGPoint(x: 58, y: top), b = CGPoint(x: 26, y: 42), c = CGPoint(x: 58, y: foot)
            pen.line(a, CGPoint(x: 158, y: top), width: 1.8)
            pen.line(c, CGPoint(x: 158, y: foot), width: 1.8)
            pen.label("d_{1}", at: CGPoint(x: 164, y: top), size: 11.5, hold: .left)
            pen.label("d_{2}", at: CGPoint(x: 164, y: foot), size: 11.5, hold: .left)
            pen.line(a, b, c, color: pen.accent, width: 2)
            pen.angle(at: a, CGPoint(x: 158, y: top), b, radius: 13, color: pen.second)
            pen.angle(at: b, a, c, radius: 14, color: pen.accent)
            pen.angle(at: c, CGPoint(x: 158, y: foot), b, radius: 13, color: pen.second)
            pen.label("\\alpha", at: CGPoint(x: 71, y: 29), size: 12.5, color: pen.second)
            pen.label("\\theta", at: CGPoint(x: 49, y: 42), size: 12.5, color: pen.accent)
            pen.label("\\beta", at: CGPoint(x: 72, y: 56), size: 12.5, color: pen.second)
        }
    }

    // MARK: Triangles

    private func rightTriangle(with pen: FigurePen) {
        let a = CGPoint(x: 142, y: 8), b = CGPoint(x: 142, y: 68), c = CGPoint(x: 34, y: 68)
        pen.path([a, b, c], closed: true, fill: pen.wash, width: 1.9)
        pen.square(at: b, a, c, side: 9)
        pen.angle(at: c, b, a, radius: 24, color: pen.second)
        pen.label("\\alpha", at: CGPoint(x: 66, y: 60), size: 13, color: pen.second)
        pen.label("karşı", at: CGPoint(x: 147, y: 39), size: 10.5, hold: .left, words: true)
        pen.label("komşu", at: CGPoint(x: 92, y: 70), size: 10.5, hold: .top, words: true)
        pen.label("hipotenüs", at: CGPoint(x: 76, y: 29), size: 10.5, hold: .right, words: true)
    }

    private func exteriorAngle(with pen: FigurePen) {
        let a = CGPoint(x: 66, y: 8), b = CGPoint(x: 28, y: 72), c = CGPoint(x: 126, y: 72), out = CGPoint(x: 172, y: 72)
        pen.path([a, b, c], closed: true, fill: pen.wash, width: 1.9)
        pen.line(c, out, width: 1.9)
        pen.angle(at: a, b, c, radius: 14, color: pen.second)
        pen.angle(at: b, a, c, radius: 14, color: pen.second)
        pen.angle(at: c, a, out, radius: 14, color: pen.accent)
        pen.label("\\alpha", at: CGPoint(x: 68, y: 31), size: 12.5, color: pen.second)
        pen.label("\\beta", at: CGPoint(x: 51, y: 61), size: 12.5, color: pen.second)
        pen.label("x", at: CGPoint(x: 140, y: 52), size: 13, color: pen.accent)
    }

    private func pythagoras(with pen: FigurePen) {
        let a = CGPoint(x: 48, y: 6), b = CGPoint(x: 48, y: 68), c = CGPoint(x: 140, y: 68)
        pen.path([a, b, c], closed: true, fill: pen.wash, width: 1.9)
        pen.square(at: b, a, c, side: 9)
        pen.label("a", at: CGPoint(x: 42, y: 38), size: 13, hold: .right)
        pen.label("b", at: CGPoint(x: 94, y: 71), size: 13, hold: .top)
        pen.label("c", at: CGPoint(x: 100, y: 30), size: 13, hold: .left, color: pen.accent)
    }

    private func specialTriangles(with pen: FigurePen) {
        let a = CGPoint(x: 18, y: 6), b = CGPoint(x: 18, y: 66), c = CGPoint(x: 52.6, y: 66)
        pen.path([a, b, c], closed: true, fill: pen.wash, width: 1.8)
        pen.square(at: b, a, c, side: 7)
        pen.label("30°", at: CGPoint(x: 26, y: 29), size: 8, words: true)
        pen.label("60°", at: CGPoint(x: 42, y: 59), size: 8, hold: .right, words: true)
        pen.label("a", at: CGPoint(x: 35, y: 68), size: 11.5, hold: .top)
        pen.label("a\\sqrt{3}", at: CGPoint(x: 14, y: 36), size: 10, hold: .right)
        pen.label("2a", at: CGPoint(x: 40, y: 34), size: 11.5, hold: .left, color: pen.accent)
        let d = CGPoint(x: 108, y: 10), e = CGPoint(x: 108, y: 66), f = CGPoint(x: 164, y: 66)
        pen.path([d, e, f], closed: true, fill: pen.wash, width: 1.8)
        pen.square(at: e, d, f, side: 7)
        pen.label("45°", at: CGPoint(x: 119, y: 31), size: 8, words: true)
        pen.label("45°", at: CGPoint(x: 150, y: 60), size: 8, hold: .right, words: true)
        pen.label("a", at: CGPoint(x: 103, y: 38), size: 11.5, hold: .right)
        pen.label("a", at: CGPoint(x: 136, y: 68), size: 11.5, hold: .top)
        pen.label("a\\sqrt{2}", at: CGPoint(x: 141, y: 32), size: 11.5, hold: .left, color: pen.accent)
    }

    private func euclid(with pen: FigurePen) {
        // The right angle is over a half circle on the longest side, so the drawing is true.
        let b = CGPoint(x: 26, y: 66), c = CGPoint(x: 164, y: 66), h = CGPoint(x: 72, y: 66)
        let a = CGPoint(x: h.x, y: h.y - ((h.x - b.x) * (c.x - h.x)).squareRoot() * 0.9)
        pen.path([a, b, c], closed: true, fill: pen.wash, width: 1.9)
        pen.line(a, h, color: pen.accent, width: 1.7)
        pen.square(at: h, a, c, side: 7, color: pen.accent)
        pen.label("c", at: CGPoint(x: 43, y: 34), size: 12.5, hold: .right)
        pen.label("b", at: CGPoint(x: 122, y: 32), size: 12.5, hold: .left)
        pen.label("h", at: CGPoint(x: 77, y: 42), size: 12.5, hold: .left, color: pen.accent)
        pen.label("p", at: CGPoint(x: 49, y: 68), size: 12.5, hold: .top)
        pen.label("k", at: CGPoint(x: 118, y: 68), size: 12.5, hold: .top)
    }

    // MARK: Circle, turning, parabola

    private func circleAngles(with pen: FigurePen) {
        func on(_ center: CGPoint, _ angle: CGFloat) -> CGPoint { CGPoint(x: center.x + cos(angle * .pi / 180) * 34, y: center.y + sin(angle * .pi / 180) * 34) }
        let one = CGPoint(x: 48, y: 42), two = CGPoint(x: 142, y: 42)
        for center in [one, two] {
            pen.circle(center, 34, width: 1.8)
            pen.arc(center, 34, from: 35, to: 145, color: pen.second, width: 3)
        }
        pen.line(on(one, 35), one, on(one, 145), color: pen.accent, width: 1.8)
        pen.angle(at: one, on(one, 35), on(one, 145), radius: 11)
        pen.dot(one, 2)
        pen.label("\\alpha", at: CGPoint(x: one.x, y: one.y + 21), size: 12.5, color: pen.accent)
        pen.line(on(two, 35), on(two, 270), on(two, 145), color: pen.accent, width: 1.8)
        pen.angle(at: on(two, 270), on(two, 35), on(two, 145), radius: 17)
        pen.dot(two, 2)
        pen.label("\\frac{\\alpha}{2}", at: CGPoint(x: two.x, y: two.y + 18), size: 12.5, color: pen.accent)
    }

    private func rotation(with pen: FigurePen) {
        let origin = CGPoint(x: 95, y: 44)
        pen.arrow(CGPoint(x: 30, y: origin.y), CGPoint(x: 160, y: origin.y), width: 1.4, head: 6)
        pen.arrow(CGPoint(x: origin.x, y: 82), CGPoint(x: origin.x, y: 2), width: 1.4, head: 6)
        let start = CGPoint(x: origin.x + 38, y: origin.y - 14), turned = CGPoint(x: origin.x - 14, y: origin.y - 38)
        pen.line(origin, start, color: pen.accent, width: 1.7)
        pen.line(origin, turned, color: pen.second, width: 1.7)
        pen.angle(at: origin, start, turned, radius: 15, color: pen.accent)
        pen.dot(start, 3, color: pen.accent)
        pen.dot(turned, 3, color: pen.second)
        pen.label("(x,y)", at: CGPoint(x: start.x + 5, y: start.y - 5), size: 11, hold: .left, color: pen.accent)
        pen.label("(-y,x)", at: CGPoint(x: turned.x - 5, y: turned.y + 3), size: 11, hold: .right, color: pen.second)
    }

    private func parabola(with pen: FigurePen) {
        let top = CGPoint(x: 100, y: 66)
        pen.arrow(CGPoint(x: 34, y: 76), CGPoint(x: 166, y: 76), width: 1.4, head: 6)
        pen.arrow(CGPoint(x: 62, y: 82), CGPoint(x: 62, y: 2), width: 1.4, head: 6)
        pen.path(stride(from: -36 as CGFloat, through: 36, by: 3).map { CGPoint(x: top.x + $0, y: top.y - $0 * $0 / 22) }, color: pen.accent, width: 2.2)
        pen.line(CGPoint(x: top.x, y: 4), CGPoint(x: top.x, y: 76), color: pen.second, width: 1.2, dash: [4, 3])
        pen.dot(top, 3, color: pen.second)
        pen.label("T(r,k)", at: CGPoint(x: top.x + 7, y: top.y - 2), size: 11, hold: .left, color: pen.second)
        pen.label("x=r", at: CGPoint(x: top.x + 4, y: 8), size: 10.5, hold: .left, color: pen.second)
    }
}
