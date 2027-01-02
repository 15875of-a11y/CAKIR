import Foundation

/// A sum typed on the calculator's keys and read the way it is written: `2π`, `3(4+1)` and `√16` are all sums.
struct Calculation: Equatable, Sendable {
    /// What has been typed, as it is shown.
    private(set) var entry = ""
    /// The sum whose answer `entry` is, until something else is typed.
    private(set) var solved: String?
    /// Angles are in degrees, as they are at school, or in radians.
    var usesDegrees = true

    private let point: Character
    private static let signs: Set<Character> = ["+", "−", "×", "÷", "^"]
    private static let limit = 80

    init(locale: Locale = .current) {
        point = locale.decimalSeparator == "," ? "," : "."
    }

    /// Types a key: a digit, the decimal point as `,`, a sign, a bracket, or a function with its bracket.
    mutating func type(_ key: String) {
        guard let first = key.first else { return }
        if solved != nil {
            solved = nil
            // A sign goes on from the answer; anything else is a new sum.
            if !Self.signs.contains(first), first != "²" { entry = "" }
        }
        guard entry.count + key.count <= Self.limit else { return }
        let last = entry.last
        if first == "," {
            let number = entry.reversed().prefix { $0.isNumber || $0 == point }
            guard !number.contains(point) else { return }
            entry += number.isEmpty ? "0\(point)" : String(point)
        } else if Self.signs.contains(first) || first == "²" {
            guard let last else {
                if first == "−" { entry = key }
                return
            }
            // A minus can follow another sign, as in 3×−2; any other sign takes the place of the one before.
            if first == "−", last == "×" || last == "÷" || last == "^" || last == "(" { entry += key; return }
            if last == "(" { return }
            while let end = entry.last, Self.signs.contains(end) { entry.removeLast() }
            if entry.isEmpty || entry.last == "(" {
                if first == "−" { entry += key }
            } else {
                entry += key
            }
        } else if first == ")" {
            guard open > 0, let last, last != "(", !Self.signs.contains(last) else { return }
            entry += key
        } else {
            entry += key
        }
    }

    /// Takes back the last key. After an answer it brings the sum back.
    mutating func back() {
        if let solved {
            entry = solved
            self.solved = nil
            return
        }
        for name in ["sin(", "cos(", "tan(", "log(", "ln("] where entry.hasSuffix(name) {
            entry.removeLast(name.count)
            return
        }
        if !entry.isEmpty { entry.removeLast() }
    }

    mutating func clear() {
        entry = ""
        solved = nil
    }

    /// Puts the answer in the sum's place. False when there isn't one.
    @discardableResult
    mutating func solve() -> Bool {
        guard solved == nil, let answer else { return false }
        solved = whole
        entry = text(answer)
        return true
    }

    /// The answer so far; nil while there is nothing to work out, or when it has none, as a division by zero.
    var answer: Double? {
        guard let read = MathExpression(whole) else { return nil }
        let value = (usesDegrees ? read.inDegrees : read).value(at: 0)
        guard value.isFinite else { return nil }
        // π isn't kept to the last figure, which would leave sin 180° a speck away from 0.
        let turns = ["sin", "cos", "tan"].contains { entry.contains($0) }
        return turns && abs(value) < 1e-12 ? 0 : value
    }

    /// Whether the sum is more than a number, so that its answer is worth showing beside it.
    var isSum: Bool { entry.contains { !$0.isNumber && $0 != point } && Double(whole.replacing(String(point), with: ".")) == nil }

    /// The sum without a sign left at its end, and with the brackets it still needs.
    private var whole: String {
        var text = entry
        while let last = text.last, Self.signs.contains(last) || last == "(" { text.removeLast() }
        // `sin` without its bracket isn't a sum yet.
        if text.hasSuffix("sin") || text.hasSuffix("cos") || text.hasSuffix("tan") || text.hasSuffix("log") || text.hasSuffix("ln") { return entry }
        return text + String(repeating: ")", count: max(text.count { $0 == "(" } - text.count { $0 == ")" }, 0))
    }

    private var open: Int { entry.count { $0 == "(" } - entry.count { $0 == ")" } }

    /// A number as it is typed: ten figures at most, and a power of ten where it is very large or small.
    func text(_ value: Double) -> String {
        guard value != 0 else { return "0" }
        let size = abs(value)
        if size >= 1e12 || size < 1e-6 {
            let power = Int(log10(size).rounded(.down)), front = value / pow(10, Double(power))
            return "\(figures(front))×10^\(power < 0 ? "−" : "")\(abs(power))"
        }
        return figures(value)
    }

    private func figures(_ value: Double) -> String {
        value.formatted(.number.precision(.significantDigits(1...10)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
            .replacing(".", with: String(point)).replacing("-", with: "−")
    }
}

extension MathExpression {
    /// The same formula with its angles in degrees.
    var inDegrees: MathExpression {
        switch self {
        case .number, .x, .pi, .e: self
        case .negative(let one): .negative(one.inDegrees)
        case .sum(let one, let other): .sum(one.inDegrees, other.inDegrees)
        case .difference(let one, let other): .difference(one.inDegrees, other.inDegrees)
        case .product(let one, let other): .product(one.inDegrees, other.inDegrees)
        case .quotient(let one, let other): .quotient(one.inDegrees, other.inDegrees)
        case .power(let one, let other): .power(one.inDegrees, other.inDegrees)
        case .absolute(let one): .absolute(one.inDegrees)
        case .log(let base, let one): .log(base.inDegrees, one.inDegrees)
        case .function(let function, let one):
            switch function {
            case .sin, .cos, .tan, .cot, .sec, .csc: .function(function, .product(one.inDegrees, .quotient(.pi, .number(180))))
            case .arcsin, .arccos, .arctan: .product(.function(function, one.inDegrees), .quotient(.number(180), .pi))
            case .ln, .log, .sqrt: .function(function, one.inDegrees)
            }
        }
    }
}
