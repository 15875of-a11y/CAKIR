import Foundation

/// A function of x as it is typed or said, such as `x^2 - 4`, `2sinx` or `|x+1|`, and the piece of the plane its graph shows.
/// It is read the way it is written by hand: `2x` is two times x, and a comma is a decimal point.
struct FunctionPlot: Hashable, Sendable {
    /// Steps of an axis each way from the origin.
    static let reaches = [5, 10, 20]

    /// What was typed, without the spaces.
    let formula: String
    let reach: Int
    private let root: MathExpression

    init?(formula: String, reach: Int = 5) {
        let tidy = Self.tidied(formula)
        guard Self.reaches.contains(reach), tidy.count <= 80, let root = MathExpression(tidy) else { return nil }
        self.formula = tidy
        self.reach = reach
        self.root = root
    }

    /// From what `name` gives.
    init?(name: String) {
        guard let dot = name.firstIndex(of: "."), let reach = Int(name[..<dot]) else { return nil }
        self.init(formula: String(name[name.index(after: dot)...]), reach: reach)
    }

    var name: String { "\(reach).\(formula)" }

    /// The formula in TeX.
    var tex: String { root.tex }

    /// Its x axis is marked in parts of π.
    var isTrigonometric: Bool { root.isTrigonometric }

    func value(at x: Double) -> Double? {
        let y = root.value(at: x)
        return y.isFinite ? y : nil
    }

    /// Takes off spaces and a leading `y =` or `f(x) =`.
    private static func tidied(_ text: String) -> String {
        var text = text.lowercased(with: Locale(identifier: "en_US")).filter { !$0.isWhitespace }
        for start in ["y=", "f(x)=", "fx="] where text.hasPrefix(start) { text.removeFirst(start.count) }
        return text
    }

    /// The graph's points from `-width` to `width`, in a new piece wherever it breaks. Those far past `height` are left out.
    func curves(width: Double, height: Double, samples: Int = 720) -> [[(x: Double, y: Double)]] {
        var pieces: [[(x: Double, y: Double)]] = [], piece: [(x: Double, y: Double)] = []
        func cut() {
            if piece.count > 1 { pieces.append(piece) }
            piece = []
        }
        for step in 0...samples {
            let x = -width + 2 * width * Double(step) / Double(samples)
            guard let y = value(at: x) else { cut(); continue }
            // From one side of the picture to the other in one step is a gap, such as the one in 1/x, not a line.
            if let last = piece.last, abs(last.y - y) > 4 * height { cut() }
            piece.append((x, min(max(y, -6 * height), 6 * height)))
        }
        cut()
        return pieces
    }
}

extension FunctionPlot {
    /// A corner of the picture, in the order they are tried for the formula.
    enum Corner: CaseIterable {
        case topLeft, topRight, footLeft, footRight

        var isLeft: Bool { self == .topLeft || self == .footLeft }
        var isTop: Bool { self == .topLeft || self == .topRight }

        /// Where a box of this size lies in the corner.
        func box(_ size: CGSize, in frame: CGRect, inset: CGFloat = 4) -> CGRect {
            let x: CGFloat = isLeft ? frame.minX + inset : frame.maxX - inset - size.width
            let y: CGFloat = isTop ? frame.minY + inset : frame.maxY - inset - size.height
            return CGRect(x: x, y: y, width: size.width, height: size.height)
        }
    }

    /// The first corner where a box of this size keeps clear of the curve, or the one that meets the least of it.
    static func quietCorner(for size: CGSize, in frame: CGRect, curves: [[CGPoint]]) -> Corner {
        var best = Corner.topLeft, fewest = Int.max
        for corner in Corner.allCases {
            let box = corner.box(size, in: frame).insetBy(dx: -3, dy: -3)
            var met = 0
            for curve in curves {
                // A steep curve goes past the whole box between two of its points, so the way between them counts.
                for (one, next) in zip(curve, curve.dropFirst()) {
                    let isPast = max(one.x, next.x) < box.minX || min(one.x, next.x) > box.maxX || max(one.y, next.y) < box.minY || min(one.y, next.y) > box.maxY
                    if !isPast { met += 1 }
                }
            }
            if met < fewest {
                best = corner
                fewest = met
            }
        }
        return best
    }
}

/// A formula in x, read into a tree.
indirect enum MathExpression: Hashable, Sendable {
    case number(Double)
    case x, pi, e
    case negative(MathExpression)
    case sum(MathExpression, MathExpression)
    case difference(MathExpression, MathExpression)
    case product(MathExpression, MathExpression)
    case quotient(MathExpression, MathExpression)
    case power(MathExpression, MathExpression)
    case absolute(MathExpression)
    case function(Function, MathExpression)
    /// A logarithm to a base.
    case log(MathExpression, MathExpression)

    enum Function: String, CaseIterable, Sendable {
        case arcsin, arccos, arctan, sin, cos, tan, cot, sec, csc, ln, log, sqrt

        var isTrigonometric: Bool {
            switch self {
            case .sin, .cos, .tan, .cot, .sec, .csc: true
            case .arcsin, .arccos, .arctan, .ln, .log, .sqrt: false
            }
        }

        func value(_ x: Double) -> Double {
            switch self {
            case .sin: Foundation.sin(x)
            case .cos: Foundation.cos(x)
            case .tan: abs(Foundation.cos(x)) < 1e-9 ? .nan : Foundation.tan(x)
            case .cot: abs(Foundation.sin(x)) < 1e-9 ? .nan : Foundation.cos(x) / Foundation.sin(x)
            case .sec: abs(Foundation.cos(x)) < 1e-9 ? .nan : 1 / Foundation.cos(x)
            case .csc: abs(Foundation.sin(x)) < 1e-9 ? .nan : 1 / Foundation.sin(x)
            case .arcsin: asin(x)
            case .arccos: acos(x)
            case .arctan: atan(x)
            case .ln: x > 0 ? Foundation.log(x) : .nan
            case .log: x > 0 ? log10(x) : .nan
            case .sqrt: x < 0 ? .nan : x.squareRoot()
            }
        }
    }

    /// Nil when it isn't a formula in x.
    init?(_ text: String) {
        var reader = MathReader(text)
        guard let read = try? reader.read() else { return nil }
        self = read
    }

    func value(at x: Double) -> Double {
        switch self {
        case .number(let number): number
        case .x: x
        case .pi: .pi
        case .e: M_E
        case .negative(let one): -one.value(at: x)
        case .sum(let one, let other): one.value(at: x) + other.value(at: x)
        case .difference(let one, let other): one.value(at: x) - other.value(at: x)
        case .product(let one, let other): one.value(at: x) * other.value(at: x)
        case .quotient(let one, let other): one.value(at: x) / other.value(at: x)
        case .power(let base, let exponent): Self.power(base.value(at: x), exponent, at: x)
        case .absolute(let one): abs(one.value(at: x))
        case .function(let function, let one): function.value(one.value(at: x))
        case .log(let base, let one): Self.logarithm(one.value(at: x), base: base.value(at: x))
        }
    }

    /// An odd root of a negative number, such as `x^(1/3)`, is a real number too.
    private static func power(_ base: Double, _ exponent: MathExpression, at x: Double) -> Double {
        if base < 0, case .quotient(let over, let under) = exponent {
            let top = over.value(at: x), root = under.value(at: x)
            if root.rounded() == root, root.truncatingRemainder(dividingBy: 2) != 0, top.rounded() == top {
                let size = pow(-base, top / root)
                return top.truncatingRemainder(dividingBy: 2) == 0 ? size : -size
            }
        }
        return pow(base, exponent.value(at: x))
    }

    private static func logarithm(_ x: Double, base: Double) -> Double {
        x > 0 && base > 0 && base != 1 ? Foundation.log(x) / Foundation.log(base) : .nan
    }

    var isTrigonometric: Bool {
        switch self {
        case .number, .x, .pi, .e: false
        case .negative(let one), .absolute(let one): one.isTrigonometric
        case .sum(let one, let other), .difference(let one, let other), .product(let one, let other), .quotient(let one, let other),
             .power(let one, let other), .log(let one, let other): one.isTrigonometric || other.isTrigonometric
        case .function(let function, let one): function.isTrigonometric || one.isTrigonometric
        }
    }

    // MARK: TeX

    /// How tightly it holds together, for knowing when it needs brackets.
    private var strength: Int {
        switch self {
        case .sum, .difference: 1
        case .negative: 2
        case .product: 3
        case .function, .log: 4
        case .power: 5
        case .number, .x, .pi, .e, .quotient, .absolute: 6
        }
    }

    private func tex(atLeast needed: Int) -> String { strength < needed ? "\\left(\(tex)\\right)" : tex }

    var tex: String {
        switch self {
        case .number(let number): Self.written(number)
        case .x: "x"
        case .pi: "\\pi"
        case .e: "e"
        case .negative(let one): "-\(one.tex(atLeast: 3))"
        case .sum(let one, let other): "\(one.tex)+\(other.tex(atLeast: 3))"
        case .difference(let one, let other): "\(one.tex)-\(other.tex(atLeast: 3))"
        case .product(let one, let other): "\(one.tex(atLeast: 3))\(other.startsWithDigit ? "\\cdot " : "")\(other.tex(atLeast: 4))"
        case .quotient(let one, let other): "\\frac{\(one.tex)}{\(other.tex)}"
        case .power(let base, let exponent): Self.power(base, exponent)
        case .absolute(let one): "\\left|\(one.tex)\\right|"
        case .function(.sqrt, let one): "\\sqrt{\(one.tex)}"
        case .function(let function, let one): "\\\(function.rawValue) \(one.tex(atLeast: 3))"
        case .log(let base, let one): "\\log_{\(base.tex)} \(one.tex(atLeast: 3))"
        }
    }

    private static func power(_ base: MathExpression, _ exponent: MathExpression) -> String {
        if case .quotient = base { return "\\left(\(base.tex)\\right)^{\(exponent.tex)}" }
        return "\(base.tex(atLeast: 6))^{\(exponent.tex)}"
    }

    private var startsWithDigit: Bool {
        switch self {
        case .number: true
        case .power(let base, _): base.startsWithDigit
        case .product(let one, _): one.startsWithDigit
        default: false
        }
    }

    /// With a decimal comma, as it is written in Turkish.
    private static func written(_ number: Double) -> String {
        if number.rounded() == number, abs(number) < 1e9 { return String(Int(number)) }
        return String(format: "%g", locale: Locale(identifier: "en_US_POSIX"), number).replacingOccurrences(of: ".", with: "{,}")
    }
}

/// Reads a formula from left to right.
private struct MathReader {
    struct Unreadable: Error {}

    private let text: [Character]
    private var at = 0
    /// Inside how many `|…|`, where the next bar closes one.
    private var bars = 0
    private var depth = 0

    private static let same: [Character: String] = ["²": "^2", "³": "^3", "⁴": "^4", "×": "*", "·": "*", "⋅": "*", "∗": "*", "÷": "/", ":": "/", "−": "-", "–": "-",
                                                    "[": "(", "]": ")", "{": "(", "}": ")"]
    /// Longest first, so `arcsin` isn't read as `a`. What a name is written as, and what it is.
    private static let names: [(String, MathExpression.Function?)] = [
        ("arcsin", .arcsin), ("arccos", .arccos), ("arctan", .arctan), ("sqrt", .sqrt), ("karekök", .sqrt), ("kök", .sqrt), ("√", .sqrt),
        ("sin", .sin), ("cos", .cos), ("tan", .tan), ("cot", .cot), ("sec", .sec), ("csc", .csc), ("cosec", .csc), ("ln", .ln), ("log", .log), ("abs", nil)
    ].sorted { $0.0.count > $1.0.count }

    init(_ source: String) {
        text = Array(source.map { Self.same[$0] ?? String($0) }.joined())
    }

    mutating func read() throws -> MathExpression {
        let whole = try sum()
        guard at == text.count else { throw Unreadable() }
        return whole
    }

    private var next: Character? { at < text.count ? text[at] : nil }

    private mutating func take(_ character: Character) -> Bool {
        guard next == character else { return false }
        at += 1
        return true
    }

    private mutating func sum() throws -> MathExpression {
        depth += 1
        defer { depth -= 1 }
        guard depth < 60 else { throw Unreadable() }
        var whole = try product()
        while true {
            if take("+") { whole = .sum(whole, try product()) } else if take("-") { whole = .difference(whole, try product()) } else { return whole }
        }
    }

    private mutating func product() throws -> MathExpression {
        var whole = try signed()
        while true {
            if take("*") {
                whole = .product(whole, try signed())
            } else if take("/") {
                whole = .quotient(whole, try signed())
            } else if startsPiece {
                whole = .product(whole, try power())
            } else {
                return whole
            }
        }
    }

    private mutating func signed() throws -> MathExpression {
        if take("-") { return .negative(try signed()) }
        if take("+") { return try signed() }
        return try power()
    }

    private mutating func power() throws -> MathExpression {
        let base = try piece()
        return take("^") ? .power(base, try signed()) : base
    }

    /// Whether what comes next can stand beside what came before, multiplied by it.
    private var startsPiece: Bool {
        guard let next else { return false }
        if next == "|" { return bars == 0 }
        return next == "(" || next.isNumber || next == "x" || next == "π" || next == "e" || next == "p" || nameHere != nil
    }

    private var nameHere: (String, MathExpression.Function?)? {
        Self.names.first { name, _ in at + name.count <= text.count && String(text[at..<(at + name.count)]) == name }
    }

    private mutating func piece() throws -> MathExpression {
        guard let character = next else { throw Unreadable() }
        if character.isNumber { return .number(try number()) }
        if let (name, function) = nameHere {
            at += name.count
            return try call(function)
        }
        if take("(") {
            // A bar inside brackets opens again, even when the brackets are themselves between bars.
            let outer = bars
            bars = 0
            let inside = try sum()
            bars = outer
            guard take(")") else { throw Unreadable() }
            return inside
        }
        if take("|") {
            bars += 1
            let inside = try sum()
            guard take("|") else { throw Unreadable() }
            bars -= 1
            return .absolute(inside)
        }
        if take("x") { return .x }
        if take("π") { return .pi }
        if take("e") { return .e }
        if take("p"), take("i") { return .pi }
        throw Unreadable()
    }

    /// What a function is of: what is in the brackets after it, or the letters and numbers up to the next sign, as in `sin2x`.
    private mutating func call(_ function: MathExpression.Function?) throws -> MathExpression {
        var base: MathExpression?
        if function == .log {
            if take("_") {
                base = try piece()
            } else if next?.isNumber == true, let bracket = text[at...].firstIndex(where: { !$0.isNumber }), text[bracket] == "(" {
                // `log2(x)` is to base 2.
                base = .number(try number())
            }
        }
        // `sin^2(x)` is the square of sin x.
        let exponent = take("^") ? try piece() : nil
        let inside: MathExpression
        if next == "(" {
            inside = try piece()
        } else {
            var run = try power()
            while startsPiece, nameHere == nil { run = .product(run, try power()) }
            inside = run
        }
        let called: MathExpression = if let base { .log(base, inside) } else if let function { .function(function, inside) } else { .absolute(inside) }
        return exponent.map { .power(called, $0) } ?? called
    }

    private mutating func number() throws -> Double {
        let start = at
        while let next, next.isNumber || ((next == "." || next == ",") && at + 1 < text.count && text[at + 1].isNumber) { at += 1 }
        guard let value = Double(String(text[start..<at]).replacingOccurrences(of: ",", with: ".")) else { throw Unreadable() }
        return value
    }
}
