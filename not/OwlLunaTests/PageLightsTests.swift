import XCTest
import PencilKit
@testable import OwlLuna

/// Notes, cards and photos that lie light on a dark page: what is on them is shown as on light paper, and ink is kept as it was written.
@MainActor
final class PageLightsTests: XCTestCase {
    private let dark = PageDefaults(template: .blank, paperColor: .midnight, pageSize: .letter)
    private let red = UIColor(red: 201 / 255, green: 69 / 255, blue: 47 / 255, alpha: 1)

    private func item(_ content: PageItem.Content, x: CGFloat, y: CGFloat, width: CGFloat = 200, height: CGFloat = 200, turned: CGFloat = 0) -> PageItem {
        PageItem(content: content, center: CGPoint(x: x, y: y), size: CGSize(width: width, height: height), rotation: turned)
    }

    private func line(y: CGFloat, from left: CGFloat = 210, to right: CGFloat = 390, stamp: TimeInterval, ink: PKInk.InkType = .pen, color: UIColor = .black) -> PKStroke {
        let made = stroke(from: CGPoint(x: left, y: y), to: CGPoint(x: right, y: y), width: 12)
        return PKStroke(ink: PKInk(ink, color: color), path: PKStrokePath(controlPoints: Array(made.path), creationDate: Date(timeIntervalSince1970: stamp)))
    }

    /// A picture 60 by 40 that is see-through to the right of `part` of its width.
    private func picture(_ color: UIColor, covering part: CGFloat = 1) throws -> Data {
        let size = CGSize(width: 60, height: 40)
        let image = UIGraphicsImageRenderer(size: size, format: UIGraphicsImageRendererFormat(scale: 1, opaque: false)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size.width * part, height: size.height))
        }
        return try XCTUnwrap(image.pngData())
    }

    private func parts(_ color: UIColor) -> [CGFloat] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }

    /// Whether two colours are one to the eye and to a file: PencilKit may give a colour back in another colour space.
    private func isSame(_ one: UIColor?, _ other: UIColor) -> Bool {
        guard let one else { return false }
        return zip(parts(one), parts(other)).allSatisfy { abs($0 - $1) < 0.0005 }
    }

    /// A colour as PencilKit draws it where it shows ink light.
    private func shown(_ color: UIColor) -> UIColor { PKInkingTool.convertColor(color, from: .light, to: .dark) }

    private func luma(_ color: [Int]) -> Int { (color[0] * 30 + color[1] * 59 + color[2] * 11) / 100 }

    private func keep(_ text: String, named name: String) {
        guard let folder = ProcessInfo.processInfo.environment["TUR_CIKTI"] else { return }
        try? text.write(toFile: folder + "/\(name).txt", atomically: true, encoding: .utf8)
    }

    // MARK: What lies light

    func testWhatIsOnThePageIsLightDarkOrSeeThrough() throws {
        let assets = temporaryRoot(self).url
        for (name, data) in [("white.png", try picture(.white)), ("black.png", try picture(.black)), ("part.png", try picture(.white, covering: 0.4))] {
            try data.write(to: assets.appending(path: name))
        }
        func tone(_ content: PageItem.Content) -> ItemTone { ItemTone.of(item(content, x: 100, y: 100), assets: assets) }
        XCTAssertNil(ItemTone.known(item(.image(file: "white.png"), x: 100, y: 100), assets: assets), "nobody has looked at it yet")
        XCTAssertEqual(tone(.image(file: "white.png")), .light)
        XCTAssertEqual(ItemTone.known(item(.image(file: "white.png"), x: 100, y: 100), assets: assets), .light, "a picture is looked at once")
        XCTAssertEqual(tone(.image(file: "black.png")), .dark)
        XCTAssertEqual(tone(.image(file: "part.png")), .clear, "a cutout that covers little of its box")
        XCTAssertEqual(tone(.image(file: "late.png")), .clear)
        try picture(.white).write(to: assets.appending(path: "late.png"))
        XCTAssertEqual(tone(.image(file: "late.png")), .light, "a picture that came later is looked at again")

        for note in ["noteYellow", "notePink", "noteBlue", "noteMint", "noteLavender", "notePeach", "indexCard", "gridNote", "tornPaper", "bubble"] {
            XCTAssertEqual(tone(.sticker(note)), .light, note)
        }
        for drawn in ["star", "arrow", "ring", "underline", "sparkles", "paperclip", "cn.table.3x3", "cn.graph.axesGrid"] {
            XCTAssertEqual(tone(.sticker(drawn)), .clear, drawn)
        }
        XCTAssertEqual(tone(.sticker("cn.rule.mat.parabol")), .light, "a rule is written on a yellow card")
        XCTAssertEqual(tone(.text(TextBox(string: "Words"))), .clear)
        keep(Sticker.allCases.map { "\($0.rawValue) \(tone(.sticker($0.rawValue)))" }.joined(separator: "\n"), named: "isik-tonlar")
    }

    func testTheTopmostThingDecides() throws {
        let assets = temporaryRoot(self).url
        try picture(.black).write(to: assets.appending(path: "black.png"))
        let note = item(.sticker("noteYellow"), x: 300, y: 300, turned: .pi / 4), photo = item(.image(file: "black.png"), x: 300, y: 300, width: 60, height: 40)
        let lights = PageLights([note, photo], assets: assets)
        XCTAssertFalse(lights.isEmpty)
        XCTAssertFalse(lights.isLight(at: CGPoint(x: 300, y: 300)), "a dark photo lies on the note")
        XCTAssertTrue(lights.isLight(at: CGPoint(x: 300, y: 350)))
        XCTAssertTrue(lights.isLight(at: CGPoint(x: 300, y: 430)), "turned, the note's corner reaches there")
        XCTAssertFalse(lights.isLight(at: CGPoint(x: 390, y: 390)), "and no longer here")
        XCTAssertTrue(PageLights([photo, note], assets: assets).isLight(at: CGPoint(x: 300, y: 300)))
        XCTAssertTrue(PageLights([photo], assets: assets).isEmpty, "with nothing light on the page there is nothing to work out")
        XCTAssertTrue(PageLights([item(.sticker("star"), x: 300, y: 300)], assets: assets).isEmpty)
    }

    func testAnItemKnowsWhatItLiesOn() throws {
        let assets = temporaryRoot(self).url
        let words = PageItem.Content.text(TextBox(string: "F = m · a"))
        let below = item(words, x: 300, y: 300, width: 120, height: 30), note = item(.sticker("noteYellow"), x: 300, y: 300)
        let above = item(words, x: 300, y: 340, width: 120, height: 30), beside = item(words, x: 300, y: 600, width: 120, height: 30)
        let edge = item(words, x: 410, y: 340, width: 120, height: 30), coming = item(words, x: 300, y: 260, width: 120, height: 30)
        let lights = PageLights([below, note, above, beside, edge], assets: assets)
        XCTAssertTrue(lights.isUnder(above))
        XCTAssertFalse(lights.isUnder(beside))
        XCTAssertFalse(lights.isUnder(below), "the note lies over it")
        XCTAssertFalse(lights.isUnder(note), "and the note on the page itself")
        XCTAssertFalse(lights.isUnder(edge), "half of it hangs over the page")
        XCTAssertTrue(lights.isUnder(coming), "a new one goes on top")
    }

    func testAStrokeGoesWithWhereMostOfItLies() {
        let lights = PageLights([item(.sticker("noteYellow"), x: 300, y: 300)], assets: temporaryRoot(self).url)
        XCTAssertTrue(lights.takes(line(y: 300, stamp: 1)))
        XCTAssertTrue(lights.takes(line(y: 300, from: 250, to: 470, stamp: 1)))
        XCTAssertFalse(lights.takes(line(y: 300, from: 350, to: 590, stamp: 1)))
        XCTAssertFalse(lights.takes(line(y: 600, stamp: 1)))
        XCTAssertFalse(lights.takes(line(y: 300, stamp: 1, ink: .marker, color: .yellow)), "the highlighter goes over things as it is")
        var moved = line(y: 300, stamp: 1)
        moved.transform = CGAffineTransform(translationX: 0, y: 300)
        XCTAssertFalse(lights.takes(moved))
        XCTAssertFalse(lights.takes(PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: [], creationDate: .now))))
    }

    // MARK: The colours

    func testEveryInkComesBackJustAsItWasChosen() {
        var table: [String] = []
        for hex in ToolPreset.inks + ToolPreset.tints {
            for alpha: CGFloat in [1, 0.5] {
                let color = ToolPreset.uiColor(hex).withAlphaComponent(alpha), turned = TurnedInk.turned(color)
                XCTAssertEqual(TurnedInk.plain(turned), color, String(hex, radix: 16))
                XCTAssertNil(TurnedInk.plain(color), "and isn't taken for turned ink itself")
                XCTAssertEqual(TurnedInk.turned(color), turned)
                let own = parts(color), seen = parts(shown(turned)), off = zip(own, seen).map { abs($0 - $1) }.max() ?? 1
                XCTAssertLessThan(off, 0.12, "\(String(hex, radix: 16)) on a note is \(seen)")
                table.append("\(String(hex, radix: 16)) \(alpha): \(own) -> \(parts(turned)) -> \(seen) off \(off)")
            }
        }
        keep(table.joined(separator: "\n"), named: "isik-renkler")
        let written = PKStroke(ink: PKInk(.pencil, color: red), path: line(y: 300, stamp: 1).path), turned = TurnedInk.turned(written)
        XCTAssertTrue(TurnedInk.isTurned(turned))
        XCTAssertFalse(TurnedInk.isTurned(written))
        XCTAssertEqual(turned.ink.inkType, .pencil)
        XCTAssertEqual(TurnedInk.plain(turned).ink.color, written.ink.color, "through a stroke too")
        XCTAssertEqual(PKDrawing(strokes: [turned]).strokes.first.map(TurnedInk.isTurned), true, "and a drawing")
        let mark = PKStroke(ink: PKInk(.marker, color: .yellow), path: line(y: 300, stamp: 1).path)
        XCTAssertFalse(TurnedInk.isTurned(TurnedInk.turned(mark)))
    }

    // MARK: Pictures of a page

    func testPicturesOfADarkPageShowWhatIsOnANoteDark() throws {
        var page = dark.newPage()
        let words = TextBox(string: "████", fontSize: 30)
        page.items = [item(.sticker("noteYellow"), x: 300, y: 300, width: 240, height: 240), item(.text(words), x: 300, y: 360, width: 160, height: 40),
                      item(.text(words), x: 300, y: 700, width: 160, height: 40)]
        let ink = PKDrawing(strokes: [line(y: 260, stamp: 1), line(y: 600, stamp: 2)]), assets = temporaryRoot(self).url
        func shades(_ image: UIImage) throws -> [Int] {
            let picture = try XCTUnwrap(image.cgImage), width = picture.width, height = picture.height
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            bytes.withUnsafeMutableBytes { raw in
                let ctx = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                ctx?.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            let scale = CGFloat(width) / page.size.width
            return [CGPoint(x: 300, y: 260), CGPoint(x: 300, y: 300), CGPoint(x: 255, y: 360), CGPoint(x: 300, y: 600), CGPoint(x: 300, y: 650), CGPoint(x: 255, y: 700)].map { spot in
                let start = (Int(spot.y * scale) * width + Int(spot.x * scale)) * 4
                return luma([Int(bytes[start]), Int(bytes[start + 1]), Int(bytes[start + 2])])
            }
        }
        let black = try shades(PageRenderer.image(of: page, ink: ink, assets: assets, width: 612))
        XCTAssertLessThan(black[0], 70, "ink on the note is dark")
        XCTAssertGreaterThan(black[1], 170, "the note is light")
        XCTAssertLessThan(black[2], 90, "and so is type on it")
        XCTAssertGreaterThan(black[3], 180, "ink on the page itself is light")
        XCTAssertLessThan(black[4], 60)
        XCTAssertGreaterThan(black[5], 180)

        page.paperColor = .white
        let white = try shades(PageRenderer.image(of: page, ink: ink, assets: assets, width: 612))
        XCTAssertLessThan(white[0], 70)
        XCTAssertLessThan(white[3], 70, "on a light page nothing changes")
        let night = try shades(PageRenderer.image(of: page, ink: ink, assets: assets, width: 612, night: true))
        XCTAssertLessThan(night[0], 70, "nor on the note of a light page shown dark")
        XCTAssertGreaterThan(night[3], 180)
    }

    func testAnSVGOfADarkPageHasItsInkOnANoteDark() {
        var page = dark.newPage()
        page.items = [item(.sticker("noteYellow"), x: 300, y: 300, width: 240, height: 240)]
        let ink = PKDrawing(strokes: [line(y: 260, stamp: 1, color: red), line(y: 600, stamp: 2, color: red)])
        let svg = String(decoding: PageSVG.data(for: page, ink: ink, assets: temporaryRoot(self).url, title: "Note"), as: UTF8.self)
        let onNote = SVGText.color(shown(TurnedInk.turned(ink.strokes[0].ink.color))).hex, onPage = SVGText.color(shown(ink.strokes[1].ink.color)).hex
        XCTAssertNotEqual(onNote, onPage)
        XCTAssertTrue(svg.contains(onNote), onNote)
        XCTAssertTrue(svg.contains(onPage), onPage)
    }

    // MARK: On the page

    private func isTurned(_ canvas: PageCanvasView) -> [Bool] { canvas.drawing.strokes.map(TurnedInk.isTurned) }

    /// How light the window is at a point of the page.
    private func shade(_ x: CGFloat, _ y: CGFloat, on open: OpenPage) throws -> Int {
        let window = try XCTUnwrap(open.controller.view.window), scale = open.canvas.zoomScale
        return luma(Screen(window).color(at: open.canvas.convert(CGPoint(x: x * scale, y: y * scale), to: nil)))
    }

    private func putDown(_ note: PageItem, on open: OpenPage) {
        open.document.updateItems(onPage: open.page, actionName: "Add Sticker") { $0.append(note) }
    }

    private func settle(_ canvas: PageCanvasView) async {
        await waitUntil(after: 0.3) { !canvas.awaitsLight && !canvas.canvasRest.isWaiting }
    }

    func testInkOnANoteIsShownDarkAndKeptAsItWasWritten() async throws {
        let open = try await OpenPage.open(self, ink: [line(y: 260, stamp: 1), line(y: 300, stamp: 2, color: red), line(y: 600, stamp: 3)], paper: .midnight)
        let canvas = open.canvas, written = open.ink.map(\.ink.color)
        XCTAssertEqual(isTurned(canvas), [false, false, false])
        putDown(item(.sticker("noteYellow"), x: 300, y: 300, width: 240, height: 240), on: open)
        await waitUntil { self.isTurned(canvas) == [true, true, false] }
        XCTAssertEqual(isTurned(canvas), [true, true, false])
        XCTAssertEqual(canvas.ink.strokes.map(\.ink.color), written, "the page's ink comes back in the colours it was written in")
        XCTAssertEqual(open.ink.map(\.ink.color), written)
        await waitUntil(20) { (try? self.shade(300, 260, on: open)).map { $0 < 90 } == true }
        XCTAssertLessThan(try shade(300, 260, on: open), 90, "black ink on the note")
        XCTAssertGreaterThan(try shade(300, 340, on: open), 170, "the note")
        XCTAssertGreaterThan(try shade(300, 600, on: open), 170, "and black ink on the page, which is written light")
        open.controller.view.window.map { keepPicture(of: $0, named: "isik-birim-1") }

        canvas.take(PKEraserTool(.vector), ruler: false, highlighterOnly: false)
        XCTAssertEqual(canvas.ink.strokes.map(\.ink.color), written)
        XCTAssertEqual(isTurned(canvas), [true, true, false], "an eraser in hand changes nothing of it")
        canvas.take(PKInkingTool(.pen, color: .black, width: 3), ruler: false, highlighterOnly: false)

        open.document.undoManager.undo()
        await waitUntil { self.isTurned(canvas) == [false, false, false] }
        XCTAssertEqual(isTurned(canvas), [false, false, false], "with the note gone it is as light as the rest")
        XCTAssertEqual(open.ink.map(\.ink.color), written)
        await waitUntil(20) { (try? self.shade(300, 260, on: open)).map { $0 > 170 } == true }
        XCTAssertGreaterThan(try shade(300, 260, on: open), 170)
    }

    func testThePenTakesTheInkForWhereItComesDown() async throws {
        let open = try await OpenPage.open(self, ink: [line(y: 600, stamp: 1)], paper: .midnight)
        let canvas = open.canvas, scale = canvas.zoomScale
        putDown(item(.sticker("noteYellow"), x: 300, y: 300, width: 240, height: 240), on: open)
        await waitUntil { !canvas.lights.isEmpty }
        canvas.take(PKInkingTool(.pen, color: red, width: 6), ruler: false, highlighterOnly: false)
        func comeDown(_ x: CGFloat, _ y: CGFloat) throws -> PKInkingTool {
            XCTAssertNotNil(canvas.hitTest(CGPoint(x: x * scale, y: y * scale), with: nil))
            return try XCTUnwrap(canvas.tool as? PKInkingTool)
        }
        XCTAssertNil(TurnedInk.plain(try comeDown(300, 600).color))
        let pen = try comeDown(300, 300)
        XCTAssertTrue(isSame(TurnedInk.plain(pen.color), red))
        XCTAssertEqual(pen.width, 6)
        XCTAssertEqual(pen.inkType, .pen)

        // The stroke as PencilKit hands it over, in the pen's own ink.
        await open.draw(line(y: 320, stamp: 2, color: pen.color))
        XCTAssertEqual(open.ink.count, 2)
        XCTAssertTrue(isSame(open.ink.last?.ink.color, red), "the page keeps it as the pen is set")
        XCTAssertEqual(isTurned(canvas), [false, true])
        XCTAssertNil(TurnedInk.plain(try comeDown(300, 650).color), "off the note it writes light again")

        // One that comes down on the note and is written beside it, and one the other way about.
        let lit = try comeDown(300, 400)
        await open.draw(line(y: 500, stamp: 3, color: lit.color))
        XCTAssertTrue(isSame(open.ink.last?.ink.color, red))
        await settle(canvas)
        XCTAssertEqual(isTurned(canvas), [false, true, false], "it is put right when the page is at rest")
        let unlit = try comeDown(300, 500)
        XCTAssertNil(TurnedInk.plain(unlit.color))
        await open.draw(line(y: 280, stamp: 4, color: unlit.color))
        await settle(canvas)
        XCTAssertEqual(isTurned(canvas), [false, true, false, true])
        XCTAssertEqual(canvas.ink.strokes.map { parts($0.ink.color) }, open.ink.map { parts($0.ink.color) })

        open.document.undoManager.undo()
        open.document.undoManager.undo()
        await waitUntil { canvas.drawing.strokes.count == 2 }
        XCTAssertEqual(isTurned(canvas), [false, true])
        XCTAssertTrue(isSame(open.ink.last?.ink.color, red))

        canvas.take(PKInkingTool(.marker, color: .yellow, width: 20), ruler: false, highlighterOnly: false)
        _ = canvas.hitTest(CGPoint(x: 300 * scale, y: 300 * scale), with: nil)
        XCTAssertEqual(canvas.tool as? PKInkingTool, PKInkingTool(.marker, color: .yellow, width: 20))
    }

    func testAColourPencilKitGivesBackAShadeOffIsStillTaken() {
        let pen = TurnedInk.turned(PKInkingTool(.pen, color: red, width: 3)), own = parts(pen.color)
        let drawn = UIColor(red: own[0] + 0.004, green: own[1] - 0.003, blue: own[2] + 0.002, alpha: own[3])
        let landed = PKStroke(ink: PKInk(.pen, color: drawn), path: line(y: 300, stamp: 1).path)
        XCTAssertFalse(TurnedInk.isTurned(landed))
        TurnedInk.learn(PKStroke(ink: PKInk(.pen, color: .blue), path: landed.path), drawnBy: pen)
        XCTAssertNil(TurnedInk.plain(.blue), "another colour isn't")
        TurnedInk.learn(landed, drawnBy: pen)
        XCTAssertTrue(isSame(TurnedInk.plain(landed).ink.color, red))
    }

    func testAPhotoIsLookedAtOffTheMainThread() async throws {
        let open = try await OpenPage.open(self, ink: [line(y: 300, stamp: 1)], paper: .chalkboard)
        let file = try await open.document.package.writeAsset(try picture(.white), ext: "png")
        putDown(item(.image(file: file), x: 300, y: 300, width: 240, height: 160), on: open)
        await waitUntil { self.isTurned(open.canvas) == [true] }
        XCTAssertEqual(isTurned(open.canvas), [true], "once it has been looked at, the ink on it is dark")
        await waitUntil(20) { (try? self.shade(300, 300, on: open)).map { $0 < 90 } == true }
        XCTAssertLessThan(try shade(300, 300, on: open), 90)
    }

    func testLightPagesAndCharcoalKeepTheirInkAsItIs() async throws {
        for paper in [PaperColor.white, .charcoal] {
            let open = try await OpenPage.open(self, ink: [line(y: 300, stamp: 1)], paper: paper)
            putDown(item(.sticker("noteYellow"), x: 300, y: 300, width: 240, height: 240), on: open)
            try? await Task.sleep(for: .seconds(0.4))
            XCTAssertTrue(open.canvas.lights.isEmpty, paper.rawValue)
            XCTAssertEqual(isTurned(open.canvas), [false], paper.rawValue)
            _ = open.canvas.hitTest(CGPoint(x: 300 * open.canvas.zoomScale, y: 300 * open.canvas.zoomScale), with: nil)
            XCTAssertNil((open.canvas.tool as? PKInkingTool).flatMap { TurnedInk.plain($0.color) }, paper.rawValue)
        }
    }
}
