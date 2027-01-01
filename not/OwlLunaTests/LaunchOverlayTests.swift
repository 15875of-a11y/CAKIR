import XCTest
import SwiftUI
@testable import OwlLuna

@MainActor
final class LaunchOverlayTests: XCTestCase {
    /// The splash plays only for the first scene of a real launch: not for UI tests, not under XCTest, not for a second window.
    func testGatePlaysOnlyForTheFirstSceneOfARealLaunch() {
        XCTAssertTrue(LaunchAnimation.isEnabled(arguments: ["OwlLuna"], underTest: false, firstScene: true))
        XCTAssertFalse(LaunchAnimation.isEnabled(arguments: ["OwlLuna", "-storageRoot", "Launch"], underTest: false, firstScene: true))
        XCTAssertFalse(LaunchAnimation.isEnabled(arguments: ["OwlLuna", "-skipLaunchAnimation"], underTest: false, firstScene: true))
        XCTAssertFalse(LaunchAnimation.isEnabled(arguments: ["OwlLuna"], underTest: true, firstScene: true))
        XCTAssertFalse(LaunchAnimation.isEnabled(arguments: ["OwlLuna"], underTest: false, firstScene: false))
    }

    func testGateIsOffInTheTestProcess() {
        XCTAssertFalse(LaunchAnimation.isEnabled)
        XCTAssertFalse(LaunchAnimation.isEnabled, "and stays off once the first scene is claimed")
    }

    func testAHurriedSplashLeavesAtOnceAndOneNobodyHasSeenIsSimplyOver() {
        var clock = SplashClock(time: 0)
        for _ in 0..<30 { XCTAssertNil(LaunchOverlay.advance(&clock, by: 16, ready: false, hurried: true)) }
        XCTAssertEqual(clock.time, 0, "nothing of it is shown while something is waiting")
        XCTAssertEqual(LaunchOverlay.advance(&clock, by: 16, ready: true, hurried: true), .finished)
        XCTAssertNil(clock.leaving, "there are no tiles to peel off")

        clock = SplashClock(time: 800)
        XCTAssertNil(LaunchOverlay.advance(&clock, by: 16, ready: false, hurried: true), "it plays on until the app is ready")
        XCTAssertEqual(clock.time, 816, accuracy: 1e-6)
        for start in [816.0, 100] {
            clock = SplashClock(time: start)
            XCTAssertEqual(LaunchOverlay.advance(&clock, by: 16, ready: true, hurried: true), .handOver, "it opens without waiting for the whole drawing")
            var events: [LaunchOverlay.Event] = []
            for _ in 0..<60 where events.isEmpty {
                if let event = LaunchOverlay.advance(&clock, by: 16, ready: true, hurried: true) { events.append(event) }
            }
            XCTAssertEqual(events, [.finished])
            XCTAssertEqual(clock.exit, EyeSplash.leaveDuration, accuracy: 16, "from \(start) ms")
        }
    }

    func testTheCurtainHoldsOnlyWhileItIsUpAndAskingHurriesIt() {
        let curtain = LaunchCurtain()
        XCTAssertFalse(curtain.holds())
        XCTAssertFalse(curtain.isHurried, "nothing waits for a splash that is not there")
        curtain.isUp = true
        XCTAssertTrue(curtain.holds())
        XCTAssertTrue(curtain.isHurried)
        curtain.isUp = false
        XCTAssertFalse(curtain.holds())
    }

    /// Asking is what sends the splash away, so a library with nothing waiting to be shown must not ask.
    func testALibraryWithNothingWaitingLeavesTheSplashToPlay() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let curtain = LaunchCurtain()
        curtain.isUp = true
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: LibraryRootView().environment(curtain).appModels())
        window.isHidden = false
        addTeardownBlock { @MainActor in window.isHidden = true }
        await AppModel.shared.start()
        let shown = ContinuousClock.now
        while !curtain.isHurried, ContinuousClock.now - shown < .seconds(1.5) { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(curtain.isHurried, "the library was ready with nothing to show, and the splash was sent away")
    }

    func testAWindowKnowsWhetherItWillReopenANotebook() {
        let scene = "launch-\(UUID().uuidString)", notebook = UUID()
        defer { WindowMemory.keep(only: []) }
        XCTAssertFalse(WindowMemory.reopens(in: scene), "nothing kept, nothing noted")
        XCTAssertTrue(WindowMemory.reopens(in: scene, fallback: notebook.uuidString), "nothing kept yet, so the scene's own note counts")
        WindowMemory.remember(notebook, beside: nil, in: scene)
        XCTAssertTrue(WindowMemory.reopens(in: scene))
        WindowMemory.remember(nil, beside: nil, in: scene)
        XCTAssertFalse(WindowMemory.reopens(in: scene, fallback: notebook.uuidString), "back in the library: what is kept here wins over an older note")
    }
}

@MainActor
final class EyeSplashTests: XCTestCase {
    /// An iPad in landscape and in portrait, a wide strip of a window, a narrow one and a phone.
    private let windows = [CGSize(width: 1194, height: 834), CGSize(width: 834, height: 1194), CGSize(width: 1366, height: 500),
                           CGSize(width: 375, height: 1024), CGSize(width: 393, height: 852)]

    private func picture(_ clock: SplashClock, size: CGSize, scheme: ColorScheme = .light) throws -> CGImage {
        let renderer = ImageRenderer(content: EyeSplash(clock: clock).frame(width: size.width, height: size.height).environment(\.colorScheme, scheme))
        renderer.scale = 1
        return try XCTUnwrap(renderer.cgImage)
    }

    /// How many pixels differ from the one in the corner, and how many are clear.
    private func count(_ image: CGImage) throws -> (marked: Int, clear: Int) {
        let width = image.width, height = image.height
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = Array(UnsafeRawBufferPointer(start: context.data, count: width * height * 4))
        var marked = 0, clear = 0
        for at in stride(from: 0, to: pixels.count, by: 4) {
            if pixels[at + 3] == 0 { clear += 1 }
            if (0..<4).contains(where: { abs(Int(pixels[at + $0]) - Int(pixels[$0])) > 6 }) { marked += 1 }
        }
        return (marked, clear)
    }

    func testSplashStartsOnBarePaperAndDrawsTheEye() throws {
        let size = CGSize(width: 1194, height: 834)
        for moment in [0, LaunchOverlay.unseen] {
            XCTAssertEqual(try count(picture(SplashClock(time: moment), size: size)).marked, 0, "nothing is drawn at \(moment) ms")
        }
        var last = 0
        for moment in [500.0, 900, EyeSplash.still] {
            let (marked, clear) = try count(picture(SplashClock(time: moment), size: size))
            XCTAssertGreaterThan(marked, last, "more is drawn at \(moment) ms")
            XCTAssertEqual(clear, 0, "the library doesn't show through before the splash opens")
            last = marked
        }
    }

    func testTheWindowGoesInThroughThePupilUntilTheLibraryIsBare() throws {
        for size in windows {
            let whole = SplashClock(time: 3000, leaving: EyeSplash.leaveDuration)
            XCTAssertEqual(try count(picture(whole, size: size)).clear, Int(size.width) * Int(size.height), "something is left over \(size)")
            var before: CGFloat = 0
            for leaving in stride(from: 0.0, through: EyeSplash.leaveDuration, by: 40) {
                let scene = EyeScene(clock: SplashClock(time: EyeSplash.handOver + leaving, leaving: leaving), size: size)
                XCTAssertGreaterThanOrEqual(scene.opening.width, before, "the opening only grows")
                before = scene.opening.width
            }
            XCTAssertTrue(EyeScene(clock: SplashClock(time: EyeSplash.still), size: size).opening.isNull)
        }
    }

    /// The pencil draws the whole eye in one go and comes back to where it started.
    func testThePencilGoesOnceRoundTheEye() {
        let start = EyeOutline.point(at: 0), end = EyeOutline.point(at: 1)
        XCTAssertEqual(start.x, end.x, accuracy: 0.01)
        XCTAssertEqual(start.y, end.y, accuracy: 0.01)
        let bounds = EyeOutline.path(upTo: 1).boundingRect
        XCTAssertEqual(bounds.width, 2 * EyeOutline.half.width, accuracy: 0.5)
        XCTAssertEqual(bounds.height, 2 * EyeOutline.half.height, accuracy: 0.5)
        var last = start, steps: [CGFloat] = []
        for index in 1...100 {
            let next = EyeOutline.point(at: Double(index) / 100)
            steps.append(hypot(next.x - last.x, next.y - last.y))
            last = next
        }
        XCTAssertLessThan(steps.max() ?? 0, 1.5 * (steps.min() ?? 0) + 2, "it travels at an even pace")
    }

    func testEverythingIsDrawnBeforeTheSplashMayLeave() {
        let beats = [EyeScene.grid, EyeScene.pencil, EyeScene.line, EyeScene.iris, EyeScene.glint, EyeScene.star] + EyeScene.name.letters.indices.map(EyeScene.letter)
        for beat in beats { XCTAssertLessThanOrEqual(beat.delay + beat.duration, EyeSplash.still) }
        XCTAssertLessThanOrEqual(EyeSplash.still, EyeSplash.handOver)
        XCTAssertLessThanOrEqual(EyeScene.dive.delay + EyeScene.dive.duration, EyeSplash.leaveDuration)
    }

    func testTheSplashHoldsUntilTheAppIsReadyThenHandsOverAndFinishesOnce() {
        var clock = SplashClock(time: 0)
        for _ in 0..<200 { XCTAssertNil(LaunchOverlay.advance(&clock, by: 600_000, ready: false)) }
        XCTAssertEqual(clock.time, 200 * LaunchOverlay.longestStep, accuracy: 1e-6, "a late frame counts for 50 ms")
        XCTAssertNil(clock.leaving, "the splash holds until the app is ready")

        clock = SplashClock(time: 0)
        var events: [LaunchOverlay.Event] = [], handedOverAt = 0.0
        for _ in 0..<400 {
            guard let event = LaunchOverlay.advance(&clock, by: 1000.0 / 60, ready: true) else { continue }
            events.append(event)
            if event == .handOver {
                handedOverAt = clock.time
                XCTAssertEqual(clock.leaving, 0)
            }
            if event == .finished { break }
        }
        XCTAssertEqual(events, [.handOver, .finished])
        XCTAssertEqual(handedOverAt, EyeSplash.handOver, accuracy: 1000.0 / 60)
        XCTAssertEqual(clock.exit, EyeSplash.leaveDuration, accuracy: 1000.0 / 60)
    }

    func testCurvesHoldTheirEndsAndSpringsPassThem() {
        let spring = SplashCurve.spring(damping: 0.58, settle: 6.4)
        for curve in [SplashCurve.linear, .glide, .bounce, .easeInOut, spring] {
            XCTAssertEqual(curve.value(-1), 0, accuracy: 1e-6)
            XCTAssertEqual(curve.value(0), 0, accuracy: 1e-6)
            XCTAssertEqual(curve.value(1), 1, accuracy: 1e-6)
            XCTAssertEqual(curve.value(2), 1, accuracy: 1e-6)
        }
        XCTAssertGreaterThan(spring.value(0.375), 1.05)
        XCTAssertGreaterThan(SplashCurve.bounce.value(0.6), 1.05)
        XCTAssertLessThan(SplashCurve.bezier(0.55, -0.25, 0.75, 0.1).value(0.25), 0)
    }

    func testBeatsWaitPlayAndRepeat() {
        let beat = SplashBeat(delay: 100, duration: 200, curve: .linear)
        XCTAssertEqual(beat.progress(0), 0)
        XCTAssertEqual(beat.progress(200), 0.5, accuracy: 1e-9)
        XCTAssertEqual(beat.progress(400), 1)
        XCTAssertEqual(beat.progress(SplashClock(time: 400).exit), 0, "nothing leaves before the hand-over")
        XCTAssertEqual(beat.cycle(50), 0)
        XCTAssertEqual(beat.cycle(350), 0.25, accuracy: 1e-9)
        XCTAssertEqual(beat.cycle(350, alternating: true), 0.75, accuracy: 1e-9)

        let blink = SplashTrack(delay: 1000, duration: 1000, stops: [.init(at: 0, value: 0), .init(at: 0.1, value: 1), .init(at: 0.2, value: 0), .init(at: 1, value: 0)])
        XCTAssertEqual(blink.value(500), 0)
        XCTAssertEqual(blink.value(1050), 0.5, accuracy: 1e-9)
        XCTAssertEqual(blink.value(1100), 1, accuracy: 1e-9)
        XCTAssertEqual(blink.value(2500), 0)
        XCTAssertEqual(blink.value(3050, repeating: true), 0.5, accuracy: 1e-9)
    }

    func testTheNameIsSetInArchivo() {
        XCTAssertEqual(CTFontCopyFamilyName(OwlLunaFonts.splashTitle(size: 20, width: 100)) as String, "Archivo")
        XCTAssertTrue(EyeScene.name.isWhole, "Archivo has every letter of the name")
        XCTAssertEqual(EyeScene.name.letters.count, 9)
        XCTAssertEqual(EyeScene.name.letters.filter(\.outline.isEmpty).count, 1, "only the space is empty")
        let narrow = SplashType("ÇAKIR", font: OwlLunaFonts.splashTitle(size: 1000, width: 62))
        let wide = SplashType("ÇAKIR", font: OwlLunaFonts.splashTitle(size: 1000, width: 125))
        XCTAssertEqual(narrow.capHeight, 0.686, accuracy: 0.01)
        XCTAssertGreaterThan(wide.width, narrow.width * 1.4)
        XCTAssertFalse(SplashType("УЧИТЬ", font: OwlLunaFonts.splashTitle(size: 1000, width: 100)).isWhole)
    }
}
