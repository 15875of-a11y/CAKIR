import XCTest

/// Writing on a yellow note of a black page can be read, as it is written and when the app is opened again.
@MainActor
final class PageLightsUITests: XCTestCase {
    /// A picture of the screen, read a point at a time.
    private struct Shot {
        private let width: Int, height: Int
        private let bytes: [UInt8]

        @MainActor
        init() {
            let image = XCUIScreen.main.screenshot().image, format = UIGraphicsImageRendererFormat()
            format.scale = 2
            format.opaque = true
            format.preferredRange = .standard
            let picture = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }.cgImage
            let w = picture?.width ?? 1, h = picture?.height ?? 1
            var data = [UInt8](repeating: 0, count: w * h * 4)
            data.withUnsafeMutableBytes { raw in
                let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                if let picture { ctx?.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h)) }
            }
            width = w; height = h; bytes = data
        }

        /// The darkest and the lightest of what shows round a point of the screen, from 0 to 255.
        func shades(round point: CGPoint, reach: CGFloat = 7) -> (darkest: Int, lightest: Int) {
            var darkest = 255, lightest = 0
            let across = Int(point.x * 2), rows = Int((point.y - reach) * 2)...Int((point.y + reach) * 2)
            for row in rows where row >= 0 && row < height && across >= 0 && across < width {
                let start = (row * width + across) * 4
                let luma = (Int(bytes[start]) * 30 + Int(bytes[start + 1]) * 59 + Int(bytes[start + 2]) * 11) / 100
                darkest = min(darkest, luma)
                lightest = max(lightest, luma)
            }
            return (darkest, lightest)
        }
    }

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String]) {
        app = XCUIApplication()
        app.launchArguments = ["-storageRoot", "isik"] + arguments
        app.launch()
    }

    private func drag(from: CGPoint, to: CGPoint) {
        let window = app.coordinate(withNormalizedOffset: .zero)
        window.withOffset(CGVector(dx: from.x, dy: from.y))
            .press(forDuration: 0.05, thenDragTo: window.withOffset(CGVector(dx: to.x, dy: to.y)), withVelocity: 300, thenHoldForDuration: 0.1)
    }

    /// Where the lines on the note run, down from its top.
    private let pencilLine: CGFloat = 0.35, penLine: CGFloat = 0.6

    private func checkTheNote(_ note: CGRect, _ when: String) {
        let shot = Shot(), bare = shot.shades(round: CGPoint(x: note.midX, y: note.minY + note.height * 0.8), reach: 3)
        XCTAssertGreaterThan(bare.darkest, 150, "the note is light, \(when)")
        for (name, line) in [("pencil", pencilLine), ("pen", penLine)] {
            for along: CGFloat in [0.35, 0.5, 0.65] {
                let seen = shot.shades(round: CGPoint(x: note.minX + note.width * along, y: note.minY + note.height * line))
                XCTAssertLessThan(seen.darkest, bare.darkest - 50, "the \(name)'s line on the note is dark at \(along), \(when)")
            }
        }
    }

    func testWritingOnANoteOfABlackPageCanBeRead() throws {
        launch(["-resetStorage", "-seedLibrary", "3", "-drawingInput", "anyInput", "-freshToolPresets"])
        let notebook = app.buttons["notebook.Physics II 3"]
        XCTAssertTrue(notebook.waitForExistence(timeout: 40))
        notebook.tap()
        XCTAssertTrue(app.buttons["editor.ribbon"].waitForExistence(timeout: 30))
        app.buttons["Add"].firstMatch.tap()
        let choose = app.buttons["editor.add.paper"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        let midnight = app.buttons["Midnight"].firstMatch, drawer = app.scrollViews["paper.drawer"], sheet = drawer.buttons["Topic Sheet"]
        XCTAssertTrue(midnight.waitForExistence(timeout: 10))
        midnight.tap()
        for _ in 0..<3 where !(sheet.exists && sheet.isHittable) { drawer.swipeUp() }
        sleep(1)
        sheet.tap()
        let page = app.element("page.canvas.2")
        XCTAssertTrue(page.waitForExistence(timeout: 20))
        sleep(2)

        app.buttons["editor.tools.extra.sticker"].tap()
        let notes = app.buttons["sticker.section.notes"], yellow = app.buttons["sticker.noteYellow"]
        XCTAssertTrue(notes.waitForExistence(timeout: 10))
        notes.tap()
        XCTAssertTrue(yellow.waitForExistence(timeout: 10))
        yellow.tap()
        let note = app.images["Sticker, Yellow Sticky Note"], done = app.buttons["editor.arrange.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10), "the note lands on the page, selected")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        sleep(1)

        let frame = note.frame
        func line(_ y: CGFloat) { drag(from: CGPoint(x: frame.minX + frame.width * 0.2, y: y), to: CGPoint(x: frame.minX + frame.width * 0.8, y: y)) }
        line(frame.minY + frame.height * pencilLine)
        app.buttons["editor.tools.2"].tap()
        line(frame.minY + frame.height * penLine)
        line(frame.maxY + 36)
        wait(for: page, until: NSPredicate(format: "value BEGINSWITH '3'"), timeout: 10, "three lines are written")
        sleep(1)
        shoot("isik-1-yazildi")
        checkTheNote(frame, "as it is written")
        let under = Shot().shades(round: CGPoint(x: frame.midX, y: frame.maxY + 36))
        XCTAssertGreaterThan(under.lightest, 110, "on the page itself the same pen writes light")

        // Opened afresh, the app knows nothing but what the notebook keeps.
        XCUIDevice.shared.press(.home)
        sleep(3)
        app.terminate()
        launch(["-drawingInput", "pencilOnly"])
        if notebook.waitForExistence(timeout: 8) { notebook.tap() }
        XCTAssertTrue(app.buttons["editor.back"].waitForExistence(timeout: 30))
        for _ in 0..<4 where !(note.waitForExistence(timeout: 5) && note.frame.maxY < app.windows.firstMatch.frame.maxY - 80) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(note.exists)
        sleep(2)
        shoot("isik-2-yeniden")
        checkTheNote(note.frame, "when the notebook is opened again")
    }
}
