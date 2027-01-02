import XCTest

/// The app in Turkish, the language it is written for.
@MainActor
final class LocalizationUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ language: String, locale: String) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-storageRoot", "languages", "-resetStorage", "-seedLibrary", "3", "-drawingInput", "anyInput",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        return app
    }

    private func tour(_ app: XCUIApplication, _ tag: String, settings: String, allNotebooks: String, undo: String) {
        let notebook = app.buttons["notebook.Physics II 3"]
        XCTAssertTrue(notebook.waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts[allNotebooks].firstMatch.waitForExistence(timeout: 10), "the library's heading is translated")
        sleep(1)
        shoot("\(tag)-library")

        notebook.tap()
        XCTAssertTrue(app.buttons["editor.ribbon"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.buttons["editor.undo"].label, undo)
        app.buttons["editor.title"].tap()
        sleep(1)
        shoot("\(tag)-title-menu")
        // Beside the menu and above where a keyboard would be: a simulator left with a keyboard attached shows one for the menu.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).tap()
        app.buttons["editor.back"].tap()

        let gear = app.buttons[settings].firstMatch
        if !gear.waitForExistence(timeout: 10) || !gear.isHittable { app.buttons["ToggleSidebar"].firstMatch.tap() }
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        sleep(1)
        shoot("\(tag)-sidebar")
        gear.tap()
        XCTAssertTrue(app.navigationBars[settings].waitForExistence(timeout: 10), "Settings is translated")
        sleep(1)
        shoot("\(tag)-settings")
        app.scrollSettings()
        sleep(1)
        shoot("\(tag)-settings-end")
    }

    private func tap(_ button: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(button.waitForExistence(timeout: 10), button.description, line: line)
        button.tap()
        usleep(700_000)
    }

    /// What one sees in the first minutes, to look at its words and how they fit.
    func testTheFirstScreensInTurkish() throws {
        let app = launch("tr", locale: "tr_TR"), aside = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.7))
        XCTAssertTrue(app.buttons["notebook.Physics II 3"].waitForExistence(timeout: 30))
        tap(app.buttons["Yeni"].firstMatch)
        XCTAssertTrue(app.textFields["Başlık"].waitForExistence(timeout: 20))
        shoot("tr-1-yeni-defter")
        tap(app.buttons["Oluştur"].firstMatch)
        XCTAssertTrue(app.buttons["editor.ribbon"].waitForExistence(timeout: 20))

        tap(app.buttons["Ekle"].firstMatch)
        shoot("tr-2-ekle")
        tap(app.buttons["Kâğıt Seç…"].firstMatch)
        XCTAssertTrue(app.scrollViews["paper.drawer"].waitForExistence(timeout: 10))
        shoot("tr-3-kagit")
        app.scrollViews["paper.drawer"].swipeUp()
        shoot("tr-4-kagit-devami")
        tap(app.buttons["Bitti"].firstMatch)

        for (card, name) in [("Sayfa", "tr-5-sayfa"), ("Görünüm", "tr-6-gorunum"), ("Çalış", "tr-7-calis")] {
            tap(app.buttons["Diğer"].firstMatch)
            tap(app.buttons[card].firstMatch)
            shoot(name)
            aside.tap()
            XCTAssertTrue(app.buttons[card].firstMatch.waitForNonExistence(timeout: 5), "the card closes")
        }
        tap(app.buttons["editor.export"])
        shoot("tr-8-paylas")
        aside.tap()
        usleep(700_000)
        tap(app.buttons["editor.tools.lasso"])
        shoot("tr-9-kement")
        tap(app.buttons["editor.back"])

        let gear = app.buttons["Ayarlar"].firstMatch
        if !gear.waitForExistence(timeout: 10) || !gear.isHittable { app.buttons["ToggleSidebar"].firstMatch.tap() }
        tap(gear)
        XCTAssertTrue(app.navigationBars["Ayarlar"].waitForExistence(timeout: 10))
        for part in 1...6 {
            shoot("tr-ayarlar-\(part)")
            app.scrollSettings()
        }
    }

    func testTheAppSpeaksTurkish() throws {
        tour(launch("tr", locale: "tr_TR"), "tr", settings: "Ayarlar", allNotebooks: "Bütün defterler", undo: "Geri Al")
    }
}
