import SwiftUI
import PencilKit

/// A line written with one kind of ink, as PencilKit draws it. Only its shape is kept, so it takes any pen's colour.
@MainActor
enum InkSample {
    nonisolated static let size = CGSize(width: 92, height: 32)
    private static let steps = 12
    private static var images: [Key: UIImage] = [:]

    private struct Key: Hashable {
        let ink: PKInkingTool.InkType
        let step: Int
    }

    /// The line a kind of ink writes, from the narrowest it is shown (`breadth` 0) to the broadest (1).
    static func image(of ink: PKInkingTool.InkType, breadth: Double = 0.3) -> UIImage {
        let key = Key(ink: ink, step: Int((min(max(breadth, 0), 1) * Double(steps)).rounded()))
        if let image = images[key] { return image }
        if images.count > 48 { images.removeAll() }
        let points = points(of: ink, breadth: CGFloat(key.step) / CGFloat(steps))
        let stroke = PKStroke(ink: PKInk(ink, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .distantPast))
        var image = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = PKDrawing(strokes: [stroke]).image(from: CGRect(origin: .zero, size: size), scale: 3)
        }
        images[key] = image
        return image
    }

    private enum Swell { case none, ends, down }

    /// A nib in PencilKit's own measure, in which a pen under 2 leaves no mark and a pencil writes broader than its size.
    private struct Nib {
        var least: CGFloat
        var most: CGFloat
        var opacity: CGFloat = 1
        var swell = Swell.none
    }

    private static func nib(of ink: PKInkingTool.InkType) -> Nib {
        switch ink {
        case .pen: Nib(least: 3, most: 10, swell: .ends)
        case .monoline: Nib(least: 2.6, most: 6.5)
        case .fountainPen: Nib(least: 4.5, most: 11, swell: .down)
        case .pencil: Nib(least: 2, most: 6, swell: .ends)
        case .marker: Nib(least: 5, most: 15)
        case .crayon: Nib(least: 3.5, most: 10, swell: .ends)
        case .watercolor: Nib(least: 3.5, most: 11, opacity: 0.5, swell: .ends)
        default: Nib(least: 3.5, most: 10)
        }
    }

    /// A wave that settles as it goes, the way a pen is tried on a scrap of paper. A pen thins at its ends, a
    /// fountain pen broadens on its way down, and the rest keep one width.
    private static func points(of ink: PKInkingTool.InkType, breadth: CGFloat) -> [PKStrokePoint] {
        let nib = nib(of: ink), count = 72
        let broad = nib.least + (nib.most - nib.least) * breadth
        return (0...count).map { index in
            let along = CGFloat(index) / CGFloat(count), turn = along * .pi * 5
            let ends = min(1, min(along, 1 - along) * 7)
            let width: CGFloat = switch nib.swell {
            case .none: broad
            case .ends: max(broad * (0.6 + 0.4 * ends), min(broad, 2.4))
            case .down: max(broad * max(0, -cos(turn)) * (0.4 + 0.6 * ends), 2.6)
            }
            return PKStrokePoint(location: CGPoint(x: 9 + 74 * along, y: 16 - (8 - 2.5 * along) * sin(turn)), timeOffset: TimeInterval(along),
                                 size: CGSize(width: width, height: width), opacity: nib.opacity, force: 1, azimuth: 0, altitude: .pi / 2)
        }
    }
}

/// The kinds of ink a pen can have, as tools standing tip up in a roll of cloth, a pocket for each.
/// They wear the pen's colour. The pen's own kind stands out of its pocket, over a check mark on the cloth.
struct PenRoll: View {
    @Binding var kind: PKInkingTool.InkType
    let ink: Color
    let paper: Color
    /// At night the lining is dark, and the tools are edged in light.
    var night = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let height: CGFloat = 88
    private static let pocket: CGFloat = 30
    private static let shape = RoundedRectangle.plate

    var body: some View {
        let kinds = ToolPreset.kinds
        let edge = PenDrawing.edge(night: night, contrast: contrast)
        HStack(spacing: 0) {
            ForEach(kinds, id: \.self) { each in
                Button { kind = each } label: {
                    Canvas { context, size in
                        PenDrawing(kind: each, ink: ink, edge: edge, night: night).draw(in: &context, size: size)
                    }
                }
                .buttonStyle(PocketButtonStyle(isChosen: each == kind, reduceMotion: reduceMotion))
                .accessibilityLabel(Text(ToolPreset.name(of: each)))
                .accessibilityAddTraits(each == kind ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Label(ToolPreset.name(of: each), systemImage: ToolPreset.symbol(of: each)) }
            }
        }
        .frame(height: Self.height)
        .background(paper)
        .overlay(alignment: .bottom) { pocket(kinds) }
        .clipShape(Self.shape)
        .overlay { Self.shape.strokeBorder(Color.hairline, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Kind"))
    }

    /// The front of the pockets, with a check over the pen's own kind.
    private func pocket(_ kinds: [PKInkingTool.InkType]) -> some View {
        PocketCloth(count: kinds.count)
            .overlay {
                HStack(spacing: 0) {
                    ForEach(kinds, id: \.self) { each in
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .heavy))
                            .foregroundStyle(Color.primaryCloth)
                            .frame(width: 14, height: 14)
                            .background(Color.onPrimaryCloth, in: Circle())
                            .opacity(each == kind ? 1 : 0)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, PocketCloth.piping)
                .animation(Motion.quick, value: kind)
            }
            .frame(height: Self.pocket)
            .shadow(color: .black.opacity(0.2), radius: 1.5, y: -1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// A tool sits low in its pocket, comes up a little under a finger, and stands out of it when it is the pen's kind.
    private struct PocketButtonStyle: ButtonStyle {
        let isChosen: Bool
        let reduceMotion: Bool

        func makeBody(configuration: Configuration) -> some View {
            let drop: CGFloat = isChosen ? 3 : (configuration.isPressed ? 9 : 13)
            configuration.label
                .offset(y: drop)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .animation(Motion.adaptive(Motion.ribbon, reduceMotion: reduceMotion), value: drop)
        }
    }
}

/// The front of a row of pockets: cloth that swells a little between its seams, piped in mustard along its top edge.
struct PocketCloth: View {
    let count: Int

    static let piping: CGFloat = 3
    /// Shade at a pocket's seams and a little light on its middle.
    private static let swell: [Gradient.Stop] = [.init(color: .black.opacity(0.2), location: 0), .init(color: .black.opacity(0), location: 0.22),
                                                 .init(color: .white.opacity(0.09), location: 0.5), .init(color: .black.opacity(0), location: 0.78),
                                                 .init(color: .black.opacity(0.2), location: 1)]

    var body: some View {
        Rectangle()
            .fill(Color.primaryCloth)
            .clothWeave(in: Rectangle())
            .overlay { LinearGradient(colors: [.white.opacity(0.08), .black.opacity(0.12)], startPoint: .top, endPoint: .bottom) }
            .overlay {
                HStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { index in
                        LinearGradient(stops: Self.swell, startPoint: .leading, endPoint: .trailing)
                            .overlay(alignment: .leading) { if index > 0 { Rectangle().fill(.black.opacity(0.22)).frame(width: 1) } }
                    }
                }
            }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color.mustard)
                    .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.35)).frame(height: 1) }
                    .frame(height: Self.piping)
                    .shadow(color: .black.opacity(0.35), radius: 0.5, y: 1)
            }
    }
}
