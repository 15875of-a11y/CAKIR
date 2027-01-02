import XCTest

/// The underline and the cut: each has a strip over the tray, and a drag on the page does its work.
@MainActor
final class PageDragUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func open(_ app: XCUIApplication, root: String) -> XCUIElement {
        app.launchArguments = ["-storageRoot", root, "-resetStorage", "-seedLibrary", "3", "-seedReplay", "-drawingInput", "anyInput", "-freshToolPresets"]
        app.launch()
        let notebook = app.buttons["notebook.Lecture Replay"]
        XCTAssertTrue(notebook.waitForExistence(timeout: 30))
        notebook.tap()
        let page = app.element("page.canvas.1")
        XCTAssertTrue(page.waitForExistence(timeout: 20))
        page.waitUntilStill()
        return page
    }

    private func strokeCount(_ canvas: XCUIElement) -> Int {
        Int(((canvas.value as? String) ?? "").split(separator: " ").first ?? "") ?? 0
    }

    private func drag(_ page: XCUIElement, _ from: CGVector, _ to: CGVector) {
        page.coordinate(withNormalizedOffset: from)
            .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: to), withVelocity: 600, thenHoldForDuration: 0.1)
    }

    func testWordsAreUnderlinedInTheLineAndColourPicked() throws {
        let app = XCUIApplication(), page = open(app, root: "underline")
        let before = strokeCount(page), tool = app.buttons["editor.tools.extra.underline"], strip = app.element("editor.tools.underline")
        tool.tap()
        XCTAssertTrue(strip.waitForExistence(timeout: 5), "its strip comes out over the tray")
        XCTAssertLessThanOrEqual(strip.frame.maxY, app.element("editor.tools.tray").frame.minY)
        drag(page, CGVector(dx: 0.2, dy: 0.2), CGVector(dx: 0.75, dy: 0.205))
        XCTAssertEqual(strokeCount(page), before + 1)
        app.buttons["editor.tools.underline.wavy"].tap()
        app.buttons["editor.tools.underline.color.2"].tap()
        drag(page, CGVector(dx: 0.2, dy: 0.28), CGVector(dx: 0.75, dy: 0.285))
        XCTAssertEqual(strokeCount(page), before + 2)
        app.buttons["editor.tools.underline.double"].tap()
        app.buttons["editor.tools.underline.color.3"].tap()
        drag(page, CGVector(dx: 0.2, dy: 0.37), CGVector(dx: 0.75, dy: 0.375))
        XCTAssertEqual(strokeCount(page), before + 4, "two lines, drawn in one go")
        shoot("arac-1-alti-cizili")
        app.buttons["editor.tools.underline.undo"].tap()
        XCTAssertEqual(strokeCount(page), before + 2, "and taken away in one")
        app.buttons["editor.tools.1"].tap()
        XCTAssertTrue(strip.waitForNonExistence(timeout: 5), "a tap on the pen that rested takes it up again")
        XCTAssertTrue(app.buttons["editor.tools.1"].isSelected)
    }

    func testAnAreaIsCutOutAndPutOnThePage() throws {
        let app = XCUIApplication(), page = open(app, root: "cut")
        let before = strokeCount(page), tool = app.buttons["editor.tools.extra.cut"]
        tool.tap()
        XCTAssertTrue(app.element("editor.tools.cut").waitForExistence(timeout: 5))
        shoot("arac-2-kes")
        drag(page, CGVector(dx: 0.12, dy: 0.12), CGVector(dx: 0.85, dy: 0.4))
        let sticker = app.buttons["cut.sticker"], onPage = app.buttons["cut.page"]
        if !sticker.waitForExistence(timeout: 10) { shoot("arac-3-yok") }
        XCTAssertTrue(sticker.exists, "it asks where the piece goes: \(app.debugDescription)")
        shoot("arac-3-kesildi")
        sticker.tap()
        XCTAssertTrue(app.buttons["sticker.add"].waitForExistence(timeout: 10), "a cut becomes a sticker")
        shoot("arac-4-etiket")
        app.buttons["sticker.add"].tap()
        XCTAssertTrue(app.buttons["sticker.made.show"].waitForExistence(timeout: 10))

        tool.tap()
        drag(page, CGVector(dx: 0.12, dy: 0.12), CGVector(dx: 0.85, dy: 0.3))
        XCTAssertTrue(onPage.waitForExistence(timeout: 10))
        onPage.tap()
        XCTAssertTrue(app.buttons["editor.arrange.done"].waitForExistence(timeout: 10), "it lands on the page, selected")
        shoot("arac-5-sayfada")
        app.buttons["editor.arrange.done"].tap()
        XCTAssertEqual(strokeCount(page), before, "the page keeps its ink")
    }
}
