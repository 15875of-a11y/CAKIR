import XCTest
@testable import OwlLuna

/// The calculator's sums and the clock that stands on the page.
final class DeskTests: XCTestCase {
    private func typed(_ keys: [String], locale: String = "tr_TR") -> Calculation {
        var sum = Calculation(locale: Locale(identifier: locale))
        for key in keys { sum.type(key) }
        return sum
    }

    private func answer(_ keys: String...) -> String? {
        let sum = typed(keys)
        return sum.answer.map(sum.text)
    }

    func testSumsAreReadAsTheyAreWritten() {
        XCTAssertEqual(answer("1", "2", "+", "3", "×", "4"), "24")
        XCTAssertEqual(answer("(", "1", "+", "2", ")", "×", "3"), "9")
        XCTAssertEqual(answer("3", "(", "4", "+", "1"), "15", "a bracket left open is closed")
        XCTAssertEqual(answer("√", "1", "6"), "4")
        XCTAssertEqual(answer("√(", "9", "+", "1", "6", ")"), "5")
        XCTAssertEqual(answer("5", "²", "+", "1"), "26")
        XCTAssertEqual(answer("2", "^", "1", "0"), "1024")
        XCTAssertEqual(answer("2", "π"), "6,283185307")
        XCTAssertEqual(answer("1", ",", "5", "×", "2"), "3")
        XCTAssertEqual(answer("1", "÷", "3"), "0,3333333333")
        XCTAssertEqual(answer("3", "×", "−", "2"), "−6")
        XCTAssertEqual(answer("−", "5", "+", "2"), "−3")
        XCTAssertEqual(answer("0", ",", "1", "+", "0", ",", "2"), "0,3")
        XCTAssertEqual(answer("log(", "1", "0", "0", "0", ")"), "3")
    }

    func testAnglesAreInDegreesUntilAskedOtherwise() {
        XCTAssertEqual(answer("sin(", "3", "0"), "0,5")
        XCTAssertEqual(answer("cos(", "6", "0", ")"), "0,5")
        XCTAssertEqual(answer("tan(", "4", "5"), "1")
        XCTAssertEqual(answer("sin(", "1", "8", "0"), "0", "no dust from the way π is kept")
        XCTAssertNil(answer("tan(", "9", "0"))
        var sum = typed(["sin(", "π", "÷", "2"])
        sum.usesDegrees = false
        XCTAssertEqual(sum.answer ?? 0, 1, accuracy: 1e-12)
    }

    func testKeysThatDontFitAreLeftOutOrTakeTheLastOnesPlace() {
        XCTAssertEqual(typed(["×", "5"]).entry, "5")
        XCTAssertEqual(typed(["5", "+", "×", "2"]).entry, "5×2")
        XCTAssertEqual(typed(["5", "×", "−", "+", "2"]).entry, "5+2")
        XCTAssertEqual(typed(["5", ")", "+", "2"]).entry, "5+2")
        XCTAssertEqual(typed(["(", ")", "2"]).entry, "(2")
        XCTAssertEqual(typed(["1", ",", "2", ",", "3"]).entry, "1,23")
        XCTAssertEqual(typed([","]).entry, "0,")
        XCTAssertEqual(typed([",", "5"], locale: "en_US").entry, "0.5")
        XCTAssertEqual(typed(["5", "²", "²"]).entry, "5²²")
        XCTAssertEqual(typed(["("]).answer, nil)
        XCTAssertNil(typed(["1", "÷", "0"]).answer)
        XCTAssertEqual(typed(Array(repeating: "9", count: 200)).entry.count, 80)
    }

    func testTheAnswerTakesTheSumsPlaceAndIsGoneOnFrom() {
        var sum = typed(["6", "×", "7"])
        XCTAssertTrue(sum.isSum)
        XCTAssertTrue(sum.solve())
        XCTAssertEqual(sum.entry, "42")
        XCTAssertEqual(sum.solved, "6×7")
        XCTAssertFalse(sum.solve(), "it is solved already")
        sum.type("+")
        sum.type("8")
        XCTAssertEqual(sum.entry, "42+8")
        XCTAssertTrue(sum.solve())
        sum.type("3")
        XCTAssertEqual(sum.entry, "3", "a number starts a new sum")
        XCTAssertFalse(sum.isSum)

        var again = typed(["sin(", "3", "0"])
        again.solve()
        XCTAssertEqual(again.solved, "sin(30)")
        again.back()
        XCTAssertEqual(again.entry, "sin(30)", "the sum comes back to be corrected")
        again.back()
        again.back()
        again.back()
        again.back()
        XCTAssertEqual(again.entry, "", "a function goes in one")
        again.back()
        again.clear()
        XCTAssertEqual(again.entry, "")
    }

    func testVeryLargeAndSmallAnswersAreReadBack() {
        var sum = typed(["1", "0", "^", "1", "5"])
        sum.solve()
        XCTAssertEqual(sum.entry, "1×10^15")
        XCTAssertEqual(sum.answer ?? 0, 1e15, accuracy: 1)
        var small = typed(["1", "÷", "1", "0", "^", "9"])
        small.solve()
        XCTAssertEqual(small.entry, "1×10^−9")
        XCTAssertEqual(small.answer ?? 0, 1e-9, accuracy: 1e-15)
    }

    func testAStopwatchCountsOnlyWhileItRuns() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        var clock = DeskClock(startingAt: start)
        XCTAssertEqual(clock.face(at: start.addingTimeInterval(65.9)), "1:05")
        clock.stop(at: start.addingTimeInterval(70))
        XCTAssertFalse(clock.isRunning)
        XCTAssertEqual(clock.face(at: start.addingTimeInterval(500)), "1:10")
        clock.start(at: start.addingTimeInterval(1000))
        XCTAssertEqual(clock.face(at: start.addingTimeInterval(1000 + 3600)), "1:01:10")
        XCTAssertEqual(clock.passed(at: start), 70, "the clock set back takes nothing away")
        clock.reset(at: start.addingTimeInterval(2000))
        XCTAssertTrue(clock.isRunning)
        XCTAssertEqual(clock.face(at: start.addingTimeInterval(2003)), "0:03")
        XCTAssertNil(clock.end)
        XCTAssertFalse(clock.isOver(at: start.addingTimeInterval(1e6)))
    }

    func testATimerEndsAtZeroAndStaysThere() throws {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        var clock = DeskClock(length: 40 * 60, startingAt: start)
        XCTAssertEqual(clock.face(at: start), "40:00")
        XCTAssertEqual(clock.face(at: start.addingTimeInterval(0.4)), "40:00", "it doesn't start a second short")
        XCTAssertEqual(clock.face(at: start.addingTimeInterval(61)), "38:59")
        XCTAssertEqual(clock.end, start.addingTimeInterval(2400))
        clock.stop(at: start.addingTimeInterval(600))
        clock.start(at: start.addingTimeInterval(900))
        XCTAssertEqual(clock.end, start.addingTimeInterval(2700), "what it rested is added")
        XCTAssertFalse(clock.isOver(at: start.addingTimeInterval(2699)))
        XCTAssertTrue(clock.isOver(at: start.addingTimeInterval(2700)))
        XCTAssertEqual(clock.face(at: start.addingTimeInterval(9999)), "0:00")
        clock.stop(at: start.addingTimeInterval(9999))
        clock.start(at: start.addingTimeInterval(9999))
        XCTAssertFalse(clock.isRunning, "one that is over doesn't go on")
        let kept = try JSONDecoder().decode(DeskClock.self, from: JSONEncoder().encode(clock))
        XCTAssertEqual(kept, clock)
        XCTAssertEqual(DeskClock.text(165 * 60), "2:45:00")
    }
}
