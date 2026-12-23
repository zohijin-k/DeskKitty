import Foundation

/// Four focus periods with short breaks, then a long one. Time comes from a
/// deadline, so sleep or a late timer never stretches a period.
struct FocusSession {
    private(set) var step = 0
    private(set) var left: TimeInterval = 1500
    private var end: Date?

    var running: Bool { end != nil }
    var resting: Bool { step % 2 == 1 }
    var round: Int { step / 2 + 1 }
    var duration: TimeInterval { step == 7 ? 900 : (resting ? 300 : 1500) }
    var label: String { step == 7 ? "Long Break" : (resting ? "Break" : "Focus") }
    var clock: String {
        let seconds = Int(left.rounded(.up))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    var action: String { running ? "일시 정지" : (left < duration ? "계속" : "시작") }

    private mutating func move(start: Bool, at now: Date) {
        step = (step + 1) % 8
        left = duration
        end = start ? now.addingTimeInterval(left) : nil
    }

    /// A break starts by itself. The next focus period waits for a click.
    /// Returns true when a period ran out, so skipping never counts as finishing.
    @discardableResult
    mutating func advance(_ now: Date = Date()) -> Bool {
        guard let deadline = end else { return false }
        left = deadline.timeIntervalSince(now)
        guard left <= 0 else { return false }
        move(start: !resting, at: deadline)
        guard let next = end else { return true }
        left = next.timeIntervalSince(now)
        if left <= 0 { move(start: false, at: now) }
        return true
    }

    mutating func toggle(_ now: Date = Date()) {
        advance(now)
        end = running ? nil : now.addingTimeInterval(left)
    }

    mutating func restart() {
        left = duration
        end = nil
    }

    mutating func skip(_ now: Date = Date()) {
        advance(now)
        move(start: running && !resting, at: now)
    }
}
