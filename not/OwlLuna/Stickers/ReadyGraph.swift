import UIKit

/// Axes with nothing drawn on them yet, and the circle and lines that go with them.
enum ReadyGraph: String, CaseIterable, Sendable {
    case axes, axesGrid, quadrant, quadrantGrid, trigAxes, unitCircle, numberLine, plainLine
    case positionTime, velocityTime, accelerationTime, forcePosition, signTable, signTable2, signTable3

    static let axesShelf: [ReadyGraph] = [.axes, .axesGrid, .quadrant, .quadrantGrid, .trigAxes, .unitCircle, .numberLine, .plainLine,
                                          .positionTime, .velocityTime, .accelerationTime, .forcePosition]
    static let signShelf: [ReadyGraph] = [.signTable, .signTable2, .signTable3]

    /// The functions drawn most, ready to place.
    static let functions = ["x", "x^2", "-x^2", "x^3", "|x|", "√x", "1/x", "2^x", "log2(x)", "sinx", "cosx", "tanx"].compactMap { FunctionPlot(formula: $0) }

    var displayName: String {
        switch self {
        case .axes: String(localized: "Coordinate Axes")
        case .axesGrid: String(localized: "Coordinate Axes on a Grid")
        case .quadrant: String(localized: "First Quadrant")
        case .quadrantGrid: String(localized: "First Quadrant on a Grid")
        case .trigAxes: String(localized: "Trigonometry Axes")
        case .unitCircle: String(localized: "Unit Circle")
        case .numberLine: String(localized: "Number Line")
        case .plainLine: String(localized: "Number Line without Numbers")
        case .positionTime: String(localized: "Position–Time Axes")
        case .velocityTime: String(localized: "Velocity–Time Axes")
        case .accelerationTime: String(localized: "Acceleration–Time Axes")
        case .forcePosition: String(localized: "Force–Position Axes")
        case .signTable: String(localized: "Sign Table, 1 Root")
        case .signTable2: String(localized: "Sign Table, 2 Roots")
        case .signTable3: String(localized: "Sign Table, 3 Roots")
        }
    }

    var size: CGSize {
        switch self {
        case .axes, .axesGrid, .unitCircle: CGSize(width: 260, height: 260)
        case .quadrant, .quadrantGrid: CGSize(width: 230, height: 210)
        case .trigAxes: CGSize(width: 340, height: 180)
        case .numberLine: CGSize(width: 340, height: 48)
        case .plainLine: CGSize(width: 340, height: 30)
        case .positionTime, .velocityTime, .accelerationTime, .forcePosition: CGSize(width: 230, height: 180)
        case .signTable, .signTable2, .signTable3: CGSize(width: 300, height: 76)
        }
    }

    func draw(with pen: FigurePen) {
        switch self {
        case .axes: Self.cross(CGPoint(x: 130, y: 130), in: CGRect(x: 8, y: 8, width: 244, height: 244), with: pen)
        case .axesGrid:
            Self.grid(CGRect(x: 20, y: 20, width: 220, height: 220), step: 20, with: pen)
            Self.cross(CGPoint(x: 130, y: 130), in: CGRect(x: 8, y: 8, width: 244, height: 244), with: pen)
            for step in -5...5 where step != 0 {
                let along = CGFloat(step) * 20
                pen.label("\(step)", at: CGPoint(x: 130 + along, y: 141), size: 8.5, color: pen.faint.withAlphaComponent(0.95))
                pen.label("\(step)", at: CGPoint(x: 125, y: 130 - along), size: 8.5, hold: .right, color: pen.faint.withAlphaComponent(0.95))
            }
        case .quadrant: Self.corner(x: "x", y: "y", in: size, with: pen)
        case .quadrantGrid:
            Self.grid(CGRect(x: 30, y: 24, width: 180, height: 160), step: 20, with: pen)
            Self.corner(x: "x", y: "y", in: size, with: pen)
        case .trigAxes: trigAxes(with: pen)
        case .unitCircle: unitCircle(with: pen)
        case .numberLine, .plainLine: numberLine(numbered: self == .numberLine, with: pen)
        case .positionTime: Self.corner(x: "t", y: "x", in: size, with: pen)
        case .velocityTime: Self.corner(x: "t", y: "v", in: size, with: pen)
        case .accelerationTime: Self.corner(x: "t", y: "a", in: size, with: pen)
        case .forcePosition: Self.corner(x: "x", y: "F", in: size, with: pen)
        case .signTable: Self.signs(roots: ["x_{1}"], with: pen)
        case .signTable2: Self.signs(roots: ["x_{1}", "x_{2}"], with: pen)
        case .signTable3: Self.signs(roots: ["x_{1}", "x_{2}", "x_{3}"], with: pen)
        }
    }

    // MARK: Parts

    static func grid(_ rect: CGRect, step: CGFloat, with pen: FigurePen) {
        for x in stride(from: rect.minX, through: rect.maxX + 0.01, by: step) {
            pen.line(CGPoint(x: x, y: rect.minY), CGPoint(x: x, y: rect.maxY), color: pen.faint, width: 0.7)
        }
        for y in stride(from: rect.minY, through: rect.maxY + 0.01, by: step) {
            pen.line(CGPoint(x: rect.minX, y: y), CGPoint(x: rect.maxX, y: y), color: pen.faint, width: 0.7)
        }
    }

    /// Both axes, whole, with their arrows and names.
    static func cross(_ origin: CGPoint, in rect: CGRect, with pen: FigurePen) {
        pen.arrow(CGPoint(x: rect.minX, y: origin.y), CGPoint(x: rect.maxX, y: origin.y))
        pen.arrow(CGPoint(x: origin.x, y: rect.maxY), CGPoint(x: origin.x, y: rect.minY))
        pen.label("x", at: CGPoint(x: rect.maxX - 2, y: origin.y - 12), size: 13, hold: .right)
        pen.label("y", at: CGPoint(x: origin.x + 9, y: rect.minY + 6), size: 13, hold: .left)
        pen.label("O", at: CGPoint(x: origin.x - 5, y: origin.y + 9), size: 10, hold: .right)
    }

    /// The axes of a graph with nothing below zero.
    private static func corner(x: String, y: String, in size: CGSize, with pen: FigurePen) {
        let origin = CGPoint(x: 30, y: size.height - 26)
        pen.arrow(CGPoint(x: origin.x - 8, y: origin.y), CGPoint(x: size.width - 6, y: origin.y))
        pen.arrow(CGPoint(x: origin.x, y: origin.y + 8), CGPoint(x: origin.x, y: 6))
        pen.label(x, at: CGPoint(x: size.width - 9, y: origin.y + 13), size: 13)
        pen.label(y, at: CGPoint(x: origin.x - 9, y: 13), size: 13, hold: .right)
        pen.label("0", at: CGPoint(x: origin.x - 6, y: origin.y + 11), size: 10, hold: .right)
    }

    private func trigAxes(with pen: FigurePen) {
        let origin = CGPoint(x: 34, y: 90), quarter: CGFloat = 66, one: CGFloat = 54
        for height in [one, -one] {
            pen.line(CGPoint(x: origin.x, y: origin.y - height), CGPoint(x: origin.x + quarter * 4, y: origin.y - height), color: pen.faint, width: 0.9, dash: [4, 4])
        }
        pen.arrow(CGPoint(x: origin.x - 12, y: origin.y), CGPoint(x: size.width - 6, y: origin.y))
        pen.arrow(CGPoint(x: origin.x, y: size.height - 6), CGPoint(x: origin.x, y: 6))
        for (step, mark) in ["\\frac{\\pi}{2}", "\\pi", "\\frac{3\\pi}{2}", "2\\pi"].enumerated() {
            let x = origin.x + quarter * CGFloat(step + 1)
            pen.line(CGPoint(x: x, y: origin.y - 4), CGPoint(x: x, y: origin.y + 4), width: 1.3)
            pen.label(mark, at: CGPoint(x: x, y: origin.y + 8), size: 12, hold: .top)
        }
        pen.label("1", at: CGPoint(x: origin.x - 7, y: origin.y - one), size: 11, hold: .right)
        pen.label("-1", at: CGPoint(x: origin.x - 7, y: origin.y + one), size: 11, hold: .right)
        pen.label("x", at: CGPoint(x: size.width - 10, y: origin.y - 12), size: 13)
        pen.label("y", at: CGPoint(x: origin.x + 9, y: 13), size: 13, hold: .left)
    }

    private func unitCircle(with pen: FigurePen) {
        let center = CGPoint(x: 130, y: 130), radius: CGFloat = 84
        for angle in [30, 45, 60, 120, 135, 150, 210, 225, 240, 300, 315, 330] as [CGFloat] {
            let way = CGVector(dx: cos(angle * .pi / 180), dy: -sin(angle * .pi / 180))
            pen.line(center, CGPoint(x: center.x + way.dx * radius, y: center.y + way.dy * radius), color: pen.faint, width: 0.7)
            pen.dot(CGPoint(x: center.x + way.dx * radius, y: center.y + way.dy * radius), 1.9, color: pen.accent)
            pen.label("\(Int(angle))°", at: CGPoint(x: center.x + way.dx * (radius + 14), y: center.y + way.dy * (radius + 12)), size: 8.5, words: true)
        }
        pen.arrow(CGPoint(x: 8, y: 130), CGPoint(x: 252, y: 130))
        pen.arrow(CGPoint(x: 130, y: 252), CGPoint(x: 130, y: 8))
        pen.circle(center, radius, color: pen.accent, width: 1.8)
        pen.label("\\cos", at: CGPoint(x: 252, y: 141), size: 11, hold: .right)
        pen.label("\\sin", at: CGPoint(x: 136, y: 12), size: 11, hold: .left)
        for (mark, at) in [("1", CGPoint(x: 220, y: 139)), ("-1", CGPoint(x: 36, y: 139)), ("1", CGPoint(x: 137, y: 38)), ("-1", CGPoint(x: 140, y: 222))] {
            pen.label(mark, at: at, size: 9.5)
        }
    }

    private func numberLine(numbered: Bool, with pen: FigurePen) {
        let y: CGFloat = 15, middle = size.width / 2
        pen.arrow(CGPoint(x: middle, y: y), CGPoint(x: size.width - 5, y: y))
        pen.arrow(CGPoint(x: middle, y: y), CGPoint(x: 5, y: y))
        for step in -5...5 {
            let x = middle + CGFloat(step) * 29
            pen.line(CGPoint(x: x, y: y - 5), CGPoint(x: x, y: y + 5), width: step == 0 && numbered ? 2 : 1.3)
            if numbered { pen.label("\(step)", at: CGPoint(x: x, y: y + 9), size: 11.5, hold: .top) }
        }
    }

    /// The empty table for the signs of a function between its roots.
    private static func signs(roots: [String], with pen: FigurePen) {
        let frame = CGRect(x: 1, y: 1, width: 298, height: 74), lead: CGFloat = 46
        pen.shape(CGPath(roundedRect: frame, cornerWidth: 6, cornerHeight: 6, transform: nil), width: 1.5)
        pen.line(CGPoint(x: frame.minX, y: 29), CGPoint(x: frame.maxX, y: 29), width: 1.4)
        pen.line(CGPoint(x: lead, y: frame.minY), CGPoint(x: lead, y: frame.maxY), width: 1.4)
        pen.label("x", at: CGPoint(x: lead / 2, y: 15), size: 13)
        pen.label("f(x)", at: CGPoint(x: lead / 2, y: 52), size: 12)
        let room = frame.maxX - lead
        pen.label("-\\infty", at: CGPoint(x: lead + 6, y: 15), size: 11, hold: .left)
        pen.label("+\\infty", at: CGPoint(x: frame.maxX - 6, y: 15), size: 11, hold: .right)
        for (index, root) in roots.enumerated() {
            let x = lead + room * CGFloat(index + 1) / CGFloat(roots.count + 1)
            pen.label(root, at: CGPoint(x: x, y: 15), size: 12)
            pen.line(CGPoint(x: x, y: 29), CGPoint(x: x, y: frame.maxY), width: 1.1)
        }
    }
}

extension FunctionPlot {
    static let size = CGSize(width: 260, height: 260)

    func draw(with pen: FigurePen) {
        let frame = CGRect(x: 14, y: 14, width: 232, height: 232), origin = CGPoint(x: frame.midX, y: frame.midY)
        // A wave is shown against parts of π and up to 4; anything else with both axes alike.
        let across = isTrigonometric ? 2 * Double.pi : Double(reach), up = isTrigonometric ? 4 : Double(reach)
        let unitX = frame.width / 2 / across, unitY = frame.height / 2 / up
        marks(across: across, up: up, unitX: unitX, unitY: unitY, origin: origin, frame: frame, with: pen)
        pen.ctx.saveGState()
        pen.ctx.clip(to: frame)
        let lines: [[CGPoint]] = curves(width: across, height: up).map { piece in
            piece.map { point in CGPoint(x: origin.x + point.x * unitX, y: origin.y - point.y * unitY) }
        }
        for line in lines { pen.path(line, color: pen.accent, width: 2.3) }
        pen.ctx.restoreGState()
        label(in: frame, clearOf: lines, with: pen)
    }

    private func marks(across: Double, up: Double, unitX: Double, unitY: Double, origin: CGPoint, frame: CGRect, with pen: FigurePen) {
        let gap = reach == 5 || isTrigonometric ? 1.0 : reach == 10 ? 2 : 4
        let stepX = isTrigonometric ? Double.pi / 2 : gap
        for step in stride(from: -up, through: up, by: gap) {
            let y = origin.y - step * unitY
            pen.line(CGPoint(x: frame.minX, y: y), CGPoint(x: frame.maxX, y: y), color: pen.faint, width: 0.6)
        }
        let columns = Int((across / stepX).rounded())
        for column in -columns...columns {
            let x = origin.x + Double(column) * stepX * unitX
            pen.line(CGPoint(x: x, y: frame.minY), CGPoint(x: x, y: frame.maxY), color: pen.faint, width: 0.6)
        }
        ReadyGraph.cross(origin, in: CGRect(x: 4, y: 4, width: 252, height: 252), with: pen)
        let small = pen.ink.withAlphaComponent(0.72)
        if isTrigonometric {
            for (column, mark) in [(-4, "-2\\pi"), (-2, "-\\pi"), (2, "\\pi"), (4, "2\\pi")] {
                pen.label(mark, at: CGPoint(x: origin.x + Double(column) * stepX * unitX * 0.965, y: origin.y + 5), size: 9, hold: .top, color: small)
            }
            for mark in [-1, 1] { pen.label("\(mark)", at: CGPoint(x: origin.x - 5, y: origin.y - Double(mark) * unitY), size: 8.5, hold: .right, color: small) }
        } else {
            for mark in stride(from: -up + gap, through: up - gap, by: gap) where mark != 0 {
                pen.label("\(Int(mark))", at: CGPoint(x: origin.x + mark * unitX, y: origin.y + 4), size: 8, hold: .top, color: small)
                pen.label("\(Int(mark))", at: CGPoint(x: origin.x - 4, y: origin.y - mark * unitY), size: 8, hold: .right, color: small)
            }
        }
    }

    /// The formula in a corner the curve keeps out of, small enough to stay on its own side of the y axis.
    private func label(in frame: CGRect, clearOf lines: [[CGPoint]], with pen: FigurePen) {
        let words = "y=\(tex)", usual: CGFloat = 12.5, room: CGFloat = 92
        let math = MathFormula(words, size: usual * 1.12, display: false, textFont: UIFont.systemFont(ofSize: usual))
        let width: CGFloat = math?.width ?? room
        let height: CGFloat = math.map { $0.ascent + $0.descent } ?? usual
        let fit: CGFloat = min(1, room / max(width, 1))
        let size = CGSize(width: width * fit, height: height * fit)
        let corner = Self.quietCorner(for: size, in: frame, curves: lines)
        let box = corner.box(size, in: frame)
        pen.label(words, at: CGPoint(x: corner.isLeft ? box.minX : box.maxX, y: box.midY), size: usual * fit, hold: corner.isLeft ? .left : .right, color: pen.accent)
    }
}
