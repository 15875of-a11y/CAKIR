import Foundation
import Testing
@testable import OwlLuna

@Suite("Typed functions")
struct FunctionPlotTests {
    private func value(_ formula: String, _ x: Double) -> Double? { FunctionPlot(formula: formula)?.value(at: x) }

    private func near(_ value: Double?, _ wanted: Double) -> Bool { value.map { abs($0 - wanted) < 1e-9 } ?? false }

    @Test("A formula is read the way it is written by hand", arguments: [
        ("x^2-4", 3, 5), ("2x+1", 3, 7), ("2x^2", 3, 18), ("-x^2", 3, -9), ("(x+1)(x-1)", 4, 15), ("x(x+1)", 4, 20), ("1/2x", 4, 2), ("2^x", 3, 8),
        ("2^-x", 1, 0.5), ("x²+3", 2, 7), ("x³", 2, 8), ("0,5x", 4, 2), ("y = 3x", 2, 6), ("f(x) = x + 1", 2, 3), ("|x|", -3, 3), ("|x-2|+1", 0, 3),
        ("2|x|", -3, 6), ("||x|-3|", 1, 2), ("√x", 9, 3), ("kök(x+1)", 8, 3), ("x×2", 4, 8), ("x:2", 4, 2), ("3", 9, 3), ("(x)", 5, 5), ("2^3^2", 0, 512)
    ] as [(String, Double, Double)])
    func reads(_ formula: String, _ x: Double, _ wanted: Double) { #expect(near(value(formula, x), wanted)) }

    @Test("Functions may go without brackets, and a logarithm may have a base")
    func functions() {
        #expect(near(value("sinx", .pi / 2), 1))
        #expect(near(value("sin2x", .pi / 4), 1))
        #expect(near(value("2sinx+1", .pi / 2), 3))
        #expect(near(value("sin(x)^2", .pi / 2), 1))
        #expect(near(value("sin^2(x)+cos^2(x)", 0.7), 1))
        #expect(near(value("sinxcosx", .pi / 4), 0.5))
        #expect(near(value("lnx", M_E), 1))
        #expect(near(value("logx", 1000), 3))
        #expect(near(value("log2(x)", 8), 3))
        #expect(near(value("log_3x", 9), 2))
        #expect(near(value("πx", 1), .pi))
        #expect(near(value("e^x", 1), M_E))
        #expect(near(value("x^(1/3)", -8), -2))
    }

    @Test("What a function is not defined for has no value")
    func undefined() {
        #expect(value("1/x", 0) == nil)
        #expect(value("√x", -1) == nil)
        #expect(value("lnx", 0) == nil)
        #expect(value("tanx", .pi / 2) == nil)
    }

    @Test("What isn't a formula in x is refused", arguments: ["", " ", "y", "x+", "(x", "x)", "|x", "a+b", "x^^2", "sin", "2..3", "merhaba", "x=3", String(repeating: "(", count: 90)])
    func refuses(_ text: String) { #expect(FunctionPlot(formula: text) == nil) }

    @Test("Its name gives it back")
    func names() {
        let plot = FunctionPlot(formula: "x^2 - 4", reach: 10)
        #expect(plot?.name == "10.x^2-4")
        #expect(plot.flatMap { FunctionPlot(name: $0.name) } == plot)
        #expect(FunctionPlot(name: "7.x") == nil)
        #expect(FunctionPlot(name: "x") == nil)
    }

    @Test("It is set in TeX with the brackets it needs", arguments: [
        ("x^2-4", "x^{2}-4"), ("2x+1", "2x+1"), ("(x+1)/2", "\\frac{x+1}{2}"), ("(x+1)^2", "\\left(x+1\\right)^{2}"), ("√(x+1)", "\\sqrt{x+1}"),
        ("|x|", "\\left|x\\right|"), ("sin2x", "\\sin 2x"), ("log2(x)", "\\log_{2} x"), ("0,5x", "0{,}5x"), ("-(x+1)", "-\\left(x+1\\right)"), ("2(x-3)", "2\\left(x-3\\right)")
    ])
    func tex(_ formula: String, _ wanted: String) { #expect(FunctionPlot(formula: formula)?.tex == wanted) }

    @Test("A graph breaks where the function does")
    func breaks() throws {
        #expect(try #require(FunctionPlot(formula: "1/x")).curves(width: 5, height: 5).count == 2)
        #expect(try #require(FunctionPlot(formula: "x^2")).curves(width: 5, height: 5).count == 1)
        #expect(try #require(FunctionPlot(formula: "tanx")).curves(width: 2 * .pi, height: 4).count == 5)
        let root = try #require(FunctionPlot(formula: "√x")).curves(width: 5, height: 5)
        #expect(root.count == 1 && (root.first?.first?.x ?? -1) >= 0)
        #expect(try #require(FunctionPlot(formula: "sinx")).isTrigonometric)
        #expect(try #require(FunctionPlot(formula: "x^2")).isTrigonometric == false)
    }

    /// The formula stands in a corner the curve keeps out of.
    @Test(arguments: [("x^2 - 3x + 1", FunctionPlot.Corner.footLeft), ("x^3", .topLeft), ("-x^2", .topLeft), ("1/x", .topLeft), ("-x", .topRight), ("abs(x)", .footLeft)])
    func theFormulaStandsClearOfTheCurve(_ formula: String, _ wanted: FunctionPlot.Corner) throws {
        let frame = CGRect(x: 14, y: 14, width: 232, height: 232)
        let lines: [[CGPoint]] = try #require(FunctionPlot(formula: formula)).curves(width: 5, height: 5).map { piece in
            piece.map { point in CGPoint(x: 130 + point.x * 23.2, y: 130 - point.y * 23.2) }
        }
        #expect(FunctionPlot.quietCorner(for: CGSize(width: 90, height: 16), in: frame, curves: lines) == wanted)
    }
}
