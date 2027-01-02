import PencilKit
import SwiftUI

/// Scratch paper beside the page: written on with the tool in hand, and put on the page or made a sticker of when it was worth it.
struct ScratchCard: View {
    let session: EditorSession
    let tools: DeskTools
    let band: AnyGesture<Void>
    let makeSticker: (StickerDraft) -> Void
    @AppStorage(SettingsKey.drawingInput) private var drawingInput: DrawingInput = .initial

    var body: some View {
        // The ink is as light or dark as on the page, and so is the paper.
        let light = session.inkIsLight, night = session.paperIsNight, blank = tools.scratch.strokes.isEmpty
        DeskCard(tool: .scratch, band: band, close: tools.putCardAway) {
            Button { tools.isLarge.toggle() } label: {
                Label(tools.isLarge ? "Smaller" : "Larger", systemImage: tools.isLarge ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
            }
            .accessibilityIdentifier("desk.scratch.size")
        } content: {
            ZStack {
                DottedPaper(ground: light ? ToolSwatch.paper(onDark: true) : Color(uiColor: PageRenderer.paperColor(.white, night: night)), dark: light || night)
                ScratchCanvas(ink: tools.scratch, policy: drawingInput.offPagePolicy, dark: light || night) { ink, goesOn in tools.scratchChanged(to: ink, goesOn: goesOn) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            HStack(spacing: Space.x1) {
                Button { tools.undoScratch() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                    .disabled(!tools.canUndoScratch)
                    .accessibilityIdentifier("desk.scratch.undo")
                Button { tools.clearScratch() } label: { Label("Clear", systemImage: "trash") }
                    .disabled(blank)
                    .accessibilityIdentifier("desk.scratch.clear")
                Button { stick() } label: { Label("Make Sticker", systemImage: "seal") }
                    .disabled(blank)
                    .accessibilityIdentifier("desk.scratch.sticker")
                Spacer(minLength: Space.x1)
                Button("Place on Page") { if session.placeScratch(tools.scratch) { tools.putCardAway() } }
                    .buttonStyle(.owlLuna(.primary, compact: true))
                    .disabled(blank || session.document.isReadOnly)
                    .accessibilityIdentifier("desk.scratch.place")
            }
            .buttonStyle(.barIcon)
            .padding(.leading, Space.x1)
            .padding(.trailing, Space.x3)
            .frame(minHeight: 48)
            .overlay(alignment: .top) { Rectangle().fill(Color.hairline).frame(height: 1) }
        }
    }

    private func stick() {
        let ink = session.scratchInk(tools.scratch)
        if !ink.strokes.isEmpty { makeSticker(StickerDraft(ink: ink)) }
    }
}

/// The paper's canvas. It keeps the drawing it is given, and tells of every stroke written or rubbed out on it.
private struct ScratchCanvas: UIViewRepresentable {
    let ink: PKDrawing
    let policy: PKCanvasViewDrawingPolicy
    let dark: Bool
    let changed: (PKDrawing, Bool) -> Void

    func makeCoordinator() -> Hand { Hand() }

    func makeUIView(context: Context) -> PaperSlipCanvas {
        let canvas = PaperSlipCanvas.onSlip()
        canvas.delegate = context.coordinator
        canvas.isAccessibilityElement = true
        canvas.accessibilityTraits = .allowsDirectInteraction
        canvas.accessibilityLabel = String(localized: "Scratch Paper")
        canvas.accessibilityIdentifier = "desk.scratch.canvas"
        context.coordinator.follow(canvas)
        return canvas
    }

    func updateUIView(_ canvas: PaperSlipCanvas, context: Context) {
        let hand = context.coordinator
        hand.changed = changed
        if canvas.drawingPolicy != policy { canvas.drawingPolicy = policy }
        let style: UIUserInterfaceStyle = dark ? .dark : .light
        if canvas.overrideUserInterfaceStyle != style { canvas.overrideUserInterfaceStyle = style }
        hand.put(ink, on: canvas)
        canvas.accessibilityValue = String(localized: "\(ink.strokes.count) strokes")
    }

    /// Holds the tray's tool over the paper.
    @MainActor
    final class Hand: NSObject, PKCanvasViewDelegate {
        var changed: (PKDrawing, Bool) -> Void = { _, _ in }
        private weak var canvas: PKCanvasView?
        /// The ink last given to the canvas or told of, and the same as the canvas has it, which needn't compare as equal.
        private var given = PKDrawing()
        private var known = PKDrawing()
        private var isPutting = false
        /// The eraser is going over the paper and has taken something off.
        private var rubs = false

        func follow(_ canvas: PKCanvasView) {
            self.canvas = canvas
            takeTool()
            NotificationCenter.default.addObserver(self, selector: #selector(takeTool), name: Toolbox.didChange, object: Toolbox.shared)
        }

        @objc private func takeTool() { canvas?.tool = Toolbox.shared.tool }

        func put(_ ink: PKDrawing, on canvas: PKCanvasView) {
            guard ink != given else { return }
            given = ink
            isPutting = true
            canvas.drawing = ink
            isPutting = false
            known = canvas.drawing
        }

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) { rubs = false }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            let now = canvasView.drawing
            guard !isPutting, now != known else { return }
            given = now
            known = now
            changed(now, rubs)
            rubs = canvasView.tool is PKEraserTool
        }
    }
}
