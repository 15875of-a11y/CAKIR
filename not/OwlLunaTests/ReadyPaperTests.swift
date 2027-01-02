import XCTest
import PencilKit
@testable import OwlLuna

/// The dark sheets the app comes with, and light ink on any dark paper.
@MainActor
final class ReadyPaperTests: XCTestCase {
    private func makeDocument(_ root: StorageRoot) async throws -> NotebookDocument {
        let manifest = NotebookManifest(title: "TYT", defaults: PageDefaults(template: .blank, paperColor: .white, pageSize: .a4),
                                        pages: [.template(.blank, color: .white, size: .a4)])
        try await NotebookPackage(root: root, id: manifest.id).create(manifest)
        return try await NotebookDocument.open(manifest.id, root: root)
    }

    /// How light a picture of a page is at a point of it, from 0 to 1.
    private func light(_ image: UIImage, at point: CGPoint, of page: NotebookPage) throws -> CGFloat {
        let whole = try XCTUnwrap(image.cgImage), pixels = CGFloat(whole.width) / page.size.width
        let spot = try XCTUnwrap(whole.cropping(to: CGRect(x: (point.x * pixels).rounded(), y: (point.y * pixels).rounded(), width: 1, height: 1)))
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue))
        ctx.draw(spot, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return CGFloat(try XCTUnwrap(ctx.data).load(as: UInt8.self)) / 255
    }

    private func sheet(_ name: String, dark share: CGFloat, in root: StorageRoot) throws -> CustomPaper {
        let size = PageSize.a4.points, url = FileManager.default.temporaryDirectory.appending(path: "\(name) \(UUID().uuidString.prefix(4)).pdf")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        try UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).writePDF(to: url) { context in
            context.beginPage()
            UIColor(white: 0.1, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height * share))
        }
        return try PaperShelf.add(file: url, to: root)
    }

    func testTheReadySheetsAreInTheApp() throws {
        XCTAssertEqual(ReadyPaper.all.map(\.id), ["cakir.soru-6", "cakir.soru-4", "cakir.konu-anlatim"], "notebooks keep these names")
        let root = temporaryRoot(self)
        for paper in ReadyPaper.all {
            let document = try XCTUnwrap(CGPDFDocument(paper.url as CFURL), paper.id)
            XCTAssertEqual(document.numberOfPages, 1, paper.id)
            let size = PageRenderer.displaySize(of: try XCTUnwrap(document.page(at: 1)))
            XCTAssertEqual(size.width, paper.size.width, accuracy: 0.1)
            XCTAssertEqual(size.height, paper.size.height, accuracy: 0.1)
            XCTAssertEqual(PaperShelf.paper(paper.id, in: root)?.name, paper.name, "Quick Note finds it again by its name")
            XCTAssertTrue(ReadyPaper.has(paper.id))
        }
        XCTAssertEqual(PaperShelf.list(root), [], "they aren't among the user's own")
        XCTAssertFalse(ReadyPaper.has(nil))
    }

    func testAPageOnAReadySheetIsWrittenOnInLightInk() async throws {
        let document = try await makeDocument(temporaryRoot(self)), session = EditorSession(document: document)
        let ink = PKDrawing(strokes: [stroke(from: CGPoint(x: 120, y: 420), to: CGPoint(x: 400, y: 420), width: 10)])
        let line = CGPoint(x: 260, y: 420), bare = CGPoint(x: 260, y: 450), assets = document.package.assetsDirectory
        for (index, paper) in ReadyPaper.all.enumerated() {
            try await session.addPage(after: index, paper: paper, size: nil)
            let page = document.pages[index + 1]
            XCTAssertEqual(page.paperID, paper.id)
            XCTAssertEqual(page.effectivePaperColor, .midnight, paper.id)
            XCTAssertEqual([false, true].map { page.inkAppearance(night: $0) }, [.dark, .dark])
            XCTAssertTrue(page.isDark(night: false))
            XCTAssertFalse(page.turnsDark(true), "it is dark as it is")
            for paperShown in [true, false] {
                let picture = PageRenderer.image(of: page, ink: ink, assets: assets, width: page.size.width, scale: 2, paper: paperShown)
                XCTAssertGreaterThan(try light(picture, at: line, of: page), 0.7, "a black pen writes light on \(paper.id)")
                XCTAssertLessThan(try light(picture, at: bare, of: page), 0.35, "\(paper.id) is dark")
            }
        }
        XCTAssertEqual(document.newPage(after: 1).paperColor, .midnight, "the next page carries on with the sheet")
        XCTAssertEqual(document.newPage(after: 1).background, document.pages[1].background)

        let page = document.pages[1]
        var options = NotebookExporter.Options()
        XCTAssertEqual(NotebookExporter.inkStyle(for: page, options: options).appearance, .dark)
        options.paper = false
        XCTAssertEqual(NotebookExporter.inkStyle(for: page, options: options).appearance, .dark, "a PDF is exported without the paper too, so its ink stays light")
        XCTAssertEqual(NotebookExporter.inkStyle(for: .template(.grid, color: .midnight, size: .a4), options: options).appearance, .light, "and a template isn't")
        document.setPaper(template: .grid, color: page.paperColor, forPage: page.id)
        XCTAssertEqual(document.pages[1].effectivePaperColor, .midnight, "a template put in its place stays dark")
    }

    func testANotebookRemembersTheColourOfItsPaper() {
        var defaults = PageDefaults(template: .grid, paperColor: .white, pageSize: .a4)
        defaults.paper = NotebookPaper(id: "cakir.soru-6", background: .pdf(file: "a.pdf", index: 0), size: PageSize.a4.points, color: .midnight)
        XCTAssertEqual(defaults.paper?.color, .midnight)
        XCTAssertEqual(defaults.newPage().effectivePaperColor, .midnight)
        defaults.paper = NotebookPaper(id: "light", background: .pdf(file: "a.pdf", index: 0), size: PageSize.a4.points)
        XCTAssertEqual(defaults.newPage().effectivePaperColor, .white)
        XCTAssertNil(defaults.extra["paper"]?["color"], "white is left out, as in the notebooks there are")
        let scan = NotebookPage(background: .pdf(file: "a.pdf", index: 0), paperColor: .charcoal, size: PageSize.a4.points)
        XCTAssertEqual(scan.effectivePaperColor, .white, "an imported PDF has no paper colour")
    }

    /// A planner made for the night comes in as a PDF like any other, and the black pen in hand has to show on it.
    func testABlackPDFThatIsBroughtInIsWrittenOnInLightInk() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        func brought(_ name: String, count: Int, isBlack: (Int) -> Bool) throws -> [NotebookPage] {
            let url = folder.appending(path: name), size = PageSize.a4.points
            try UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).writePDF(to: url) { context in
                for index in 0..<count {
                    context.beginPage()
                    UIColor(white: isBlack(index) ? 0.05 : 1, alpha: 1).setFill()
                    context.fill(CGRect(origin: .zero, size: size))
                    UIColor(white: 0.5, alpha: 1).setFill()
                    for line in 1..<20 { context.fill(CGRect(x: 40, y: CGFloat(line) * 40, width: size.width - 80, height: 1)) }
                }
            }
            return try PDFImport.pages(at: url, file: name)
        }
        let planner = try brought("planner.pdf", count: 20) { $0 != 11 }
        XCTAssertEqual(planner.indices.filter { planner[$0].effectivePaperColor != .midnight }, [11], "every page of a dark planner is looked at")
        let book = try brought("book.pdf", count: 30) { $0 == 0 }
        XCTAssertEqual(book.indices.filter { book[$0].effectivePaperColor == .midnight }, [0], "a black cover says nothing of the book")
        XCTAssertEqual(try brought("one.pdf", count: 1) { _ in true }.map(\.effectivePaperColor), [.midnight])

        let ink = PKDrawing(strokes: [stroke(from: CGPoint(x: 120, y: 420), to: CGPoint(x: 400, y: 420), width: 10)]), line = CGPoint(x: 260, y: 420)
        for (page, isBlack) in [(planner[3], true), (planner[11], false)] {
            XCTAssertEqual([false, true].map { page.inkAppearance(night: $0) }, isBlack ? [.dark, .dark] : [.light, .light])
            let shown = try light(PageRenderer.image(of: page, ink: ink, assets: folder, width: page.size.width, scale: 2), at: line, of: page)
            XCTAssertEqual(shown > 0.7, isBlack, "a black pen shows on it")
        }
    }

    func testDarkPaperOfOnesOwnIsWrittenOnInLightInk() async throws {
        let root = temporaryRoot(self), document = try await makeDocument(temporaryRoot(self))
        for (name, share, color) in [("Black", 1, PaperColor.midnight), ("Nearly", 0.9, .midnight), ("Half", 0.5, .white), ("Light", 0, .white)] as [(String, CGFloat, PaperColor)] {
            let paper = try sheet(name, dark: share, in: root)
            XCTAssertEqual(paper.color, .white, "how dark it is isn't known until it is used")
            let kept = try await document.keepCopy(of: paper)
            XCTAssertEqual(kept.color, color, name)
            XCTAssertEqual(kept.page().effectivePaperColor, color, name)
        }
    }

    func testEveryTemplateShowsItsRulesOnMidnight() throws {
        let assets = FileManager.default.temporaryDirectory
        for template in PaperTemplate.allCases where template != .blank {
            let page = NotebookPage.template(template, color: .midnight, size: .a4)
            let picture = try XCTUnwrap(PageRenderer.image(of: page, ink: PKDrawing(), assets: assets, width: 400, scale: 2).cgImage)
            let side = 100
            let ctx = try XCTUnwrap(CGContext(data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            ctx.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
            let cells = UnsafeRawBufferPointer(start: try XCTUnwrap(ctx.data), count: picture.width * picture.height)
            XCTAssertGreaterThan(cells.max() ?? 0, 44, "\(template) is ruled")
            XCTAssertGreaterThan(cells.reduce(0) { (sum: Int, cell: UInt8) -> Int in cell < 40 ? sum + 1 : sum }, side * side, "\(template) is dark")
        }
    }

    /// The sheets with a little writing on them, and every template on Midnight, to be looked at. Only where `TUR_CIKTI` names a folder for them.
    func testSheetsToLookAt() async throws {
        guard let folder = ProcessInfo.processInfo.environment["TUR_CIKTI"] else { throw XCTSkip("no folder for the pictures") }
        let document = try await makeDocument(temporaryRoot(self)), session = EditorSession(document: document)
        let inks: [(PKInkingTool.InkType, UIColor, CGFloat)] = [(.pencil, .black, 3), (.pen, .black, 3), (.pen, UIColor(hex: 0x1F5AE0), 3), (.pen, UIColor(hex: 0xD13438), 3),
                                                                (.marker, UIColor(hex: 0xFFE14D), 18)]
        var strokes: [PKStroke] = []
        for (row, (kind, color, width)) in inks.enumerated() {
            let points = (0..<60).map { (step: Int) -> PKStrokePoint in
                let along = CGFloat(step) / 59, x = 60 + along * 180, wave = CGFloat(sin(Double(along) * 20)) * 9
                return PKStrokePoint(location: CGPoint(x: x, y: 190 + CGFloat(row) * 26 + wave), timeOffset: TimeInterval(along), size: CGSize(width: width, height: width),
                                     opacity: 1, force: 1, azimuth: 0, altitude: .pi / 3)
            }
            strokes.append(PKStroke(ink: PKInk(kind, color: color), path: PKStrokePath(controlPoints: points, creationDate: .now)))
        }
        let ink = PKDrawing(strokes: strokes), width: CGFloat = 430, gap: CGFloat = 16
        for (index, paper) in ReadyPaper.all.enumerated() { try await session.addPage(after: index, paper: paper, size: nil) }
        func board(_ pages: [NotebookPage], columns: Int, width: CGFloat, ink: PKDrawing) -> UIImage {
            let height = width * PageSize.a4.points.height / PageSize.a4.points.width, rows = (pages.count + columns - 1) / columns
            let size = CGSize(width: gap + CGFloat(columns) * (width + gap), height: gap + CGFloat(rows) * (height + gap))
            return UIGraphicsImageRenderer(size: size).image { context in
                UIColor(white: 0.5, alpha: 1).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                for (index, page) in pages.enumerated() {
                    PageRenderer.image(of: page, ink: ink, assets: document.package.assetsDirectory, width: width, scale: 2)
                        .draw(at: CGPoint(x: gap + CGFloat(index % columns) * (width + gap), y: gap + CGFloat(index / columns) * (height + gap)))
                }
            }
        }
        let sheets = board(Array(document.pages.dropFirst()), columns: 2, width: width, ink: ink)
        let night = board(PaperTemplate.allCases.map { .template($0, color: .midnight, size: .a4) }, columns: 6, width: 230, ink: PKDrawing())
        for (name, image) in [("pafta-sablon", sheets), ("pafta-gece", night)] {
            try image.jpegData(compressionQuality: 0.85)?.write(to: URL(filePath: folder).appending(path: "\(name).jpg"))
        }
    }
}
