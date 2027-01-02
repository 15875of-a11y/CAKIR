import SwiftUI

/// A calculator with the keys of school: sums are typed as they are written, and the answer can be put on the page.
struct CalculatorCard: View {
    let session: EditorSession
    let tools: DeskTools
    let band: AnyGesture<Void>
    /// The sum had no answer when it was asked for.
    @State private var hasNoAnswer = false

    private static let rows: [[CalculatorKey]] = [
        [.sin, .cos, .tan, .log, .ln],
        [.root, .square, .power, .pi, .e],
        [.digit(7), .digit(8), .digit(9), .back, .clear],
        [.digit(4), .digit(5), .digit(6), .times, .over],
        [.digit(1), .digit(2), .digit(3), .plus, .minus],
        [.digit(0), .point, .open, .shut, .equals],
    ]

    var body: some View {
        DeskCard(tool: .calculator, band: band, close: tools.putCardAway) {
            EmptyView()
        } content: {
            ScrollView {
                VStack(spacing: Space.x3) {
                    display
                    VStack(spacing: 6) {
                        ForEach(Self.rows, id: \.self) { row in
                            HStack(spacing: 6) {
                                ForEach(row, id: \.self) { key in
                                    Button { press(key) } label: { Text(verbatim: key.face) }
                                        .buttonStyle(CalculatorKeyStyle(kind: key.kind))
                                        .accessibilityLabel(Text(key.name))
                                        .accessibilityIdentifier("desk.calculator.key.\(key.id)")
                                }
                            }
                        }
                    }
                    foot
                }
                .padding(Space.x3)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }

    private func press(_ key: CalculatorKey) {
        UISelectionFeedbackGenerator().selectionChanged()
        hasNoAnswer = false
        switch key {
        case .back: tools.sum.back()
        case .clear: tools.sum.clear()
        case .equals:
            hasNoAnswer = !tools.sum.solve() && tools.sum.solved == nil && !tools.sum.entry.isEmpty
            if let solved = tools.sum.solved { AccessibilityNotification.Announcement("\(solved) = \(tools.sum.entry)").post() }
        default: tools.sum.type(key.typed)
        }
    }

    /// The sum over its answer. The answer stands there, paler, before it is asked for.
    private var display: some View {
        let sum = tools.sum
        let early: String? = sum.solved == nil && sum.isSum ? sum.answer.map { sum.text($0) } : nil
        let spoken = sum.solved.map { "\($0) = \(sum.entry)" } ?? sum.entry
        return VStack(alignment: .trailing, spacing: 2) {
            Group {
                if hasNoAnswer {
                    Text("No answer").foregroundStyle(Color.tomato)
                } else if let solved = sum.solved {
                    Text(verbatim: "\(solved) =")
                } else if let early {
                    Text(verbatim: "= \(early)")
                } else {
                    Text(verbatim: " ")
                }
            }
            .font(.callout.monospacedDigit())
            .foregroundStyle(Color.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .truncationMode(.head)
            Text(verbatim: sum.entry.isEmpty ? "0" : sum.entry)
                .font(.system(size: 32, weight: .semibold).monospacedDigit())
                .foregroundStyle(Color.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .truncationMode(.head)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .trailing)
        }
        .padding(.horizontal, Space.x3)
        .padding(.vertical, Space.x2)
        .well(in: RoundedRectangle.track)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Calculator"))
        .accessibilityValue(Text(verbatim: spoken))
        .accessibilityIdentifier("desk.calculator.display")
    }

    private var foot: some View {
        let sum = tools.sum
        return HStack(spacing: Space.x2) {
            Button { tools.sum.usesDegrees.toggle() } label: {
                Text(sum.usesDegrees ? "Degrees" : "Radians")
            }
            .buttonStyle(.owlLuna(.secondary, compact: true))
            .accessibilityHint(Text("Changes between degrees and radians"))
            .accessibilityIdentifier("desk.calculator.angles")
            Spacer(minLength: 0)
            Button("Place on Page") { session.addText(Self.line(of: sum)) }
                .buttonStyle(.owlLuna(.primary, compact: true))
                .disabled(sum.entry.isEmpty || session.document.isReadOnly)
                .accessibilityIdentifier("desk.calculator.place")
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// The sum with its answer, as it is written on a page.
    static func line(of sum: Calculation) -> String {
        if let solved = sum.solved { return "\(solved) = \(sum.entry)" }
        guard sum.isSum, let answer = sum.answer else { return sum.entry }
        return "\(sum.entry) = \(sum.text(answer))"
    }
}

/// A key of the calculator.
enum CalculatorKey: Hashable, Identifiable {
    case digit(Int), point, plus, minus, times, over, power, square, root, open, shut, pi, e
    case sin, cos, tan, log, ln
    case back, clear, equals

    enum Kind { case digit, sign, function, equals }

    /// What it types.
    var typed: String {
        switch self {
        case .digit(let digit): "\(digit)"
        case .point: ","
        case .plus: "+"
        case .minus: "−"
        case .times: "×"
        case .over: "÷"
        case .power: "^"
        case .square: "²"
        case .root: "√("
        case .open: "("
        case .shut: ")"
        case .pi: "π"
        case .e: "e"
        case .sin: "sin("
        case .cos: "cos("
        case .tan: "tan("
        case .log: "log("
        case .ln: "ln("
        case .back, .clear, .equals: ""
        }
    }

    /// What is printed on it.
    var face: String {
        switch self {
        case .point: Locale.current.decimalSeparator == "," ? "," : "."
        case .power: "xʸ"
        case .square: "x²"
        case .root: "√"
        case .sin: "sin"
        case .cos: "cos"
        case .tan: "tan"
        case .log: "log"
        case .ln: "ln"
        case .back: "⌫"
        case .clear: "C"
        case .equals: "="
        default: typed
        }
    }

    var id: String {
        switch self {
        case .digit(let digit): "\(digit)"
        case .point: "point"
        case .plus: "plus"
        case .minus: "minus"
        case .times: "times"
        case .over: "over"
        case .power: "power"
        case .square: "square"
        case .root: "root"
        case .open: "open"
        case .shut: "shut"
        case .pi: "pi"
        case .e: "e"
        case .sin: "sin"
        case .cos: "cos"
        case .tan: "tan"
        case .log: "log"
        case .ln: "ln"
        case .back: "back"
        case .clear: "clear"
        case .equals: "equals"
        }
    }

    /// What VoiceOver calls it.
    var name: String {
        switch self {
        case .point: String(localized: "Decimal point")
        case .plus: String(localized: "Plus")
        case .minus: String(localized: "Minus")
        case .times: String(localized: "Times")
        case .over: String(localized: "Divided by")
        case .power: String(localized: "To the power of")
        case .square: String(localized: "Squared")
        case .root: String(localized: "Square root")
        case .open: String(localized: "Open bracket")
        case .shut: String(localized: "Close bracket")
        case .back: String(localized: "Delete")
        case .clear: String(localized: "Clear")
        case .equals: String(localized: "Equals")
        default: face
        }
    }

    var kind: Kind {
        switch self {
        case .digit, .point: .digit
        case .plus, .minus, .times, .over, .back, .clear: .sign
        case .equals: .equals
        default: .function
        }
    }
}

/// A key that goes down when it is pressed: figures on white, signs in the app's blue, functions smaller and sunk in.
private struct CalculatorKeyStyle: AppButtonStyle {
    let kind: CalculatorKey.Kind

    func look(_ configuration: ButtonStyleConfiguration) -> some View {
        Key(configuration: configuration, kind: kind)
    }

    private struct Key: View {
        let configuration: ButtonStyleConfiguration
        let kind: CalculatorKey.Kind
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let pressed = configuration.isPressed, shape = RoundedRectangle.track
            configuration.label
                .font(.system(size: kind == .function ? 17 : 21, weight: kind == .function ? .medium : .semibold))
                .foregroundStyle(kind == .equals ? Color.onPrimaryCloth : kind == .sign ? Color.accentColor : Color.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    switch kind {
                    case .equals: ClothFill(pressed: pressed, shape: shape)
                    case .function: shape.fill(pressed ? Color.hairline : Color.well)
                    case .digit, .sign: Color.clear.board(in: shape, pressed: pressed)
                    }
                }
                .scaleEffect(pressed && !reduceMotion ? 0.95 : 1)
                .contentShape(Rectangle())
                .hoverEffect(.highlight)
                .animation(Motion.quick, value: pressed)
        }
    }
}
