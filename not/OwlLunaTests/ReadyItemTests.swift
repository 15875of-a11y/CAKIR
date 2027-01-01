import XCTest
@testable import OwlLuna

/// What the app draws by itself: rule cards, axes, tables, figures and the small stickers.
@MainActor
final class ReadyItemTests: XCTestCase {
    private static let ready: [PlacedArt] = {
        let graphs = ReadyGraph.allCases.map { PlacedArt.ready(.graph($0)) }
        let figures = ReadyFigure.allCases.map { PlacedArt.ready(.figure($0)) }
        let tables: [PlacedArt] = [.ready(.table(columns: 1, rows: 1)), .ready(.table(columns: 4, rows: 5)), .ready(.table(columns: 12, rows: 30))]
        let plots = ["x^2-3x+1", "sin x", "1/x"].compactMap { FunctionPlot(formula: $0) }.map { PlacedArt.ready(.plot($0)) }
        return graphs + figures + tables + plots
    }()
    private static let rules = RuleCard.all.map { PlacedArt.ready(.rule($0)) }

    func testEveryRuleCardIsWhole() {
        let cards = RuleCard.all
        XCTAssertGreaterThanOrEqual(cards.count, 110)
        XCTAssertEqual(Set(cards.map(\.id)).count, cards.count, "notebooks keep the ids")
        for lesson in RuleLesson.allCases { XCTAssertGreaterThan(cards.count { $0.lesson == lesson }, 5, lesson.rawValue) }
        for card in cards {
            XCTAssertNotNil(CardSheet(named: card.sheet), card.id)
            XCTAssertFalse(card.title.isEmpty, card.id)
        }
        let drawn = Set(cards.compactMap(\.figure))
        XCTAssertEqual(drawn, Set(RuleFigure.allCases), "a figure nobody uses, or a name that isn't one")
    }

    func testACardWithSomethingMissingIsLeftOut() {
        let text = """
        == a | mat | Bir | yellow | parabola
        $x^2$

        == b | yok | Ders yok | yellow
        satır

        == c | fiz | Satır yok | white

        == d | fiz | İki | white
        bir
        iki
        """
        let cards = RuleCard.read(text)
        XCTAssertEqual(cards.map(\.id), ["a", "d"])
        XCTAssertEqual(cards[0].figure, .parabola)
        XCTAssertEqual(cards[1].lines, ["bir", "iki"])
    }

    func testRulesAreFoundByTheirWordsWithoutTurkishLetters() {
        let found = RuleCard.all.filter { $0.matches("yondes acı") }
        XCTAssertFalse(found.isEmpty)
        XCTAssertTrue(RuleCard.all.allSatisfy { $0.matches("  ") })
        XCTAssertTrue(RuleCard.all.filter { $0.matches("qwxyz") }.isEmpty)
    }

    func testEveryNameInANotebookReadsBackToItsDrawing() {
        for art in Self.ready + Self.rules + Sticker.allCases.map(PlacedArt.sticker) { XCTAssertEqual(PlacedArt(art.name), art, art.name) }
        for name in ["", "cn.", "cn.graph.", "cn.graph.none", "cn.table.0x3", "cn.table.99x3", "cn.rule.none", "cn.newer.thing"] { XCTAssertNil(PlacedArt(name), name) }
    }

    /// Words too long for their card, or a figure drawn over its edge, would be cut off on the page.
    func testNothingIsDrawnOverItsOwnEdge() throws {
        let air: CGFloat = 24
        for art in Self.ready + Self.rules {
            for onDark in [false, true] {
                let size = art.defaultSize, canvas = CGSize(width: (size.width + air * 2).rounded(.up), height: (size.height + air * 2).rounded(.up))
                let image = UIGraphicsImageRenderer(size: canvas, format: UIGraphicsImageRendererFormat(scale: 1)).image { context in
                    art.draw(in: context.cgContext, rect: CGRect(origin: CGPoint(x: air, y: air), size: size), onDark: onDark)
                }
                let picture = try XCTUnwrap(image.cgImage), width = picture.width, height = picture.height
                var bytes = [UInt8](repeating: 0, count: width * height)
                let context = try XCTUnwrap(CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                                      bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue))
                context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
                let inside = CGRect(origin: CGPoint(x: air, y: air), size: size).insetBy(dx: -2, dy: -2)
                var drawn = 0, over = 0
                for y in 0..<height {
                    for x in 0..<width where bytes[y * width + x] > 24 {
                        drawn += 1
                        if !inside.contains(CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5)) { over += 1 }
                    }
                }
                XCTAssertGreaterThan(drawn, 20, "\(art.name) is empty")
                XCTAssertEqual(over, 0, "\(art.name) is drawn over its edge")
            }
        }
    }

    /// Everything on a few sheets, to be looked at. Only where `TUR_CIKTI` names a folder for them.
    func testContactSheets() throws {
        guard let folder = ProcessInfo.processInfo.environment["TUR_CIKTI"] else { throw XCTSkip("no folder for the pictures") }
        func keep(_ name: String, _ arts: [PlacedArt], columns: Int, cell: CGFloat, onDark: Bool = false) throws {
            let gap: CGFloat = 12
            let heights = arts.map { ceil($0.defaultSize.height * cell / $0.defaultSize.width) }
            let rows = stride(from: 0, to: arts.count, by: columns).map { Array($0..<min($0 + columns, arts.count)) }
            let tall = rows.reduce(gap) { $0 + ($1.map { heights[$0] }.max() ?? 0) + gap }
            let size = CGSize(width: gap + CGFloat(columns) * (cell + gap), height: tall)
            let image = UIGraphicsImageRenderer(size: size, format: UIGraphicsImageRendererFormat(scale: 1, opaque: true)).image { context in
                UIColor(hex: onDark ? 0x151D33 : 0xF3F5FA).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                var top = gap
                for row in rows {
                    for (column, index) in row.enumerated() {
                        let spot = CGRect(x: gap + CGFloat(column) * (cell + gap), y: top, width: cell, height: heights[index])
                        arts[index].draw(in: context.cgContext, rect: spot, onDark: onDark)
                    }
                    top += (row.map { heights[$0] }.max() ?? 0) + gap
                }
            }
            try XCTUnwrap(image.jpegData(compressionQuality: 0.82)).write(to: URL(filePath: folder).appending(path: "pafta-\(name).jpg"))
        }
        for lesson in RuleLesson.allCases {
            try keep("kural-\(lesson.rawValue)", RuleCard.all.filter { $0.lesson == lesson }.map { .ready(.rule($0)) }, columns: 7, cell: 260)
        }
        try keep("hazir", Self.ready, columns: 8, cell: 200)
        try keep("hazir-koyu", Self.ready, columns: 8, cell: 200, onDark: true)
        try keep("etiket", Sticker.allCases.map(PlacedArt.sticker), columns: 9, cell: 150)
    }
}
