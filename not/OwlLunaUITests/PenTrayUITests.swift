import XCTest

/// The pens as they stand in the tray, and the options of the one in hand: its slip to try it on and a pencil's leads.
@MainActor
final class PenTrayUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-storageRoot", "pentray", "-resetStorage", "-seedLibrary", "3", "-seedHandwriting", "-drawingInput", "anyInput", "-freshToolPresets"] + extra
        app.launch()
        let notebook = app.buttons["notebook.Studio Notes 2"]
        XCTAssertTrue(notebook.waitForExistence(timeout: 40))
        notebook.tap()
        XCTAssertTrue(app.element("page.canvas.1").waitForExistence(timeout: 30))
        app.element("editor.tools.tray").waitUntilStill()
    }

    private func drag(_ element: XCUIElement, from: CGVector, to: CGVector) {
        element.coordinate(withNormalizedOffset: from)
            .press(forDuration: 0.05, thenDragTo: element.coordinate(withNormalizedOffset: to), withVelocity: 400, thenHoldForDuration: 0.05)
    }

    func testAPencilIsSetToALeadAndTriedOnItsSlip() throws {
        launch()
        let pencil = app.buttons["editor.tools.1"], slip = app.element("editor.tools.pen.trial"), clear = app.buttons["editor.tools.pen.trial.clear"]
        XCTAssertTrue(pencil.isSelected)
        shoot("kalem-1-tepsi")
        let before = app.element("page.canvas.1").value as? String
        pencil.tap()
        XCTAssertTrue(slip.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["editor.tools.pen.grade.2B"].isSelected, "the first pencil is a 2B")
        shoot("kalem-2-ayar")

        let soft = app.buttons["editor.tools.pen.grade.6B"]
        soft.tap()
        wait(for: soft, until: NSPredicate(format: "isSelected == true"), timeout: 5, "the lead is changed")
        XCTAssertFalse(app.buttons["editor.tools.pen.grade.2B"].isSelected)
        XCTAssertFalse(clear.exists)
        drag(slip, from: CGVector(dx: 0.1, dy: 0.3), to: CGVector(dx: 0.8, dy: 0.5))
        drag(slip, from: CGVector(dx: 0.1, dy: 0.55), to: CGVector(dx: 0.7, dy: 0.75))
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "what is written on the slip stays there")
        shoot("kalem-3-dene")
        clear.tap()
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.element("page.canvas.1").value as? String, before, "nothing of it goes on the page")

        app.buttons["Highlighter"].tap()
        XCTAssertTrue(app.switches["editor.tools.pen.even"].waitForExistence(timeout: 5))
        XCTAssertFalse(soft.exists, "only a pencil has a lead")
        shoot("kalem-4-fosforlu")
        app.buttons["Fountain Pen"].tap()
        shoot("kalem-5-dolma")
    }

    func testPensLieToThePageInATrayAtASide() throws {
        launch(["-appearance", "dark"])
        shoot("kalem-6-koyu")
        for edge in ["leading", "trailing", "top"] {
            app.buttons["editor.tools.customise"].tap()
            let place = app.buttons["editor.tools.place.\(edge)"]
            XCTAssertTrue(place.waitForExistence(timeout: 5))
            place.tap()
            XCTAssertTrue(place.waitForNonExistence(timeout: 5))
            app.element("editor.tools.tray").waitUntilStill()
            app.buttons["editor.tools.3"].tap()
            wait(for: app.buttons["editor.tools.3"], until: NSPredicate(format: "isSelected == true"), timeout: 5, "a pen is taken up at the \(edge)")
            sleep(1)
            shoot("kalem-7-\(edge)")
            app.buttons["editor.tools.eraser"].tap()
            wait(for: app.buttons["editor.tools.eraser"], until: NSPredicate(format: "isSelected == true"), timeout: 5, "and the eraser")
        }
        shoot("kalem-8-silgi")
    }

    func testTheTrayInTurkish() throws {
        launch(["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"])
        app.buttons["editor.tools.1"].tap()
        XCTAssertTrue(app.element("editor.tools.pen.trial").waitForExistence(timeout: 5))
        XCTAssertEqual(app.element("editor.tools.pen.trial").label, "Deneme Kâğıdı")
        shoot("kalem-9-turkce")
    }
}
