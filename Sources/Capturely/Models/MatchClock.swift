import Foundation

/// Text for the match stopwatch and the stop-time countdown. FrameBar mirrors this format.
enum MatchClock {
    static func elapsed(since start: Date, now: Date = Date()) -> String {
        format(max(0, now.timeIntervalSince(start)))
    }

    /// "18:02" before the deadline, "+3:10" once it has passed.
    static func remaining(until deadline: Date, now: Date = Date()) -> (text: String, overdue: Bool, warning: Bool) {
        let left = deadline.timeIntervalSince(now)
        if left <= 0 { return ("+" + format(-left), true, true) }
        return (format(left.rounded(.up)), false, left <= 300)
    }

    static func format(_ interval: TimeInterval) -> String {
        let total = Int(interval)
        let hours = total / 3600, minutes = total / 60 % 60, seconds = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, seconds) : String(format: "%d:%02d", minutes, seconds)
    }
}
