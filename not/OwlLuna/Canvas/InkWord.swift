import Foundation

/// Finds the handwriting a finger is held on: the word, sign or drawing under it, or the whole line it stands in.
/// It looks at where the strokes lie and at nothing else, so it works for formulas and drawings as it does for words.
enum InkWord {
    /// A stroke as it lies on its page.
    struct Mark: Equatable, Sendable {
        /// Its place in the page's ink.
        let index: Int
        let box: CGRect
        /// The way it goes, a few points apart.
        let path: [CGPoint]
        /// Highlighter lies under words and isn't one of them.
        var isHighlight = false

        init(index: Int, path: [CGPoint], isHighlight: Bool = false) {
            self.index = index
            self.path = path
            self.isHighlight = isHighlight
            self.box = path.dropFirst().reduce(CGRect(origin: path.first ?? .zero, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
        }
    }

    /// How tall letters are taken to be where there is nothing to measure, and the least and the most they can be.
    private static let letter: CGFloat = 14
    private static let letters: ClosedRange<CGFloat> = 7...46
    /// How far along the line, in letters, a stroke may be from the next one of its word.
    private static let gap: CGFloat = 0.62
    /// The same for a sign that stands alone, as those of a formula do: 2x + 3 = 7.
    private static let wideGap: CGFloat = 1.35
    /// A stroke larger than this both ways is a part of a drawing, unless the letters round it are as large.
    private static let drawing: CGFloat = 40
    /// How far above or below, in letters, a dot, an accent or the other half of a fraction may be.
    private static let rise: CGFloat = 0.42

    /// What is written under `point`, as places in the page's ink. Empty when no stroke lies within `reach` of it.
    static func word(at point: CGPoint, reach: CGFloat, in marks: [Mark]) -> [Int] {
        guard let start = nearest(to: point, reach: reach, in: marks) else { return [] }
        guard !start.isHighlight else { return [start.index] }
        let written = marks.filter { !$0.isHighlight }
        let height = letterHeight(near: start, in: written), tallest = max(drawing, height * 1.5)
        var word = grown(from: [start], in: written, across: height * gap, down: height * rise, tallest: tallest)
        // A sign by itself belongs to what it stands beside.
        if word.count <= 2, width(of: word) < height * 1.6 {
            word = grown(from: word, in: written, across: height * wideGap, down: height * rise, tallest: tallest)
        }
        // A drawing has its letters standing a little way off.
        if word.contains(where: { $0.box.width > tallest && $0.box.height > tallest }) {
            word = grown(from: word, in: written, across: height * 0.9, down: height * 0.75, tallest: tallest)
        }
        return withDots(word, in: written, height: height).map(\.index).sorted()
    }

    /// The line `word` stands in, from one side of the page to the other.
    static func line(of word: [Int], in marks: [Mark]) -> [Int] {
        let written = marks.filter { !$0.isHighlight }, held = Set(word), start = written.filter { held.contains($0.index) }
        guard let first = start.first else { return word }
        let height = letterHeight(near: first, in: written), body = band(of: start), tall = body.upperBound - body.lowerBound
        func isInReach(_ mark: Mark, _ slack: CGFloat) -> Bool {
            // What is much taller than the line is a drawing or a margin, not a part of it.
            mark.box.height <= max(tall * 2.2, height * 3) && mark.box.midY >= body.lowerBound - slack && mark.box.midY <= body.upperBound + slack
        }
        let main = written.filter { mark in
            if held.contains(mark.index) { return true }
            let shared = min(mark.box.maxY, body.upperBound) - max(mark.box.minY, body.lowerBound)
            return isInReach(mark, 0) || isInReach(mark, height * 0.5) && shared >= min(mark.box.height, tall) * 0.5
        }
        // The bar of a t or the tail of a y is over or under the rest, and touches its letter.
        let found = Set(main.map(\.index))
        let parts = written.filter { mark in
            !found.contains(mark.index) && isInReach(mark, height * 0.9) && main.contains { $0.box.insetBy(dx: -1, dy: -1).intersects(mark.box.insetBy(dx: -0.01, dy: -0.01)) }
        }
        return withDots(main + parts, in: written, height: height).map(\.index).sorted()
    }

    /// The chosen strokes parted into the lines they are written in, from the top.
    static func lines(of chosen: [Int], in marks: [Mark]) -> [[Mark]] {
        let held = Set(chosen)
        var left = marks.filter { held.contains($0.index) }.sorted { $0.box.minY < $1.box.minY }, lines: [[Mark]] = []
        while let first = left.first(where: { $0.box.height >= 4 }) ?? left.first {
            let word = first.isHighlight ? [first.index] : word(at: first.path.first ?? .zero, reach: 1, in: left)
            let found = Set(line(of: word.contains(first.index) ? word : [first.index], in: left))
            lines.append(left.filter { found.contains($0.index) })
            left.removeAll { found.contains($0.index) }
        }
        return lines.sorted { ($0.map(\.box.minY).min() ?? 0) < ($1.map(\.box.minY).min() ?? 0) }
    }

    /// The stroke that goes closest by `point`. Writing comes before a highlight it lies on.
    private static func nearest(to point: CGPoint, reach: CGFloat, in marks: [Mark]) -> Mark? {
        func closest(_ marks: [Mark]) -> Mark? {
            var best: (mark: Mark, distance: CGFloat)?
            for mark in marks where mark.box.insetBy(dx: -reach, dy: -reach).contains(point) {
                let distance = distance(from: point, to: mark.path)
                if distance <= reach, distance < best?.distance ?? .infinity { best = (mark, distance) }
            }
            return best?.mark
        }
        return closest(marks.filter { !$0.isHighlight }) ?? closest(marks.filter(\.isHighlight))
    }

    /// The height of a letter about here. Letters are drawn in parts, so most strokes round `start` are lower than that: it is
    /// the height that seven in ten of them stay under, leaving out dots and drawings.
    private static func letterHeight(near start: Mark, in marks: [Mark]) -> CGFloat {
        let around = start.box.insetBy(dx: -90, dy: -44)
        let heights = marks.filter { $0.box.intersects(around) || $0 == start }.map(\.box.height).filter { $0 >= 4 && $0 <= 60 }.sorted()
        guard !heights.isEmpty else { return letter }
        return min(max(heights[heights.count * 7 / 10], letters.lowerBound), letters.upperBound)
    }

    /// `seed` and everything that follows from it, each stroke no further than `across` and `down` from one already there.
    /// What is under `tallest` is taken for a letter, which stands by its neighbours with its whole box.
    private static func grown(from seed: [Mark], in marks: [Mark], across: CGFloat, down: CGFloat, tallest: CGFloat) -> [Mark] {
        var found = seed, waiting = seed, left = marks.filter { mark in !seed.contains { $0.index == mark.index } }
        while let next = waiting.popLast() {
            var still: [Mark] = []
            for mark in left {
                if isNear(mark, next, across: across, down: down, tallest: tallest) {
                    found.append(mark)
                    waiting.append(mark)
                } else {
                    still.append(mark)
                }
            }
            left = still
        }
        return found
    }

    /// Dots and accents stand clear of their letters: each goes with the stroke nearest to it, one under it before one over it.
    private static func withDots(_ found: [Mark], in marks: [Mark], height: CGFloat) -> [Mark] {
        func isDot(_ mark: Mark) -> Bool { mark.box.width < height * 0.55 && mark.box.height < height * 0.55 }
        let held = Set(found.map(\.index)), letters = marks.filter { !isDot($0) }
        return found + marks.filter { dot in
            guard isDot(dot), !held.contains(dot.index) else { return false }
            var best: (index: Int, distance: CGFloat)?
            for letter in letters {
                let across = max(letter.box.minX - dot.box.maxX, dot.box.minX - letter.box.maxX, 0)
                let under = letter.box.minY - dot.box.maxY, over = dot.box.minY - letter.box.maxY
                guard across <= height * 0.6, under <= height * 1.2, over <= height * 0.6 else { continue }
                let distance = across * 1.2 + max(under, over * 1.7, 0)
                if distance < best?.distance ?? .infinity { best = (letter.index, distance) }
            }
            return best.map { held.contains($0.index) } ?? false
        }
    }

    /// Whether two strokes pass within `across` of one another along the line and `down` of one another over and under it.
    private static func isNear(_ one: Mark, _ other: Mark, across: CGFloat, down: CGFloat, tallest: CGFloat) -> Bool {
        guard one.box.insetBy(dx: -across, dy: -down).intersects(other.box.insetBy(dx: -0.01, dy: -0.01)) else { return false }
        // Letters of a word stand side by side: it is enough that their boxes do, when they share most of their height.
        let shared = min(one.box.maxY, other.box.maxY) - max(one.box.minY, other.box.minY)
        let small = one.box.height < tallest && other.box.height < tallest && one.box.width < 90 && other.box.width < 90
        if small, shared > min(one.box.height, other.box.height) * 0.5 { return true }
        for a in one.path {
            for b in other.path {
                let x = (a.x - b.x) / across, y = (a.y - b.y) / down
                if x * x + y * y <= 1 { return true }
            }
        }
        return false
    }

    private static func width(of marks: [Mark]) -> CGFloat {
        (marks.map(\.box.maxX).max() ?? 0) - (marks.map(\.box.minX).min() ?? 0)
    }

    /// Where the body of a word stands, leaving out the few strokes that reach over or under the rest.
    private static func band(of marks: [Mark]) -> ClosedRange<CGFloat> {
        let tops = marks.map(\.box.minY).sorted(), feet = marks.map(\.box.maxY).sorted()
        let top = tops[tops.count / 4], foot = feet[feet.count - 1 - feet.count / 4]
        return foot - top >= 6 ? top...foot : (top + foot) / 2 - 3...(top + foot) / 2 + 3
    }

    private static func distance(from point: CGPoint, to path: [CGPoint]) -> CGFloat {
        guard let first = path.first else { return .infinity }
        guard path.count > 1 else { return hypot(point.x - first.x, point.y - first.y) }
        return zip(path, path.dropFirst()).map { a, b -> CGFloat in
            let along = CGPoint(x: b.x - a.x, y: b.y - a.y), length = along.x * along.x + along.y * along.y
            let share = length > 0 ? min(max(((point.x - a.x) * along.x + (point.y - a.y) * along.y) / length, 0), 1) : 0
            return hypot(point.x - a.x - along.x * share, point.y - a.y - along.y * share)
        }.min() ?? .infinity
    }
}
