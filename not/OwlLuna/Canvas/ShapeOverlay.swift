import UIKit
import PencilKit

/// Lies over the pages while one of the strips beside the tray is out: it takes the drags, so the canvases underneath draw
/// nothing, and shows the shape or the line in its ink, or the area being cut out, as it is dragged out.
final class ShapeOverlay: UIView {
    /// Whether a touch at a point should go to what lies under the overlay, such as a selected picture's handles.
    var passesThrough: ((CGPoint) -> Bool)?

    private let shade = CAShapeLayer()
    private let outline = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isAccessibilityElement = false
        shade.fillRule = .evenOdd
        shade.fillColor = UIColor.black.withAlphaComponent(0.3).cgColor
        layer.addSublayer(shade)
        outline.fillColor = nil
        outline.lineCap = .round
        outline.lineJoin = .round
        layer.addSublayer(outline)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        super.point(inside: point, with: event) && passesThrough?(point) != true
    }

    /// Shows a line through each of `lines`, given in this view's own points.
    func show(_ lines: [[CGPoint]], color: UIColor, width: CGFloat) {
        let path = CGMutablePath()
        for points in lines { path.addLines(between: points) }
        CATransaction.withoutActions {
            shade.path = nil
            outline.path = path
            outline.strokeColor = color.cgColor
            outline.lineWidth = width
            outline.lineDashPattern = nil
        }
    }

    /// Shows the area to cut out, the rest of its page in shade.
    func show(cutting area: CGRect, of page: CGRect) {
        let path = CGMutablePath()
        path.addRect(page)
        path.addRect(area)
        CATransaction.withoutActions {
            shade.path = path
            outline.path = CGPath(rect: area, transform: nil)
            outline.strokeColor = UIColor.mustard.resolvedColor(with: traitCollection).cgColor
            outline.lineWidth = 2
            outline.lineDashPattern = [9, 7]
        }
    }

    func clear() {
        shade.path = nil
        outline.path = nil
    }
}

extension ShapeSnap {
    /// A shape drawn with `tool`, in its ink and about as broad as its strokes by hand, from the corner nearest `start`.
    static func stroke(_ shape: SnappedShape, tool: PKInkingTool, startingNear start: CGPoint) -> PKStroke {
        stroke(through: shape.controlPoints(startingNear: start), tool: tool)
    }

    /// A stroke of `tool` through `locations`, in its ink and about as broad as its strokes by hand.
    static func stroke(through locations: [CGPoint], tool: PKInkingTool) -> PKStroke {
        let size = CGSize(width: pointSize(for: tool), height: pointSize(for: tool))
        let points = locations.enumerated().map { index, location in
            PKStrokePoint(location: location, timeOffset: 0.005 * Double(index), size: size, opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKStroke(ink: PKInk(tool.inkType, color: tool.color), path: PKStrokePath(controlPoints: points, creationDate: Date()))
    }

    /// PencilKit draws a pen's, fineliner's or fountain pen's nib 2 pt narrower all round than its points: a pen's shape is
    /// drawn as wide as it is set, and never finer than a stroke by hand, and the others at the size a stroke by hand records.
    static func pointSize(for tool: PKInkingTool) -> CGFloat {
        switch tool.inkType {
        case .pen: max(tool.width / 2 + 2, 3)
        case .monoline: tool.width + 2
        case .fountainPen: 2.2 + 0.57 * tool.width
        default: tool.width
        }
    }

    /// How broad a shape drawn with `tool` comes out, for the outline shown while it is dragged.
    static func drawnWidth(for tool: PKInkingTool) -> CGFloat {
        switch tool.inkType {
        case .pen, .monoline, .fountainPen: max(2 * (pointSize(for: tool) - 2), 1)
        default: max(tool.width, 1)
        }
    }
}

/// A shape picked from the strip over the tray, drawn from where a drag starts to where it ends.
enum ShapeKind: String, CaseIterable, Identifiable, Sendable {
    case line, arrow, elbow, curve, circle, rectangle, rounded, triangle, diamond
    var id: String { rawValue }

    var title: String {
        switch self {
        case .line: String(localized: "Line")
        case .arrow: String(localized: "Arrow")
        case .elbow: String(localized: "Elbow Connector")
        case .curve: String(localized: "Curved Connector")
        case .circle: String(localized: "Circle")
        case .rectangle: String(localized: "Rectangle")
        case .rounded: String(localized: "Rounded Rectangle")
        case .triangle: String(localized: "Triangle")
        case .diamond: String(localized: "Diamond")
        }
    }

    var symbol: String {
        switch self {
        case .line: "line.diagonal"
        case .arrow: "arrow.up.right"
        case .elbow: "arrow.turn.right.up"
        case .curve: "point.topleft.down.to.point.bottomright.curvepath"
        case .circle: "circle"
        case .rectangle: "rectangle"
        case .rounded: "app"
        case .triangle: "triangle"
        case .diamond: "diamond"
        }
    }

    /// A circle is the ellipse in the drag's box, and a true circle when the box is nearly square. A triangle
    /// stands on the box's foot. A line or an arrow nearly level or upright is made so by moving its end, never
    /// its start; an arrow points where the drag ends, its head larger for a wider pen. The connectors and the rounded
    /// rectangle are the plain figure here; `points` rounds them.
    func shape(from a: CGPoint, to b: CGPoint, width: CGFloat = 0) -> SnappedShape {
        let box = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
        switch self {
        case .line:
            return .line(a, ShapeRecognizer.squared(end: b, keepingStart: a))
        case .arrow, .elbow, .curve:
            let tip = ShapeRecognizer.squared(end: b, keepingStart: a)
            return .arrow(a, tip, head: min(14 + 3 * width, ShapeRecognizer.distance(a, tip) / 3))
        case .circle:
            var radii = CGSize(width: box.width / 2, height: box.height / 2)
            if abs(radii.width - radii.height) < 0.14 * max(radii.width, radii.height) {
                radii = CGSize(width: (radii.width + radii.height) / 2, height: (radii.width + radii.height) / 2)
            }
            return .ellipse(center: CGPoint(x: box.midX, y: box.midY), radii: radii, rotation: 0)
        case .rectangle, .rounded:
            return .polygon([CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
                             CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY)])
        case .triangle:
            return .polygon([CGPoint(x: box.midX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY)])
        case .diamond:
            return .polygon([CGPoint(x: box.midX, y: box.minY), CGPoint(x: box.maxX, y: box.midY),
                             CGPoint(x: box.midX, y: box.maxY), CGPoint(x: box.minX, y: box.midY)])
        }
    }

    /// The points it is drawn through from where a drag began to where it is.
    func points(from a: CGPoint, to b: CGPoint, width: CGFloat = 0) -> [CGPoint] {
        let plain = shape(from: a, to: b, width: width)
        switch (self, plain) {
        case (.elbow, .arrow(_, _, let head)): return Connector.elbow(from: a, to: b, head: head) ?? plain.controlPoints(startingNear: a)
        case (.curve, .arrow(_, _, let head)): return Connector.curve(from: a, to: b, head: head) ?? plain.controlPoints(startingNear: a)
        case (.rounded, .polygon(let corners)): return Connector.rounded(corners)
        default: return plain.controlPoints(startingNear: a)
        }
    }
}

/// The figures of the strip that bend: the two connectors, which run from box to box with an arrow's head at their end, and
/// the rounded rectangle. They are plain ink once drawn, moved and resized by the lasso.
enum Connector {
    /// Out of the first box, across and into the second, its two turns rounded. Nil where the ends are nearly level or upright,
    /// for which an arrow does.
    static func elbow(from a: CGPoint, to b: CGPoint, head: CGFloat) -> [CGPoint]? {
        let across = abs(b.x - a.x), down = abs(b.y - a.y)
        guard min(across, down) >= 12 else { return nil }
        let middle = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let first = across >= down ? CGPoint(x: middle.x, y: a.y) : CGPoint(x: a.x, y: middle.y)
        let second = across >= down ? CGPoint(x: middle.x, y: b.y) : CGPoint(x: b.x, y: middle.y)
        let radius = min(12, min(across, down) / 2, max(across, down) / 4)
        var points = [a, a, a]
        points += side(a, first)
        points += turn(from: a, at: first, to: second, radius: radius)
        points += side(first, second)
        points += turn(from: first, at: second, to: b, radius: radius)
        points += side(second, b)
        return points + tip(from: second, at: b, head: head)
    }

    /// An S from one end to the other, leaving and arriving level, or upright where it is taller than it is wide.
    static func curve(from a: CGPoint, to b: CGPoint, head: CGFloat) -> [CGPoint]? {
        let across = abs(b.x - a.x), down = abs(b.y - a.y)
        guard min(across, down) >= 12 else { return nil }
        let middle = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let first = across >= down ? CGPoint(x: middle.x, y: a.y) : CGPoint(x: a.x, y: middle.y)
        let second = across >= down ? CGPoint(x: middle.x, y: b.y) : CGPoint(x: b.x, y: middle.y)
        let count = max(Int((across + down) / 12), 12)
        var points = [a, a, a]
        for index in 1..<count {
            let t = CGFloat(index) / CGFloat(count), rest = 1 - t
            let w0: CGFloat = rest * rest * rest, w1: CGFloat = 3 * rest * rest * t, w2: CGFloat = 3 * rest * t * t, w3: CGFloat = t * t * t
            let x: CGFloat = a.x * w0 + first.x * w1 + second.x * w2 + b.x * w3
            let y: CGFloat = a.y * w0 + first.y * w1 + second.y * w2 + b.y * w3
            points.append(CGPoint(x: x, y: y))
        }
        return points + tip(from: second, at: b, head: head)
    }

    /// The corners of a level rectangle, rounded, from the middle of its first side round to there again.
    static func rounded(_ corners: [CGPoint]) -> [CGPoint] {
        guard corners.count == 4 else { return corners }
        let sides = [ShapeRecognizer.distance(corners[0], corners[1]), ShapeRecognizer.distance(corners[1], corners[2])]
        let radius = min(18, min(sides[0], sides[1]) / 3)
        let start = CGPoint(x: (corners[0].x + corners[1].x) / 2, y: (corners[0].y + corners[1].y) / 2)
        var points = [start, start, start], from = start
        for index in 1...4 {
            let corner = corners[index % 4], next = index == 4 ? start : corners[(index + 1) % 4]
            points += side(from, corner, short: radius)
            points += turn(from: from, at: corner, to: next, radius: radius)
            from = corner
        }
        points += side(corners[0], start)
        return points + [start, start, start]
    }

    /// Points along a straight side, about 24 pt apart, none of them nearer to an end than a turn reaches.
    private static func side(_ a: CGPoint, _ b: CGPoint, short: CGFloat = 12) -> [CGPoint] {
        let length = ShapeRecognizer.distance(a, b), steps = Int(length / 24)
        guard steps > 1 else { return [] }
        return (1..<steps).compactMap { index -> CGPoint? in
            let along = length * CGFloat(index) / CGFloat(steps)
            guard along > short + 2, length - along > short + 2 else { return nil }
            let t = along / length
            return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
    }

    /// Round a corner, `radius` before it to `radius` after it.
    private static func turn(from a: CGPoint, at corner: CGPoint, to b: CGPoint, radius: CGFloat) -> [CGPoint] {
        func toward(_ end: CGPoint) -> CGPoint {
            let length = max(ShapeRecognizer.distance(corner, end), 0.001), reach = min(radius, length / 2) / length
            return CGPoint(x: corner.x + (end.x - corner.x) * reach, y: corner.y + (end.y - corner.y) * reach)
        }
        let from = toward(a), to = toward(b)
        return (0...6).map { index -> CGPoint in
            let t = CGFloat(index) / 6, rest = 1 - t
            let w0: CGFloat = rest * rest, w1: CGFloat = 2 * rest * t, w2: CGFloat = t * t
            return CGPoint(x: from.x * w0 + corner.x * w1 + to.x * w2, y: from.y * w0 + corner.y * w1 + to.y * w2)
        }
    }

    /// An arrow's head at `b` for a line that comes from `a`.
    private static func tip(from a: CGPoint, at b: CGPoint, head: CGFloat) -> [CGPoint] {
        let (left, right) = SnappedShape.barbs(tail: a, tip: b, head: head)
        return [b, b, b, left, left, left, b, b, b, right, right, right]
    }
}
