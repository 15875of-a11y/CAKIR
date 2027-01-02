import XCTest

/// The dark sheets the app comes with, from the paper drawer, and a template on Midnight.
@MainActor
final class ReadyPaperUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func open(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ["-storageRoot", "sablon", "-resetStorage", "-seedLibrary", "3", "-drawingInput", "anyInput", "-freshToolPresets"] + extra
        app.launch()
        let notebook = app.buttons["notebook.Physics II 3"]
        XCTAssertTrue(notebook.waitForExistence(timeout: 40))
        notebook.tap()
        XCTAssertTrue(app.buttons["editor.ribbon"].waitForExistence(timeout: 30))
    }

    private func openDrawer(from add: String) {
        app.buttons[add].firstMatch.tap()
        let choose = app.buttons["editor.add.paper"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        XCTAssertTrue(app.scrollViews["paper.drawer"].waitForExistence(timeout: 10))
    }

    private func write(on page: XCUIElement, _ lines: [(CGVector, CGVector)]) {
        for (from, to) in lines {
            page.coordinate(withNormalizedOffset: from)
                .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: to), withVelocity: 500, thenHoldForDuration: 0.05)
        }
    }

    func testWritingOnTheQuestionSheetInTurkish() throws {
        open(["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"])
        openDrawer(from: "Ekle")
        let sheet = app.buttons["paper.ready.cakir.soru-6"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "the ready sheets lead the drawer")
        XCTAssertEqual(sheet.label, "Soru · 6 Kutu")
        for id in ["cakir.soru-4", "cakir.konu-anlatim", "cakir.kocluk-takip"] { XCTAssertTrue(app.buttons["paper.ready.\(id)"].exists, id) }
        sleep(1)
        shoot("sablon-1-cekmece")
        sheet.tap()
        XCTAssertFalse(app.scrollViews["paper.drawer"].waitForExistence(timeout: 2), "picking it adds the page and closes the drawer")
        let page = app.element("page.canvas.2")
        XCTAssertTrue(page.waitForExistence(timeout: 20))
        sleep(2)
        write(on: page, [(CGVector(dx: 0.10, dy: 0.24), CGVector(dx: 0.17, dy: 0.29)), (CGVector(dx: 0.17, dy: 0.24), CGVector(dx: 0.10, dy: 0.29)),
                         (CGVector(dx: 0.20, dy: 0.265), CGVector(dx: 0.26, dy: 0.265)), (CGVector(dx: 0.23, dy: 0.245), CGVector(dx: 0.23, dy: 0.285)),
                         (CGVector(dx: 0.29, dy: 0.25), CGVector(dx: 0.33, dy: 0.29)), (CGVector(dx: 0.33, dy: 0.29), CGVector(dx: 0.38, dy: 0.24))])
        wait(for: page, until: NSPredicate(format: "value BEGINSWITH '6'"), timeout: 10, "six strokes are on it")
        shoot("sablon-2-sayfa")
    }

    func testAnyTemplateCanBeMidnight() throws {
        open([])
        openDrawer(from: "Add")
        let midnight = app.buttons["Midnight"].firstMatch
        XCTAssertTrue(midnight.waitForExistence(timeout: 5))
        midnight.tap()
        let topics = app.scrollViews["paper.drawer"].buttons["Topic Sheet"]
        for _ in 0..<3 where !(topics.exists && topics.isHittable) { app.scrollViews["paper.drawer"].swipeUp() }
        sleep(1)
        shoot("sablon-3-gece")
        topics.tap()
        let page = app.element("page.canvas.2")
        XCTAssertTrue(page.waitForExistence(timeout: 20))
        sleep(2)
        write(on: page, [(CGVector(dx: 0.2, dy: 0.35), CGVector(dx: 0.6, dy: 0.4))])
        shoot("sablon-4-gece-sayfa")
    }
}
