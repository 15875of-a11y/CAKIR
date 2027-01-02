import PencilKit
import SwiftUI
import XCTest
@testable import OwlLuna

/// What lies beside a notebook: how the tools come out and go, the timer's bell, and the scratch paper's steps.
@MainActor
final class DeskToolsTests: XCTestCase {
    private func freshDefaults() throws -> UserDefaults {
        let suite = "DeskToolsTests-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suite) }
        return try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    private func line(_ y: CGFloat) -> PKStroke { stroke(from: CGPoint(x: 20, y: y), to: CGPoint(x: 220, y: y)) }

    // MARK: Out and away

    func testOneCardIsOutAtATimeAndTheTimerStandsByItself() {
        let tools = DeskTools(ring: {})
        for tool in DeskTools.Tool.allCases { XCTAssertFalse(tools.isOut(tool)) }
        tools.toggle(.scratch)
        tools.drift = CGSize(width: -40, height: -60)
        tools.toggle(.timer)
        XCTAssertTrue(tools.isOut(.scratch))
        XCTAssertTrue(tools.isOut(.timer))
        XCTAssertEqual(tools.clock?.isRunning, false, "the stopwatch waits to be started")

        tools.toggle(.calculator)
        XCTAssertEqual(tools.card, .calculator, "the calculator takes the scratch paper's place")
        XCTAssertEqual(tools.drift, .zero, "in the corner it comes out in")
        XCTAssertTrue(tools.isOut(.timer))
        tools.toggle(.calculator)
        XCTAssertNil(tools.card)
        tools.toggle(.timer)
        XCTAssertNil(tools.clock)
    }

    // MARK: Timer

    func testTheTimerIsStillGoingAfterTheAppWasClosed() throws {
        let defaults = try freshDefaults(), start = Date.now.addingTimeInterval(-300)
        let tools = DeskTools(defaults: defaults, ring: {})
        tools.setClock(length: 600, at: start)
        let later = DeskTools(defaults: defaults, ring: { XCTFail("nothing has ended") })
        XCTAssertEqual(later.clock, tools.clock)
        XCTAssertEqual(try XCTUnwrap(later.clock).shown(at: start.addingTimeInterval(300)), 300, accuracy: 0.01)
        XCTAssertFalse(later.isTimeUp)
        tools.setClock(length: 60, at: start)
        XCTAssertTrue(DeskTools(defaults: defaults, ring: { XCTFail("it ended while the app was closed") }).isTimeUp)
        tools.putClockAway()
        XCTAssertNil(DeskTools(defaults: defaults, ring: {}).clock)
    }

    func testATimerRingsOnceAndStartsOverWithATap() async {
        var rings = 0
        let tools = DeskTools(ring: { rings += 1 })
        tools.setClock(length: 1)
        XCTAssertFalse(tools.isTimeUp)
        await waitUntil(10) { tools.isTimeUp }
        XCTAssertTrue(tools.isTimeUp)
        XCTAssertEqual(rings, 1)
        tools.startOrStop()
        XCTAssertFalse(tools.isTimeUp)
        XCTAssertEqual(tools.clock?.isRunning, true, "from its whole length")
        tools.startOrStop()
        XCTAssertEqual(tools.clock?.isRunning, false)
        try? await Task.sleep(for: .seconds(1.3))
        XCTAssertEqual(rings, 1, "a stopped timer doesn't ring")
    }

    func testAStopwatchStopsAndGoesOn() throws {
        let tools = DeskTools(ring: {}), start = Date.now
        tools.setClock(length: nil, at: start)
        tools.startOrStop(at: start.addingTimeInterval(65))
        XCTAssertEqual(tools.clock?.face(at: start.addingTimeInterval(500)), "1:05")
        tools.startOrStop(at: start.addingTimeInterval(500))
        XCTAssertEqual(tools.clock?.face(at: start.addingTimeInterval(510)), "1:15")
        tools.startOver(at: start.addingTimeInterval(510))
        XCTAssertEqual(tools.clock?.face(at: start.addingTimeInterval(512)), "0:02")
    }

    // MARK: Scratch paper

    func testScratchWorkIsTakenBackStepByStep() {
        let tools = DeskTools(ring: {}), one = PKDrawing(strokes: [line(30)]), two = PKDrawing(strokes: one.strokes + [line(60)])
        XCTAssertFalse(tools.canUndoScratch)
        tools.scratchChanged(to: one)
        tools.scratchChanged(to: two)
        tools.undoScratch()
        XCTAssertEqual(tools.scratch.strokes.count, 1)
        tools.scratchChanged(to: two)
        // One pass of the eraser, in two bits.
        tools.scratchChanged(to: one)
        tools.scratchChanged(to: PKDrawing(), goesOn: true)
        XCTAssertTrue(tools.scratch.strokes.isEmpty)
        tools.undoScratch()
        XCTAssertEqual(tools.scratch.strokes.count, 2, "the pass is one step")
        tools.clearScratch()
        XCTAssertTrue(tools.scratch.strokes.isEmpty)
        tools.undoScratch()
        XCTAssertEqual(tools.scratch.strokes.count, 2, "clearing can be taken back")
        while tools.canUndoScratch { tools.undoScratch() }
        XCTAssertTrue(tools.scratch.strokes.isEmpty)
        tools.clearScratch()
        XCTAssertFalse(tools.canUndoScratch, "there was nothing to clear")
    }

    func testScratchWorkIsKept() async throws {
        let file = temporaryRoot(self).url.appending(path: "desk/scratch.drawing")
        let tools = DeskTools(file: file, ring: {})
        tools.scratchChanged(to: PKDrawing(strokes: [line(30), line(60)]))
        await waitUntil(10) { FileManager.default.fileExists(atPath: file.path) }
        XCTAssertEqual(DeskTools(file: file, ring: {}).scratch.strokes.count, 2)
    }

    /// Written over a page shown larger than it is, the work lands on it as large as it was seen, and no larger than the page.
    func testScratchWorkLandsAsLargeAsItWasSeen() async throws {
        let page = try await OpenPage.open(self, ink: [line(700)]), ink = PKDrawing(strokes: [line(30), line(60)])
        let scale = page.controller.pageScale
        XCTAssertGreaterThan(scale, 1, "a letter page fills a window 834 points wide")
        XCTAssertTrue(page.session.placeScratch(ink))
        XCTAssertEqual(page.ink.count, 3)
        let placed = PKDrawing(strokes: Array(page.ink.suffix(2))).bounds
        XCTAssertEqual(placed.width * scale, ink.bounds.width, accuracy: 3)
        XCTAssertEqual(page.session.inkSelectionCount, 2, "the lasso holds it, to be moved into place")
        XCTAssertFalse(page.session.placeScratch(PKDrawing()))

        let wide = PKDrawing(strokes: [stroke(from: .zero, to: CGPoint(x: 4000, y: 0))])
        XCTAssertLessThanOrEqual(page.session.scratchInk(wide).bounds.width, 612)
    }

    // MARK: Places

    func testACardStaysInItsRoomHoweverFarItIsCarried() {
        let lane = EdgeInsets(top: 0, leading: 56, bottom: 0, trailing: 0)
        for screen in [CGSize(width: 1210, height: 748), CGSize(width: 834, height: 1124), CGSize(width: 393, height: 700), CGSize(width: 320, height: 420)] {
            let room = DeskToolCards.room(in: screen, lane: lane, foot: 64)
            XCTAssertTrue(CGRect(origin: .zero, size: screen).contains(room))
            for tool in [DeskTools.Tool.scratch, .calculator] {
                for isLarge in [false, true] {
                    let size = DeskToolCards.size(of: tool, isLarge: isLarge, in: room.size)
                    for drift in [CGSize.zero, CGSize(width: -5000, height: -5000), CGSize(width: 5000, height: 5000), CGSize(width: -60, height: -10)] {
                        let frame = CGRect(origin: DeskToolCards.place(size, drift: drift, in: room), size: size)
                        XCTAssertTrue(room.insetBy(dx: -0.01, dy: -0.01).contains(frame), "\(tool) at \(frame) in \(room)")
                    }
                }
            }
        }
        let room = DeskToolCards.room(in: .zero, lane: lane, foot: 64)
        XCTAssertEqual(room.size, .zero, "a pane not laid out yet")
    }

    func testTheTimerLeavesABarItsPlaceOnANarrowPage() {
        XCTAssertEqual(DeskToolCards.clockDrop(in: 834, barIsOut: false), 0)
        XCTAssertGreaterThan(DeskToolCards.clockDrop(in: 834, barIsOut: true), 48, "an iPad held upright: the timer goes under the bar")
        XCTAssertGreaterThan(DeskToolCards.clockDrop(in: 1032, barIsOut: true), 48)
        XCTAssertEqual(DeskToolCards.clockDrop(in: 1210, barIsOut: true), 0, "on its side both fit")
    }

    // MARK: Calculator

    func testASumIsPutOnThePageWithItsAnswer() {
        var sum = Calculation(locale: Locale(identifier: "tr_TR"))
        for key in [CalculatorKey.digit(2), .plus, .digit(3), .times, .digit(4)] { sum.type(key.typed) }
        XCTAssertEqual(CalculatorCard.line(of: sum), "2+3×4 = 14")
        sum.solve()
        XCTAssertEqual(CalculatorCard.line(of: sum), "2+3×4 = 14")
        sum.clear()
        sum.type("7")
        XCTAssertEqual(CalculatorCard.line(of: sum), "7", "a number is no sum")
        for key in [CalculatorKey.root, .digit(9), .shut, .e, .pi, .ln] { XCTAssertFalse(key.typed.isEmpty, key.id) }
    }

    func testTheSymbolsExist() {
        for name in DeskTools.Tool.allCases.map(\.symbol) + ["pencil.and.ruler", "stopwatch", "graduationcap", "arrow.counterclockwise", "seal", "bell.fill"] {
            XCTAssertNotNil(UIImage(systemName: name), name)
        }
    }

    // MARK: To look at

    func testADeskToLookAt() async throws {
        let page = try await OpenPage.open(self, ink: [])
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for dark in [false, true] {
            let tools = DeskTools.shared
            addTeardownBlock { @MainActor in
                tools.putCardAway()
                tools.putClockAway()
                tools.clearScratch()
                tools.sum.clear()
            }
            tools.scratchChanged(to: PKDrawing(strokes: (1...5).map { line(CGFloat($0) * 34) }))
            tools.setClock(length: 2400, at: .now.addingTimeInterval(-700))
            tools.sum.clear()
            for key in [CalculatorKey.sin, .digit(3), .digit(0), .shut, .times, .digit(8)] { tools.sum.type(key.typed) }
            for tool in [DeskTools.Tool.scratch, .calculator] {
                if !tools.isOut(tool) { tools.toggle(tool) }
                let window = UIWindow(windowScene: scene)
                window.frame = CGRect(x: 0, y: 0, width: 760, height: 620)
                let host = UIHostingController(rootView: ZStack {
                    Color.desk.ignoresSafeArea()
                    DeskToolCards(session: page.session, lane: EdgeInsets(), foot: 0, clockSide: .leading, barIsOut: false) { _ in }
                })
                host.overrideUserInterfaceStyle = dark ? .dark : .light
                window.rootViewController = host
                window.makeKeyAndVisible()
                addTeardownBlock { @MainActor in window.isHidden = true }
                try await Task.sleep(for: .seconds(0.8))
                keepPicture(of: window, named: "pafta-masa-\(tool.rawValue)\(dark ? "-koyu" : "")")
                window.isHidden = true
            }
        }
    }
}
