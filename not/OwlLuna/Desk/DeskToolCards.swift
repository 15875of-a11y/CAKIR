import SwiftUI

/// The desk tools that are out, over the pages: one card that is carried by its band, and the timer in the corner the ribbons leave free.
struct DeskToolCards: View {
    let session: EditorSession
    /// What the tray and the zoom window keep of the pages' edges.
    let lane: EdgeInsets
    let foot: CGFloat
    /// The corner the timer stands in.
    let clockSide: HorizontalEdge
    /// A bar is out at the top of the pages, for caught ink or for something picked up.
    let barIsOut: Bool
    let makeSticker: (StickerDraft) -> Void
    @State private var tools = DeskTools.shared
    @GestureState private var pull = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Only what is out takes touches here, so the pages under the rest do.
        GeometryReader { proxy in
            let room = Self.room(in: proxy.size, lane: lane, foot: foot)
            ZStack(alignment: .topLeading) {
                if let clock = tools.clock, room.width > 0 {
                    ClockPill(tools: tools, clock: clock)
                        .frame(width: room.width, alignment: clockSide == .leading ? .leading : .trailing)
                        .offset(x: room.minX, y: room.minY + Self.clockDrop(in: proxy.size.width, barIsOut: barIsOut))
                        .transition(.opacity)
                }
                if let card = tools.card, room.width > 0, room.height > 0 {
                    let size = Self.size(of: card, isLarge: tools.isLarge, in: room.size)
                    let drift = CGSize(width: tools.drift.width + pull.width, height: tools.drift.height + pull.height)
                    let place = Self.place(size, drift: drift, in: room)
                    shown(card, band: carrying(size, in: room))
                        .frame(width: size.width, height: size.height)
                        .offset(x: place.x, y: place.y)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .id(card)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        // The card keeps its place when a keyboard comes up.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .animation(Motion.adaptive(Motion.standard, reduceMotion: reduceMotion), value: tools.card)
        .animation(Motion.adaptive(Motion.standard, reduceMotion: reduceMotion), value: tools.clock == nil)
        .animation(Motion.adaptive(Motion.standard, reduceMotion: reduceMotion), value: tools.isLarge)
        .animation(Motion.adaptive(Motion.standard, reduceMotion: reduceMotion), value: barIsOut)
    }

    @ViewBuilder
    private func shown(_ card: DeskTools.Tool, band: AnyGesture<Void>) -> some View {
        switch card {
        case .scratch: ScratchCard(session: session, tools: tools, band: band, makeSticker: makeSticker)
        case .calculator: CalculatorCard(session: session, tools: tools, band: band)
        case .timer: EmptyView()
        }
    }

    /// Carries the card. Let go of past an edge, it stays at the edge.
    private func carrying(_ size: CGSize, in room: CGRect) -> AnyGesture<Void> {
        let drag = DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .updating($pull) { value, pulled, _ in pulled = value.translation }
            .onEnded { value in
                let drift = CGSize(width: tools.drift.width + value.translation.width, height: tools.drift.height + value.translation.height)
                let place = Self.place(size, drift: drift, in: room)
                tools.drift = CGSize(width: place.x - (room.maxX - size.width), height: place.y - (room.maxY - size.height))
            }
        return AnyGesture(drag.map { _ in () })
    }

    // MARK: Places

    /// Where the tools can stand: the pages less the tray, the zoom window and a margin.
    static func room(in size: CGSize, lane: EdgeInsets, foot: CGFloat) -> CGRect {
        let margin = Space.x3
        let width: CGFloat = size.width - lane.leading - lane.trailing - margin * 2
        let height: CGFloat = size.height - lane.top - foot - margin * 2
        return CGRect(x: lane.leading + margin, y: lane.top + margin, width: max(width, 0), height: max(height, 0))
    }

    /// How far down the timer goes to leave a bar its place, where the pages aren't wide enough for both side by side.
    static func clockDrop(in width: CGFloat, barIsOut: Bool) -> CGFloat { barIsOut && width < 1140 ? 56 : 0 }

    static func size(of tool: DeskTools.Tool, isLarge: Bool, in room: CGSize) -> CGSize {
        let wanted = tool == .calculator ? CGSize(width: 312, height: 500) : isLarge ? CGSize(width: 680, height: 560) : CGSize(width: 400, height: 380)
        return CGSize(width: min(wanted.width, room.width), height: min(wanted.height, room.height))
    }

    /// The top left corner of a card carried so far from the bottom right corner, kept in the room.
    static func place(_ size: CGSize, drift: CGSize, in room: CGRect) -> CGPoint {
        let right = room.maxX - size.width, bottom = room.maxY - size.height
        return CGPoint(x: min(max(right + drift.width, room.minX), right), y: min(max(bottom + drift.height, room.minY), bottom))
    }
}

/// A card of the desk: a band of cloth it is carried by, and what it is for under it.
struct DeskCard<Extra: View, Content: View>: View {
    let tool: DeskTools.Tool
    let band: AnyGesture<Void>
    let close: () -> Void
    @ViewBuilder var extra: Extra
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Label(tool.title, systemImage: tool.symbol)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .padding(.leading, Space.x3)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .gesture(band)
                    .hoverEffect(.highlight)
                    .accessibilityAddTraits(.isHeader)
                extra
                Button(action: close) { Label("Close", systemImage: "xmark") }
                    .accessibilityIdentifier("desk.\(tool.rawValue).close")
            }
            .buttonStyle(BandIconStyle())
            .foregroundStyle(Color.onPrimaryCloth)
            .background { Rectangle().fill(Color.primaryCloth).clothWeave(in: Rectangle()) }
            .dynamicTypeSize(...barTextLimit)
            content
        }
        // What misses a button on the card writes nothing on the page under it.
        .background { Color.surface.contentShape(Rectangle()).onTapGesture {} }
        .clipShape(RoundedRectangle.card)
        .board(in: RoundedRectangle.card)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("desk.\(tool.rawValue)")
    }
}

/// An icon on a band of cloth.
struct BandIconStyle: AppButtonStyle {
    func look(_ configuration: ButtonStyleConfiguration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.subheadline.weight(.bold))
            .frame(width: 44, height: 44)
            .background { if configuration.isPressed { RoundedRectangle.thumb.fill(Color.black.opacity(0.18)).padding(5) } }
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .accessibilityShowsLargeContentViewer { configuration.label.labelStyle(.titleAndIcon) }
    }
}

private extension RoundedRectangle {
    static let card = RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous)
}

/// The desk tools as rows of a menu. Each puts its tool out, or away again.
struct DeskRows: View {
    @State private var tools = DeskTools.shared

    var body: some View {
        ForEach(DeskTools.Tool.allCases) { tool in
            Button { tools.toggle(tool) } label: { Label(tool.title, systemImage: tool.symbol) }
                .menuChosen(tools.isOut(tool))
                .accessibilityIdentifier("desk.open.\(tool.rawValue)")
        }
    }
}

// MARK: Timer

/// The time on a small board, with a ring that runs out with it. A tap on the time sets another.
struct ClockPill: View {
    let tools: DeskTools
    let clock: DeskClock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The lengths worth a row: short ones for a set of questions, and the two sittings of the exam.
    static let lengths: [Int] = [10, 20, 30, 40]
    static let tyt = 165, ayt = 180

    var body: some View {
        let running = clock.isRunning && !tools.isTimeUp
        HStack(spacing: 0) {
            OwlLunaMenu(Text("Set Time")) { choices } label: { face }
                .accessibilityIdentifier("desk.timer.face")
            Button { tools.startOrStop() } label: { Label(running ? "Stop" : "Start", systemImage: running ? "pause.fill" : "play.fill") }
                .accessibilityIdentifier("desk.timer.start")
            Button { tools.startOver() } label: { Label("Start Over", systemImage: "arrow.counterclockwise") }
                .accessibilityIdentifier("desk.timer.over")
            Button { tools.putClockAway() } label: { Label("Close", systemImage: "xmark") }
                .accessibilityIdentifier("desk.timer.close")
        }
        .fontWeight(.semibold)
        .buttonStyle(.barIcon)
        .padding(.horizontal, Space.x1)
        .padding(.vertical, 2)
        .fixedSize()
        .board(in: RoundedRectangle.bar)
        .overlay {
            if tools.isTimeUp { RoundedRectangle.bar.strokeBorder(Color.tomato, lineWidth: 2).allowsHitTesting(false) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("desk.timer")
    }

    /// Redrawn on the clock's own seconds, a moment after each has passed.
    @ViewBuilder
    private var face: some View {
        if tools.isTimeUp {
            HStack(spacing: Space.x2) {
                Image(systemName: "bell.fill").symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                Text("Time's up")
            }
            .foregroundStyle(Color.tomato)
        } else if let since = clock.since {
            TimelineView(.periodic(from: since.addingTimeInterval(-clock.before), by: 1)) { moment in
                reading(at: moment.date.addingTimeInterval(0.05))
            }
        } else {
            reading(at: .now)
        }
    }

    private func reading(at now: Date) -> some View {
        HStack(spacing: Space.x2) {
            if let length = clock.length {
                let left = clock.shown(at: now) / length
                ZStack {
                    Circle().stroke(Color.hairline, lineWidth: 3)
                    Circle().trim(from: 0, to: left).stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                }
                .frame(width: 17, height: 17)
            } else {
                Image(systemName: "stopwatch")
            }
            Text(verbatim: clock.face(at: now)).monospacedDigit()
        }
        .foregroundStyle(Color.ink)
    }

    @ViewBuilder
    private var choices: some View {
        Button { tools.setClock(length: nil) } label: { Label("Stopwatch", systemImage: "stopwatch") }
            .menuChosen(clock.length == nil)
        ForEach(Self.lengths, id: \.self) { minutes in
            Button { tools.setClock(length: TimeInterval(minutes * 60)) } label: { Label("\(minutes) Minutes", systemImage: "timer") }
                .menuChosen(clock.length == TimeInterval(minutes * 60))
                .accessibilityIdentifier("desk.timer.\(minutes)")
        }
        ForEach([Self.tyt, Self.ayt], id: \.self) { minutes in
            let sitting = minutes == Self.tyt ? "TYT" : "AYT"
            Button { tools.setClock(length: TimeInterval(minutes * 60)) } label: {
                Label("\(sitting), \(minutes) Minutes", systemImage: "graduationcap")
            }
            .menuChosen(clock.length == TimeInterval(minutes * 60))
            .accessibilityIdentifier("desk.timer.\(minutes)")
        }
    }
}
