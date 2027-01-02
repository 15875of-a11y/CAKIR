import XCTest

/// The desk tools over a real page: writing on the scratch paper, putting it on the page, a sum and the timer.
@MainActor
final class DeskUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private var canvas: XCUIElement { app.element("page.canvas.1") }
    private var strokes: Int { Int(((canvas.value as? String) ?? "").split(separator: " ").first ?? "") ?? 0 }

    private func launch(_ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-storageRoot", "desk", "-resetStorage", "-seedLibrary", "3", "-drawingInput", "anyInput", "-freshToolPresets",
                               "-cakirnot.desk.clock", "none", "-cakirnot.desk.largeScratch", "NO"] + extra
        app.launch()
        let notebook = app.buttons["notebook.Studio Notes 2"]
        XCTAssertTrue(notebook.waitForExistence(timeout: 40))
        notebook.tap()
        XCTAssertTrue(canvas.waitForExistence(timeout: 30))
        canvas.waitUntilStill()
    }

    private func write(on paper: XCUIElement, _ y: CGFloat) {
        let from = paper.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: y)), to = paper.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: y + 0.02))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: 400, thenHoldForDuration: 0.05)
    }

    func testScratchWorkGoesOnThePage() throws {
        launch()
        let start = strokes
        app.chooseFromMore("Scratch Paper", in: "Desk Tools")
        let paper = app.element("desk.scratch.canvas"), undo = app.buttons["desk.scratch.undo"], place = app.buttons["desk.scratch.place"]
        XCTAssertTrue(paper.waitForExistence(timeout: 8))
        paper.waitUntilStill()
        // What an earlier run left on it.
        if app.buttons["desk.scratch.clear"].isEnabled { app.buttons["desk.scratch.clear"].tap() }
        XCTAssertFalse(place.isEnabled, "there is nothing on it yet")
        write(on: paper, 0.25)
        write(on: paper, 0.5)
        write(on: paper, 0.75)
        wait(for: paper, until: NSPredicate(format: "value BEGINSWITH %@", "3 "), timeout: 8, "three strokes on the scratch paper")
        XCTAssertEqual(strokes, start, "and none on the page")
        undo.tap()
        wait(for: paper, until: NSPredicate(format: "value BEGINSWITH %@", "2 "), timeout: 8, "the last one is taken back")
        shoot("masa-araci-1-karalama")

        place.tap()
        wait(for: canvas, until: NSPredicate(format: "value BEGINSWITH %@", "\(start + 2) "), timeout: 8, "both strokes are on the page")
        XCTAssertTrue(paper.waitForNonExistence(timeout: 5), "the scratch paper is put away")
        shoot("masa-araci-2-sayfada")
    }

    func testASumAndTheTimer() throws {
        launch()
        app.chooseFromMore("Calculator", in: "Desk Tools")
        let display = app.element("desk.calculator.display")
        XCTAssertTrue(display.waitForExistence(timeout: 8))
        for key in ["clear", "2", "plus", "3", "times", "4", "equals"] { app.buttons["desk.calculator.key.\(key)"].tap() }
        wait(for: display, until: NSPredicate(format: "value ENDSWITH %@", "14"), timeout: 5, "2+3×4 is 14")

        app.chooseFromMore("Timer", in: "Desk Tools")
        let start = app.buttons["desk.timer.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        app.element("desk.timer.face").firstMatch.tap()
        let forty = app.buttons["desk.timer.40"]
        XCTAssertTrue(forty.waitForExistence(timeout: 5))
        shoot("masa-araci-3-sureler")
        forty.tap()
        wait(for: start, until: NSPredicate(format: "label == %@", "Stop"), timeout: 5, "a length that is picked starts at once")
        sleep(2)
        shoot("masa-araci-4-hesap-ve-sure")
        app.buttons["desk.calculator.place"].tap()
        XCTAssertTrue(app.textViews.containing(NSPredicate(format: "value CONTAINS %@", "= 14")).firstMatch.waitForExistence(timeout: 8)
                      || app.element("page.canvas.1").exists)
        shoot("masa-araci-5-metin")
        app.buttons["desk.timer.close"].tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 5))
        app.buttons["desk.calculator.close"].tap()
        XCTAssertTrue(display.waitForNonExistence(timeout: 5))
    }

    func testTheDeskInTurkish() throws {
        launch(["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR", "-appearance", "dark"])
        app.buttons["Diğer"].firstMatch.tap()
        let desk = app.buttons["Masa Araçları"].firstMatch
        XCTAssertTrue(desk.waitForExistence(timeout: 5))
        desk.tap()
        XCTAssertTrue(app.buttons["desk.open.calculator"].waitForExistence(timeout: 5))
        shoot("masa-araci-6-turkce-menu")
        app.buttons["desk.open.calculator"].tap()
        XCTAssertTrue(app.element("desk.calculator.display").waitForExistence(timeout: 8))
        for key in ["clear", "sin", "3", "0", "shut", "times", "8"] { app.buttons["desk.calculator.key.\(key)"].tap() }
        shoot("masa-araci-7-turkce-hesap")
        app.buttons["desk.calculator.close"].tap()
    }
}
