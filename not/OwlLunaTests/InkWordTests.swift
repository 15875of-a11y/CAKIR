import XCTest
import PencilKit
@testable import OwlLuna

/// What a finger held on handwriting takes hold of.
final class InkWordTests: XCTestCase {
    /// Strokes put down one after another, as they would be written.
    private struct Writing {
        var marks: [InkWord.Mark] = []

        @discardableResult
        mutating func add(_ path: [CGPoint], highlight: Bool = false) -> Int {
            marks.append(InkWord.Mark(index: marks.count, path: path, isHighlight: highlight))
            return marks.count - 1
        }

        /// A letter as a zigzag in a box of its own.
        mutating func letter(x: CGFloat, foot: CGFloat, width: CGFloat = 8, height: CGFloat = 14) -> Int {
            add((0...6).map { step in CGPoint(x: x + width * CGFloat(step) / 6, y: step % 2 == 0 ? foot : foot - height) })
        }

        /// A word of `count` letters from `x`, and where it ends.
        mutating func word(_ count: Int, x: CGFloat, foot: CGFloat, letterGap: CGFloat = 2.5) -> (letters: [Int], end: CGFloat) {
            var letters: [Int] = [], x = x
            for _ in 0..<count {
                letters.append(letter(x: x, foot: foot))
                x += 8 + letterGap
            }
            return (letters, x - letterGap)
        }
    }

    private func line(_ a: CGPoint, _ b: CGPoint) -> [CGPoint] {
        (0...20).map { CGPoint(x: a.x + (b.x - a.x) * CGFloat($0) / 20, y: a.y + (b.y - a.y) * CGFloat($0) / 20) }
    }

    func testAWordIsTakenWholeAndAlone() {
        var writing = Writing()
        let first = writing.word(4, x: 60, foot: 100), second = writing.word(3, x: first.end + 11, foot: 100)
        let under = writing.word(6, x: 60, foot: 126)
        let marks = writing.marks
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 64, y: 93), reach: 12, in: marks), first.letters)
        XCTAssertEqual(InkWord.word(at: CGPoint(x: second.end - 3, y: 93), reach: 12, in: marks), second.letters)
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 90, y: 120), reach: 12, in: marks), under.letters, "the line under it is another")
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 400, y: 300), reach: 12, in: marks), [], "bare paper")
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 64, y: 70), reach: 12, in: marks), [], "near is not on it")
    }

    /// A heading in capitals half a thumb tall is one word too, its last letter with the rest: an O that size is no drawing.
    func testALargeHeadingIsOneWord() {
        for height in [20.0, 36, 48, 60] as [CGFloat] {
            let marks = BlockLetters.strokes("HELLO", origin: CGPoint(x: 90, y: 100), height: height).enumerated().map { index, stroke in
                InkWord.Mark(index: index, path: stroke.path.map(\.location))
            }
            for mark in marks {
                XCTAssertEqual(InkWord.word(at: mark.path[mark.path.count / 2], reach: 12, in: marks), Array(marks.indices), "letters \(height) tall, held at \(mark.index)")
            }
        }
    }

    func testDotsAndAccentsGoWithTheirWord() {
        var writing = Writing()
        let word = writing.word(4, x: 60, foot: 100)
        let dot = writing.add([CGPoint(x: 75, y: 82), CGPoint(x: 75.5, y: 82.5)])
        let tail = writing.add([CGPoint(x: 86, y: 101), CGPoint(x: 87, y: 104), CGPoint(x: 85, y: 106)])
        let above = writing.word(4, x: 60, foot: 74)
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 64, y: 93), reach: 12, in: writing.marks), word.letters + [dot, tail])
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 64, y: 66), reach: 12, in: writing.marks), above.letters)
    }

    func testALoneSignTakesWhatStandsBesideIt() {
        var writing = Writing()
        // 2x + 3 = 7
        let two = writing.letter(x: 60, foot: 100), x = writing.letter(x: 70, foot: 100)
        let plus = [writing.add(line(CGPoint(x: 90, y: 93), CGPoint(x: 99, y: 93))), writing.add(line(CGPoint(x: 94.5, y: 88), CGPoint(x: 94.5, y: 98)))]
        let three = writing.letter(x: 112, foot: 100)
        let equals = [writing.add(line(CGPoint(x: 133, y: 91), CGPoint(x: 142, y: 91))), writing.add(line(CGPoint(x: 133, y: 96), CGPoint(x: 142, y: 96)))]
        let seven = writing.letter(x: 155, foot: 100)
        let all = [two, x] + plus + [three] + equals + [seven]
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 94, y: 93), reach: 12, in: writing.marks), all)
        XCTAssertEqual(InkWord.line(of: [three], in: writing.marks), all)
    }

    func testAFractionKeepsItsHalves() {
        var writing = Writing()
        let top = writing.letter(x: 64, foot: 92), bar = writing.add(line(CGPoint(x: 58, y: 97), CGPoint(x: 80, y: 97))), foot = writing.letter(x: 64, foot: 116)
        for hold in [CGPoint(x: 68, y: 86), CGPoint(x: 78, y: 97), CGPoint(x: 68, y: 110)] {
            XCTAssertEqual(InkWord.word(at: hold, reach: 10, in: writing.marks), [top, bar, foot])
        }
    }

    func testADrawingIsTakenWithTheLinesThatMeet() {
        var writing = Writing()
        let a = CGPoint(x: 100, y: 300), b = CGPoint(x: 300, y: 300), c = CGPoint(x: 180, y: 160)
        let sides = [writing.add(line(a, b)), writing.add(line(b, c)), writing.add(line(c, a))]
        let label = writing.letter(x: 176, foot: 154)
        let far = writing.word(4, x: 60, foot: 400)
        let inside = writing.letter(x: 190, foot: 250)
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 200, y: 302), reach: 12, in: writing.marks), sides + [label])
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 64, y: 393), reach: 12, in: writing.marks), far.letters)
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 194, y: 243), reach: 12, in: writing.marks), [inside], "the box round a slanting line is mostly empty")
    }

    func testWritingComesBeforeTheHighlightUnderIt() {
        var writing = Writing()
        let band = writing.add(line(CGPoint(x: 50, y: 93), CGPoint(x: 200, y: 93)), highlight: true)
        let word = writing.word(4, x: 60, foot: 100)
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 66, y: 93), reach: 12, in: writing.marks), word.letters)
        XCTAssertEqual(InkWord.word(at: CGPoint(x: 180, y: 95), reach: 12, in: writing.marks), [band])
        XCTAssertEqual(InkWord.line(of: [band], in: writing.marks), [band])
    }

    func testACatchIsPartedIntoTheLinesItIsWrittenIn() {
        var writing = Writing()
        let first = writing.word(4, x: 60, foot: 100), beside = writing.word(3, x: 180, foot: 101), under = writing.word(6, x: 60, foot: 130), left = writing.word(2, x: 60, foot: 160)
        let chosen = first.letters + beside.letters + under.letters
        let lines = InkWord.lines(of: chosen, in: writing.marks).map { $0.map(\.index).sorted() }
        XCTAssertEqual(lines, [first.letters + beside.letters, under.letters])
        XCTAssertFalse(lines.flatMap { $0 }.contains(left.letters[0]), "what isn't caught is left out")
        XCTAssertEqual(InkWord.lines(of: [], in: writing.marks).count, 0)
    }

    func testALineHasItsWordsAndDotsAndNothingElse() {
        var writing = Writing()
        let margin = writing.add(line(CGPoint(x: 40, y: 20), CGPoint(x: 40, y: 700)))
        let first = writing.word(4, x: 60, foot: 100), second = writing.word(3, x: 180, foot: 102), third = writing.word(5, x: 400, foot: 98)
        let dot = writing.add([CGPoint(x: 184, y: 83), CGPoint(x: 184.5, y: 83)])
        _ = writing.word(6, x: 60, foot: 126)
        _ = writing.word(6, x: 60, foot: 74)
        let line = InkWord.line(of: first.letters, in: writing.marks)
        XCTAssertEqual(line, first.letters + second.letters + third.letters + [dot])
        XCTAssertFalse(line.contains(margin))
    }
}
