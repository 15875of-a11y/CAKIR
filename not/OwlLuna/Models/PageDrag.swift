import UIKit
import PencilKit

/// What a drag on the page does while one of the strips is out beside the tray.
enum PageDrag: Equatable, Sendable {
    /// Draws the shape in the ink of the pen in hand.
    case shape(ShapeKind)
    /// Draws a level line under what was written, in the underline's own colour.
    case underline
    /// Cuts the area out as a picture.
    case cut

    /// The shortcut that brings its strip out and puts it away.
    var extra: ToolExtra {
        switch self {
        case .shape: .shapes
        case .underline: .underline
        case .cut: .cut
        }
    }

    /// What VoiceOver says when it comes out.
    var announcement: String {
        switch self {
        case .shape(let kind): String(localized: "Shapes: \(kind.title). Drag on the page to draw it.")
        case .underline: String(localized: "Underline on. Drag along the words.")
        case .cut: String(localized: "Drag a box round what you want to cut out.")
        }
    }
}

/// How the underline tool draws: a line under the words in its own colour, whatever pen is in hand.
struct Underline: Codable, Equatable, Sendable {
    enum Style: String, Codable, CaseIterable, Identifiable, Sendable {
        case single, double, wavy, dashed
        var id: String { rawValue }

        var title: String {
            switch self {
            case .single: String(localized: "Single Line")
            case .double: String(localized: "Double Line")
            case .wavy: String(localized: "Wavy Line")
            case .dashed: String(localized: "Dashed Line")
            }
        }
    }

    struct Tint: Identifiable, Equatable, Sendable {
        let color: UInt32
        let name: LocalizedStringResource
        var id: UInt32 { color }
    }

    static let tints = [Tint(color: 0xE031_31FF, name: "Red"), Tint(color: 0x2563_EBFF, name: "Blue"), Tint(color: 0x1F9D_55FF, name: "Green"),
                        Tint(color: 0xE87A_0CFF, name: "Orange"), Tint(color: 0x8B3F_D1FF, name: "Violet")]

    var style = Style.single
    var color: UInt32 = Self.tints[0].color

    private static let width: CGFloat = 2.4
    private static let gap: CGFloat = 5.5
    private static let dash: CGFloat = 8
    private static let wave: (height: CGFloat, length: CGFloat) = (2.9, 12)

    /// The fineliner it draws with.
    var tool: PKInkingTool { PKInkingTool(.monoline, color: ToolPreset.uiColor(color), width: Self.width) }

    /// Where a line from `start` that the drag took to `end` ends: level with its start, unless the drag clearly slopes, as along
    /// words in a photo taken askew.
    static func end(from start: CGPoint, to end: CGPoint) -> CGPoint {
        let across = abs(end.x - start.x), down = abs(end.y - start.y)
        return down <= max(across * 0.25, 12) ? CGPoint(x: end.x, y: start.y) : end
    }

    /// The points each of its strokes is drawn through. PencilKit smooths a path, so a stroke's ends are given three times.
    func lines(from start: CGPoint, to dragged: CGPoint) -> [[CGPoint]] {
        let end = Self.end(from: start, to: dragged)
        let length = ShapeRecognizer.distance(start, end)
        guard length >= 1 else { return [] }
        let along = CGPoint(x: (end.x - start.x) / length, y: (end.y - start.y) / length)
        // Down the page from a line read from left to right, whichever way it was drawn.
        let side: CGFloat = along.x < 0 ? -1 : 1
        func point(_ distance: CGFloat, _ below: CGFloat) -> CGPoint {
            let x: CGFloat = start.x + along.x * distance - along.y * below * side
            let y: CGFloat = start.y + along.y * distance + along.x * below * side
            return CGPoint(x: x, y: y)
        }
        func straight(_ from: CGFloat, _ to: CGFloat, below: CGFloat = 0) -> [CGPoint] {
            SnappedShape.line(point(from, below), point(to, below)).controlPoints(startingNear: start)
        }
        switch style {
        case .single:
            return [straight(0, length)]
        case .double:
            return [straight(0, length), straight(0, length, below: Self.gap)]
        case .wavy:
            let steps = max(Int((length / 2).rounded()), 4)
            return [(0...steps).map { step -> CGPoint in
                let distance: CGFloat = length * CGFloat(step) / CGFloat(steps)
                let turn: CGFloat = 2 * .pi * distance / Self.wave.length
                return point(distance, sin(turn) * Self.wave.height)
            }]
        case .dashed:
            // Dashes and gaps of one size, as many as fit, ending with a dash.
            let count = max(Int(((length / Self.dash + 1) / 2).rounded()), 1)
            let size = length / CGFloat(count * 2 - 1)
            return (0..<count).map { index -> [CGPoint] in
                let from: CGFloat = CGFloat(index * 2) * size
                return straight(from, from + size)
            }
        }
    }

    func strokes(from start: CGPoint, to end: CGPoint) -> [PKStroke] {
        let tool = tool
        return lines(from: start, to: end).map { ShapeSnap.stroke(through: $0, tool: tool) }
    }
}
