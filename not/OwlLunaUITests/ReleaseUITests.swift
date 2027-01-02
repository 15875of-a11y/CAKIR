import XCTest

/// The app as it is given out. The other tests run the debug build with a library of their own; this one is made to run the release
/// build on a clean simulator as well, where the tests' launch arguments mean nothing, and does what one does on the first day.
@MainActor
final class ReleaseUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private var canvas: XCUIElement { app.element("page.canvas.1") }

    /// These are settings of the system and the app, which any build reads.
    private func launch(input: String = "anyInput") {
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR", "-drawingInput", input]
        app.launch()
    }

    private func tap(_ button: XCUIElement, _ timeout: TimeInterval = 15, line: UInt = #line) {
        XCTAssertTrue(button.waitForExistence(timeout: timeout), button.description, line: line)
        // A notice can lie over it for a moment.
        wait(for: button, until: NSPredicate(format: "isHittable == true"), timeout: 12, button.description)
        button.tap()
        usleep(600_000)
    }

    private func write(_ x0: CGFloat, _ x1: CGFloat, _ y: CGFloat) {
        canvas.coordinate(withNormalizedOffset: CGVector(dx: x0, dy: y))
            .press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: x1, dy: y + 0.004)), withVelocity: 400, thenHoldForDuration: 0.05)
    }

    func testTheFirstDay() throws {
        launch()
        let new = app.buttons["Yeni Defter"].firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 90), "the empty library offers a notebook")
        sleep(2)
        shoot("yayin-0-ilk-acilis")
        new.tap()
        let title = app.textFields["Başlık"]
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        title.tap()
        title.typeText("Parabol")
        shoot("yayin-1-yeni-defter")
        tap(app.buttons["Oluştur"].firstMatch)
        XCTAssertTrue(canvas.waitForExistence(timeout: 30))
        canvas.waitUntilStill()

        // Writing, and a sticker made of it by holding it.
        write(0.25, 0.42, 0.3)
        write(0.5, 0.68, 0.3)
        wait(for: canvas, until: NSPredicate(format: "value BEGINSWITH %@", "2 "), timeout: 10, "two strokes are on the page")
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.301)).press(forDuration: 1)
        tap(app.buttons["editor.ink.keepSticker"])
        shoot("yayin-2-etiket-yap")
        tap(app.buttons["sticker.add"])
        XCTAssertTrue(app.buttons["sticker.add"].waitForNonExistence(timeout: 15), "the sticker is saved")

        // It is in the drawer, and so are the rule cards.
        tap(app.buttons["editor.tools.extra.sticker"])
        tap(app.element("sticker.section.mine"))
        sleep(1)
        shoot("yayin-3-etiketlerim")
        tap(app.element("sticker.section.rules"))
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "sticker.rule.")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "the rule cards are in the app")
        sleep(1)
        shoot("yayin-4-kurallar")
        card.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 10), "a card that is picked goes on the page")
        sleep(1)
        shoot("yayin-4-kart-sayfada")

        // A page of the sheets that come with the app.
        tap(app.buttons["Ekle"].firstMatch)
        tap(app.buttons["editor.add.paper"])
        tap(app.buttons["paper.ready.cakir.soru-6"])
        XCTAssertTrue(app.element("page.canvas.2").waitForExistence(timeout: 20), "the sheet is a page of the notebook")
        sleep(2)
        shoot("yayin-5-sablon")

        // The pen's card and the calculator.
        tap(app.buttons["Diğer"].firstMatch)
        tap(app.buttons["Masa Araçları"].firstMatch)
        tap(app.buttons["desk.open.calculator"].firstMatch)
        for key in ["clear", "7", "times", "8", "equals"] { app.buttons["desk.calculator.key.\(key)"].tap() }
        wait(for: app.element("desk.calculator.display"), until: NSPredicate(format: "value ENDSWITH %@", "56"), timeout: 5, "7×8 is 56")
        shoot("yayin-6-hesap")
        tap(app.buttons["desk.calculator.close"])

        // Shut down and opened again, all of it is still there.
        tap(app.buttons["editor.back"])
        sleep(2)
        shoot("yayin-7-kitaplik")
        app.terminate()
        launch(input: "pencilOnly")
        // By any name: the keyboard may have put its own spelling in place of the one typed.
        let notebook = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "notebook.")).firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 60), "the notebook is in the library")
        notebook.tap()
        XCTAssertTrue(app.buttons["editor.ribbon"].waitForExistence(timeout: 30))
        // It opens where one left it, on the second page, and a finger scrolls now.
        sleep(1)
        for _ in 0..<4 where !(canvas.exists && canvas.isHittable) { app.swipeDown() }
        wait(for: canvas, until: NSPredicate(format: "value BEGINSWITH %@", "2 "), timeout: 20, "the writing is still on the page")
        sleep(1)
        shoot("yayin-8-yeniden-acilis")
    }
}
