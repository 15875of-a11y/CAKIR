import Foundation

/// Paper for studying: a topic sheet, questions beside their solutions, a mistake log and the analysis of a practice exam.
/// Each is laid out as plain data in units of an 800-wide page, for a page of any height, and drawn by the page renderer.
enum StudyPaper {
    enum Tone: CaseIterable, Sendable {
        /// The name of a part, a label, and a hint that stays out of the way.
        case title, label, hint
        /// Lines to write on, and the edges of boxes.
        case line, edge
        /// Behind a box, behind a column beside another, and behind the field that matters most.
        case wash, shade, field
    }

    enum Align: Sendable { case left, middle, right }
    /// Which corners of a fill are round: all of them, or only those that lie in a corner of the box it is in.
    enum Round: Sendable { case all, left, top, bottom }

    enum Mark: Sendable {
        /// Across the page or down it.
        case rule(from: CGPoint, to: CGPoint, Tone)
        case box(CGRect, corner: CGFloat, Tone)
        case fill(CGRect, corner: CGFloat, Round, Tone)
        case dots(CGRect, gap: CGFloat)
        case words(String, at: CGPoint, size: CGFloat, Align, Tone, isBold: Bool, spread: CGFloat)
    }

    /// Everything printed on the sheets, in the language the catalogue has it written in.
    enum Word: String, CaseIterable, Sendable {
        case topicSheet = "Topic Sheet", questionSheet = "Question and Solution", mistakeLog = "Mistake Log", examSheet = "Exam Analysis"
        case lesson = "Lesson", topic = "Topic or Unit", date = "Date", source = "Book or Exam", exam = "Practice Exam"
        case keys = "Key Ideas", keysHint = "what you should know with the page closed"
        case definition = "Definition · Concept", formula = "Formula · Rule"
        case detail = "In Detail", detailHint = "concept on the left · explanation and example on the right"
        case concept = "Concept", explanation = "Explanation · Example"
        case summary = "Summary in 3 Sentences", summaryHint = "in your own words, without looking"
        case question = "Question", solution = "Solution", rule = "Which Rule?"
        case myself = "On my own", helped = "With help", again = "Solve again"
        case origin = "Source · No.", subject = "Topic", why = "Why Was It Wrong?", right = "The Right Way", repeats = "Review"
        case unknown = "Didn't know it", slip = "Slip in the working", misread = "Misread it", late = "Ran out of time", unseen = "Couldn't see the way"
        case dayOne = "Day 1", dayWeek = "Day 7", dayMonth = "Day 30"
        case scores = "Scores", correct = "Correct", wrong = "Wrong", empty = "Blank", net = "Net", target = "Target", time = "Time", total = "Total"
        case mistakes = "Topics I Got Wrong", reasons = "Why?", plan = "What Will I Do This Week?"
    }

    static let reasons: [Word] = [.unknown, .slip, .misread, .late, .unseen]

    /// The sheet's marks from the back to the front. `say` gives a word in the reader's language.
    static func marks(_ template: PaperTemplate, height: CGFloat, say: @escaping (Word) -> String) -> [Mark] {
        var sheet = Sheet(height: height, say: say)
        switch template {
        case .topicSheet: sheet.topic()
        case .questionSheet: sheet.questions()
        case .mistakeLog: sheet.mistakes()
        case .examSheet: sheet.exam()
        default: break
        }
        return sheet.marks
    }
}

/// Lays a sheet out from the top down.
private struct Sheet {
    typealias Word = StudyPaper.Word

    let height: CGFloat
    let say: (Word) -> String
    var marks: [StudyPaper.Mark] = []

    /// A page on its side has room beside the boxes, and little under them.
    private var isWide: Bool { height < 700 }
    private var side: CGFloat { isWide ? 28 : 40 }
    private var left: CGFloat { side }
    private var right: CGFloat { 800 - side }
    private var width: CGFloat { right - left }
    /// Where the boxes have to end.
    private var foot: CGFloat { height - (isWide ? 22 : 44) }

    init(height: CGFloat, say: @escaping (Word) -> String) {
        self.height = height
        self.say = say
    }

    // MARK: Pieces

    private mutating func words(_ text: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat, _ tone: StudyPaper.Tone, align: StudyPaper.Align = .left,
                                isBold: Bool = false, spread: CGFloat = 0) {
        marks.append(.words(text, at: CGPoint(x: x, y: y), size: size, align, tone, isBold: isBold, spread: spread))
    }

    /// A label in small capitals over a box or a column.
    private mutating func label(_ word: Word, _ x: CGFloat, _ y: CGFloat, align: StudyPaper.Align = .left) {
        words(capitals(word), x, y, size: 8.6, .label, align: align, isBold: true, spread: 1.5)
    }

    private func capitals(_ word: Word) -> String { say(word).uppercased(with: .current) }

    private mutating func panel(_ rect: CGRect, corner: CGFloat = 8) {
        marks.append(.fill(rect, corner: corner, .all, .wash))
        marks.append(.box(rect, corner: corner, .edge))
    }

    private mutating func line(_ x0: CGFloat, _ x1: CGFloat, _ y: CGFloat, _ tone: StudyPaper.Tone = .line) {
        marks.append(.rule(from: CGPoint(x: x0, y: y), to: CGPoint(x: x1, y: y), tone))
    }

    private mutating func upright(_ x: CGFloat, _ y0: CGFloat, _ y1: CGFloat, _ tone: StudyPaper.Tone = .edge) {
        marks.append(.rule(from: CGPoint(x: x, y: y0), to: CGPoint(x: x, y: y1), tone))
    }

    /// Lines to write on, `gap` apart, ending above `bottom`.
    private mutating func lines(_ x0: CGFloat, _ x1: CGFloat, from top: CGFloat, to bottom: CGFloat, gap: CGFloat = 28) {
        var y = top
        while y <= bottom {
            line(x0, x1, y)
            y += gap
        }
    }

    private mutating func tick(_ word: Word, _ x: CGFloat, _ y: CGFloat) {
        marks.append(.box(CGRect(x: x, y: y - 9, width: 11, height: 11), corner: 2.5, .label))
        words(say(word), x + 17, y, size: 10, .label)
    }

    /// The name of a part with what it is for at the far end, over the box that starts 30 further down.
    private mutating func heading(_ word: Word, hint: Word? = nil, _ x0: CGFloat, _ x1: CGFloat, top: CGFloat) -> CGFloat {
        words(capitals(word), x0, top + 20, size: isWide ? 11 : 13, .title, isBold: true, spread: isWide ? 2.2 : 3)
        if let hint { words(say(hint), x1, top + 20, size: 9, .hint, align: .right, spread: 0.7) }
        return top + 30
    }

    /// The sheet's name, the fields to fill in and the line under them. Gives where the sheet itself starts.
    private mutating func head(_ name: Word, _ fields: [(word: Word, share: CGFloat)]) -> CGFloat {
        let boxes: CGRect
        if isWide {
            words(capitals(name), left, 41, size: 10, .title, isBold: true, spread: 2.2)
            boxes = CGRect(x: left + 210, y: 26, width: width - 210, height: 22)
        } else {
            words(capitals(name), left, 40, size: 9.5, .label, isBold: true, spread: 2.6)
            words("ÇAKIR", 400, 40, size: 10.5, .title, align: .middle, spread: 6)
            words("YKS", right, 40, size: 9.5, .hint, align: .right, spread: 2.6)
            boxes = CGRect(x: left, y: 72, width: width, height: 30)
        }
        let gap: CGFloat = isWide ? 14 : 24, room = boxes.width - gap * CGFloat(fields.count - 1)
        var x = boxes.minX
        for (index, field) in fields.enumerated() {
            let box = CGRect(x: x, y: boxes.minY, width: room * field.share, height: boxes.height)
            label(field.word, box.minX + 3, box.minY - 7)
            marks.append(.fill(box, corner: 5, .all, index == 1 ? .field : .wash))
            marks.append(.box(box, corner: 5, .edge))
            x = box.maxX + gap
        }
        let end = boxes.maxY + (isWide ? 10 : 16)
        line(left, right, end, .edge)
        return end + (isWide ? 2 : 6)
    }

    private mutating func footer(_ name: Word) {
        guard !isWide else { return }
        words(capitals(name), left, height - 22, size: 8, .hint, spread: 2.2)
        words("ONE LIFE", 400, height - 22, size: 8, .hint, align: .middle, spread: 4)
        words("ÇAKIR", right, height - 22, size: 8, .hint, align: .right, spread: 2.2)
    }

    // MARK: Sheets

    mutating func topic() {
        let top = head(.topicSheet, [(.lesson, 0.27), (.topic, 0.53), (.date, 0.2)])
        if isWide {
            let middle: CGFloat = 290
            let keys = heading(.keys, left, middle, top: top), half = keys + (foot - keys) * 0.55
            panel(CGRect(x: left, y: keys, width: middle - left, height: half - keys))
            lines(left + 12, middle - 12, from: keys + 28, to: half - 10, gap: 24)
            let summary = heading(.summary, left, middle, top: half + 2)
            panel(CGRect(x: left, y: summary, width: middle - left, height: foot - summary))
            sentences(CGRect(x: left, y: summary, width: middle - left, height: foot - summary))
            let detail = heading(.detail, hint: .detailHint, middle + 18, right, top: top)
            details(CGRect(x: middle + 18, y: detail, width: right - middle - 18, height: foot - detail), gap: 24)
        } else {
            let keys = heading(.keys, hint: .keysHint, left, right, top: top)
            let box = CGRect(x: left, y: keys, width: width, height: height > 1080 ? 176 : 148)
            panel(box)
            label(.definition, box.minX + 16, box.minY + 18)
            label(.formula, box.midX + 16, box.minY + 18)
            upright(box.midX, box.minY + 10, box.maxY - 10)
            for start in [box.minX, box.midX] { lines(start + 16, start + box.width / 2 - 16, from: box.minY + 52, to: box.maxY - 10) }
            let summary = CGRect(x: left, y: foot - 102, width: width, height: 102)
            let detail = heading(.detail, hint: .detailHint, left, right, top: box.maxY + 4)
            details(CGRect(x: left, y: detail, width: width, height: summary.minY - 34 - detail), gap: 28)
            _ = heading(.summary, hint: .summaryHint, left, right, top: summary.minY - 30)
            panel(summary)
            sentences(summary)
        }
        footer(.topicSheet)
    }

    /// The concept on the left, a third as wide as what is said about it.
    private mutating func details(_ box: CGRect, gap: CGFloat) {
        let split = box.minX + box.width * 0.27
        panel(box)
        marks.append(.fill(CGRect(x: box.minX, y: box.minY, width: split - box.minX, height: box.height), corner: 8, .left, .shade))
        upright(split, box.minY, box.maxY)
        label(.concept, box.minX + 14, box.minY + 18)
        label(.explanation, split + 16, box.minY + 18)
        lines(box.minX + 14, split - 12, from: box.minY + 24 + gap * 2, to: box.maxY - 10, gap: gap * 2)
        lines(split + 16, box.maxX - 16, from: box.minY + 24 + gap, to: box.maxY - 10, gap: gap)
    }

    /// Three numbered lines.
    private mutating func sentences(_ box: CGRect) {
        let gap = (box.height - 14) / 3
        for number in 1...3 {
            let y = box.minY + gap * CGFloat(number)
            words("\(number)", box.minX + 14, y - 4, size: 10, .label, isBold: true)
            line(box.minX + 30, box.maxX - 14, y)
        }
    }

    mutating func questions() {
        let top = head(.questionSheet, [(.lesson, 0.27), (.topic, 0.53), (.date, 0.2)])
        let count = isWide ? 1 : 2, space: CGFloat = 6
        let each = (foot - top - space * CGFloat(count - 1)) / CGFloat(count)
        for index in 0..<count { question(top: top + CGFloat(index) * (each + space), bottom: top + CGFloat(index) * (each + space) + each) }
        footer(.questionSheet)
    }

    /// The question on the left, as wide as a column of a test book. Its solution is beside it, over the rule it was solved with.
    private mutating func question(top: CGFloat, bottom: CGFloat) {
        let split = left + width * 0.5, start = heading(.question, left, split - 8, top: top)
        _ = heading(.solution, split + 8, right, top: top)
        panel(CGRect(x: left, y: start, width: split - 8 - left, height: bottom - start))
        let rule = CGRect(x: split + 8, y: bottom - (bottom - start) * 0.36, width: right - split - 8, height: (bottom - start) * 0.36)
        let solution = CGRect(x: rule.minX, y: start, width: rule.width, height: rule.minY - 10 - start)
        panel(solution)
        marks.append(.dots(solution.insetBy(dx: 12, dy: 12), gap: 22))
        marks.append(.fill(rule, corner: 8, .all, .shade))
        marks.append(.box(rule, corner: 8, .edge))
        label(.rule, rule.minX + 14, rule.minY + 18)
        var x = right
        // From the far end, over the solution: how it was solved.
        for word in [Word.again, .helped, .myself] {
            x -= 30 + CGFloat(say(word).count) * 5.4
            tick(word, x, top + 20)
        }
    }

    mutating func mistakes() {
        let top = head(.mistakeLog, [(.lesson, 0.27), (.source, 0.53), (.date, 0.2)]) + 8
        let columns: [(word: Word, width: CGFloat)] = [(.origin, 0.19), (.subject, 0.17), (.why, 0.215), (.right, 0.315), (.repeats, 0.11)]
        let box = CGRect(x: left, y: top, width: width, height: foot - top)
        let first = box.minY + 26, rows = max(Int((box.maxY - first) / (isWide ? 104 : 138)), 1), tall = (box.maxY - first) / CGFloat(rows)
        panel(box)
        marks.append(.fill(CGRect(x: box.minX, y: box.minY, width: box.width, height: 26), corner: 8, .top, .shade))
        var x = box.minX
        for (index, column) in columns.enumerated() {
            if index > 0 { upright(x, box.minY, box.maxY) }
            label(column.word, x + 10, box.minY + 17)
            for row in 0..<rows {
                let start = first + CGFloat(row) * tall, end = start + tall
                switch column.word {
                case .why:
                    for (place, reason) in StudyPaper.reasons.enumerated() { tick(reason, x + 11, start + (tall - 86) / 2 + 12 + CGFloat(place) * 18) }
                case .repeats:
                    for (place, day) in [Word.dayOne, .dayWeek, .dayMonth].enumerated() { tick(day, x + 11, start + (tall - 60) / 2 + 12 + CGFloat(place) * 24) }
                default:
                    lines(x + 10, x + box.width * column.width - 10, from: start + 28, to: end - 8, gap: 26)
                }
            }
            x += box.width * column.width
        }
        for row in 0..<rows { line(box.minX, box.maxX, first + CGFloat(row) * tall, .edge) }
        footer(.mistakeLog)
    }

    mutating func exam() {
        let top = head(.examSheet, [(.exam, 0.27), (.source, 0.53), (.date, 0.2)])
        if isWide {
            let middle = left + width * 0.52, start = heading(.scores, left, middle, top: top)
            let table = scores(left, middle, top: start, rows: 6, tall: 22)
            let why = heading(.reasons, left, middle, top: table + 2)
            tallies(CGRect(x: left, y: why, width: middle - left, height: foot - why))
            let wrong = heading(.mistakes, middle + 18, right, top: top), half = wrong + (foot - wrong) * 0.5
            panel(CGRect(x: middle + 18, y: wrong, width: right - middle - 18, height: half - wrong))
            lines(middle + 32, right - 14, from: wrong + 28, to: half - 10, gap: 24)
            let plan = heading(.plan, middle + 18, right, top: half + 2)
            checklist(CGRect(x: middle + 18, y: plan, width: right - middle - 18, height: foot - plan), gap: 26)
        } else {
            let start = heading(.scores, left, right, top: top)
            let table = scores(left, right, top: start, rows: 8, tall: 30)
            let plan = CGRect(x: left, y: foot - 166, width: width, height: 166)
            let wrong = heading(.mistakes, left, right, top: table + 4), middle = left + width * 0.5
            let box = CGRect(x: left, y: wrong, width: middle - 8 - left, height: plan.minY - 34 - wrong)
            panel(box)
            lines(box.minX + 16, box.maxX - 16, from: box.minY + 32, to: box.maxY - 10)
            let why = heading(.reasons, middle + 8, right, top: table + 4)
            tallies(CGRect(x: middle + 8, y: why, width: right - middle - 8, height: box.height))
            _ = heading(.plan, left, right, top: plan.minY - 30)
            checklist(plan, gap: 30)
        }
        footer(.examSheet)
    }

    /// A row for each lesson and one for the sum. Gives where the table ends.
    private mutating func scores(_ x0: CGFloat, _ x1: CGFloat, top: CGFloat, rows: Int, tall: CGFloat) -> CGFloat {
        let columns: [(word: Word, share: CGFloat)] = [(.lesson, 0.235), (.correct, 0.135), (.wrong, 0.135), (.empty, 0.11), (.net, 0.11), (.target, 0.135), (.time, 0.14)]
        let box = CGRect(x: x0, y: top, width: x1 - x0, height: tall * CGFloat(rows + 2))
        panel(box)
        marks.append(.fill(CGRect(x: x0, y: top, width: box.width, height: tall), corner: 8, .top, .shade))
        marks.append(.fill(CGRect(x: x0, y: box.maxY - tall, width: box.width, height: tall), corner: 8, .bottom, .shade))
        var x = x0
        for (index, column) in columns.enumerated() {
            let wide = box.width * column.share
            if index > 0 { upright(x, top, box.maxY, .line) }
            if index == 0 { label(column.word, x + 12, top + tall / 2 + 3) } else { label(column.word, x + wide / 2, top + tall / 2 + 3, align: .middle) }
            x += wide
        }
        for row in 1...rows + 1 { line(x0, x1, top + CGFloat(row) * tall, row == 1 || row == rows + 1 ? .edge : .line) }
        label(.total, x0 + 12, box.maxY - tall / 2 + 3)
        return box.maxY
    }

    /// Ten squares for each reason, to be ticked one for each mistake.
    private mutating func tallies(_ box: CGRect) {
        panel(box)
        let gap = (box.height - 12) / CGFloat(StudyPaper.reasons.count), count = 10
        let side = min(14, gap * 0.62), step = min(side + 5, (box.width * 0.56) / CGFloat(count))
        for (index, reason) in StudyPaper.reasons.enumerated() {
            let y = box.minY + 6 + gap * (CGFloat(index) + 0.5)
            words(say(reason), box.minX + 14, y + 3.5, size: 10.5, .label)
            for square in 0..<count {
                let x = box.maxX - 14 - step * CGFloat(count - square) + (step - side)
                marks.append(.box(CGRect(x: x, y: y - side / 2, width: side, height: side), corner: 2.5, .edge))
            }
        }
    }

    private mutating func checklist(_ box: CGRect, gap: CGFloat) {
        panel(box)
        var y = box.minY + gap + 4
        while y <= box.maxY - 10 {
            marks.append(.box(CGRect(x: box.minX + 14, y: y - 14, width: 12, height: 12), corner: 2.5, .label))
            line(box.minX + 36, box.maxX - 16, y)
            y += gap
        }
    }
}
