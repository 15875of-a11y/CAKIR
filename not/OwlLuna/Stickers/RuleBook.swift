import Foundation

/// The lessons the ready-made rule cards belong to.
enum RuleLesson: String, CaseIterable, Identifiable, Sendable {
    case maths = "mat", geometry = "geo", physics = "fiz", chemistry = "kim", biology = "biy", turkish = "tur"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .maths: String(localized: "Maths")
        case .geometry: String(localized: "Geometry")
        case .physics: String(localized: "Physics")
        case .chemistry: String(localized: "Chemistry")
        case .biology: String(localized: "Biology")
        case .turkish: String(localized: "Turkish")
        }
    }

    var symbol: String {
        switch self {
        case .maths: "function"
        case .geometry: "triangle"
        case .physics: "atom"
        case .chemistry: "flask"
        case .biology: "leaf"
        case .turkish: "textformat.abc"
        }
    }
}

/// The small drawing over a rule's words.
enum RuleFigure: String, CaseIterable, Sendable {
    case parabola, rightTriangle, zRule, fRule, uRule, mRule, pencilRule, exteriorAngle, pythagoras, specialTriangles, euclid, circleAngles, rotation
}

/// A rule to stick beside a question: its name, a figure for some, and a few lines with their formulas in TeX.
/// The cards are written in Turkish in `kurallar.txt`, for the lessons of the exam.
struct RuleCard: Hashable, Identifiable, Sendable {
    /// Kept in notebooks.
    let id: String
    let lesson: RuleLesson
    let title: String
    /// The name of a `CardSheet`.
    let sheet: String
    let figure: RuleFigure?
    let lines: [String]

    static func == (one: RuleCard, other: RuleCard) -> Bool { one.id == other.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    static let all: [RuleCard] = {
        guard let url = Bundle.main.url(forResource: "kurallar", withExtension: "txt"), let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return read(text)
    }()

    private static let byID = Dictionary(all.map { ($0.id, $0) }) { first, _ in first }

    static func named(_ id: String) -> RuleCard? { byID[id] }

    /// Reads cards from text: a line of `== id | lesson | title | sheet | figure`, then the card's own lines up to an empty one.
    /// A card with something missing is left out.
    static func read(_ text: String) -> [RuleCard] {
        var cards: [RuleCard] = [], head: [String]?, lines: [String] = []
        func close() {
            defer { (head, lines) = (nil, []) }
            guard let head, head.count >= 4, let lesson = RuleLesson(rawValue: head[1]), !head[0].isEmpty, !head[2].isEmpty, !lines.isEmpty else { return }
            cards.append(RuleCard(id: head[0], lesson: lesson, title: head[2], sheet: head[3], figure: head.count > 4 ? RuleFigure(rawValue: head[4]) : nil, lines: lines))
        }
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.hasPrefix("== ") {
                close()
                head = line.dropFirst(3).split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            } else if line.isEmpty {
                close()
            } else if head != nil {
                lines.append(line)
            }
        }
        close()
        return cards
    }

    /// Whether its name, its lesson or its words hold every word of what is looked for.
    func matches(_ query: String) -> Bool {
        let wanted = StickerBook.key(query).split(whereSeparator: \.isWhitespace)
        guard !wanted.isEmpty else { return true }
        let held = StickerBook.key(([title, lesson.displayName] + lines).joined(separator: " "))
        return wanted.allSatisfy { held.contains($0) }
    }
}
