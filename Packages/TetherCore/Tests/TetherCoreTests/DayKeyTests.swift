import Foundation
import Testing
@testable import TetherCore

/// The day key names a day in the given time zone, and is cheap enough to call on every redraw.
@Suite("Day keys")
struct DayKeyTests {
    /// 2026-11-30 00:00 in India (UTC+5:30), which is still 29 Nov in UTC.
    private let midnightIST = 1_795_977_000

    @Test func itNamesTheDayInTheGivenTimeZone() {
        #expect(DayScorer.dayKey(dayStart: midnightIST, timeZone: TimeZone(identifier: "Asia/Kolkata")!) == "2026-11-30")
        #expect(DayScorer.dayKey(dayStart: midnightIST, timeZone: TimeZone(identifier: "UTC")!) == "2026-11-29")
        #expect(DayScorer.dayKey(dayStart: 0, timeZone: TimeZone(identifier: "UTC")!) == "1970-01-01")
    }

    @Test func aThousandKeysTakeLessThanTenthOfASecond() {
        let clock = ContinuousClock()
        let took = clock.measure {
            for day in 0..<1_000 { _ = DayScorer.dayKey(dayStart: midnightIST + day * 86_400) }
        }
        #expect(took < .milliseconds(100))
    }
}
