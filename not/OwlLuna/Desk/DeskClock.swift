import Foundation

/// A stopwatch, or a timer that counts down from a length. It goes by the time of day, so it is right after the iPad has slept.
struct DeskClock: Codable, Equatable, Sendable {
    /// What it counts down from; nil for a stopwatch.
    private(set) var length: TimeInterval?
    /// When it was last set going; nil while it is stopped.
    private(set) var since: Date?
    /// What had passed before that.
    private(set) var before: TimeInterval = 0

    init(length: TimeInterval? = nil, startingAt now: Date? = nil) {
        self.length = length.map { max($0, 1) }
        since = now
    }

    var isRunning: Bool { since != nil }

    func passed(at now: Date) -> TimeInterval {
        // The iPad's clock can be set back while it runs.
        let all = before + max(since.map { now.timeIntervalSince($0) } ?? 0, 0)
        return min(all, length ?? .infinity)
    }

    /// What its face says: how long it has been, or how long is left.
    func shown(at now: Date) -> TimeInterval { length.map { $0 - passed(at: now) } ?? passed(at: now) }

    func isOver(at now: Date) -> Bool { length.map { passed(at: now) >= $0 } ?? false }

    /// When a timer that is running ends.
    var end: Date? {
        guard let length, let since else { return nil }
        return since.addingTimeInterval(length - before)
    }

    mutating func start(at now: Date) {
        guard !isRunning, !isOver(at: now) else { return }
        since = now
    }

    mutating func stop(at now: Date) {
        before = passed(at: now)
        since = nil
    }

    /// Back to where it began, still going if it was.
    mutating func reset(at now: Date) {
        before = 0
        if isRunning { since = now }
    }

    /// `1:05:09` or `12:34`. A timer's seconds are rounded up, so it starts at its whole length and ends at 0:00.
    static func text(_ seconds: TimeInterval, roundingUp: Bool = false) -> String {
        let whole = Int(max(seconds, 0).rounded(roundingUp ? .up : .down)), minutes = whole / 60
        let end = (whole % 60).formatted(.number.precision(.integerLength(2)).grouping(.never))
        guard minutes >= 60 else { return "\(minutes):\(end)" }
        return "\(minutes / 60):\((minutes % 60).formatted(.number.precision(.integerLength(2)).grouping(.never))):\(end)"
    }

    func face(at now: Date) -> String { Self.text(shown(at: now), roundingUp: length != nil) }
}
