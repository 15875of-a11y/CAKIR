import PencilKit

/// How hard a pencil's lead is, as it is printed on pencils: a hard one writes fine and pale, a soft one broad and dark.
/// A grade is only a width and a strength. A pencil set to another width or strength has none.
enum PencilGrade: String, CaseIterable, Identifiable, Sendable {
    case h4 = "4H", h2 = "2H", hb = "HB", b2 = "2B", b4 = "4B", b6 = "6B"
    var id: String { rawValue }

    /// 2B is the pencil at the width Apple Notes has it, and the others are finer or broader than that.
    var width: Double {
        let range = ToolPreset.widths(of: .pencil), usual = Double(PKInkingTool.InkType.pencil.defaultWidth), finest = range.lowerBound
        return switch self {
        case .h4: finest + (usual - finest) * 0.3
        case .h2: finest + (usual - finest) * 0.5
        case .hb: finest + (usual - finest) * 0.75
        case .b2: usual
        case .b4: min(usual * 1.5, range.upperBound)
        case .b6: min(usual * 2.1, range.upperBound)
        }
    }

    /// How much of the paper the lead covers.
    var opacity: Double {
        switch self {
        case .h4: 0.5
        case .h2: 0.65
        case .hb: 0.8
        case .b2, .b4, .b6: 1
        }
    }

    /// The grade of a pencil that is set like one.
    init?(_ pen: ToolPreset) {
        guard pen.inkType == .pencil,
              let grade = Self.allCases.first(where: { abs($0.width - pen.width) < 0.02 && abs($0.opacity - pen.opacity) < 0.01 }) else { return nil }
        self = grade
    }

    /// Gives a pencil this lead, in the colour it has.
    func set(_ pen: inout ToolPreset) {
        pen.width = width
        pen.opacity = opacity
    }
}
