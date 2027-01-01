import XCTest

/// Speaking onto the page, and going over the rules from the library.
@MainActor
final class SpeakUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testWhatIsSaidGoesOntoThePageAsText() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-storageRoot", "speak", "-resetStorage", "-seedLibrary", "3", "-seedReplay", "-drawingInput", "anyInput", "-freshToolPresets", "-fakeDictation"]
        app.launch()
        let notebook = app.buttons["notebook.Lecture Replay"]
        XCTAssertTrue(notebook.waitForExistence(timeout: 30))
        notebook.tap()
        XCTAssertTrue(app.element("page.canvas.1").waitForExistence(timeout: 20))
        let speak = app.buttons["editor.tools.extra.speak"]
        XCTAssertTrue(speak.waitForExistence(timeout: 10), "speaking is one tap away")
        speak.tap()
        let words = app.element("speak.text")
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        let said = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "sin b."), object: words)
        XCTAssertEqual(XCTWaiter.wait(for: [said], timeout: 20), .completed, "the words appear while they are said")
        XCTAssertFalse(words.label.contains("yeni satır"), "and a new line is not written down")
        shoot("ses-1-dinliyor")
        app.buttons["speak.mic"].tap()
        let clear = app.buttons["speak.clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        let idle = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: clear)
        XCTAssertEqual(XCTWaiter.wait(for: [idle], timeout: 10), .completed)
        shoot("ses-2-bitti")
        app.buttons["speak.place"].tap()
        XCTAssertTrue(app.buttons["editor.arrange.done"].waitForExistence(timeout: 10), "it lands on the page, selected")
        shoot("ses-3-sayfada")
        app.buttons["editor.arrange.done"].tap()
        app.buttons["editor.undo"].tap()
    }

    func testRulesAreGoneOverFromTheLibrary() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-storageRoot", "desk", "-resetStorage", "-seedLibrary", "3"]
        app.launch()
        XCTAssertTrue(app.buttons["notebook.Physics II 3"].waitForExistence(timeout: 30))
        let row = app.buttons["sidebar.stickers"]
        if !row.exists || !row.isHittable { app.buttons["ToggleSidebar"].firstMatch.tap() }
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        let rules = app.buttons["stickerdesk.rules"]
        XCTAssertTrue(rules.waitForExistence(timeout: 10))
        shoot("masa-1-etiketlerim")
        rules.tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "sticker.rule.")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        shoot("masa-2-kurallar")
        card.tap()
        XCTAssertTrue(app.element("sticker.viewer.card").waitForExistence(timeout: 10))
        shoot("masa-3-kart")
        let quiz = app.buttons["sticker.viewer.covers"], cover = app.buttons["sticker.viewer.cover"].firstMatch
        quiz.tap()
        XCTAssertTrue(cover.waitForExistence(timeout: 5), "the card is covered, to be remembered first")
        shoot("masa-4-kendini-dene")
        cover.tap()
        app.buttons["sticker.viewer.next"].tap()
        XCTAssertTrue(cover.waitForExistence(timeout: 5), "and so is the next one")
        quiz.tap()
        app.buttons["sticker.viewer.close"].tap()
        XCTAssertTrue(app.buttons["stickerdesk.done"].waitForExistence(timeout: 5))
        app.buttons["stickerdesk.done"].tap()
    }
}
