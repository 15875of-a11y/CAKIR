import XCTest
import PencilKit
@testable import OwlLuna

/// What a drag on the page does while a strip is out: the underline, the cut, and the shapes that bend.
@MainActor
final class PageDragTests: XCTestCase {
    private func freshToolbox() throws -> (Toolbox, UserDefaults) {
        let suite = "PageDragTests-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (Toolbox(defaults: defaults), defaults)
    }

    private func makeDocument() throws -> NotebookDocument {
        let root = StorageRoot(url: FileManager.default.temporaryDirectory.appending(path: "drag-tests-\(UUID().uuidString)", directoryHint: .isDirectory))
        addTeardownBlock { try? FileManager.default.removeItem(at: root.url) }
        let defaults = PageDefaults(template: .blank, paperColor: .white, pageSize: .letter)
        let manifest = NotebookManifest(title: "Drags", defaults: defaults, pages: [defaults.newPage()])
        return NotebookDocument(package: NotebookPackage(root: root, id: manifest.id), load: ManifestLoad(manifest: manifest))
    }

    // MARK: The underline

    func testAnUnderlineIsLevelUnlessTheDragClearlySlopes() {
        let start = CGPoint(x: 100, y: 200)
        XCTAssertEqual(Underline.end(from: start, to: CGPoint(x: 300, y: 212)), CGPoint(x: 300, y: 200), "a shaky drag gives a level line")
        XCTAssertEqual(Underline.end(from: start, to: CGPoint(x: 300, y: 300)), CGPoint(x: 300, y: 300), "a slope is kept")
        XCTAssertEqual(Underline.end(from: start, to: CGPoint(x: 20, y: 190)), CGPoint(x: 20, y: 200), "backwards too")
    }

    func testEachStyleDrawsItsLinesFromEndToEnd() throws {
        let start = CGPoint(x: 100, y: 200), end = CGPoint(x: 340, y: 204)
        for style in Underline.Style.allCases {
            let lines = Underline(style: style).lines(from: start, to: end), points = lines.flatMap { $0 }
            XCTAssertEqual(try XCTUnwrap(points.map(\.x).min()), 100, accuracy: 0.01, style.rawValue)
            XCTAssertEqual(try XCTUnwrap(points.map(\.x).max()), 340, accuracy: 0.01, style.rawValue)
            for point in points { XCTAssertEqual(point.y, 200, accuracy: 6, style.rawValue) }
        }
        XCTAssertEqual(Underline(style: .single).lines(from: start, to: end).count, 1)
        let double = Underline(style: .double).lines(from: start, to: end)
        XCTAssertEqual(double.count, 2)
        XCTAssertGreaterThan(double[1][0].y, double[0][0].y, "the second line is under the first")
        XCTAssertGreaterThan(Underline(style: .double).lines(from: end, to: start)[1][0].y, 200, "whichever way it is drawn")
        XCTAssertEqual(Underline(style: .wavy).lines(from: start, to: end).count, 1, "a wave is one stroke")
        let dashes = Underline(style: .dashed).lines(from: start, to: end)
        XCTAssertEqual(dashes.count, 16, "240 pt in dashes and gaps of about 8 pt")
        for dash in dashes { XCTAssertEqual(try XCTUnwrap(dash.last).x - dash[0].x, 240.0 / 31, accuracy: 0.01) }
        XCTAssertTrue(Underline().lines(from: start, to: start).isEmpty, "a tap draws nothing")
    }

    func testAnUnderlineHasItsOwnInkWhateverPenIsInHand() {
        let line = Underline(style: .single, color: Underline.tints[0].color)
        let stroke = line.strokes(from: .zero, to: CGPoint(x: 100, y: 0))[0]
        XCTAssertEqual(stroke.ink.inkType, .monoline)
        XCTAssertEqual(ToolPreset.bytes(of: stroke.ink.color), 0xE031_31FF, "red to begin with")
        XCTAssertEqual(ToolPreset.colorName(Underline.tints[0].color), "Red")
        XCTAssertEqual(Set(Underline.tints.map(\.id)).count, Underline.tints.count)
    }

    func testTheUnderlineIsKeptAndPutAwayByTakingUpAPen() throws {
        let (toolbox, defaults) = try freshToolbox()
        XCTAssertNil(toolbox.drag)
        XCTAssertEqual(toolbox.underline, Underline())
        toolbox.setStrip(.underline, out: true)
        XCTAssertEqual(toolbox.drag, .underline)
        XCTAssertTrue(toolbox.isPenResting, "the line has its own colour, so no pen is in hand")
        XCTAssertEqual(toolbox.penHelpersOn, [.underline])
        let wavy = Underline(style: .wavy, color: Underline.tints[1].color)
        toolbox.setUnderline(wavy)
        XCTAssertEqual(Toolbox(defaults: defaults).underline, wavy, "the next time it draws the same line")
        XCTAssertNil(Toolbox(defaults: defaults).drag, "but it is put away between launches")

        let pen = try XCTUnwrap(toolbox.shelf.usable.first)
        XCTAssertEqual(toolbox.choice, .pen(pen.id))
        toolbox.take(.pen(pen.id))
        XCTAssertNil(toolbox.drag, "the pen that rested is taken up again")

        toolbox.setStrip(.cut, out: true)
        XCTAssertEqual(toolbox.drag, .cut)
        XCTAssertNil(toolbox.shape)
        toolbox.setStrip(.shapes, out: true)
        XCTAssertNotNil(toolbox.shape, "one strip takes the other's place")
        XCTAssertFalse(toolbox.isPenResting, "a shape is drawn in the pen's ink")
        toolbox.take(.eraser)
        XCTAssertNil(toolbox.drag)
    }

    // MARK: The cut

    func testACutsAreaIsItsBoxWhicheverWayItIsDragged() {
        let box = CGRect(x: 20, y: 30, width: 200, height: 90)
        XCTAssertEqual(PageCut.area(from: CGPoint(x: 20, y: 30), to: CGPoint(x: 220, y: 120)), box)
        XCTAssertEqual(PageCut.area(from: CGPoint(x: 220, y: 30), to: CGPoint(x: 20, y: 120)), box)
        XCTAssertEqual(PageCut.area(from: CGPoint(x: 220, y: 120), to: CGPoint(x: 20, y: 30)), box)
    }

    func testACutIsThePieceOfThePageWithItsInk() async throws {
        let document = try makeDocument(), session = EditorSession(document: document), page = document.pages[0]
        let tool = PKInkingTool(.monoline, color: .red, width: 6)
        let drawing = PKDrawing(strokes: [ShapeSnap.stroke(through: SnappedShape.line(CGPoint(x: 60, y: 100), CGPoint(x: 260, y: 100)).controlPoints(startingNear: .zero), tool: tool)])
        _ = await document.ink(page.id)
        XCTAssertTrue(document.updateInk([page.id: drawing], actionName: "Write"))
        Toolbox.shared.setStrip(.cut, out: true)
        addTeardownBlock { @MainActor in Toolbox.shared.setStrip(.cut, out: false) }

        session.cut(CGRect(x: 50, y: 60, width: 6, height: 80), ofPage: page.id)
        await document.finishPendingWork()
        XCTAssertNil(session.pageCut, "a slip of the hand cuts nothing")
        XCTAssertEqual(Toolbox.shared.drag, .cut)

        session.cut(CGRect(x: 50, y: 60, width: 220, height: 80), ofPage: page.id)
        await document.finishPendingWork()
        let cut = try XCTUnwrap(session.pageCut)
        XCTAssertEqual(cut.width, 220)
        XCTAssertEqual(cut.picture.size.width / cut.picture.size.height, 220.0 / 80, accuracy: 0.02)
        XCTAssertNil(Toolbox.shared.drag, "the strip goes away with it")

        let before = document.pages[0].items.count
        try await session.place(cut)
        XCTAssertEqual(document.pages[0].items.count, before + 1)
        XCTAssertEqual(try XCTUnwrap(document.pages[0].items.last).size.width, 220, accuracy: 1, "as large as it was")
    }

    // MARK: The shapes that bend

    func testAConnectorRunsFromEndToEndWithAHead() throws {
        for kind in [ShapeKind.elbow, .curve] {
            for (a, b) in [(CGPoint(x: 0, y: 0), CGPoint(x: 200, y: 90)), (CGPoint(x: 200, y: 300), CGPoint(x: 120, y: 20))] {
                let points = kind.points(from: a, to: b, width: 2)
                XCTAssertEqual(points.first, a, kind.rawValue)
                XCTAssertTrue(points.contains(b), "\(kind.rawValue): its head is where the drag ended")
                let box = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y)).insetBy(dx: -24, dy: -24)
                for point in points { XCTAssertTrue(box.contains(point), "\(kind.rawValue) stays in its box") }
            }
            let level = kind.points(from: .zero, to: CGPoint(x: 200, y: 4), width: 2)
            XCTAssertEqual(level, ShapeKind.arrow.points(from: .zero, to: CGPoint(x: 200, y: 4), width: 2), "nearly level, an arrow does")
        }
    }

    func testARoundedRectangleClosesAndHasNoSharpCorner() throws {
        let points = ShapeKind.rounded.points(from: .zero, to: CGPoint(x: 160, y: 100))
        XCTAssertEqual(points.first, points.last)
        let corner = try XCTUnwrap(points.map { ShapeRecognizer.distance($0, CGPoint(x: 160, y: 100)) }.min())
        XCTAssertGreaterThan(corner, 5)
        XCTAssertEqual(try XCTUnwrap(points.map(\.x).max()), 160, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(points.map(\.y).max()), 100, accuracy: 0.01)
        XCTAssertEqual(ShapeKind.diamond.shape(from: .zero, to: CGPoint(x: 80, y: 60)),
                       .polygon([CGPoint(x: 40, y: 0), CGPoint(x: 80, y: 30), CGPoint(x: 40, y: 60), CGPoint(x: 0, y: 30)]))
    }

    // MARK: Symbols

    func testEverySymbolExists() {
        for name in ShapeKind.allCases.map(\.symbol) + ToolExtra.allCases.map(\.symbol) + ["seal", "plus.square.on.square", "doc.on.doc", "xmark"] {
            XCTAssertNotNil(UIImage(systemName: name), name)
        }
    }
}
