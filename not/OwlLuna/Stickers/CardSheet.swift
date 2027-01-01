import UIKit

/// The card or sticky note a sticker of any shape is laid on. Drawn as vectors in a y-down context. Thread-safe.
enum CardSheet: Sendable {
    case white, yellow, night, mint, pink, blue

    /// Light writing is wanted on it.
    var isDark: Bool { self == .night }

    /// What the sheet keeps round what is written on it, in page points.
    var margin: CGFloat { isNote ? 15 : 13 }

    /// A note is folded at one corner; the others are cards with round ones.
    private var isNote: Bool {
        switch self {
        case .yellow, .mint, .pink, .blue: true
        case .white, .night: false
        }
    }

    private var colors: (fill: UInt32, edge: UInt32) {
        switch self {
        case .white: (0xFFFFFF, 0xD5DBE6)
        case .night: (0x151D33, 0x33426B)
        case .yellow: (0xFFE27A, 0xE8C552)
        case .mint: (0xC6EAD0, 0x9CD0AC)
        case .pink: (0xF9B9CD, 0xE594AE)
        case .blue: (0xB4D8F3, 0x8DBADD)
        }
    }

    /// Fills `rect`, with its shadow inside it. `unit` is how long a page point is in the context.
    func draw(in ctx: CGContext, rect: CGRect, unit: CGFloat = 1) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let sheet = rect.inset(by: UIEdgeInsets(top: unit, left: 2 * unit, bottom: 3.5 * unit, right: 2 * unit))
        guard sheet.width > 0, sheet.height > 0 else { return }
        if isNote { note(sheet, unit: unit, in: ctx) } else { card(sheet, unit: unit, in: ctx) }
    }

    private func card(_ sheet: CGRect, unit: CGFloat, in ctx: CGContext) {
        let radius = min(9 * unit, sheet.width / 2, sheet.height / 2)
        let path = CGPath(roundedRect: sheet, cornerWidth: radius, cornerHeight: radius, transform: nil)
        shadow(path, unit: unit, in: ctx)
        ctx.addPath(path)
        ctx.setFillColor(UIColor(hex: colors.fill).cgColor)
        ctx.fillPath()
        let line = 0.8 * unit
        let edge = sheet.insetBy(dx: line / 2, dy: line / 2)
        let inner = max(radius - line / 2, 0)
        ctx.addPath(CGPath(roundedRect: edge, cornerWidth: min(inner, edge.width / 2), cornerHeight: min(inner, edge.height / 2), transform: nil))
        ctx.setStrokeColor(UIColor(hex: colors.edge).cgColor)
        ctx.setLineWidth(line)
        ctx.strokePath()
    }

    private func note(_ sheet: CGRect, unit: CGFloat, in ctx: CGContext) {
        let fold = min(17 * unit, min(sheet.width, sheet.height) * 0.22)
        let corner = CGPoint(x: sheet.maxX, y: sheet.maxY)
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: sheet.minX, y: sheet.minY), CGPoint(x: sheet.maxX, y: sheet.minY), CGPoint(x: corner.x, y: corner.y - fold),
                                CGPoint(x: corner.x - fold, y: corner.y), CGPoint(x: sheet.minX, y: sheet.maxY)])
        path.closeSubpath()
        shadow(path, unit: unit, in: ctx)
        ctx.addPath(path)
        ctx.setFillColor(UIColor(hex: colors.fill).cgColor)
        ctx.fillPath()
        ctx.addLines(between: [CGPoint(x: corner.x, y: corner.y - fold), CGPoint(x: corner.x - fold, y: corner.y), CGPoint(x: corner.x - fold, y: corner.y - fold)])
        ctx.closePath()
        ctx.setFillColor(UIColor(hex: colors.edge).cgColor)
        ctx.fillPath()
    }

    /// Soft without a blur, which a PDF would turn into a picture.
    private func shadow(_ path: CGPath, unit: CGFloat, in ctx: CGContext) {
        let tint = UIColor.black.withAlphaComponent(0.05).cgColor
        ctx.setFillColor(tint)
        ctx.setStrokeColor(tint)
        ctx.setLineJoin(.round)
        for (offset, spread) in [(1, 2.4), (1.6, 1), (2, 0)] as [(CGFloat, CGFloat)] {
            ctx.saveGState()
            ctx.translateBy(x: 0, y: offset * unit)
            ctx.addPath(path)
            ctx.setLineWidth(max(spread * unit, 0.01))
            ctx.drawPath(using: spread > 0 ? .fillStroke : .fill)
            ctx.restoreGState()
        }
    }
}
