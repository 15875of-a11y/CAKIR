import XCTest

/// Touch and hold on handwriting, on a real canvas: the card it opens, what its rows do, and the pen that comes back.
@MainActor
final class HoldInkUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private var canvas: XCUIElement { app.element("page.canvas.1") }
    private var pen: XCUIElement { app.buttons["editor.tools.1"] }
    private var copy: XCUIElement { app.buttons["editor.ink.copy"] }
    private var strokes: Int { Int(((canvas.value as? String) ?? "").split(separator: " ").first ?? "") ?? 0 }

    private func launch(_ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-storageRoot", "holdink", "-resetStorage", "-seedLibrary", "3", "-drawingInput", "anyInput", "-freshToolPresets"] + extra
        app.launch()
        let notebook = app.buttons["notebook.Studio Notes 2"]
        XCTAssertTrue(notebook.waitForExistence(timeout: 40))
        notebook.tap()
        XCTAssertTrue(canvas.waitForExistence(timeout: 30))
        canvas.waitUntilStill()
    }

    private func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate { canvas.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }

    private func draw(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) {
        at(x0, y0).press(forDuration: 0.05, thenDragTo: at(x1, y1), withVelocity: 400, thenHoldForDuration: 0.05)
    }

    private func hold(_ x: CGFloat, _ y: CGFloat, _ message: String = "held writing opens its card") {
        at(x, y).press(forDuration: 1)
        XCTAssertTrue(copy.waitForExistence(timeout: 8), message)
    }

    private func wait(_ count: Int, _ message: String) {
        wait(for: canvas, until: NSPredicate(format: "value BEGINSWITH %@", "\(count) "), timeout: 8, message)
    }

    func testHeldWritingOpensItsCardAndThePenComesBack() throws {
        launch()
        let start = strokes
        // Two strokes that stand as words of one line.
        draw(0.25, 0.3, 0.42, 0.302)
        draw(0.5, 0.3, 0.68, 0.302)
        XCTAssertEqual(strokes, start + 2)
        XCTAssertTrue(pen.isSelected)

        hold(0.33, 0.301)
        XCTAssertEqual(strokes, start + 2, "the hold leaves no dot")
        for row in ["cut", "duplicate", "delete", "keepSticker", "picture", "move", "line", "colour", "width", "underline", "read"] {
            XCTAssertTrue(app.buttons["editor.ink.\(row)"].exists, "the card has \(row)")
        }
        XCTAssertFalse(app.buttons["editor.ink.done"].exists, "with the card open the bar stays away")
        shoot("basili-1-menu")
        copy.tap()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 5))
        wait(for: pen, until: NSPredicate(format: "isSelected == true"), timeout: 5, "the pen is back in hand")

        // Writing carries on at once.
        draw(0.25, 0.5, 0.42, 0.502)
        wait(start + 3, "the next stroke is drawn")

        hold(0.33, 0.301)
        app.buttons["editor.ink.line"].tap()
        XCTAssertTrue(app.buttons["editor.ink.move"].waitForExistence(timeout: 8), "the card opens again on the whole line")
        app.buttons["editor.ink.move"].tap()
        let status = app.staticTexts["editor.ink.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.hasPrefix("2 strokes"), "both words of the line: \(status.label)")
        shoot("basili-2-satir")
        app.buttons["editor.ink.done"].tap()
        wait(for: pen, until: NSPredicate(format: "isSelected == true"), timeout: 5, "the pen is back once the line is let go")

        hold(0.58, 0.301)
        app.buttons["editor.ink.underline"].tap()
        wait(start + 4, "a line goes under the word")
        shoot("basili-3-alti-cizili")
        wait(for: pen, until: NSPredicate(format: "isSelected == true"), timeout: 5)

        hold(0.33, 0.501)
        at(0.8, 0.9).tap()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 5))
        wait(for: pen, until: NSPredicate(format: "isSelected == true"), timeout: 5, "put away, the card lets the word go")
        XCTAssertEqual(strokes, start + 4)
    }

    func testHeldWritingBecomesAnElementAndAPicture() throws {
        launch()
        draw(0.25, 0.3, 0.42, 0.302)
        hold(0.33, 0.301)
        app.buttons["editor.ink.keepSticker"].tap()
        XCTAssertTrue(app.element("sticker.sheet").waitForExistence(timeout: 10), "the sheet that makes a sticker opens")
        shoot("basili-4-oge")
        app.buttons["sticker.add"].tap()
        XCTAssertTrue(app.element("sticker.sheet").waitForNonExistence(timeout: 10))
        wait(for: pen, until: NSPredicate(format: "isSelected == true"), timeout: 5)

        hold(0.33, 0.301)
        app.buttons["editor.ink.picture"].tap()
        let keep = app.buttons["cut.sticker"]
        if !keep.waitForExistence(timeout: 10) {
            shoot("basili-5-yok")
            XCTFail("the piece that was cut out asks where it goes: \(app.debugDescription)")
        }
        shoot("basili-5-goruntu")
    }

    /// The same card in Turkish, at night.
    func testTheCardInTurkish() throws {
        launch(["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR", "-appearance", "dark", "-seedHandwriting"])
        draw(0.25, 0.3, 0.42, 0.302)
        hold(0.33, 0.301)
        XCTAssertEqual(copy.label, "Kopyala")
        shoot("basili-6-turkce")
        app.buttons["editor.ink.colour"].tap()
        XCTAssertTrue(app.buttons["editor.ink.colour.custom"].waitForExistence(timeout: 8))
        shoot("basili-7-renk")
    }
}
