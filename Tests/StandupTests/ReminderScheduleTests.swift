import XCTest
@testable import Standup

final class ReminderScheduleTests: XCTestCase {
    func testClampsMinutesToSupportedRange() {
        XCTAssertEqual(
            ReminderSchedule.clamped(0),
            ReminderSchedule.minimumMinutes
        )
        XCTAssertEqual(ReminderSchedule.clamped(45), 45)
        XCTAssertEqual(
            ReminderSchedule.clamped(121),
            ReminderSchedule.maximumMinutes
        )
    }

    func testConvertsMinutesToSeconds() {
        XCTAssertEqual(ReminderSchedule.interval(for: 45), 2_700)
    }

    func testFormatsRemainingTime() {
        let now = Date(timeIntervalSince1970: 1_000)
        let reminder = now.addingTimeInterval(90)

        XCTAssertEqual(
            ReminderSchedule.remainingText(until: reminder, now: now),
            "1:30"
        )
        XCTAssertEqual(
            ReminderSchedule.remainingText(until: nil, now: now),
            "Paused"
        )
    }

    func testDialMapsCardinalPointsToMinutes() {
        let size = CGSize(width: 200, height: 200)

        XCTAssertEqual(
            MinuteDialMath.minutes(at: CGPoint(x: 100, y: 0), in: size),
            120
        )
        XCTAssertEqual(
            MinuteDialMath.minutes(at: CGPoint(x: 200, y: 100), in: size),
            30
        )
        XCTAssertEqual(
            MinuteDialMath.minutes(at: CGPoint(x: 100, y: 200), in: size),
            60
        )
        XCTAssertEqual(
            MinuteDialMath.minutes(at: CGPoint(x: 0, y: 100), in: size),
            90
        )
    }
}
