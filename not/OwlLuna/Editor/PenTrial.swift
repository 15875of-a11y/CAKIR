import SwiftUI
import PencilKit

/// The slip of paper at the top of a pen's options: the line the pen writes as it is set, with the pen at the end of it.
/// Written on, the slip shows the writing instead, and the pen can be set another way between two words.
struct PenTrial: View {
    let pen: ToolPreset
    let kind: PKInkingTool.InkType
    /// The page is Chalkboard, or paper that Dark Mode turns dark: the slip is as the page is, and so is the ink.
    let onDark: Bool
    let turned: Bool
    /// What the pen is called and how it is set. At the largest text sizes they stand over the slip, where they have its whole width.
    let title: String
    let detail: String
    @State private var slip = TrialSlip()
    @AppStorage(SettingsKey.drawingInput) private var drawingInput: DrawingInput = .initial
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.colorSchemeContrast) private var contrast

    static let height: CGFloat = 112
    private static let shape = RoundedRectangle.bar

    var body: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Space.x2) {
                words
                paper(titled: false)
            }
        } else {
            paper(titled: true)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.headline).foregroundStyle(Color.ink)
            Text(detail).font(.footnote).foregroundStyle(Color.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func paper(titled: Bool) -> some View {
        let dark = onDark || turned, blank = slip.isBlank
        return ZStack(alignment: .topLeading) {
            TrialPaper(ground: ground, dark: dark)
            if let tool = pen.tool {
                Image(uiImage: TrialLine.image(of: tool, dark: dark))
                    .opacity(blank ? 1 : 0)
                TrialCanvas(slip: slip, tool: tool, policy: policy, dark: dark)
            }
            lyingPen(dark: dark)
                .opacity(blank ? 1 : 0)
                .allowsHitTesting(false)
            if titled {
                words
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: 186, alignment: .leading)
                    .padding(.leading, Space.x3)
                    .padding(.top, Space.x2)
                    .opacity(blank ? 1 : 0)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
        .overlay(alignment: .bottomTrailing) {
            if blank {
                Text("Write here to try it")
                    .font(.caption)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, Space.x3)
                    .padding(.bottom, Space.x2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            } else {
                Button("Clear") { slip.clear() }
                    .buttonStyle(.owlLuna(.secondary, compact: true))
                    .accessibilityIdentifier("editor.tools.pen.trial.clear")
                    .padding(Space.x1)
            }
        }
        .clipShape(Self.shape)
        .overlay { Self.shape.strokeBorder(contrast == .increased ? plateEdge(contrast) : Color.hairline, lineWidth: 1).allowsHitTesting(false) }
        .environment(\.colorScheme, dark ? .dark : .light)
        .animation(Motion.quick, value: blank)
    }

    private var ground: Color { onDark ? ToolSwatch.paper(onDark: true) : Color(uiColor: PageRenderer.paperColor(.white, night: turned)) }

    /// What may write on the slip, as on a page: what Draw With says, and on a Mac the pointer.
    private var policy: PKCanvasViewDrawingPolicy {
        guard !Device.isMac else { return .anyInput }
        switch drawingInput {
        case .system: return UIPencilInteraction.prefersPencilOnlyDrawing ? .pencilOnly : .anyInput
        default: return drawingInput.policy
        }
    }

    /// The pen with its tip where the line ends, running off the slip's corner as if a hand held it there.
    private func lyingPen(dark: Bool) -> some View {
        let ink = ToolSwatch.ink(pen, onDark: onDark, solid: true, turned: turned), size = CGSize(width: 64, height: 264)
        let edge = PenDrawing.edge(night: dark, contrast: contrast), mark = PenMark(pen)
        return Canvas { context, size in
            PenDrawing(kind: kind, ink: ink, edge: edge, night: dark, scale: 2.1, mark: mark, markAt: 33).draw(in: &context, size: size)
        }
        .frame(width: size.width, height: size.height)
        .shadow(color: .black.opacity(dark ? 0.6 : 0.3), radius: 5, x: -3, y: -5)
        .rotationEffect(.degrees(-122), anchor: UnitPoint(x: 0.5, y: 2 / size.height))
        .offset(x: TrialLine.end.x - size.width / 2, y: TrialLine.end.y - 2)
        .frame(width: 0, height: 0, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// Paper with a faint grid of dots.
private struct TrialPaper: View {
    let ground: Color
    let dark: Bool

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ground))
            var dots = Path()
            for x in stride(from: 8, to: size.width, by: 14) {
                for y in stride(from: 6, to: size.height, by: 14) { dots.addEllipse(in: CGRect(x: x - 0.7, y: y - 0.7, width: 1.4, height: 1.4)) }
            }
            context.fill(dots, with: .color(dark ? Color.white.opacity(0.2) : Color.labelInk.opacity(0.16)))
        }
        .accessibilityHidden(true)
    }
}

/// A wave that settles as it goes, the way a pen is tried on a scrap of paper, in the pen's own ink and as broad as it is set.
@MainActor
enum TrialLine {
    static let end = CGPoint(x: 168, y: 80)
    private static let size = CGSize(width: 184, height: PenTrial.height)
    /// The broadest it is drawn. A broader line would be a blot on a slip this small.
    private static let broadest: CGFloat = 22
    private static var images: [Key: UIImage] = [:]

    private struct Key: Hashable {
        let ink: PKInkingTool.InkType
        let color: UInt32
        let width: Int
        let dark: Bool
    }

    static func image(of tool: PKInkingTool, dark: Bool) -> UIImage {
        let key = Key(ink: tool.inkType, color: ToolPreset.bytes(of: tool.color), width: Int((tool.width * 10).rounded()), dark: dark)
        if let image = images[key] { return image }
        if images.count > 24 { images.removeAll() }
        var image = UIImage()
        UITraitCollection(userInterfaceStyle: dark ? .dark : .light).performAsCurrent {
            image = PKDrawing(strokes: [stroke(of: tool)]).image(from: CGRect(origin: .zero, size: size), scale: 3)
        }
        images[key] = image
        return image
    }

    /// A pencil pressed as in writing lets the grain of the paper through.
    static func stroke(of tool: PKInkingTool, press firm: CGFloat? = nil) -> PKStroke {
        let breadth = min(ShapeSnap.pointSize(for: tool), broadest), steps = 110
        let firm: CGFloat = firm ?? (tool.inkType == .pencil ? 0.55 : 1)
        let points = (0...steps).map { (index: Int) -> PKStrokePoint in
            let along = CGFloat(index) / CGFloat(steps), turn = along * .pi * 6
            let tail: CGFloat = min(1, (1 - along) * 25)
            let height: CGFloat = (13 - 5 * along) * (1 - along * 0.25) * tail
            // A hand sets the pen down and lifts it off, and presses a little harder on the way down.
            let ends: CGFloat = min(1, 0.45 + min(along, 1 - along) * 8), press: CGFloat = 1 - 0.14 * max(0, cos(turn))
            return PKStrokePoint(location: CGPoint(x: 16 + (end.x - 16) * along, y: end.y - height * sin(turn)), timeOffset: TimeInterval(along),
                                 size: CGSize(width: breadth, height: breadth), opacity: ends * press * firm, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKStroke(ink: PKInk(tool.inkType, color: tool.color), path: PKStrokePath(controlPoints: points, creationDate: .distantPast))
    }
}

/// What is written on the slip.
@MainActor
@Observable
final class TrialSlip: NSObject, PKCanvasViewDelegate {
    /// Nothing is written on it, nor being written.
    private(set) var isBlank = true
    @ObservationIgnored fileprivate weak var canvas: PKCanvasView?

    func clear() {
        canvas?.drawing = PKDrawing()
        isBlank = true
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) { isBlank = false }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        let blank = canvasView.drawing.strokes.isEmpty
        if isBlank != blank { isBlank = blank }
    }
}

private struct TrialCanvas: UIViewRepresentable {
    let slip: TrialSlip
    let tool: PKInkingTool
    let policy: PKCanvasViewDrawingPolicy
    let dark: Bool

    func makeUIView(context: Context) -> SlipCanvas {
        let canvas = SlipCanvas()
        canvas.isScrollEnabled = false
        canvas.minimumZoomScale = 1
        canvas.maximumZoomScale = 1
        canvas.bounces = false
        canvas.showsVerticalScrollIndicator = false
        canvas.showsHorizontalScrollIndicator = false
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.scrollsToTop = false
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.maximumSupportedContentVersion = .latest
        canvas.delegate = slip
        canvas.isAccessibilityElement = true
        canvas.accessibilityTraits = .allowsDirectInteraction
        canvas.accessibilityLabel = String(localized: "Writing Slip")
        canvas.accessibilityHint = String(localized: "Write here to try it")
        canvas.accessibilityIdentifier = "editor.tools.pen.trial"
        slip.canvas = canvas
        return canvas
    }

    func updateUIView(_ canvas: SlipCanvas, context: Context) {
        if (canvas.tool as? PKInkingTool) != tool { canvas.tool = tool }
        if canvas.drawingPolicy != policy { canvas.drawingPolicy = policy }
        let style: UIUserInterfaceStyle = dark ? .dark : .light
        if canvas.overrideUserInterfaceStyle != style { canvas.overrideUserInterfaceStyle = style }
    }

    /// Keeps nothing for Undo, so ⌘Z never takes back a stroke on a page because of the slip, and writing on it holds
    /// still whatever would scroll or move with the touch.
    final class SlipCanvas: PKCanvasView {
        override var undoManager: UndoManager? { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            var above = superview
            while let view = above {
                for pan in view.gestureRecognizers ?? [] where pan is UIPanGestureRecognizer { pan.require(toFail: drawingGestureRecognizer) }
                above = view.superview
            }
        }
    }
}

/// The leads a pencil can be given, each with what it shades, from the hardest to the softest.
struct PencilGrades: View {
    let pen: ToolPreset
    let onDark: Bool
    let turned: Bool
    let choose: (PencilGrade) -> Void
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let chosen = PencilGrade(pen), dark = onDark || turned
        VStack(alignment: .leading, spacing: Space.x2) {
            HStack {
                Text("Lead").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                Spacer(minLength: Space.x2)
                Text("Hard to soft").font(.subheadline).foregroundStyle(Color.textSecondary).lineLimit(1)
            }
            .accessibilityHidden(true)
            HStack(spacing: Space.x1) {
                ForEach(PencilGrade.allCases) { grade in
                    Button { choose(grade) } label: { cell(grade, isChosen: grade == chosen, dark: dark) }
                        .buttonStyle(.plain)
                        .hoverEffect(.lift)
                        .accessibilityLabel(Text(verbatim: grade.rawValue))
                        .accessibilityAddTraits(grade == chosen ? .isSelected : [])
                        .accessibilityIdentifier("editor.tools.pen.grade.\(grade.rawValue)")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Lead"))
        }
    }

    private func cell(_ grade: PencilGrade, isChosen: Bool, dark: Bool) -> some View {
        let shape = RoundedRectangle.track, paper = onDark ? ToolSwatch.paper(onDark: true) : Color(uiColor: PageRenderer.paperColor(.white, night: turned))
        return VStack(spacing: 2) {
            Image(uiImage: GradePatch.image(of: grade, color: pen.tint, dark: dark))
            Text(verbatim: grade.rawValue)
                .font(.caption.weight(.bold))
                .foregroundStyle(dark ? Color.white : Color.labelInk)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(paper, in: shape)
        .overlay { shape.strokeBorder(isChosen ? Color.accentColor : Color.hairline, lineWidth: isChosen ? 2 : 1) }
        .contentShape(shape)
    }
}

/// A patch shaded to and fro with a pencil of one grade, in the pencil's colour.
@MainActor
enum GradePatch {
    static let size = CGSize(width: 40, height: 28)
    private static var images: [Key: UIImage] = [:]

    private struct Key: Hashable {
        let grade: PencilGrade
        let color: UInt32
        let dark: Bool
    }

    static func image(of grade: PencilGrade, color: UInt32, dark: Bool) -> UIImage {
        let key = Key(grade: grade, color: color, dark: dark)
        if let image = images[key] { return image }
        if images.count > 48 { images.removeAll() }
        let stroke = Self.stroke(of: grade, color: color)
        var image = UIImage()
        UITraitCollection(userInterfaceStyle: dark ? .dark : .light).performAsCurrent {
            image = PKDrawing(strokes: [stroke]).image(from: CGRect(origin: .zero, size: size), scale: 3)
        }
        images[key] = image
        return image
    }

    static func stroke(of grade: PencilGrade, color: UInt32, press: CGFloat = 0.5) -> PKStroke {
        var pen = ToolPreset(ink: .pencil, color: color, width: grade.width)
        grade.set(&pen)
        return PKStroke(ink: PKInk(.pencil, color: pen.uiColor), path: PKStrokePath(controlPoints: points(width: pen.width, press: press), creationDate: .distantPast))
    }

    /// Eight slanting strokes without lifting the pencil, closer together than the lead is broad.
    private static func points(width: Double, press: CGFloat) -> [PKStrokePoint] {
        let turns = 9, steps = 9
        var points: [PKStrokePoint] = []
        for turn in 0..<turns {
            let from = corner(turn, of: turns), to = corner(turn + 1, of: turns)
            for step in 0..<steps {
                let along = CGFloat(step) / CGFloat(steps)
                let place = CGPoint(x: from.x + (to.x - from.x) * along, y: from.y + (to.y - from.y) * along)
                points.append(PKStrokePoint(location: place, timeOffset: Double(points.count) * 0.01, size: CGSize(width: width, height: width),
                                            opacity: press, force: 1, azimuth: 0, altitude: .pi / 2))
            }
        }
        return points
    }

    private static func corner(_ turn: Int, of turns: Int) -> CGPoint {
        let x: CGFloat = 6 + (size.width - 14) * CGFloat(turn) / CGFloat(turns)
        return turn % 2 == 0 ? CGPoint(x: x, y: size.height - 5) : CGPoint(x: x + 5, y: 5)
    }
}
