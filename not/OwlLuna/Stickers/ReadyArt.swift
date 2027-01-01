import UIKit

/// A drawing the app brings along to put on a page: one of the built-in stickers, or a ready-made one. Thread-safe.
enum PlacedArt: Hashable, Identifiable, Sendable {
    case sticker(Sticker)
    case ready(ReadyArt)

    /// From the name a notebook keeps.
    init?(_ name: String) {
        if let sticker = Sticker(rawValue: name) {
            self = .sticker(sticker)
        } else if let ready = ReadyArt(name: name) {
            self = .ready(ready)
        } else {
            return nil
        }
    }

    var name: String {
        switch self {
        case .sticker(let sticker): sticker.rawValue
        case .ready(let ready): ready.name
        }
    }

    var id: String { name }

    var displayName: String {
        switch self {
        case .sticker(let sticker): sticker.displayName
        case .ready(let ready): ready.displayName
        }
    }

    /// The size a new one is placed at, in page points.
    var defaultSize: CGSize {
        switch self {
        case .sticker(let sticker): sticker.defaultSize
        case .ready(let ready): ready.size
        }
    }

    func draw(in ctx: CGContext, rect: CGRect, onDark: Bool) {
        switch self {
        case .sticker(let sticker): sticker.draw(in: ctx, rect: rect)
        case .ready(let ready): ready.draw(in: ctx, rect: rect, onDark: onDark)
        }
    }

    func image(width: CGFloat, scale: CGFloat, onDark: Bool = false) -> UIImage {
        let shape = defaultSize, size = CGSize(width: width, height: width * shape.height / max(shape.width, 1))
        return UIGraphicsImageRenderer(size: size, format: UIGraphicsImageRendererFormat(scale: scale)).image { context in
            draw(in: context.cgContext, rect: CGRect(origin: .zero, size: size), onDark: onDark)
        }
    }
}

extension PageItem {
    /// What a placed sticker draws. Nil for one made by a newer version.
    var art: PlacedArt? {
        if case .sticker(let name) = content { return PlacedArt(name) }
        return nil
    }
}

/// A ready-made drawing: axes and graphs, tables, figures, and rules written on cards. It is drawn in the page's own ink,
/// light on dark paper. Names are stored in notebooks: a drawing can be made better, its name never changed.
enum ReadyArt: Hashable, Sendable {
    case graph(ReadyGraph)
    case table(columns: Int, rows: Int)
    case figure(ReadyFigure)
    case rule(RuleCard)
    /// The graph of a function the user typed.
    case plot(FunctionPlot)

    static let tableColumns = 1...12
    static let tableRows = 1...30

    init?(name: String) {
        guard name.hasPrefix("cn."), let dot = name.dropFirst(3).firstIndex(of: ".") else { return nil }
        let kind = name.dropFirst(3)[..<dot], rest = String(name[name.index(after: dot)...])
        switch kind {
        case "graph":
            guard let graph = ReadyGraph(rawValue: rest) else { return nil }
            self = .graph(graph)
        case "table":
            let sides = rest.split(separator: "x").compactMap { Int($0) }
            guard sides.count == 2, Self.tableColumns.contains(sides[0]), Self.tableRows.contains(sides[1]) else { return nil }
            self = .table(columns: sides[0], rows: sides[1])
        case "figure":
            guard let figure = ReadyFigure(rawValue: rest) else { return nil }
            self = .figure(figure)
        case "rule":
            guard let card = RuleCard.named(rest) else { return nil }
            self = .rule(card)
        case "plot":
            guard let plot = FunctionPlot(name: rest) else { return nil }
            self = .plot(plot)
        default:
            return nil
        }
    }

    var name: String {
        switch self {
        case .graph(let graph): "cn.graph.\(graph.rawValue)"
        case .table(let columns, let rows): "cn.table.\(columns)x\(rows)"
        case .figure(let figure): "cn.figure.\(figure.rawValue)"
        case .rule(let card): "cn.rule.\(card.id)"
        case .plot(let plot): "cn.plot.\(plot.name)"
        }
    }

    var displayName: String {
        switch self {
        case .graph(let graph): graph.displayName
        case .table(let columns, let rows): String(localized: "Table, \(columns) by \(rows)")
        case .figure(let figure): figure.displayName
        case .rule(let card): card.title
        case .plot(let plot): "y = \(plot.formula)"
        }
    }

    /// The size a new one is placed at, in page points.
    var size: CGSize {
        switch self {
        case .graph(let graph): graph.size
        case .table(let columns, let rows): TableArt.size(columns: columns, rows: rows)
        case .figure(let figure): figure.size
        case .rule(let card): card.size
        case .plot: FunctionPlot.size
        }
    }

    /// Draws in a y-down context, as large as `rect` is wide.
    func draw(in ctx: CGContext, rect: CGRect, onDark: Bool) {
        let size = size
        guard size.width > 0, rect.width > 0 else { return }
        let matrix = ctx.textMatrix
        ctx.saveGState()
        defer {
            ctx.restoreGState()
            ctx.textMatrix = matrix
        }
        ctx.translateBy(x: rect.minX, y: rect.minY)
        ctx.scaleBy(x: rect.width / size.width, y: rect.width / size.width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let pen = FigurePen(ctx: ctx, onDark: onDark)
        switch self {
        case .graph(let graph): graph.draw(with: pen)
        case .table(let columns, let rows): TableArt.draw(columns: columns, rows: rows, with: pen)
        case .figure(let figure): figure.draw(with: pen)
        case .rule(let card): card.draw(in: ctx, size: size)
        case .plot(let plot): plot.draw(with: pen)
        }
    }
}

/// Lines, letters and curves of a ready-made drawing, in its own points, y down.
struct FigurePen {
    let ctx: CGContext
    /// The lines and letters, dark on light paper and light on dark.
    let ink: UIColor
    /// A grid's lines and what is only there to help.
    let faint: UIColor
    /// A curve, an angle or whatever the drawing is about.
    let accent: UIColor
    let second: UIColor
    /// A wash inside a shape.
    let wash: UIColor

    init(ctx: CGContext, onDark: Bool) {
        self.ctx = ctx
        ink = UIColor(hex: onDark ? 0xF1F4FC : 0x1B2438)
        faint = UIColor(hex: onDark ? 0x93A0BD : 0x8A94AB, alpha: onDark ? 0.42 : 0.45)
        accent = UIColor(hex: onDark ? 0x7FA5FF : 0x2563EB)
        second = UIColor(hex: onDark ? 0xFF8A8D : 0xD93843)
        wash = UIColor(hex: onDark ? 0x7FA5FF : 0x2563EB, alpha: onDark ? 0.16 : 0.09)
    }

    private func stroke(_ color: UIColor?, _ width: CGFloat, dash: [CGFloat]) {
        ctx.setStrokeColor((color ?? ink).cgColor)
        ctx.setLineWidth(width)
        ctx.setLineDash(phase: 0, lengths: dash)
        ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [])
    }

    func line(_ points: CGPoint..., color: UIColor? = nil, width: CGFloat = 1.6, dash: [CGFloat] = []) {
        path(points, color: color, width: width, dash: dash)
    }

    func path(_ points: [CGPoint], closed: Bool = false, fill: UIColor? = nil, color: UIColor? = nil, width: CGFloat = 1.6, dash: [CGFloat] = []) {
        guard points.count > 1 else { return }
        if let fill {
            ctx.addLines(between: points)
            ctx.closePath()
            ctx.setFillColor(fill.cgColor)
            ctx.fillPath()
        }
        ctx.addLines(between: points)
        if closed { ctx.closePath() }
        stroke(color, width, dash: dash)
    }

    func shape(_ path: CGPath, fill: UIColor? = nil, color: UIColor? = nil, width: CGFloat = 1.6, dash: [CGFloat] = []) {
        if let fill {
            ctx.addPath(path)
            ctx.setFillColor(fill.cgColor)
            ctx.fillPath()
        }
        ctx.addPath(path)
        stroke(color, width, dash: dash)
    }

    func ellipse(_ rect: CGRect, fill: UIColor? = nil, color: UIColor? = nil, width: CGFloat = 1.6, dash: [CGFloat] = []) {
        shape(CGPath(ellipseIn: rect, transform: nil), fill: fill, color: color, width: width, dash: dash)
    }

    func circle(_ center: CGPoint, _ radius: CGFloat, fill: UIColor? = nil, color: UIColor? = nil, width: CGFloat = 1.6, dash: [CGFloat] = []) {
        ellipse(CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2), fill: fill, color: color, width: width, dash: dash)
    }

    func dot(_ center: CGPoint, _ radius: CGFloat = 2.6, color: UIColor? = nil) {
        ctx.setFillColor((color ?? ink).cgColor)
        ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    /// Part of an ellipse's edge, from one angle to another, clockwise on the page from its right end, in degrees.
    func arc(_ center: CGPoint, _ radius: CGFloat, from start: CGFloat, to end: CGFloat, flat: CGFloat = 1, color: UIColor? = nil, width: CGFloat = 1.6,
             dash: [CGFloat] = []) {
        let steps = max(Int(abs(end - start) / 5), 2)
        path((0...steps).map { step in
            let angle = (start + (end - start) * CGFloat(step) / CGFloat(steps)) * .pi / 180
            return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius * flat)
        }, color: color, width: width, dash: dash)
    }

    func arrow(_ from: CGPoint, _ to: CGPoint, color: UIColor? = nil, width: CGFloat = 1.6, head: CGFloat = 8) {
        line(from, to, color: color, width: width)
        let angle = atan2(to.y - from.y, to.x - from.x)
        let wings = [angle + .pi - 0.42, angle + .pi + 0.42].map { CGPoint(x: to.x + cos($0) * head, y: to.y + sin($0) * head) }
        ctx.addLines(between: [wings[0], to, wings[1]])
        ctx.closePath()
        ctx.setFillColor((color ?? ink).cgColor)
        ctx.fillPath()
    }

    /// The wedge of an angle at a corner, between the ways to two other points.
    func angle(at corner: CGPoint, _ one: CGPoint, _ other: CGPoint, radius: CGFloat = 16, color: UIColor? = nil, filled: Bool = true) {
        let color = color ?? accent
        let start = atan2(one.y - corner.y, one.x - corner.x)
        var turn = atan2(other.y - corner.y, other.x - corner.x) - start
        while turn > .pi { turn -= 2 * .pi }
        while turn < -.pi { turn += 2 * .pi }
        let steps = 20
        let edge = (0...steps).map { step in
            let at = start + turn * CGFloat(step) / CGFloat(steps)
            return CGPoint(x: corner.x + cos(at) * radius, y: corner.y + sin(at) * radius)
        }
        if filled {
            ctx.addLines(between: [corner] + edge)
            ctx.closePath()
            ctx.setFillColor(color.withAlphaComponent(0.22).cgColor)
            ctx.fillPath()
        }
        path(edge, color: color, width: 1.4)
    }

    /// The small square of a right angle.
    func square(at corner: CGPoint, _ one: CGPoint, _ other: CGPoint, side: CGFloat = 9, color: UIColor? = nil) {
        func toward(_ point: CGPoint) -> CGVector {
            let length = max(hypot(point.x - corner.x, point.y - corner.y), 0.001)
            return CGVector(dx: (point.x - corner.x) / length * side, dy: (point.y - corner.y) / length * side)
        }
        let a = toward(one), b = toward(other)
        path([CGPoint(x: corner.x + a.dx, y: corner.y + a.dy), CGPoint(x: corner.x + a.dx + b.dx, y: corner.y + a.dy + b.dy),
              CGPoint(x: corner.x + b.dx, y: corner.y + b.dy)], color: color, width: 1.2)
    }

    /// Where a label is held: by its middle, or by the end that is nearest to what it names.
    enum Hold { case middle, left, right, top, bottom }

    /// A formula in TeX, or plain words when it can't be set as one.
    func label(_ tex: String, at point: CGPoint, size: CGFloat = 14, hold: Hold = .middle, color: UIColor? = nil, words: Bool = false) {
        let color = color ?? ink
        let font = UIFont.systemFont(ofSize: size, weight: words ? .medium : .regular)
        if !words, let math = MathFormula(tex, size: size * 1.12, display: false, textFont: font) {
            let height = math.ascent + math.descent
            let corner = place(CGSize(width: math.width, height: height), at: point, hold: hold)
            math.draw(in: ctx, at: CGPoint(x: corner.x, y: corner.y + math.ascent), color: color.cgColor)
        } else {
            let text = NSAttributedString(string: tex, attributes: [.font: font, .foregroundColor: color])
            let corner = place(text.size(), at: point, hold: hold)
            UIGraphicsPushContext(ctx)
            text.draw(at: corner)
            UIGraphicsPopContext()
        }
    }

    private func place(_ size: CGSize, at point: CGPoint, hold: Hold) -> CGPoint {
        switch hold {
        case .middle: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2)
        case .left: CGPoint(x: point.x, y: point.y - size.height / 2)
        case .right: CGPoint(x: point.x - size.width, y: point.y - size.height / 2)
        case .top: CGPoint(x: point.x - size.width / 2, y: point.y)
        case .bottom: CGPoint(x: point.x - size.width / 2, y: point.y - size.height)
        }
    }
}

/// A plain table with a header, for filling in by hand.
enum TableArt {
    static func size(columns: Int, rows: Int) -> CGSize {
        let cell = min(70, 460 / CGFloat(max(columns, 1)))
        return CGSize(width: cell * CGFloat(columns) + 2, height: 30 * CGFloat(rows) + 2)
    }

    static func draw(columns: Int, rows: Int, with pen: FigurePen) {
        let size = size(columns: columns, rows: rows)
        let frame = CGRect(x: 1, y: 1, width: size.width - 2, height: size.height - 2)
        let cell = CGSize(width: frame.width / CGFloat(columns), height: frame.height / CGFloat(rows))
        let radius = min(6, cell.height / 2, cell.width / 2)
        let outline = CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)
        if rows > 1 {
            pen.ctx.saveGState()
            pen.ctx.addPath(outline)
            pen.ctx.clip()
            pen.ctx.setFillColor(pen.wash.cgColor)
            pen.ctx.fill(CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: cell.height))
            pen.ctx.restoreGState()
        }
        for column in stride(from: 1, to: columns, by: 1) {
            let x = frame.minX + cell.width * CGFloat(column)
            pen.line(CGPoint(x: x, y: frame.minY), CGPoint(x: x, y: frame.maxY), width: 1)
        }
        for row in stride(from: 1, to: rows, by: 1) {
            let y = frame.minY + cell.height * CGFloat(row)
            pen.line(CGPoint(x: frame.minX, y: y), CGPoint(x: frame.maxX, y: y), width: row == 1 ? 1.5 : 1)
        }
        pen.shape(outline, width: 1.5)
    }
}
