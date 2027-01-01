import SwiftUI

/// The strip of whatever a drag on the page does: the shapes, the underline's lines and colours, or what to do for a cut.
struct PageStrip: View {
    let session: EditorSession
    let toolbox: Toolbox
    var button = ToolTray.button
    var axis = Axis.horizontal
    /// The length there is for it. A longer one scrolls.
    var room = CGFloat.infinity

    var body: some View {
        switch toolbox.drag {
        case .underline: UnderlineStrip(session: session, toolbox: toolbox, axis: axis, room: room)
        case .cut: CutStrip(toolbox: toolbox, axis: axis, room: room)
        case .shape, nil: ShapeStrip(session: session, toolbox: toolbox, button: button, axis: axis, room: room)
        }
    }

    /// How long the strip of `drag` is along its buttons.
    static func length(of drag: PageDrag?) -> CGFloat {
        switch drag {
        case .underline: UnderlineStrip.length
        case .cut: CutStrip.length
        case .shape, nil: ShapeStrip.length()
        }
    }
}

/// The board a strip stands on, as thick as the tray. One longer than its room scrolls.
struct StripBoard<Buttons: View>: View {
    let axis: Axis
    let length: CGFloat
    var room = CGFloat.infinity
    @ViewBuilder let buttons: Buttons

    var body: some View {
        let across = axis == .horizontal, scrolls = length > room
        Group {
            if scrolls { ScrollView(across ? .horizontal : .vertical) { stack }.scrollIndicators(.hidden) } else { stack }
        }
        .frame(width: across ? (scrolls ? room : nil) : ToolTray.height, height: across ? ToolTray.height : (scrolls ? room : nil))
        .board(in: RoundedRectangle.bar)
        .accessibilityElement(children: .contain)
    }

    private var stack: some View {
        let across = axis == .horizontal
        return (across ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))) { buttons }
            .padding(across ? .horizontal : .vertical, Space.x2)
    }
}

/// The hairline between two runs of a strip's buttons.
struct StripRule: View {
    let axis: Axis

    var body: some View {
        let across = axis == .horizontal
        Rectangle().fill(Color.hairline).frame(width: across ? 1 : 24, height: across ? 24 : 1).padding(across ? .horizontal : .vertical, Space.x2)
    }
}

/// How the underline draws: its lines, then its colours, with Undo at the end.
struct UnderlineStrip: View {
    let session: EditorSession
    let toolbox: Toolbox
    var axis = Axis.horizontal
    var room = CGFloat.infinity

    private static let dot: CGFloat = 38
    static var length: CGFloat {
        CGFloat(Underline.Style.allCases.count + 1) * ToolTray.button + CGFloat(Underline.tints.count) * dot + 2 * (1 + Space.x2 * 2) + Space.x2 * 2
    }

    var body: some View {
        let line = toolbox.underline, across = axis == .horizontal
        StripBoard(axis: axis, length: Self.length, room: room) {
            ForEach(Underline.Style.allCases) { style in
                let chosen = line.style == style
                Button { pick(chosen, named: style.title) { $0.style = style } } label: {
                    Label { Text(style.title) } icon: { UnderlineSample(style: style, color: line.color) }
                }
                .buttonStyle(TrayIconStyle(isOn: chosen))
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("editor.tools.underline.\(style.rawValue)")
            }
            StripRule(axis: axis)
            ForEach(Array(Underline.tints.enumerated()), id: \.element.id) { index, tint in
                let chosen = line.color == tint.color
                Button { pick(chosen, named: String(localized: tint.name)) { $0.color = tint.color } } label: {
                    Label { Text(tint.name) } icon: { Circle().fill(Color(uiColor: ToolPreset.uiColor(tint.color))).frame(width: 18, height: 18) }
                }
                .buttonStyle(TrayIconStyle(isOn: chosen, width: across ? Self.dot : ToolTray.button))
                .frame(height: across ? nil : Self.dot)
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("editor.tools.underline.color.\(index + 1)")
            }
            StripRule(axis: axis)
            Button { session.document.undoManager.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                .buttonStyle(TrayIconStyle())
                .disabled(!session.canUndo)
                .undoHold(session, beside: !across)
                .accessibilityIdentifier("editor.tools.underline.undo")
        }
        .accessibilityLabel(Text("Underline Words"))
        .accessibilityIdentifier("editor.tools.underline")
    }

    private func pick(_ isChosen: Bool, named name: String, _ change: (inout Underline) -> Void) {
        guard !isChosen else { return }
        var line = toolbox.underline
        change(&line)
        toolbox.setUnderline(line)
        UISelectionFeedbackGenerator().selectionChanged()
        AccessibilityNotification.Announcement(name).post()
    }
}

/// A short piece of an underline, drawn as the page would have it.
private struct UnderlineSample: View {
    let style: Underline.Style
    let color: UInt32

    var body: some View {
        Canvas { context, size in
            let middle = size.height / 2 - (style == .double ? 2.75 : 0)
            var line = Path()
            for points in Underline(style: style, color: color).lines(from: CGPoint(x: 1, y: middle), to: CGPoint(x: size.width - 1, y: middle)) {
                line.addLines(points)
            }
            context.stroke(line, with: .color(Color(uiColor: ToolPreset.uiColor(color))), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 26, height: 18)
    }
}

/// What to do for a cut, and the way out of it.
struct CutStrip: View {
    let toolbox: Toolbox
    var axis = Axis.horizontal
    var room = CGFloat.infinity

    /// Upright there is only the scissors and the way out. Across, the words take what room they need.
    static var length: CGFloat { ToolTray.button * 2 + 1 + Space.x2 * 4 }

    var body: some View {
        let across = axis == .horizontal
        StripBoard(axis: axis, length: Self.length) {
            Image(systemName: ToolExtra.cut.symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(Color.ink)
                .frame(width: ToolTray.button, height: ToolTray.button)
                .accessibilityHidden(true)
            if across {
                Text("Drag a box round what you want to cut out.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .frame(maxWidth: max(min(room, 440) - Self.length, 120))
                    .fixedSize(horizontal: false, vertical: true)
            }
            StripRule(axis: axis)
            Button { toolbox.setStrip(.cut, out: false) } label: { Label("Cancel", systemImage: "xmark") }
                .buttonStyle(TrayIconStyle())
                .accessibilityIdentifier("editor.tools.cut.cancel")
        }
        .accessibilityLabel(Text("Cut an Area"))
        .accessibilityIdentifier("editor.tools.cut")
    }
}
