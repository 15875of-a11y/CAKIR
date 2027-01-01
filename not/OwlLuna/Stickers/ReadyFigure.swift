import UIKit

/// The figures of geometry, physics, chemistry and logic that are slow to draw well by hand.
enum ReadyFigure: String, CaseIterable, Sendable {
    case triangle, rightTriangle, equilateral, square, rectangle, parallelogram, rhombus, trapezoid, hexagon, circle
    case cube, prism, cylinder, cone, sphere, pyramid
    case venn2, venn3
    case benzene, cyclohexane, atom, beaker, flask, testTube
    case incline, spring, pulley, resistor, battery, bulb, convexLens, concaveLens

    enum Family: CaseIterable, Identifiable {
        case plane, solids, sets, chemistry, physics
        var id: Self { self }

        var displayName: String {
            switch self {
            case .plane: String(localized: "Plane Figures")
            case .solids: String(localized: "Solids")
            case .sets: String(localized: "Sets")
            case .chemistry: String(localized: "Chemistry")
            case .physics: String(localized: "Physics")
            }
        }

        var figures: [ReadyFigure] { ReadyFigure.allCases.filter { $0.family == self } }
    }

    var family: Family {
        switch self {
        case .triangle, .rightTriangle, .equilateral, .square, .rectangle, .parallelogram, .rhombus, .trapezoid, .hexagon, .circle: .plane
        case .cube, .prism, .cylinder, .cone, .sphere, .pyramid: .solids
        case .venn2, .venn3: .sets
        case .benzene, .cyclohexane, .atom, .beaker, .flask, .testTube: .chemistry
        case .incline, .spring, .pulley, .resistor, .battery, .bulb, .convexLens, .concaveLens: .physics
        }
    }

    var displayName: String {
        switch self {
        case .triangle: String(localized: "Triangle")
        case .rightTriangle: String(localized: "Right Triangle")
        case .equilateral: String(localized: "Equilateral Triangle")
        case .square: String(localized: "Square")
        case .rectangle: String(localized: "Rectangle")
        case .parallelogram: String(localized: "Parallelogram")
        case .rhombus: String(localized: "Rhombus")
        case .trapezoid: String(localized: "Trapezium")
        case .hexagon: String(localized: "Regular Hexagon")
        case .circle: String(localized: "Circle and Radius")
        case .cube: String(localized: "Cube")
        case .prism: String(localized: "Rectangular Prism")
        case .cylinder: String(localized: "Cylinder")
        case .cone: String(localized: "Cone")
        case .sphere: String(localized: "Sphere")
        case .pyramid: String(localized: "Square Pyramid")
        case .venn2: String(localized: "Venn Diagram, 2 Sets")
        case .venn3: String(localized: "Venn Diagram, 3 Sets")
        case .benzene: String(localized: "Benzene Ring")
        case .cyclohexane: String(localized: "Six-Carbon Ring")
        case .atom: String(localized: "Atom and Shells")
        case .beaker: String(localized: "Beaker")
        case .flask: String(localized: "Flask")
        case .testTube: String(localized: "Test Tube")
        case .incline: String(localized: "Inclined Plane")
        case .spring: String(localized: "Spring and Weight")
        case .pulley: String(localized: "Pulley")
        case .resistor: String(localized: "Resistor")
        case .battery: String(localized: "Battery")
        case .bulb: String(localized: "Bulb")
        case .convexLens: String(localized: "Converging Lens")
        case .concaveLens: String(localized: "Diverging Lens")
        }
    }

    var size: CGSize {
        switch self {
        case .square, .hexagon, .circle, .cube, .sphere, .benzene, .cyclohexane, .atom: CGSize(width: 140, height: 140)
        case .rhombus: CGSize(width: 180, height: 130)
        case .triangle, .equilateral, .rightTriangle, .cone, .pyramid: CGSize(width: 160, height: 140)
        case .rectangle, .parallelogram, .trapezoid, .prism: CGSize(width: 190, height: 120)
        case .cylinder: CGSize(width: 110, height: 150)
        case .venn2: CGSize(width: 220, height: 140)
        case .venn3: CGSize(width: 200, height: 190)
        case .beaker, .flask: CGSize(width: 110, height: 130)
        case .testTube: CGSize(width: 46, height: 140)
        case .incline: CGSize(width: 200, height: 120)
        case .spring: CGSize(width: 90, height: 170)
        case .pulley: CGSize(width: 120, height: 180)
        case .resistor, .battery, .bulb: CGSize(width: 130, height: 50)
        case .convexLens, .concaveLens: CGSize(width: 240, height: 130)
        }
    }

    func draw(with pen: FigurePen) {
        switch family {
        case .plane: plane(with: pen)
        case .solids: solid(with: pen)
        case .sets: venn(with: pen)
        case .chemistry: chemistry(with: pen)
        case .physics: physics(with: pen)
        }
    }

    // MARK: Plane figures

    private func plane(with pen: FigurePen) {
        switch self {
        case .triangle:
            let a = CGPoint(x: 62, y: 20), b = CGPoint(x: 16, y: 118), c = CGPoint(x: 146, y: 118)
            pen.path([a, b, c], closed: true, fill: pen.wash, width: 2)
            named(["A", "B", "C"], [a, b, c], with: pen)
        case .equilateral:
            let a = CGPoint(x: 80, y: 20), b = CGPoint(x: 23, y: 119), c = CGPoint(x: 137, y: 119)
            pen.path([a, b, c], closed: true, fill: pen.wash, width: 2)
            named(["A", "B", "C"], [a, b, c], with: pen)
            for (one, other) in [(a, b), (b, c), (c, a)] { tick(one, other, with: pen) }
        case .rightTriangle:
            let a = CGPoint(x: 20, y: 20), b = CGPoint(x: 20, y: 118), c = CGPoint(x: 146, y: 118)
            pen.path([a, b, c], closed: true, fill: pen.wash, width: 2)
            pen.square(at: b, a, c, side: 12)
            named(["A", "B", "C"], [a, b, c], with: pen)
        case .square:
            let corners = [CGPoint(x: 20, y: 20), CGPoint(x: 120, y: 20), CGPoint(x: 120, y: 120), CGPoint(x: 20, y: 120)]
            pen.path(corners, closed: true, fill: pen.wash, width: 2)
            pen.square(at: corners[3], corners[0], corners[2], side: 11)
            for index in 0..<4 { tick(corners[index], corners[(index + 1) % 4], with: pen) }
        case .rectangle:
            let corners = [CGPoint(x: 15, y: 18), CGPoint(x: 175, y: 18), CGPoint(x: 175, y: 102), CGPoint(x: 15, y: 102)]
            pen.path(corners, closed: true, fill: pen.wash, width: 2)
            pen.square(at: corners[3], corners[0], corners[2], side: 11)
        case .parallelogram:
            let corners = [CGPoint(x: 52, y: 20), CGPoint(x: 178, y: 20), CGPoint(x: 138, y: 100), CGPoint(x: 12, y: 100)]
            pen.path(corners, closed: true, fill: pen.wash, width: 2)
            pen.line(corners[0], CGPoint(x: 52, y: 100), color: pen.accent, width: 1.3, dash: [4, 3])
            pen.square(at: CGPoint(x: 52, y: 100), corners[0], corners[2], side: 8, color: pen.accent)
        case .rhombus:
            let corners = [CGPoint(x: 90, y: 12), CGPoint(x: 168, y: 65), CGPoint(x: 90, y: 118), CGPoint(x: 12, y: 65)]
            pen.path(corners, closed: true, fill: pen.wash, width: 2)
            pen.line(corners[0], corners[2], color: pen.accent, width: 1.3, dash: [4, 3])
            pen.line(corners[1], corners[3], color: pen.accent, width: 1.3, dash: [4, 3])
            pen.square(at: CGPoint(x: 90, y: 65), corners[0], corners[1], side: 8, color: pen.accent)
        case .trapezoid:
            let corners = [CGPoint(x: 55, y: 20), CGPoint(x: 135, y: 20), CGPoint(x: 176, y: 100), CGPoint(x: 14, y: 100)]
            pen.path(corners, closed: true, fill: pen.wash, width: 2)
            pen.line(corners[0], CGPoint(x: 55, y: 100), color: pen.accent, width: 1.3, dash: [4, 3])
            pen.square(at: CGPoint(x: 55, y: 100), corners[0], corners[2], side: 8, color: pen.accent)
        case .hexagon:
            pen.path(Self.ring(CGPoint(x: 70, y: 70), 58, from: 0), closed: true, fill: pen.wash, width: 2)
            pen.dot(CGPoint(x: 70, y: 70), 2.2)
        default:
            let center = CGPoint(x: 70, y: 70)
            pen.circle(center, 58, fill: pen.wash, width: 2)
            pen.line(center, CGPoint(x: 128, y: 70), color: pen.accent, width: 1.6)
            pen.dot(center)
            pen.label("O", at: CGPoint(x: 62, y: 62), size: 12)
            pen.label("r", at: CGPoint(x: 99, y: 61), size: 13, color: pen.accent)
        }
    }

    /// Names a figure's corners just outside them.
    private func named(_ names: [String], _ corners: [CGPoint], with pen: FigurePen) {
        let middle = CGPoint(x: corners.map(\.x).reduce(0, +) / CGFloat(corners.count), y: corners.map(\.y).reduce(0, +) / CGFloat(corners.count))
        for (name, corner) in zip(names, corners) {
            let length = max(hypot(corner.x - middle.x, corner.y - middle.y), 1)
            pen.label(name, at: CGPoint(x: corner.x + (corner.x - middle.x) / length * 11, y: corner.y + (corner.y - middle.y) / length * 11), size: 12)
        }
    }

    /// The short line across a side that says it is as long as the others marked so.
    private func tick(_ one: CGPoint, _ other: CGPoint, with pen: FigurePen) {
        let middle = CGPoint(x: (one.x + other.x) / 2, y: (one.y + other.y) / 2), angle = atan2(other.y - one.y, other.x - one.x) + .pi / 2
        pen.line(CGPoint(x: middle.x + cos(angle) * 5, y: middle.y + sin(angle) * 5), CGPoint(x: middle.x - cos(angle) * 5, y: middle.y - sin(angle) * 5), width: 1.4)
    }

    private static func ring(_ center: CGPoint, _ radius: CGFloat, from start: CGFloat) -> [CGPoint] {
        (0..<6).map { corner in
            let angle = (start + CGFloat(corner) * 60) * .pi / 180
            return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        }
    }

    // MARK: Solids

    private func solid(with pen: FigurePen) {
        switch self {
        case .cube: box(CGRect(x: 12, y: 44, width: 84, height: 84), depth: CGVector(dx: 32, dy: -32), with: pen)
        case .prism: box(CGRect(x: 10, y: 40, width: 130, height: 70), depth: CGVector(dx: 38, dy: -30), with: pen)
        case .cylinder:
            let top = CGPoint(x: 55, y: 22), foot = CGPoint(x: 55, y: 128), radius: CGFloat = 43
            pen.ctx.setFillColor(pen.wash.cgColor)
            pen.ctx.fill(CGRect(x: 12, y: 22, width: 86, height: 106))
            pen.arc(foot, radius, from: 180, to: 360, flat: 0.3, color: pen.faint, width: 1.5, dash: [4, 3])
            pen.arc(foot, radius, from: 0, to: 180, flat: 0.3, width: 2)
            pen.ellipse(CGRect(x: 12, y: 22 - radius * 0.3, width: 86, height: radius * 0.6), width: 2)
            pen.line(CGPoint(x: 12, y: top.y), CGPoint(x: 12, y: foot.y), width: 2)
            pen.line(CGPoint(x: 98, y: top.y), CGPoint(x: 98, y: foot.y), width: 2)
        case .cone:
            let top = CGPoint(x: 80, y: 10), foot = CGPoint(x: 80, y: 116)
            pen.path([top, CGPoint(x: 20, y: 116), CGPoint(x: 140, y: 116)], fill: pen.wash, color: .clear, width: 0.1)
            pen.arc(foot, 60, from: 180, to: 360, flat: 0.27, color: pen.faint, width: 1.5, dash: [4, 3])
            pen.arc(foot, 60, from: 0, to: 180, flat: 0.27, width: 2)
            pen.path([CGPoint(x: 20, y: 116), top, CGPoint(x: 140, y: 116)], width: 2)
            pen.line(top, foot, CGPoint(x: 140, y: 116), color: pen.accent, width: 1.3, dash: [4, 3])
            pen.square(at: foot, top, CGPoint(x: 140, y: 116), side: 8, color: pen.accent)
        case .sphere:
            let center = CGPoint(x: 70, y: 70)
            pen.circle(center, 58, fill: pen.wash, width: 2)
            pen.arc(center, 58, from: 180, to: 360, flat: 0.28, color: pen.faint, width: 1.5, dash: [4, 3])
            pen.arc(center, 58, from: 0, to: 180, flat: 0.28, width: 1.5)
            pen.line(center, CGPoint(x: 128, y: 70), color: pen.accent, width: 1.3, dash: [4, 3])
            pen.dot(center, 2.2)
        default:
            let top = CGPoint(x: 80, y: 10)
            let base = [CGPoint(x: 14, y: 128), CGPoint(x: 104, y: 128), CGPoint(x: 146, y: 94), CGPoint(x: 56, y: 94)]
            pen.path([top, base[0], base[1], base[2]], closed: true, fill: pen.wash, width: 2)
            pen.line(top, base[1], width: 2)
            pen.path([base[0], base[3], base[2]], color: pen.faint, width: 1.5, dash: [4, 3])
            pen.line(top, base[3], color: pen.faint, width: 1.5, dash: [4, 3])
            pen.line(top, CGPoint(x: 80, y: 111), color: pen.accent, width: 1.3, dash: [4, 3])
        }
    }

    /// A box seen from its front, with its hidden edges dashed.
    private func box(_ front: CGRect, depth: CGVector, with pen: FigurePen) {
        func back(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x + depth.dx, y: point.y + depth.dy) }
        let corners = [CGPoint(x: front.minX, y: front.minY), CGPoint(x: front.maxX, y: front.minY), CGPoint(x: front.maxX, y: front.maxY), CGPoint(x: front.minX, y: front.maxY)]
        pen.path(corners, closed: true, fill: pen.wash, width: 2)
        pen.path([corners[0], back(corners[0]), back(corners[1]), back(corners[2]), corners[2]], width: 2)
        pen.line(corners[1], back(corners[1]), width: 2)
        for end in [corners[3], back(corners[0]), back(corners[2])] { pen.line(back(corners[3]), end, color: pen.faint, width: 1.5, dash: [4, 3]) }
    }

    // MARK: Sets

    private func venn(with pen: FigurePen) {
        pen.shape(CGPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2), cornerWidth: 6, cornerHeight: 6, transform: nil), width: 1.4)
        pen.label("E", at: CGPoint(x: size.width - 12, y: 14), size: 13)
        if self == .venn2 {
            pen.circle(CGPoint(x: 82, y: 74), 50, fill: pen.wash, width: 2)
            pen.circle(CGPoint(x: 138, y: 74), 50, fill: pen.wash, width: 2)
            pen.label("A", at: CGPoint(x: 44, y: 22), size: 14)
            pen.label("B", at: CGPoint(x: 176, y: 22), size: 14)
        } else {
            pen.circle(CGPoint(x: 74, y: 76), 46, fill: pen.wash, width: 2)
            pen.circle(CGPoint(x: 126, y: 76), 46, fill: pen.wash, width: 2)
            pen.circle(CGPoint(x: 100, y: 122), 46, fill: pen.wash, width: 2)
            pen.label("A", at: CGPoint(x: 32, y: 32), size: 14)
            pen.label("B", at: CGPoint(x: 168, y: 32), size: 14)
            pen.label("C", at: CGPoint(x: 148, y: 166), size: 14)
        }
    }

    // MARK: Chemistry

    private func chemistry(with pen: FigurePen) {
        switch self {
        case .benzene, .cyclohexane:
            let center = CGPoint(x: 70, y: 70)
            pen.path(Self.ring(center, 52, from: 90), closed: true, width: 2.4)
            if self == .benzene { pen.circle(center, 31, width: 2.2) }
        case .atom:
            let center = CGPoint(x: 70, y: 70)
            for (radius, count) in [(30, 2), (47, 8), (64, 1)] as [(CGFloat, Int)] {
                pen.circle(center, radius, width: 1.3)
                for electron in 0..<count {
                    let angle = (CGFloat(electron) / CGFloat(count) * 360 - 90) * .pi / 180
                    pen.dot(CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius), 3.2, color: pen.accent)
                }
            }
            pen.circle(center, 15, fill: pen.second.withAlphaComponent(0.25), color: pen.second, width: 1.6)
            pen.label("+", at: center, size: 14, color: pen.second)
        case .beaker:
            pen.ctx.setFillColor(pen.accent.withAlphaComponent(0.2).cgColor)
            pen.ctx.fill(CGRect(x: 17, y: 62, width: 76, height: 58))
            pen.line(CGPoint(x: 17, y: 62), CGPoint(x: 93, y: 62), color: pen.accent, width: 1.5)
            pen.path([CGPoint(x: 9, y: 10), CGPoint(x: 17, y: 20), CGPoint(x: 17, y: 114), CGPoint(x: 23, y: 120), CGPoint(x: 87, y: 120), CGPoint(x: 93, y: 114),
                      CGPoint(x: 93, y: 10)], width: 2)
            for y in [44, 62, 80, 98] as [CGFloat] { pen.line(CGPoint(x: 78, y: y), CGPoint(x: 93, y: y), width: 1.1) }
        case .flask:
            pen.path([CGPoint(x: 34, y: 76), CGPoint(x: 76, y: 76), CGPoint(x: 100, y: 120), CGPoint(x: 10, y: 120)], closed: true,
                     fill: pen.accent.withAlphaComponent(0.2), color: .clear, width: 0.1)
            pen.line(CGPoint(x: 34, y: 76), CGPoint(x: 76, y: 76), color: pen.accent, width: 1.5)
            pen.path([CGPoint(x: 44, y: 10), CGPoint(x: 44, y: 54), CGPoint(x: 10, y: 114), CGPoint(x: 14, y: 121), CGPoint(x: 96, y: 121), CGPoint(x: 100, y: 114),
                      CGPoint(x: 66, y: 54), CGPoint(x: 66, y: 10)], width: 2)
            pen.line(CGPoint(x: 38, y: 10), CGPoint(x: 72, y: 10), width: 2)
        default:
            let glass = CGMutablePath()
            glass.move(to: CGPoint(x: 9, y: 8))
            glass.addLine(to: CGPoint(x: 9, y: 117))
            glass.addArc(center: CGPoint(x: 23, y: 117), radius: 14, startAngle: .pi, endAngle: 0, clockwise: true)
            glass.addLine(to: CGPoint(x: 37, y: 8))
            pen.ctx.saveGState()
            pen.ctx.addPath(glass)
            pen.ctx.clip()
            pen.ctx.setFillColor(pen.accent.withAlphaComponent(0.2).cgColor)
            pen.ctx.fill(CGRect(x: 0, y: 64, width: 46, height: 76))
            pen.ctx.restoreGState()
            pen.line(CGPoint(x: 9, y: 64), CGPoint(x: 37, y: 64), color: pen.accent, width: 1.5)
            pen.shape(glass, width: 2)
            pen.line(CGPoint(x: 4, y: 8), CGPoint(x: 42, y: 8), width: 2)
        }
    }

    // MARK: Physics

    private func physics(with pen: FigurePen) {
        switch self {
        case .incline: incline(with: pen)
        case .spring:
            pen.line(CGPoint(x: 15, y: 8), CGPoint(x: 75, y: 8), width: 2.4)
            for x in stride(from: 20 as CGFloat, through: 74, by: 9) { pen.line(CGPoint(x: x, y: 8), CGPoint(x: x + 5, y: 2), width: 1.1) }
            var coil = [CGPoint(x: 45, y: 8), CGPoint(x: 45, y: 20)]
            for turn in 0..<9 { coil.append(CGPoint(x: turn.isMultiple(of: 2) ? 57 : 33, y: 25 + CGFloat(turn) * 9)) }
            coil += [CGPoint(x: 45, y: 102), CGPoint(x: 45, y: 116)]
            pen.path(coil, width: 1.9)
            pen.path(Self.rectangle(CGRect(x: 24, y: 116, width: 42, height: 36)), closed: true, fill: pen.wash, width: 2)
            pen.label("m", at: CGPoint(x: 45, y: 134), size: 14)
        case .pulley:
            pen.line(CGPoint(x: 30, y: 8), CGPoint(x: 90, y: 8), width: 2.4)
            for x in stride(from: 35 as CGFloat, through: 88, by: 9) { pen.line(CGPoint(x: x, y: 8), CGPoint(x: x + 5, y: 2), width: 1.1) }
            pen.line(CGPoint(x: 60, y: 8), CGPoint(x: 60, y: 44), width: 1.8)
            pen.circle(CGPoint(x: 60, y: 44), 26, fill: pen.wash, width: 2)
            pen.dot(CGPoint(x: 60, y: 44), 3)
            pen.line(CGPoint(x: 34, y: 44), CGPoint(x: 34, y: 130), width: 1.8)
            pen.line(CGPoint(x: 86, y: 44), CGPoint(x: 86, y: 106), width: 1.8)
            pen.path(Self.rectangle(CGRect(x: 14, y: 130, width: 40, height: 40)), closed: true, fill: pen.wash, width: 2)
            pen.path(Self.rectangle(CGRect(x: 71, y: 106, width: 30, height: 30)), closed: true, fill: pen.wash, width: 2)
            pen.label("m_{1}", at: CGPoint(x: 34, y: 150), size: 13)
            pen.label("m_{2}", at: CGPoint(x: 86, y: 121), size: 12)
        case .resistor:
            pen.path([CGPoint(x: 6, y: 30), CGPoint(x: 32, y: 30), CGPoint(x: 38, y: 19), CGPoint(x: 49, y: 41), CGPoint(x: 60, y: 19), CGPoint(x: 71, y: 41),
                      CGPoint(x: 82, y: 19), CGPoint(x: 93, y: 41), CGPoint(x: 98, y: 30), CGPoint(x: 124, y: 30)], width: 2)
            pen.label("R", at: CGPoint(x: 65, y: 8), size: 13)
        case .battery:
            pen.line(CGPoint(x: 6, y: 28), CGPoint(x: 59, y: 28), width: 2)
            pen.line(CGPoint(x: 71, y: 28), CGPoint(x: 124, y: 28), width: 2)
            pen.line(CGPoint(x: 59, y: 10), CGPoint(x: 59, y: 46), width: 2)
            pen.line(CGPoint(x: 71, y: 19), CGPoint(x: 71, y: 37), width: 4)
            pen.label("+", at: CGPoint(x: 47, y: 15), size: 13)
            pen.label("-", at: CGPoint(x: 83, y: 15), size: 13)
        case .bulb:
            let center = CGPoint(x: 65, y: 25), reach = 17 * cos(CGFloat.pi / 4)
            pen.line(CGPoint(x: 6, y: 25), CGPoint(x: 48, y: 25), width: 2)
            pen.line(CGPoint(x: 82, y: 25), CGPoint(x: 124, y: 25), width: 2)
            pen.circle(center, 17, fill: pen.wash, width: 2)
            for side in [-1, 1] as [CGFloat] {
                pen.line(CGPoint(x: center.x - reach, y: center.y - reach * side), CGPoint(x: center.x + reach, y: center.y + reach * side), width: 1.8)
            }
        default: lens(converging: self == .convexLens, with: pen)
        }
    }

    private func incline(with pen: FigurePen) {
        let foot = CGPoint(x: 12, y: 106), heel = CGPoint(x: 188, y: 106), top = CGPoint(x: 188, y: 22)
        pen.path([foot, heel, top], closed: true, fill: pen.wash, width: 2)
        pen.square(at: heel, foot, top, side: 9)
        pen.angle(at: foot, heel, top, radius: 34)
        pen.label("\\alpha", at: CGPoint(x: 57, y: 96), size: 14, color: pen.accent)
        // The block stands on the slope, half way up.
        let slope = atan2(top.y - foot.y, top.x - foot.x)
        let along = CGVector(dx: cos(slope), dy: sin(slope)), out = CGVector(dx: sin(slope), dy: -cos(slope))
        let start = CGPoint(x: foot.x + along.dx * 88, y: foot.y + along.dy * 88)
        func at(_ a: CGFloat, _ b: CGFloat) -> CGPoint { CGPoint(x: start.x + along.dx * a + out.dx * b, y: start.y + along.dy * a + out.dy * b) }
        pen.path([at(0, 0), at(40, 0), at(40, 26), at(0, 26)], closed: true, fill: pen.accent.withAlphaComponent(0.25), width: 2)
        pen.label("m", at: at(20, 13), size: 14)
    }

    private func lens(converging: Bool, with pen: FigurePen) {
        let middle = CGPoint(x: 120, y: 65)
        pen.line(CGPoint(x: 6, y: 65), CGPoint(x: 234, y: 65), width: 1.3)
        let glass = CGMutablePath()
        if converging {
            glass.move(to: CGPoint(x: middle.x, y: 10))
            glass.addQuadCurve(to: CGPoint(x: middle.x, y: 120), control: CGPoint(x: middle.x + 26, y: 65))
            glass.addQuadCurve(to: CGPoint(x: middle.x, y: 10), control: CGPoint(x: middle.x - 26, y: 65))
        } else {
            glass.move(to: CGPoint(x: middle.x - 14, y: 10))
            glass.addLine(to: CGPoint(x: middle.x + 14, y: 10))
            glass.addQuadCurve(to: CGPoint(x: middle.x + 14, y: 120), control: CGPoint(x: middle.x - 6, y: 65))
            glass.addLine(to: CGPoint(x: middle.x - 14, y: 120))
            glass.addQuadCurve(to: CGPoint(x: middle.x - 14, y: 10), control: CGPoint(x: middle.x + 6, y: 65))
            glass.closeSubpath()
        }
        pen.shape(glass, fill: pen.accent.withAlphaComponent(0.2), color: pen.accent, width: 2)
        for (name, x) in [("2F", 20), ("F", 70), ("F", 170), ("2F", 220)] as [(String, CGFloat)] {
            pen.dot(CGPoint(x: x, y: 65), 2.4)
            pen.label(name, at: CGPoint(x: x, y: 71), size: 11, hold: .top)
        }
    }

    private static func rectangle(_ rect: CGRect) -> [CGPoint] {
        [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)]
    }
}
