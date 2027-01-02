import XCTest
import PencilKit
@testable import OwlLuna

/// Touch and hold on handwriting: it is caught, its card opens, and the tool that was in hand comes back.
@MainActor
final class HoldInkTests: XCTestCase {
    @MainActor
    private struct Editor {
        let session: EditorSession, controller: PageStackController, toolbox: Toolbox, page: UUID
        var document: NotebookDocument { session.document }
        var strokes: [PKStroke] { document.loadedInk(page)?.strokes ?? [] }
        /// A point of the first page, in the stack's points: the page stands 16 points into it.
        func hold(_ x: CGFloat, _ y: CGFloat) -> Bool { controller.holdInk(at: CGPoint(x: x + 16, y: y + 16)) }
    }

    /// Two words of two letters each on one line, and a word on the line under it. A letter is a slanting stroke.
    private var writing: [PKStroke] {
        [(100, 200), (110, 200), (140, 200), (150, 200), (100, 232), (110, 232)].map { x, foot in
            stroke(from: CGPoint(x: x, y: foot), to: CGPoint(x: x + 7, y: foot - 15), width: 2)
        }
    }

    private func openEditor(_ ink: [PKStroke]) async throws -> Editor {
        let flow = UserDefaults.standard.object(forKey: SettingsKey.pageFlow)
        UserDefaults.standard.set(PageFlow.continuous.rawValue, forKey: SettingsKey.pageFlow)
        addTeardownBlock { UserDefaults.standard.set(flow, forKey: SettingsKey.pageFlow) }
        let paper = PageDefaults(template: .blank, paperColor: .white, pageSize: .letter), root = temporaryRoot(self)
        let manifest = NotebookManifest(title: "Notes", defaults: paper, pages: [paper.newPage(), paper.newPage()])
        let package = NotebookPackage(root: root, id: manifest.id), page = manifest.pages[0].id
        try await package.create(manifest)
        _ = try await package.write(SaveSnapshot(manifest: manifest, ink: [page: PKDrawing(strokes: ink)]))
        let session = EditorSession(document: try await NotebookDocument.open(manifest.id, root: root))
        let toolbox = Toolbox(defaults: nil)
        let controller = PageStackController(session: session, toolbox: toolbox)
        session.canvas = controller
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 834, height: 1194)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        addTeardownBlock { @MainActor in window.isHidden = true }
        controller.view.layoutIfNeeded()
        await waitUntil { controller.canvas(forPage: 0)?.isLoaded == true }
        session.document.undoManager.groupsByEvent = false
        return Editor(session: session, controller: controller, toolbox: toolbox, page: page)
    }

    private func step(_ editor: Editor, _ change: () -> Void) {
        editor.document.undoManager.beginUndoGrouping()
        change()
        editor.document.undoManager.endUndoGrouping()
    }

    func testHeldWritingIsCaughtAndThePenComesBack() async throws {
        let editor = try await openEditor(writing), pen = editor.toolbox.choice
        XCTAssertNotNil(editor.toolbox.pen, "a pen is in hand")
        XCTAssertFalse(editor.hold(400, 500), "on bare paper nothing is held")
        XCTAssertNil(editor.session.inkMenu)
        XCTAssertEqual(editor.toolbox.choice, pen)

        XCTAssertTrue(editor.hold(104, 192))
        XCTAssertEqual(editor.session.inkSelectionCount, 2, "the word, and not the one beside it or under it")
        XCTAssertEqual(editor.session.inkMenu?.isHeld, true, "its card is open")
        XCTAssertTrue(editor.session.inkBarWaits, "and stands in for the bar")
        XCTAssertNil(editor.session.inkMenu?.pastePoint)
        XCTAssertEqual(editor.toolbox.choice, .lasso)
        XCTAssertFalse(editor.document.undoManager.canUndo, "holding is no change")

        editor.controller.releaseHeldInk()
        XCTAssertEqual(editor.session.inkSelectionCount, 0)
        XCTAssertEqual(editor.toolbox.choice, pen, "the pen is back at once")
        XCTAssertEqual(editor.strokes.count, 6)
    }

    func testAPenTakenUpMeanwhileStaysInHand() async throws {
        let editor = try await openEditor(writing), pens = editor.toolbox.shelf.usable
        editor.toolbox.take(.pen(pens[0].id))
        XCTAssertTrue(editor.hold(104, 192))
        editor.toolbox.take(.pen(pens[1].id))
        XCTAssertEqual(editor.session.inkSelectionCount, 0, "the writing is let go")
        XCTAssertEqual(editor.toolbox.choice, .pen(pens[1].id))
    }

    func testThePencilsSwitchesDontTakeNoteOfAHold() async throws {
        let editor = try await openEditor(writing), pen = editor.toolbox.choice
        editor.toolbox.take(.eraser)
        editor.toolbox.take(pen)
        XCTAssertTrue(editor.hold(104, 192))
        editor.controller.releaseHeldInk()
        editor.toolbox.switchPrevious()
        XCTAssertEqual(editor.toolbox.choice, .eraser, "the tool before the pen is the eraser still")
    }

    func testWithTheLassoInHandTheWritingStaysCaught() async throws {
        let editor = try await openEditor(writing)
        editor.toolbox.take(.lasso)
        XCTAssertTrue(editor.hold(144, 192))
        XCTAssertEqual(editor.session.inkMenu?.isHeld, false)
        XCTAssertFalse(editor.session.inkBarWaits, "the lasso's own bar stays")
        editor.controller.releaseHeldInk()
        XCTAssertEqual(editor.session.inkSelectionCount, 2)
        XCTAssertEqual(editor.toolbox.choice, .lasso)
    }

    func testTheStripThatWasOutComesBackWithThePen() async throws {
        let editor = try await openEditor(writing)
        editor.toolbox.setStrip(.underline, out: true)
        XCTAssertTrue(editor.hold(104, 192))
        XCTAssertNil(editor.toolbox.drag, "the strip is away while writing is held")
        editor.controller.releaseHeldInk()
        XCTAssertEqual(editor.toolbox.drag, .underline)
    }

    func testTheWholeLineIsCaughtFromAWordOfIt() async throws {
        let editor = try await openEditor(writing)
        XCTAssertTrue(editor.hold(104, 192))
        editor.session.inkMenu = nil
        editor.controller.catchWholeLines()
        XCTAssertEqual(editor.session.inkSelectionCount, 4, "both words, and not the line under them")
        XCTAssertEqual(editor.session.inkMenu?.isHeld, true, "and the card opens again")
    }

    func testAnUnderlineGoesUnderEachLineAsOneStep() async throws {
        let editor = try await openEditor(writing)
        XCTAssertTrue(editor.hold(104, 192))
        step(editor) { editor.controller.underlineInkSelection() }
        XCTAssertEqual(editor.strokes.count, 7)
        let line = try XCTUnwrap(editor.strokes.last), first = try XCTUnwrap(line.path.first?.location), last = try XCTUnwrap(line.path.last?.location)
        XCTAssertEqual(line.ink.color, editor.toolbox.underline.tool.color)
        XCTAssertEqual(first.x, 98, accuracy: 3)
        XCTAssertEqual(last.x, 119, accuracy: 3)
        XCTAssertEqual(first.y, 204, accuracy: 3, "just under the word")
        XCTAssertEqual(editor.session.inkSelectionCount, 2, "the word stays caught, without its line")
        editor.controller.releaseHeldInk()
        editor.document.undoManager.undo()
        XCTAssertEqual(editor.strokes.count, 6)

        editor.toolbox.take(.lasso)
        editor.controller.catchInk(inside: [CGPoint(x: 0, y: 0), CGPoint(x: 600, y: 0), CGPoint(x: 600, y: 600), CGPoint(x: 0, y: 600)])
        XCTAssertEqual(editor.session.inkSelectionCount, 6)
        step(editor) { editor.controller.underlineInkSelection() }
        XCTAssertEqual(editor.strokes.count, 8, "two lines of writing, two underlines")
    }

    func testCuttingHeldWritingGivesThePenBack() async throws {
        let editor = try await openEditor(writing), pen = editor.toolbox.choice
        let pasteboard = InkClipboard.pasteboard
        InkClipboard.pasteboard = UIPasteboard(name: UIPasteboard.Name("hold-ink"), create: true) ?? pasteboard
        addTeardownBlock { @MainActor in InkClipboard.pasteboard = pasteboard }
        XCTAssertTrue(editor.hold(104, 192))
        step(editor) { editor.controller.cutInkSelection() }
        XCTAssertEqual(editor.strokes.count, 4)
        XCTAssertEqual(InkClipboard.ink()?.strokes.count, 2)
        XCTAssertEqual(editor.toolbox.choice, pen)
        XCTAssertEqual(editor.session.inkSelectionCount, 0)
    }

    func testACopyOfHeldWritingStaysCaughtToBeMoved() async throws {
        let editor = try await openEditor(writing), pen = editor.toolbox.choice
        XCTAssertTrue(editor.hold(104, 192))
        step(editor) { editor.controller.duplicateInkSelection() }
        XCTAssertEqual(editor.strokes.count, 8)
        XCTAssertEqual(editor.session.inkSelectionCount, 2)
        XCTAssertEqual(editor.toolbox.choice, .lasso)
        editor.controller.clearInkSelection()
        XCTAssertEqual(editor.toolbox.choice, pen)
    }

    func testAPictureIsCutOutRoundHeldWriting() async throws {
        let editor = try await openEditor(writing)
        XCTAssertTrue(editor.hold(104, 192))
        editor.controller.cutOutInkSelection()
        editor.controller.releaseHeldInk()
        await waitUntil { editor.session.pageCut != nil }
        let cut = try XCTUnwrap(editor.session.pageCut)
        XCTAssertEqual(cut.width, 43, accuracy: 6, "the word and a little room round it")
        XCTAssertEqual(cut.picture.size.width, cut.width, accuracy: 1)
    }

    func testAnErasedPartOfAStrokeIsNotHeld() {
        var line = stroke(from: CGPoint(x: 0, y: 100), to: CGPoint(x: 200, y: 100), width: 2)
        line.mask = UIBezierPath(rect: CGRect(x: 0, y: 80, width: 80, height: 40))
        let marks = InkLasso.marks(of: PKDrawing(strokes: [line]))
        XCTAssertEqual(marks.count, 1)
        XCTAssertLessThan(marks.first?.box.maxX ?? 200, 90)
    }
}
