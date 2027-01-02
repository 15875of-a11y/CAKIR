import XCTest
import PencilKit
@testable import OwlLuna

/// The notebooks the installation page shows, made in the folder `vitrin` and written in the app's own pencil and pens.
/// Their strokes are in vitrin.json, and `ShowcaseUITests` opens them. Only where pictures are asked for.
@MainActor
final class ShowcaseTests: XCTestCase {
    private struct Script: Decodable {
        struct Line: Decodable {
            let k: String, c: String, w: Double, f: Double, p: [Int]
        }
        struct Card: Decodable {
            let ad: String, ders: String, gorunum: String, cizgiler: [Line]
        }
        let sayfalar: [[Line]]
        let etiketler: [Card]
    }

    private static let lessons = ["Matematik", "Geometri", "Fizik", "Kimya", "Biyoloji", "Türkçe"]

    func testTheNotebooksOfTheShowcase() async throws {
        guard ProcessInfo.processInfo.environment["TUR_CIKTI"] != nil else { throw XCTSkip("no folder for the pictures") }
        let folder = try XCTUnwrap(LaunchOptions.testFolder(named: "vitrin"))
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let root = StorageRoot(url: folder)
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "vitrin", withExtension: "json"))
        let script = try JSONDecoder().decode(Script.self, from: Data(contentsOf: file))
        let stickers = try await makeStickers(script.etiketler, root: root)

        let maths = try await open("Matematik", cloth: .cobalt, pages: 2, hoursAgo: 0, root: root)
        try await lay("cakir.konu-anlatim", ink: script.sayfalar[0], onPage: 0, of: maths)
        try await place("cn.rule.geo.sin-cos-teorem", width: 126, at: CGPoint(x: 480, y: 372), turned: 0.03, onPage: 0, of: maths)
        try await lay("cakir.soru-4", ink: script.sayfalar[2], onPage: 1, of: maths)
        let session = EditorSession(document: maths)
        let questions: [(CGPoint, String, [String])] = [
            (CGPoint(x: 164, y: 220), "f(x) = x² − 6x + 5 fonksiyonunun grafiği olan parabolün tepe noktası aşağıdakilerden hangisidir?",
             ["A) (3, −4)", "B) (3, 4)", "C) (−3, −4)", "D) (6, 5)", "E) (1, 5)"]),
            (CGPoint(x: 424, y: 220), "Sürtünmesiz yatay düzlemde duran 4 kg kütleli cisme yatay doğrultuda 20 N kuvvet uygulanıyor. Cismin ivmesi kaç m/s² olur?",
             ["A) 2", "B) 4", "C) 5", "D) 8", "E) 10"]),
            (CGPoint(x: 164, y: 544), "0,5 mol CaCO₃ bileşiği kaç gramdır? (Ca: 40, C: 12, O: 16)", ["A) 25", "B) 40", "C) 50", "D) 75", "E) 100"]),
        ]
        for (center, words, choices) in questions {
            let picture = question(words, choices: choices), png = try XCTUnwrap(picture.pngData())
            let asset = try await maths.package.writeAsset(png, ext: "png")
            maths.updateItems(onPage: maths.pages[1].id, actionName: "Showcase") {
                $0.append(PageItem(content: .image(file: asset), center: center, size: picture.size))
            }
        }
        try await session.addSticker(stickers["Parabolün tepesi"].unwrapped(), width: 74, onPage: 1, at: CGPoint(x: 240, y: 392))
        try await session.addSticker(stickers["Newton 2"].unwrapped(), width: 104, onPage: 1, at: CGPoint(x: 486, y: 306))
        try await place("cn.rule.kim.mol", width: 112, at: CGPoint(x: 226, y: 716), turned: -0.03, onPage: 1, of: maths)
        try await place("noteYellow", width: 128, at: CGPoint(x: 424, y: 600), turned: 0.03, onPage: 1, of: maths)
        write("Deneme 4, soru 27.\nSüre yetmedi, tekrar çöz.", size: 13, at: CGPoint(x: 424, y: 600), width: 108, turned: 0.03, onPage: 1, of: maths)
        try await close(maths)

        let physics = try await open("Fizik", cloth: .plum, style: .firstPage, pages: 1, hoursAgo: 20, root: root)
        try await lay(nil, ink: script.sayfalar[1], onPage: 0, of: physics)
        try await place("cn.rule.fiz.surtunme", width: 168, at: CGPoint(x: 470, y: 208), turned: 0.02, onPage: 0, of: physics)
        try await place("noteYellow", width: 138, at: CGPoint(x: 478, y: 600), turned: -0.04, onPage: 0, of: physics)
        write("Hata yaptığım yer:\neğik düzlemde yola paralel kuvvet için cos değil sin yazılır.", size: 13, at: CGPoint(x: 478, y: 600), width: 116, turned: -0.04, onPage: 0, of: physics)
        try await close(physics)

        for (index, other) in [("Deneme Analizi", ClothColor.tomato), ("Kimya", .jade), ("Biyoloji", .moss), ("Türkçe", .mustard)].enumerated() {
            let style: CoverStyle = index == 0 ? .print : .cloth
            try await close(try await open(other.0, cloth: other.1, style: style, pages: 1, hoursAgo: Double(30 + index * 26), root: root))
        }
        XCTAssertEqual(stickers.count, script.etiketler.count)
    }

    // MARK: Stickers

    private func makeStickers(_ cards: [Script.Card], root: StorageRoot) async throws -> [String: CustomSticker] {
        let library = StickerLibrary(root: root)
        await library.load()
        for (category, name) in zip(library.book.categories, Self.lessons) { library.renameCategory(category.id, to: name) }
        var made: [String: CustomSticker] = [:]
        for card in cards.reversed() {
            let look = try XCTUnwrap(StickerMaking.Look(rawValue: card.gorunum)), sticker = try StickerMaking.make(from: drawing(card.cizgiler), look: look)
            made[card.ad] = try await library.add(sticker, name: card.ad, category: library.book.category(named: card.ders)?.id)
        }
        try await Task.sleep(for: .seconds(2))
        return made
    }

    // MARK: Notebooks

    private func open(_ title: String, cloth: ClothColor, style: CoverStyle = .cloth, pages: Int, hoursAgo: Double, root: StorageRoot) async throws -> NotebookDocument {
        let defaults = PageDefaults(template: .wideRuled, paperColor: .white, pageSize: .a4)
        let cover = CoverSpec(style: style, cloth: cloth, inks: (.teal, .blue), seed: 7)
        var manifest = NotebookManifest(title: title, createdAt: Date.now.addingTimeInterval(-hoursAgo * 3600), cover: cover, defaults: defaults,
                                        pages: (0..<pages).map { _ in .template(.wideRuled, color: .white, size: .a4) })
        manifest.library.isFavorite = hoursAgo == 0
        if hoursAgo == 0 { manifest.library.lastOpenedAt = .now }
        try await NotebookPackage(root: root, id: manifest.id).create(manifest)
        return try await NotebookDocument.open(manifest.id, root: root)
    }

    private func close(_ document: NotebookDocument) async throws {
        await document.finishPendingWork()
        let isSaved = await document.flush()
        XCTAssertTrue(isSaved, document.manifest.title)
    }

    /// The page on a ready sheet, or as it is, with its handwriting.
    private func lay(_ sheet: String?, ink: [Script.Line], onPage index: Int, of document: NotebookDocument) async throws {
        let page = document.pages[index].id
        if let sheet {
            let paper = try XCTUnwrap(ReadyPaper.all.first { $0.id == sheet })
            document.setPaper(try await document.keepCopy(of: paper), forPage: page)
        }
        let strokes = try drawing(ink)
        _ = await document.ink(page)
        XCTAssertTrue(document.updateInk([page: strokes], actionName: "Showcase"))
    }

    private func place(_ name: String, width: CGFloat, at center: CGPoint, turned: CGFloat, onPage index: Int, of document: NotebookDocument) async throws {
        let shape = try XCTUnwrap(PlacedArt(name), name).defaultSize
        let size = CGSize(width: width, height: (width * shape.height / shape.width).rounded())
        document.updateItems(onPage: document.pages[index].id, actionName: "Showcase") {
            $0.append(PageItem(content: .sticker(name), center: center, size: size, rotation: turned))
        }
    }

    private func write(_ words: String, size: CGFloat, at center: CGPoint, width: CGFloat, turned: CGFloat, onPage index: Int, of document: NotebookDocument) {
        let box = TextBox(string: words, fontSize: size)
        document.updateItems(onPage: document.pages[index].id, actionName: "Showcase") {
            $0.append(PageItem(content: .text(box), center: center, size: CGSize(width: width, height: width * 0.8), rotation: turned))
        }
    }

    /// A printed question, as a photo or a screenshot brings one.
    private func question(_ words: String, choices: [String]) -> UIImage {
        let size = CGSize(width: 226, height: 100)
        return UIGraphicsImageRenderer(size: size, format: UIGraphicsImageRendererFormat(scale: 4, opaque: false)).image { _ in
            UIColor(white: 0.985, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 4).fill()
            let serif = UIFont(name: "Georgia", size: 10) ?? .systemFont(ofSize: 10), ink = UIColor(white: 0.08, alpha: 1)
            let look: [NSAttributedString.Key: Any] = [.font: serif, .foregroundColor: ink]
            (words as NSString).draw(with: CGRect(x: 10, y: 9, width: size.width - 20, height: 62), options: .usesLineFragmentOrigin, attributes: look, context: nil)
            let widths = choices.map { ($0 as NSString).size(withAttributes: look).width }
            let gap = (size.width - 20 - widths.reduce(0, +)) / CGFloat(max(choices.count - 1, 1))
            // Long ones go in two rows, or they would run into one another.
            guard gap >= 8 else {
                let column = (size.width - 20) / 3
                for (index, choice) in choices.enumerated() {
                    (choice as NSString).draw(at: CGPoint(x: 10 + column * CGFloat(index % 3), y: index < 3 ? 62 : 79), withAttributes: look)
                }
                return
            }
            var x: CGFloat = 10
            for (choice, width) in zip(choices, widths) {
                (choice as NSString).draw(at: CGPoint(x: x, y: 78), withAttributes: look)
                x += width + min(gap, 24)
            }
        }
    }

    // MARK: Ink

    private func drawing(_ lines: [Script.Line]) throws -> PKDrawing {
        let start = Date.now.addingTimeInterval(-3600)
        return PKDrawing(strokes: try lines.enumerated().map { index, line in try stroke(line, at: start.addingTimeInterval(Double(index) * 0.4)) })
    }

    /// A hand sets the pen down and lifts it off, and presses a little harder in the middle.
    private func stroke(_ line: Script.Line, at date: Date) throws -> PKStroke {
        let kind: PKInkingTool.InkType = line.k == "pencil" ? .pencil : line.k == "marker" ? .marker : .pen
        let color = (try XCTUnwrap(UInt32(line.c, radix: 16)) << 8) | 0xFF
        var pen = ToolPreset(ink: kind, color: color, width: line.w)
        if kind == .pencil { PencilGrade.b2.set(&pen) }
        pen.width = line.w
        // A pencil held upright leaves a line half as broad as its lead.
        let tool = try XCTUnwrap(pen.tool), breadth = ShapeSnap.pointSize(for: tool) * (kind == .pencil ? 0.52 : 1), count = line.p.count / 2
        let points = (0..<count).map { (index: Int) -> PKStrokePoint in
            let along = CGFloat(index) / CGFloat(max(count - 1, 1)), rise: CGFloat = sin(.pi * along)
            let press: CGFloat = kind == .marker ? 1 : CGFloat(line.f) * (0.84 + 0.22 * rise)
            let shade: CGFloat = kind == .pencil ? min(1, CGFloat(line.f) * (0.62 + 0.3 * rise)) : 1
            let spot = CGPoint(x: CGFloat(line.p[index * 2]) / 10, y: CGFloat(line.p[index * 2 + 1]) / 10)
            return PKStrokePoint(location: spot, timeOffset: TimeInterval(index) * 0.01, size: CGSize(width: breadth * press, height: breadth * press),
                                 opacity: shade, force: 1, azimuth: 0.6, altitude: 1)
        }
        return PKStroke(ink: PKInk(tool.inkType, color: tool.color), path: PKStrokePath(controlPoints: points, creationDate: date))
    }
}

private extension Optional {
    func unwrapped(file: StaticString = #filePath, line: UInt = #line) throws -> Wrapped { try XCTUnwrap(self, file: file, line: line) }
}
