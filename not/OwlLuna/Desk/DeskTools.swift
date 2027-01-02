import AudioToolbox
import PencilKit
import SwiftUI

/// What lies beside a notebook: scratch paper, a timer and a calculator. They are the same in every notebook and window,
/// and stay out until they are put away.
@MainActor
@Observable
final class DeskTools {
    static let shared = DeskTools(defaults: .standard, file: URL.applicationSupportDirectory.appending(path: "scratch-paper.drawing"))

    enum Tool: String, CaseIterable, Identifiable, Sendable {
        case scratch, timer, calculator
        var id: String { rawValue }

        var title: String {
            switch self {
            case .scratch: String(localized: "Scratch Paper")
            case .timer: String(localized: "Timer")
            case .calculator: String(localized: "Calculator")
            }
        }

        var symbol: String {
            switch self {
            case .scratch: "scribble"
            case .timer: "timer"
            case .calculator: "plus.forwardslash.minus"
            }
        }
    }

    /// The card that is out, one at a time: the scratch paper or the calculator.
    private(set) var card: Tool?
    /// The timer stands by itself. Nil while it is put away.
    private(set) var clock: DeskClock?
    /// The time a timer was set for has passed, and nobody has touched it since.
    private(set) var isTimeUp = false
    var sum = Calculation()
    /// How far the card was carried from the corner it comes out in.
    var drift: CGSize = .zero
    /// The scratch paper at its larger size.
    var isLarge: Bool { didSet { defaults?.set(isLarge, forKey: Self.largeKey) } }
    /// What is written on the scratch paper, and how it was before each of the last steps.
    private(set) var scratch = PKDrawing()
    private var steps: [PKDrawing] = []

    var canUndoScratch: Bool { !steps.isEmpty }

    private static let clockKey = "cakirnot.desk.clock", largeKey = "cakirnot.desk.largeScratch", mostSteps = 60
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let file: URL?
    @ObservationIgnored private let ring: @MainActor () -> Void
    @ObservationIgnored private var bell: Task<Void, Never>?
    @ObservationIgnored private var saving: Task<Void, Never>?

    init(defaults: UserDefaults? = nil, file: URL? = nil, ring: @escaping @MainActor () -> Void = { AudioServicesPlayAlertSound(1005) }) {
        self.defaults = defaults
        self.file = file
        self.ring = ring
        isLarge = defaults?.bool(forKey: Self.largeKey) ?? false
        if let data = defaults?.data(forKey: Self.clockKey), let saved = try? JSONDecoder().decode(DeskClock.self, from: data) { clock = saved }
        if let file, let data = try? Data(contentsOf: file), let ink = try? PKDrawing(data: data) { scratch = ink }
        // A timer that ended while the app was closed says so, without a sound.
        isTimeUp = clock?.isOver(at: .now) ?? false
        setBell()
    }

    func isOut(_ tool: Tool) -> Bool { tool == .timer ? clock != nil : card == tool }

    func toggle(_ tool: Tool) {
        if tool == .timer {
            if clock == nil { setClock(length: nil, running: false) } else { putClockAway() }
        } else {
            card = card == tool ? nil : tool
            drift = .zero
        }
        let words = isOut(tool) ? String(localized: "\(tool.title) opened") : String(localized: "\(tool.title) put away")
        AccessibilityNotification.Announcement(words).post()
    }

    func putCardAway() { card = nil }

    // MARK: Clock

    /// A timer for so many seconds, or a stopwatch. Picking one sets it going.
    func setClock(length: TimeInterval?, running: Bool = true, at now: Date = .now) {
        clock = DeskClock(length: length, startingAt: running ? now : nil)
        clockChanged()
    }

    /// One whose time is up starts over.
    func startOrStop(at now: Date = .now) {
        guard var changed = clock else { return }
        if changed.isOver(at: now) {
            changed.reset(at: now)
            changed.start(at: now)
        } else if changed.isRunning {
            changed.stop(at: now)
        } else {
            changed.start(at: now)
        }
        clock = changed
        clockChanged()
    }

    func startOver(at now: Date = .now) {
        clock?.reset(at: now)
        clockChanged()
    }

    func putClockAway() {
        clock = nil
        clockChanged()
    }

    private func clockChanged() {
        isTimeUp = false
        defaults?.set(clock.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.clockKey)
        setBell()
    }

    /// While a timer counts down the iPad stays awake, or nobody would hear the end.
    private func setBell() {
        bell?.cancel()
        bell = nil
        guard let end = clock?.end, end > .now else {
            IdleTimer.shared.hold(false, by: self)
            return
        }
        IdleTimer.shared.hold(true, by: self)
        bell = Task { [weak self] in
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
            guard !Task.isCancelled else { return }
            self?.timeIsUp(since: end)
        }
    }

    /// Seen long after, as when the app was left for another, it only says so.
    private func timeIsUp(since end: Date) {
        IdleTimer.shared.hold(false, by: self)
        isTimeUp = true
        if Date.now.timeIntervalSince(end) < 5 { ring() }
        AccessibilityNotification.Announcement(String(localized: "Time's up")).post()
    }

    // MARK: Scratch paper

    /// The canvas wrote or rubbed something. What one pass of the eraser takes off is one step: it `goesOn` from its first bit.
    func scratchChanged(to ink: PKDrawing, goesOn: Bool = false) {
        if !goesOn { keepStep() }
        scratch = ink
        save()
    }

    func undoScratch() {
        guard let before = steps.popLast() else { return }
        scratch = before
        save()
    }

    func clearScratch() {
        guard !scratch.strokes.isEmpty else { return }
        keepStep()
        scratch = PKDrawing()
        save()
    }

    private func keepStep() {
        steps.append(scratch)
        if steps.count > Self.mostSteps { steps.removeFirst() }
    }

    /// Saved once the pen has rested.
    private func save() {
        guard let file else { return }
        saving?.cancel()
        saving = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled, let ink = self?.scratch else { return }
            await Self.write(ink, to: file)
        }
    }

    @concurrent
    nonisolated private static func write(_ ink: PKDrawing, to file: URL) async {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? ink.dataRepresentation().write(to: file, options: .atomic)
    }
}

extension EditorSession {
    /// What is on the scratch paper, as large on the page as it is seen on the paper, and no larger than the page.
    func scratchInk(_ written: PKDrawing) -> PKDrawing {
        // PencilKit now and then leaves a stroke with no points, which nothing on a page expects.
        let ink = PKDrawing(strokes: written.strokes.filter { !$0.path.isEmpty }), bounds = ink.bounds
        guard !bounds.isNull, bounds.width > 0 || bounds.height > 0 else { return ink }
        let page = shownPage?.size ?? CGSize(width: 595, height: 842)
        let seen: CGFloat = 1 / max(canvas?.pageScale ?? 1, 0.05)
        let across: CGFloat = page.width * 0.9 / max(bounds.width, 1), down: CGFloat = page.height * 0.9 / max(bounds.height, 1)
        let scale = min(seen, across, down)
        return ink.transformed(using: CGAffineTransform(scaleX: scale, y: scale))
    }

    /// Puts it in the middle of what shows of the page, caught by the lasso.
    @discardableResult
    func placeScratch(_ ink: PKDrawing) -> Bool {
        let placed = scratchInk(ink)
        guard !placed.strokes.isEmpty, let canvas else { return false }
        return canvas.placeInk(placed, at: nil, actionName: String(localized: "Add Scratch Work"))
    }
}
