import SwiftUI

/// A card open on the page for ink: on what the lasso caught, or where bare paper was tapped or held to paste.
struct InkMenu: Equatable {
    /// What it opens beside, in the page view's points.
    var rect: CGRect
    /// Where in the page stack to paste. Nil on caught ink, which the card recolours, widens, cuts, copies, duplicates or deletes.
    var pastePoint: CGPoint?
    /// The clipboard holds a picture, not ink.
    var picture = false
    /// The ink was touched and held with another tool in hand: once the card has done its work it is let go, and the tool is back.
    var isHeld = false
}

/// Where a pasted picture goes: on the page that was held, or on a page of its own beside it.
enum PicturePlacing {
    case here, pageBefore, pageAfter
}

/// Lies clear over the pages and hangs the ink's card where the page stack says the ink or the tap is.
struct InkCard: View {
    let session: EditorSession
    /// Kept while the card closes, so its rows stay as they were until it has gone.
    @State private var last: InkMenu?
    /// The same for how the ink looked, once it has been let go.
    @State private var look: InkLook?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Color.clear
            .cardMenu((session.inkMenu ?? last)?.picture == true ? Text("Picture") : Text("Ink"),
                      isPresented: Binding(get: { session.inkMenu != nil }, set: { if !$0 { session.inkMenu = nil } }),
                      under: (session.inkMenu ?? last)?.rect ?? .zero, closed: { chosen in
                          // Put away with nothing chosen, held writing is let go. A card opened again by what was chosen keeps it.
                          if !chosen, session.inkMenu == nil { session.canvas?.releaseHeldInk() }
                      }) { rows }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: session.inkMenu) { _, menu in if let menu { last = menu } }
            .onChange(of: session.inkLook, initial: true) { _, now in if let now { look = now } }
            .task(id: session.inkMenu == nil) {
                guard session.inkMenu == nil, session.inkBarWaits else { return }
                try? await Task.sleep(for: .milliseconds(450))
                if !Task.isCancelled { session.inkBarWaits = false }
            }
    }

    @ViewBuilder
    private var rows: some View {
        if let menu = session.inkMenu ?? last, let point = menu.pastePoint, menu.picture {
            Button { session.canvas?.pastePicture(at: point, placing: .here) } label: { Label("Paste Here", systemImage: "doc.on.clipboard") }
                .accessibilityIdentifier("editor.picture.paste")
            Button { session.canvas?.pastePicture(at: point, placing: .pageBefore) } label: { Label("Paste as Page Before", systemImage: "arrow.up.doc") }
                .accessibilityIdentifier("editor.picture.pasteBefore")
            Button { session.canvas?.pastePicture(at: point, placing: .pageAfter) } label: { Label("Paste as Page After", systemImage: "arrow.down.doc") }
                .accessibilityIdentifier("editor.picture.pasteAfter")
        } else if let point = (session.inkMenu ?? last)?.pastePoint {
            Button { session.canvas?.pasteInk(at: point) } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                .accessibilityIdentifier("editor.ink.paste")
        } else {
            // At the largest text sizes the card is scrolled through, and starts with the ink's look.
            let isLarge = typeSize.isAccessibilitySize
            if isLarge {
                looks
                commands
            } else {
                MenuTiles { commands }
            }
            MenuBreak()
            Button { session.makeSticker?() } label: { Label("Create Element", systemImage: "seal") }
                .accessibilityIdentifier("editor.ink.keepSticker")
            Button {
                session.canvas?.cutOutInkSelection()
                session.canvas?.releaseHeldInk()
            } label: { Label("Take a Screenshot", systemImage: "camera.viewfinder") }
                .accessibilityIdentifier("editor.ink.picture")
            if (session.inkMenu ?? last)?.isHeld == true {
                Button {} label: { Label("Move and Resize", systemImage: "arrow.up.and.down.and.arrow.left.and.right") }
                    .accessibilityIdentifier("editor.ink.move")
            }
            Button { session.canvas?.catchWholeLines() } label: { Label("Select the Whole Line", systemImage: "text.line.first.and.arrowtriangle.forward") }
                .accessibilityIdentifier("editor.ink.line")
            MenuBreak()
            if !isLarge { looks }
            Button { session.readInk?() } label: { Label("Turn into Text", systemImage: "text.viewfinder") }
                .accessibilityIdentifier("editor.ink.read")
            if session.canMakeInkCard() {
                Button { session.makeInkCard?() } label: { Label("Make Flashcard", systemImage: "rectangle.on.rectangle.angled") }
                    .accessibilityIdentifier("editor.ink.flashcard")
            }
        }
    }

    /// How the ink looks, and the line under it.
    @ViewBuilder
    private var looks: some View {
        if !session.document.isReadOnly, let look = session.inkLook ?? look {
            InkColourRow(session: session, look: look)
            InkWidthRow(session: session, look: look)
            Button {
                session.canvas?.underlineInkSelection()
                session.canvas?.releaseHeldInk()
            } label: {
                Label { Text("Underline It") } icon: { Image(systemName: "underline").foregroundStyle(underlineColour) }
            }
            .accessibilityIdentifier("editor.ink.underline")
            MenuBreak()
        }
    }

    /// What is done to ink most often, side by side.
    @ViewBuilder
    private var commands: some View {
        Button {
            session.canvas?.copyInkSelection()
            session.canvas?.releaseHeldInk()
        } label: { Label("Copy", systemImage: "doc.on.doc") }
            .accessibilityIdentifier("editor.ink.copy")
        if !session.document.isReadOnly {
            Button { session.canvas?.cutInkSelection() } label: { Label("Cut", systemImage: "scissors") }
                .accessibilityIdentifier("editor.ink.cut")
            Button { session.canvas?.duplicateInkSelection() } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                .accessibilityIdentifier("editor.ink.duplicate")
            Button(role: .destructive) { session.canvas?.deleteInkSelection() } label: { Label("Delete", systemImage: "trash") }
                .accessibilityIdentifier("editor.ink.delete")
        }
    }

    /// The colour the underline is drawn in.
    private var underlineColour: Color { Color(uiColor: Toolbox.shared.underline.tool.color) }
}
