import Foundation

enum ReminderSchedule {
    static let minimumMinutes = 1
    static let maximumMinutes = 120
    static let defaultMinutes = 45
    static let defaultsKey = "reminderIntervalMinutes"

    static func clamped(_ minutes: Int) -> Int {
        min(max(minutes, minimumMinutes), maximumMinutes)
    }

    static func interval(for minutes: Int) -> TimeInterval {
        TimeInterval(clamped(minutes) * 60)
    }

    static func remainingText(until date: Date?, now: Date = Date()) -> String {
        guard let date else {
            return "Paused"
        }

        let remaining = max(0, Int(ceil(date.timeIntervalSince(now))))
        return String(format: "%d:%02d", remaining / 60, remaining % 60)
    }
}
