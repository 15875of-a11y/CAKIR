import XCTest

/// Pictures for the installation page, in Turkish, of the notebooks `ShowcaseTests` made on the same simulator.
@MainActor
final class ShowcaseUITests: XCTestCase {
    private var app: XCUIApplication!
    private var canvas: XCUIElement { app.element("page.canvas.1") }

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["TUR_CIKTI"] != nil else { throw XCTSkip("no folder for the pictures") }
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(_ notebook: String?, orientation: UIDeviceOrientation, _ extra: [String] = []) throws {
        XCUIDevice.shared.orientation = orientation
        app = XCUIApplication()
        app.launchArguments = ["-storageRoot", "vitrin", "-drawingInput", "pencilOnly", "-freshToolPresets", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"] + extra
        app.launch()
        let cover = app.buttons["notebook.\(notebook ?? "Matematik")"], back = app.buttons["editor.back"]
        // A window opens again with the notebook it had open, and the pictures start in the library.
        let limit = Date(timeIntervalSinceNow: 40)
        while !cover.exists, !back.exists, Date.now < limit { usleep(300_000) }
        if back.exists { back.tap() }
        XCTAssertTrue(cover.waitForExistence(timeout: 20), "ShowcaseTests makes the notebooks first")
        guard notebook != nil else {
            sleep(3)
            return
        }
        cover.tap()
        XCTAssertTrue(canvas.waitForExistence(timeout: 30))
        canvas.waitUntilStill()
        sleep(2)
    }

    /// A point of the first page, in its own points. The canvas is only as tall as what shows of the page, from its top down.
    private func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        let scale = canvas.frame.width / 595.28
        return canvas.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x * scale, dy: y * scale))
    }

    /// Moves the pages up by `distance` on the screen. A rest at the end stops them there, and the first points only start the scrolling.
    private func slide(by distance: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 0, dy: distance / 2))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance - 10)), withVelocity: 500, thenHoldForDuration: 0.4)
        sleep(2)
    }

    private func close(_ element: XCUIElement) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5)).tap()
        _ = element.waitForNonExistence(timeout: 5)
    }

    func testLibrary() throws {
        try launch(nil, orientation: .landscapeLeft)
        shoot("vitrin-kitaplik")
        let desk = app.buttons["sidebar.stickers"]
        if !desk.exists || !desk.isHittable { app.buttons["ToggleSidebar"].firstMatch.tap() }
        XCTAssertTrue(desk.waitForExistence(timeout: 5))
        shoot("vitrin-kitaplik-yan")
        desk.tap()
        sleep(2)
        shoot("vitrin-etiketlerim")
        app.element("stickerdesk.rules").tap()
        sleep(2)
        shoot("vitrin-kurallar")
    }

    func testMiddleOfAPageOnItsSide() throws {
        try launch("Matematik", orientation: .landscapeLeft)
        slide(by: 285 * canvas.frame.width / 595.28 + 10)
        shoot("vitrin-konu-orta")
    }

    func testPagesUpright() throws {
        try launch("Matematik", orientation: .portrait)
        shoot("vitrin-konu-dik")
        let top = canvas.frame.minY, second = app.element("page.canvas.2")
        slide(by: 560)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        slide(by: second.frame.minY - top)
        shoot("vitrin-soru-dik")
        app.terminate()
        try launch("Fizik", orientation: .portrait)
        shoot("vitrin-fizik-dik")
    }

    func testHeldWritingOnItsSide() throws {
        try launch("Matematik", orientation: .landscapeLeft)
        shoot("vitrin-konu-yan")
        at(352, 189).press(forDuration: 1)
        XCTAssertTrue(app.buttons["editor.ink.copy"].waitForExistence(timeout: 8))
        sleep(1)
        shoot("vitrin-basili")
        app.buttons["editor.ink.line"].tap()
        XCTAssertTrue(app.buttons["editor.ink.keepSticker"].waitForExistence(timeout: 8))
        shoot("vitrin-basili-satir")
        app.buttons["editor.ink.keepSticker"].tap()
        XCTAssertTrue(app.element("sticker.sheet").waitForExistence(timeout: 10))
        sleep(1)
        shoot("vitrin-etiket-yap")
    }

    func testPens() throws {
        try launch("Fizik", orientation: .landscapeLeft)
        shoot("vitrin-fizik-yan")
        app.buttons["editor.tools.add"].tap()
        let same = app.buttons["editor.tools.case.same"]
        XCTAssertTrue(same.waitForExistence(timeout: 5))
        shoot("vitrin-kutu")
        close(same)
        app.buttons["editor.tools.1"].tap()
        let slip = app.element("editor.tools.pen.trial")
        XCTAssertTrue(slip.waitForExistence(timeout: 5))
        shoot("vitrin-kalem")
        close(slip)
        app.buttons["editor.tools.extra.sticker"].tap()
        sleep(3)
        shoot("vitrin-cekmece")
        app.buttons["sticker.section.rules"].firstMatch.tap()
        sleep(2)
        shoot("vitrin-cekmece-kurallar")
    }
}
