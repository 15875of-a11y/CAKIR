import XCTest
@testable import OwlLuna

/// The names and categories of the user's own stickers: how they are kept, sorted, searched and brought back from a backup.
final class StickerBookTests: XCTestCase {
    private func lessons() -> StickerBook {
        .starting(named: [("Matematik", "function"), ("Geometri", "triangle"), ("Fizik", "atom")])
    }

    private func id(_ book: StickerBook, _ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> UUID {
        try XCTUnwrap(book.category(named: name)?.id, file: file, line: line)
    }

    func testABookIsWrittenAndReadAsItWas() throws {
        var book = lessons()
        let geometry = try id(book, "Geometri")
        book.edit("a") {
            $0.name = "Z kuralı"
            $0.category = geometry
            $0.madeAt = Date(timeIntervalSince1970: 1_800_000_000)
            $0.width = 182.5
            $0.look = "clear"
            $0.isLight = true
            $0.words = "a = b"
        }
        book.noteUse(.own("a"))
        book.noteUse(.art("noteYellow"))
        book.lastCategory = geometry
        XCTAssertEqual(StickerBook(try book.encoded()), book)
    }

    func testAFileThatIsNotABookIsRefusedAndADamagedPartIsLeftOut() throws {
        XCTAssertNil(StickerBook(Data("not json".utf8)))
        XCTAssertNil(StickerBook(Data("[1, 2]".utf8)))
        let known = UUID()
        let json = """
        {"version": 7, "new": {"from": "later"}, "recent": ["own:a", "nonsense", "art:star", "art:"],
         "categories": [{"id": "\(known.uuidString)", "name": "Fizik", "symbol": "atom"}, {"name": 4}],
         "stickers": {"a": {"name": "Atış", "category": "\(known.uuidString)", "width": "wide"}, "b": 3}}
        """
        let book = try XCTUnwrap(StickerBook(Data(json.utf8)))
        XCTAssertEqual(book.categories.map(\.name), ["Fizik"])
        XCTAssertEqual(book.entries.keys.sorted(), ["a"])
        XCTAssertEqual(book.entries["a"]?.name, "Atış")
        XCTAssertEqual(book.category(of: "a"), known)
        XCTAssertNil(book.entries["a"]?.width, "a field that can't be read is left at its default")
        XCTAssertEqual(book.recent, [.own("a"), .art("star")])
        XCTAssertEqual(StickerBook(Data("{}".utf8)), StickerBook(), "an empty book is a book")
    }

    func testACategoryIsMadeOnceWhateverItsCaseOrAccents() throws {
        var book = StickerBook()
        let first = try XCTUnwrap(book.addCategory("  Üçgenler ", symbol: "triangle"))
        XCTAssertEqual(book.categories.first?.name, "Üçgenler")
        XCTAssertEqual(book.addCategory("ÜÇGENLER", symbol: "star"), first)
        XCTAssertEqual(book.addCategory("ucgenler", symbol: "star"), first)
        XCTAssertEqual(book.categories.count, 1)
        XCTAssertNil(book.addCategory(" \n ", symbol: "star"))
        let dotted = try XCTUnwrap(book.addCategory("İntegral", symbol: "sum"))
        XCTAssertEqual(book.addCategory("integral", symbol: "sum"), dotted, "a Turkish İ and i are one letter")
        XCTAssertEqual(book.addCategory("INTEGRAL", symbol: "sum"), dotted)
    }

    func testRenamingKeepsNamesApart() throws {
        var book = lessons()
        let physics = try id(book, "Fizik")
        XCTAssertFalse(book.renameCategory(physics, to: "matematik"), "another category has it")
        XCTAssertFalse(book.renameCategory(physics, to: "   "))
        XCTAssertTrue(book.renameCategory(physics, to: "FİZİK"), "its own name in another case is free")
        XCTAssertTrue(book.renameCategory(physics, to: "Mekanik"))
        XCTAssertEqual(book.categories.map(\.name), ["Matematik", "Geometri", "Mekanik"])
        XCTAssertFalse(book.renameCategory(UUID(), to: "Yok"))
    }

    func testDeletingACategoryKeepsItsStickers() throws {
        var book = lessons()
        let physics = try id(book, "Fizik")
        book.edit("a") { $0.category = physics }
        book.lastCategory = physics
        book.removeCategory(physics)
        XCTAssertNil(book.category(of: "a"))
        XCTAssertNotNil(book.entries["a"])
        XCTAssertNil(book.lastCategory)
        XCTAssertEqual(book.categories.count, 2)
    }

    func testMovingACategoryStopsAtTheEnds() throws {
        var book = lessons()
        let maths = try id(book, "Matematik")
        book.moveCategory(maths, by: 1)
        XCTAssertEqual(book.categories.map(\.name), ["Geometri", "Matematik", "Fizik"])
        book.moveCategory(maths, by: 9)
        XCTAssertEqual(book.categories.map(\.name), ["Geometri", "Fizik", "Matematik"])
        book.moveCategory(maths, by: -9)
        XCTAssertEqual(book.categories.map(\.name), ["Matematik", "Geometri", "Fizik"])
        book.moveCategory(UUID(), by: 1)
        XCTAssertEqual(book.categories.count, 3)
    }

    func testTheLastUsedComeFirstOnceEach() {
        var book = StickerBook()
        for index in 0..<30 { book.noteUse(.own("\(index)")) }
        XCTAssertEqual(book.recent.count, StickerBook.recentLimit)
        XCTAssertEqual(book.recent.first, .own("29"))
        book.noteUse(.own("20"))
        XCTAssertEqual(book.recent.first, .own("20"))
        XCTAssertEqual(book.recent.filter { $0 == .own("20") }.count, 1)
        book.forget("20")
        XCTAssertFalse(book.recent.contains(.own("20")))
    }

    func testSearchLooksAtTheNameTheCategoryAndTheHandwriting() throws {
        var book = lessons()
        let physics = try id(book, "Fizik")
        book.edit("a") {
            $0.name = "Serbest düşme"
            $0.category = physics
            $0.words = "v = v0 + g t"
        }
        for query in ["düşme", "dusme", "DÜŞME", "fizik serbest", "v0", "  ", "FİZİK"] { XCTAssertTrue(book.matches("a", query), query) }
        for query in ["geometri", "düşme üçgen"] { XCTAssertFalse(book.matches("a", query), query) }
        XCTAssertFalse(book.matches("unknown", "düşme"))
        XCTAssertTrue(book.matches("unknown", ""))
    }

    func testABackupBringsItsStickersIntoTheCategoriesHere() throws {
        var here = lessons(), backup = lessons()
        let physicsHere = try id(here, "Fizik"), physicsThere = try id(backup, "Fizik")
        XCTAssertNotEqual(physicsHere, physicsThere)
        let chemistry = try XCTUnwrap(backup.addCategory("Kimya", symbol: "flask"))
        here.edit("kept") { $0.name = "Burada" }
        backup.edit("kept") { $0.name = "Yedekte" }
        backup.edit("fizik") { $0.name = "Atış"; $0.category = physicsThere }
        backup.edit("kimya") { $0.name = "Mol"; $0.category = chemistry }
        backup.edit("gone") { $0.name = "Gelmedi" }
        here.merge(backup, for: ["kept", "fizik", "kimya", "nameless"])
        XCTAssertEqual(here.entries["kept"]?.name, "Burada", "what is here stays as it is")
        XCTAssertEqual(here.category(of: "fizik"), physicsHere, "a category of the same name is the same one")
        XCTAssertEqual(here.category(here.category(of: "kimya"))?.name, "Kimya", "and one that isn't here comes along")
        XCTAssertNil(here.entries["gone"], "a sticker whose picture didn't come has no entry")
        XCTAssertNil(here.entries["nameless"])
        XCTAssertEqual(here.categories.map(\.name), ["Matematik", "Geometri", "Fizik", "Kimya"])
    }

    func testAReferenceReadsBackAsItWasWritten() {
        for ref in [StickerRef.own("A-1"), .art("tablo.3x4"), .art("grafik:x^2")] { XCTAssertEqual(StickerRef(ref.text), ref) }
        XCTAssertNil(StickerRef("own"))
        XCTAssertNil(StickerRef("other:a"))
    }

    func testALongNameIsCutAndKeptOnOneLine() {
        XCTAssertEqual(StickerBook.tidied(" a\nb ", limit: 10), "a b")
        XCTAssertEqual(StickerBook.tidied(String(repeating: "x", count: 90), limit: 60)?.count, 60)
        XCTAssertNil(StickerBook.tidied("\n", limit: 10))
    }
}
