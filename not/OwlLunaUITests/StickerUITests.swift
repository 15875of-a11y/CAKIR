import XCTest

/// Stickers of your own: made of handwriting, kept in a category, found again and put on a page.
@MainActor
final class StickerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func open(_ app: XCUIApplication, root: String, _ arguments: [String] = []) -> XCUIElement {
        app.launchArguments = ["-storageRoot", root, "-resetStorage", "-seedLibrary", "3", "-seedReplay", "-drawingInput", "anyInput", "-freshToolPresets"] + arguments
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

    private func catchLine(_ app: XCUIApplication, on page: XCUIElement) {
        app.buttons["editor.tools.lasso"].tap()
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.43))
            .press(forDuration: 0.1, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.53)), withVelocity: 400, thenHoldForDuration: 0.2)
        XCTAssertTrue(app.staticTexts["editor.ink.status"].waitForExistence(timeout: 5))
    }

    private func openDrawer(_ app: XCUIApplication, section: String) {
        let shortcut = app.buttons["editor.tools.extra.sticker"]
        XCTAssertTrue(shortcut.waitForExistence(timeout: 5), "stickers are one tap away")
        shortcut.tap()
        let tab = app.buttons["sticker.section.\(section)"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
    }

    func testHandwritingBecomesAStickerAndIsPutOnAPageAgain() throws {
        let app = XCUIApplication()
        let page = open(app, root: "stickers")
        let strokes = strokeCount(page)
        catchLine(app, on: page)
        shoot("etiket-1-kement")
        app.buttons["editor.ink.sticker"].tap()
        let add = app.buttons["sticker.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "the sheet asks how the sticker should look")
        app.buttons["sticker.look.card"].tap()
        let category = app.buttons["sticker.category.Maths"]
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.tap()
        let name = app.textFields["sticker.name"]
        name.tap()
        name.typeText("Z rule")
        shoot("etiket-2-pencere")
        add.tap()
        XCTAssertTrue(app.buttons["sticker.made.show"].waitForExistence(timeout: 10), "a note says it was kept")
        shoot("etiket-3-eklendi")
        XCTAssertEqual(strokeCount(page), strokes, "the handwriting stays on the page")
        app.buttons["editor.ink.done"].tap()

        openDrawer(app, section: "mine")
        let mine = app.buttons["sticker.mine.1"]
        XCTAssertTrue(mine.waitForExistence(timeout: 10))
        let filter = app.buttons["sticker.filter.Physics"]
        filter.tap()
        XCTAssertTrue(mine.waitForNonExistence(timeout: 5), "it isn't under another category")
        app.buttons["sticker.filter.Maths"].tap()
        XCTAssertTrue(mine.waitForExistence(timeout: 5))
        shoot("etiket-4-cekmece")
        mine.tap()
        XCTAssertTrue(app.buttons["editor.arrange.done"].waitForExistence(timeout: 10), "it lands on the page, selected")
        shoot("etiket-5-sayfada")
        app.buttons["editor.arrange.done"].tap()
        app.buttons["editor.undo"].tap()
        XCTAssertEqual(strokeCount(page), strokes)
    }

    func testReadyMadeItemsArePutOnThePage() throws {
        let app = XCUIApplication()
        _ = open(app, root: "elements")
        let done = app.buttons["editor.arrange.done"]
        func leave() {
            XCTAssertTrue(done.waitForExistence(timeout: 10))
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        }
        openDrawer(app, section: "rules")
        let search = app.searchFields["sticker.rules.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        shoot("hazir-1-kurallar")
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "sticker.rule.")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        shoot("hazir-2-kural-sayfada")
        leave()

        openDrawer(app, section: "graphs")
        shoot("hazir-3-grafikler")
        let formula = app.textFields["sticker.function"]
        XCTAssertTrue(formula.waitForExistence(timeout: 5))
        formula.tap()
        formula.typeText("x^2-3x+1")
        shoot("hazir-4-fonksiyon")
        app.buttons["sticker.function.add"].tap()
        shoot("hazir-5-grafik-sayfada")
        leave()

        openDrawer(app, section: "tables")
        shoot("hazir-6-tablolar")
        app.buttons["sticker.table.add"].tap()
        leave()
        for section in ["notes", "figures", "extras", "recent"] {
            openDrawer(app, section: section)
            sleep(1)
            shoot("hazir-7-\(section)")
            let tile = app.buttons.matching(NSPredicate(format: "identifier MATCHES %@", "sticker\\.(?!section|drawer|mine|new|filter)[A-Za-z0-9:.]+")).firstMatch
            XCTAssertTrue(tile.waitForExistence(timeout: 5), section)
            tile.tap()
            leave()
        }
        shoot("hazir-8-sayfa")
    }
}

extension XCTestCase {
    /// Keeps a picture of the screen with the test, and in the folder `TUR_CIKTI` names when there is one.
    @MainActor
    func shoot(_ name: String) {
        usleep(600_000)
        let screen = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screen)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let folder = ProcessInfo.processInfo.environment["TUR_CIKTI"] else { return }
        try? screen.image.jpegData(compressionQuality: 0.8)?.write(to: URL(filePath: folder).appending(path: "\(name).jpg"))
    }
}
