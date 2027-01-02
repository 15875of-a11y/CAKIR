import SwiftUI
import PencilKit

/// The pens that lie ready in the pen case, six to a row, each set the way it is mostly used.
enum ReadyPens: String, CaseIterable, Identifiable, Sendable {
    case pencils, coloured, pens, highlighters, paints
    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .pencils: "Pencils"
        case .coloured: "Coloured Pencils"
        case .pens: "Ballpoint and Fountain Pens"
        case .highlighters: "Highlighters"
        case .paints: "Crayons and Watercolours"
        }
    }

    var pens: [ToolPreset] {
        switch self {
        case .pencils: Self.graphite
        case .coloured: Self.leads
        case .pens: Self.inkPens
        case .highlighters: Self.markers
        case .paints: Self.crayons + Self.brushes
        }
    }

    private static let black: UInt32 = 0x0000_00FF, blue: UInt32 = 0x2747_B8FF, red: UInt32 = 0xC945_2FFF

    private static func pens(_ ink: PKInkingTool.InkType, width: Double? = nil, _ colors: [UInt32]) -> [ToolPreset] {
        let usual = width ?? Double(ink.defaultWidth)
        return colors.map { (color: UInt32) -> ToolPreset in ToolPreset(ink: ink, color: color, width: usual) }
    }

    /// A pencil of every lead, from the hardest to the softest.
    private static let graphite: [ToolPreset] = PencilGrade.allCases.map { (grade: PencilGrade) -> ToolPreset in
        var pen = ToolPreset(ink: .pencil, color: black, width: grade.width)
        grade.set(&pen)
        return pen
    }
    private static let leads = pens(.pencil, [red, 0xE07A_1FFF, 0x2F8F_4EFF, blue, 0x7A3E_9DFF, 0x7A52_30FF])
    private static let inkPens = pens(.pen, width: 2.7, [black, blue, red]) + pens(.monoline, [black]) + pens(.fountainPen, [black, blue])
    private static let markers = pens(.marker, width: 20, [0xFFD4_26FF, 0x7ED9_8BFF, 0xFF8F_B8FF, 0x7CC4_FFFF, 0xFFB0_5CFF, 0xC9A2_FFFF])
    private static let crayons = pens(.crayon, [red, 0xE8B0_23FF, 0x2F8F_4EFF])
    private static let brushes = pens(.watercolor, [0x3D8F_D9FF, 0xD957_8CFF, 0x7A3E_9DFF])
}

/// The pen case: the ready pens stand in their pockets, and sewn on the front of each is the line its pen writes.
/// The one that is touched goes in the tray and is taken up.
struct PenCase: View {
    let toolbox: Toolbox
    /// The page writes light, or Dark Mode turns its paper dark, and the pens wear their ink as it is there.
    let onDark: Bool
    let turned: Bool
    /// On a smaller iPad on its side the rows stand closer, so that all of them show at once.
    var isShort = false
    /// A pen like the one in hand, in another colour.
    let another: () -> Void
    @Environment(\.panelClose) private var close

    var body: some View {
        VStack(alignment: .leading, spacing: isShort ? Space.x2 : Space.x3) {
            ForEach(ReadyPens.allCases) { row in
                VStack(alignment: .leading, spacing: 6) {
                    Text(row.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.textSecondary)
                        .accessibilityAddTraits(.isHeader)
                    CaseRow(row: row, toolbox: toolbox, onDark: onDark, turned: turned) { pen in leave { take(pen) } }
                }
            }
            Button { leave(another) } label: {
                Label("Another Like the One in Hand", systemImage: "plus.square.on.square")
                    .lineLimit(3)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.owlLuna(.secondary, compact: true))
            .accessibilityIdentifier("editor.tools.case.same")
        }
        .padding(.horizontal, Space.x4)
        .padding(.vertical, isShort ? Space.x3 : Space.x4)
        .frame(width: 304 + Space.x4 * 2)
    }

    /// The case is shut first: with the last place in the tray taken, the button it opened from goes.
    private func leave(_ then: @escaping () -> Void) {
        if let close { close(then: then) } else { then() }
    }

    private func take(_ pen: ToolPreset) {
        guard toolbox.addPen(like: pen) != nil else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        AccessibilityNotification.Announcement(CaseRow.name(of: pen, light: onDark || turned)).post()
    }
}

/// One row of pockets.
private struct CaseRow: View {
    let row: ReadyPens
    let toolbox: Toolbox
    let onDark: Bool
    let turned: Bool
    let take: (ToolPreset) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let height: CGFloat = 88, pocket: CGFloat = 30
    private static let shape = RoundedRectangle.plate

    /// "Pencil, HB", and every other pen by its colour.
    static func name(of pen: ToolPreset, light: Bool) -> String {
        guard pen.tint == 0x0000_00FF, let grade = PencilGrade(pen) else { return pen.name(light: light) }
        return String(localized: "\(pen.kindName), \(grade.rawValue)")
    }

    var body: some View {
        let night = scheme == .dark && !onDark, edge = PenDrawing.edge(night: night, contrast: contrast)
        HStack(spacing: 0) {
            ForEach(Array(row.pens.enumerated()), id: \.element.id) { index, pen in
                let ink = ToolSwatch.ink(pen, onDark: onDark, solid: true, turned: turned), mark = PenMark(pen), name = Self.name(of: pen, light: onDark || turned)
                Button { take(pen) } label: {
                    Canvas { context, size in
                        PenDrawing(kind: pen.inkType ?? .pen, ink: ink, edge: edge, night: night, mark: mark).draw(in: &context, size: size)
                    }
                }
                .buttonStyle(CasePenStyle(reduceMotion: reduceMotion))
                .accessibilityLabel(Text(name))
                .accessibilityAddTraits(toolbox.shelf.holds(pen) ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Label(name, systemImage: pen.symbol) }
                .accessibilityIdentifier("editor.tools.case.\(row.rawValue).\(index + 1)")
            }
        }
        .frame(height: Self.height)
        .background(ToolSwatch.paper(onDark: onDark, night: night))
        .overlay(alignment: .bottom) { pockets }
        .clipShape(Self.shape)
        .overlay { Self.shape.strokeBorder(Color.hairline, lineWidth: 1).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(row.title))
    }

    private var pockets: some View {
        let dark = onDark || turned
        let paper = onDark ? ToolSwatch.paper(onDark: true) : Color(uiColor: PageRenderer.paperColor(.white, night: turned))
        return PocketCloth(count: row.pens.count)
            .overlay {
                HStack(spacing: 0) {
                    ForEach(row.pens) { pen in
                        Image(uiImage: CaseSample.image(of: pen, dark: dark))
                            .background(paper)
                            .clipShape(RoundedRectangle.thumb)
                            .overlay { RoundedRectangle.thumb.strokeBorder(.black.opacity(0.25), lineWidth: 0.5) }
                            .overlay(alignment: .topTrailing) { if toolbox.shelf.holds(pen) { check } }
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, PocketCloth.piping)
            }
            .frame(height: Self.pocket)
            .shadow(color: .black.opacity(0.2), radius: 1.5, y: -1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The tray has this pen already.
    private var check: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 7, weight: .heavy))
            .foregroundStyle(Color.primaryCloth)
            .frame(width: 12, height: 12)
            .background(Color.onPrimaryCloth, in: Circle())
            .overlay { Circle().strokeBorder(Color.primaryCloth, lineWidth: 1) }
            .offset(x: 4, y: -4)
    }

    /// A pen sits low in its pocket, and comes up under a finger.
    private struct CasePenStyle: ButtonStyle {
        let reduceMotion: Bool

        func makeBody(configuration: Configuration) -> some View {
            let drop: CGFloat = configuration.isPressed ? 2 : 8
            configuration.label
                .offset(y: drop)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .animation(Motion.adaptive(Motion.ribbon, reduceMotion: reduceMotion), value: drop)
        }
    }
}

/// The short line on a pocket, in its pen's own ink and as broad as it is set.
@MainActor
enum CaseSample {
    static let size = CGSize(width: 42, height: 18)
    private static var images: [Key: UIImage] = [:]

    private struct Key: Hashable {
        let pen: UUID
        let dark: Bool
    }

    static func image(of pen: ToolPreset, dark: Bool) -> UIImage {
        let key = Key(pen: pen.id, dark: dark)
        if let image = images[key] { return image }
        guard let tool = pen.tool else { return UIImage() }
        var image = UIImage()
        UITraitCollection(userInterfaceStyle: dark ? .dark : .light).performAsCurrent {
            image = PKDrawing(strokes: [stroke(of: tool)]).image(from: CGRect(origin: .zero, size: size), scale: 3)
        }
        images[key] = image
        return image
    }

    private static func stroke(of tool: PKInkingTool) -> PKStroke {
        let breadth = min(ShapeSnap.pointSize(for: tool), 10), steps = 48
        // A highlighter and a brush go straight, where a wave would run together.
        let swing: CGFloat = breadth > 6 ? 0 : 3.6
        // Pressed as in writing, each lead has its own grey.
        let press: CGFloat = tool.inkType == .pencil ? 0.36 : 1
        let points = (0...steps).map { (index: Int) -> PKStrokePoint in
            let along = CGFloat(index) / CGFloat(steps), turn = along * .pi * 5
            let ends: CGFloat = min(1, 0.5 + min(along, 1 - along) * 6)
            return PKStrokePoint(location: CGPoint(x: 6 + 30 * along, y: 9 - swing * sin(turn)), timeOffset: TimeInterval(along),
                                 size: CGSize(width: breadth, height: breadth), opacity: ends * press, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKStroke(ink: PKInk(tool.inkType, color: tool.color), path: PKStrokePath(controlPoints: points, creationDate: .distantPast))
    }
}
