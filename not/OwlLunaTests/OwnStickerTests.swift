import XCTest
import PencilKit
@testable import OwlLuna

/// Stickers made of the user's own handwriting and pictures: how they look, what they are called and where they are filed.
@MainActor
final class OwnStickerTests: XCTestCase {
    private func ink(_ color: UIColor = .black) -> PKDrawing {
        let lines = [stroke(from: CGPoint(x: 100, y: 200), to: CGPoint(x: 300, y: 200), width: 12), stroke(from: CGPoint(x: 100, y: 200), to: CGPoint(x: 100, y: 300), width: 12)]
        return PKDrawing(strokes: lines.map { PKStroke(ink: PKInk(.pen, color: color), path: $0.path) })
    }

    private func picture(_ size: CGSize = CGSize(width: 400, height: 200), _ color: UIColor = .red) -> UIImage {
        UIGraphicsImageRenderer(size: size, format: UIGraphicsImageRendererFormat(scale: 1, opaque: true)).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    /// Red, green, blue and alpha at a place given as a part of the whole.
    private func colour(of image: UIImage, _ x: CGFloat, _ y: CGFloat) throws -> [Int] {
        let picture = try XCTUnwrap(image.cgImage)
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let column = (CGFloat(picture.width) * x).rounded(), row = (CGFloat(picture.height) * y).rounded()
        context.translateBy(x: -column, y: row - CGFloat(picture.height) + 1)
        context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        return bytes.map(Int.init)
    }

    /// Every pixel of a column, from the top.
    private func column(of image: UIImage, _ x: CGFloat) throws -> [[Int]] {
        let picture = try XCTUnwrap(image.cgImage), height = picture.height
        var bytes = [UInt8](repeating: 0, count: 4 * height)
        let context = try XCTUnwrap(CGContext(data: &bytes, width: 1, height: height, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.translateBy(x: -(CGFloat(picture.width) * x).rounded(), y: 0)
        context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: height))
        return stride(from: 0, to: bytes.count, by: 4).map { start in bytes[start..<start + 4].map(Int.init) }
    }

    // MARK: Looks

    func testBareInkIsDrawnDarkForLightPaperAndLightForDark() throws {
        let day = try XCTUnwrap(StickerMaking.image(of: ink(), look: .clear)), night = try XCTUnwrap(StickerMaking.image(of: ink(), look: .clear, onDark: true))
        XCTAssertEqual(try colour(of: day, 0.7, 0.7)[3], 0, "nothing behind it")
        let dark = try column(of: day, 0.5).filter { $0[3] == 255 }, light = try column(of: night, 0.5).filter { $0[3] == 255 }
        XCTAssertFalse(dark.isEmpty)
        XCTAssertTrue(dark.allSatisfy { $0[0] < 60 })
        XCTAssertFalse(light.isEmpty)
        XCTAssertTrue(light.allSatisfy { $0[0] > 190 })
    }

    func testACardAYellowNoteAndADarkCardAreLaidUnderTheInk() throws {
        let card = try XCTUnwrap(StickerMaking.image(of: ink(), look: .card)), note = try XCTUnwrap(StickerMaking.image(of: ink(), look: .note))
        let night = try XCTUnwrap(StickerMaking.image(of: ink(), look: .night))
        XCTAssertEqual(try colour(of: card, 0.7, 0.7), [255, 255, 255, 255])
        let yellow = try colour(of: note, 0.7, 0.5)
        XCTAssertGreaterThan(yellow[0], 240)
        XCTAssertLessThan(yellow[2], 160)
        XCTAssertLessThan(try colour(of: night, 0.7, 0.7)[0], 50)
        XCTAssertGreaterThan(try column(of: night, 0.5).map { $0[0] }.max() ?? 0, 190, "and the ink on it is light")
        let bare = try XCTUnwrap(StickerMaking.image(of: ink(), look: .clear))
        XCTAssertGreaterThan(card.size.width, bare.size.width, "with air round it")
        XCTAssertNil(StickerMaking.image(of: PKDrawing(), look: .card), "no ink, no sticker")
    }

    func testInkWrittenLightOnDarkPaperIsSeenOnAWhiteCard() throws {
        let white = ink(.white)
        XCTAssertTrue(StickerMaking.isWrittenLight(white))
        XCTAssertFalse(StickerMaking.isWrittenLight(ink()))
        let card = try XCTUnwrap(StickerMaking.image(of: white, look: .card))
        XCTAssertLessThan(try column(of: card, 0.5).map { $0[0] }.min() ?? 255, 90)
    }

    func testAPictureKeepsItsShapeAndTheWidthItHadOnThePage() throws {
        let whole = try StickerMaking.make(from: picture(CGSize(width: 4000, height: 2000)), look: .whole, width: 321)
        let image = try XCTUnwrap(UIImage(data: whole.png))
        XCTAssertEqual(image.size.width / image.size.height, 2, accuracy: 0.01)
        XCTAssertLessThanOrEqual(image.size.width, 1600)
        XCTAssertEqual(whole.width, 321)
        XCTAssertNil(whole.ink)
        let framed = try XCTUnwrap(UIImage(data: StickerMaking.make(from: picture(), look: .framed).png))
        XCTAssertEqual(try colour(of: framed, 0.5, 4 / framed.size.height), [255, 255, 255, 255], "a white edge")
        XCTAssertEqual(try colour(of: framed, 0.5, 0.5), [255, 0, 0, 255])
    }

    func testTheLooksOnOfferAreTheOnesThatCanBeMade() throws {
        XCTAssertEqual(StickerDraft(ink: ink()).looks, [.clear, .card, .note, .night])
        XCTAssertEqual(StickerDraft(ink: ink(), picture: picture()).looks, [.clear, .card, .note, .night, .page])
        XCTAssertEqual(StickerDraft(picture: picture()).looks, [.whole, .framed, .subject])
        let draft = StickerDraft(ink: ink(), picture: picture(), width: 210)
        XCTAssertNotNil(try draft.made(.card).ink, "it can be put back as ink")
        XCTAssertNil(try draft.made(.page).ink)
        XCTAssertEqual(try draft.made(.page).width, 210)
    }

    // MARK: The shelf

    func testAStickerKeepsItsNameItsCategoryAndItsInk() async throws {
        let root = temporaryRoot(self), library = StickerLibrary(root: root)
        await library.load()
        XCTAssertEqual(library.book.categories.map(\.name), StickerLibrary.lessons.map(\.name))
        let maths = library.book.categories[0].id, physics = library.book.categories[2].id
        let sticker = try await library.add(try StickerMaking.make(from: ink(), look: .clear), name: "  Z kuralı ", category: maths)
        XCTAssertEqual(library.title(of: sticker), "Z kuralı")
        XCTAssertTrue(library.isClearInk(sticker))
        XCTAssertEqual(StickerMaking.ink(of: sticker)?.strokes.count, 2)
        XCTAssertEqual(library.list(.category(maths)).map(\.id), [sticker.id])
        XCTAssertTrue(library.list(.category(physics)).isEmpty)
        XCTAssertTrue(library.list(.loose).isEmpty)
        XCTAssertEqual(library.list(.all, matching: "KURALI z").count, 1)
        XCTAssertTrue(library.list(.all, matching: "yöndeş").isEmpty)
        library.move(sticker, to: physics)
        library.rename(sticker, to: "M kuralı")
        await library.settle()

        let again = StickerLibrary(root: root)
        await again.load()
        let same = try XCTUnwrap(again.list(.category(physics)).first)
        XCTAssertEqual(same.id, sticker.id)
        XCTAssertEqual(again.title(of: same), "M kuralı")
        XCTAssertEqual(again.width(of: same), library.width(of: sticker))
    }

    func testStickersOfADeletedCategoryStayWithoutOne() async throws {
        let library = StickerLibrary(root: temporaryRoot(self))
        await library.load()
        let optics = try XCTUnwrap(library.addCategory("Optik"))
        XCTAssertEqual(library.addCategory("OPTİK"), optics, "one of each name")
        let sticker = try await library.add(try StickerMaking.make(from: picture(), look: .whole), name: "", category: optics)
        XCTAssertEqual(library.title(of: sticker), "Optik", "without a name it goes by its category")
        XCTAssertEqual(library.count(in: optics), 1)
        library.removeCategory(optics)
        XCTAssertEqual(library.list(.loose).map(\.id), [sticker.id])
        library.remove(sticker)
        XCTAssertTrue(library.stickers.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sticker.url.path(percentEncoded: false)))
        XCTAssertFalse(sticker.hasInk)
        await library.settle()
    }

    func testTheNewestComesFirstWhateverTheFilesSay() async throws {
        let root = temporaryRoot(self), library = StickerLibrary(root: root)
        let first = try await library.add(try StickerMaking.make(from: picture(), look: .whole), name: "1", category: nil)
        let second = try await library.add(try StickerMaking.make(from: picture(), look: .whole), name: "2", category: nil)
        await library.settle()
        try FileManager.default.setAttributes([.creationDate: Date.now.addingTimeInterval(500), .modificationDate: Date.now.addingTimeInterval(500)],
                                              ofItemAtPath: first.url.path(percentEncoded: false))
        let again = StickerLibrary(root: root)
        await again.load()
        XCTAssertEqual(again.stickers.map(\.id), [second.id, first.id])
    }

    func testABackupBringsStickersBackWithTheirCategories() async throws {
        let old = temporaryRoot(self), new = temporaryRoot(self)
        let before = StickerLibrary(root: old)
        await before.load()
        let optics = try XCTUnwrap(before.addCategory("Optik"))
        let sticker = try await before.add(try StickerMaking.make(from: ink(), look: .note), name: "Ayna", category: optics)
        await before.settle()
        XCTAssertEqual(try StickerShelf.restore(from: old, to: new), 1)
        let after = StickerLibrary(root: new)
        await after.load()
        let back = try XCTUnwrap(after.sticker(sticker.id))
        XCTAssertEqual(after.title(of: back), "Ayna")
        XCTAssertEqual(after.book.category(after.book.category(of: back.id))?.name, "Optik")
        XCTAssertTrue(back.hasInk)
    }
}
