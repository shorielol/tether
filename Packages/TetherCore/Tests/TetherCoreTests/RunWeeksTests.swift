import Foundation
import Testing
@testable import TetherCore

@Suite("Run weeks: kilometres per week for the Runs screen")
struct RunWeeksTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        calendar.firstWeekday = 2
        return calendar
    }

    /// Thursday 17 Dec 2026, 09:00 IST.
    let now = Date(timeIntervalSince1970: 1_797_478_200)

    func run(daysAgo: Double, km: Double) -> (start: Int, metres: Double) {
        (start: Int(now.timeIntervalSince1970 - daysAgo * 86_400), metres: km * 1_000)
    }

    @Test func runsAddUpInTheirOwnWeek() {
        let weeks = RunWeeks.make([run(daysAgo: 1, km: 5), run(daysAgo: 2, km: 3), run(daysAgo: 8, km: 10)],
                                  weeks: 4, now: now, calendar: calendar)
        #expect(weeks.count == 4)
        #expect(weeks.last?.metres == 8_000)
        #expect(weeks.last?.runs == 2)
        #expect(weeks[2].metres == 10_000)
        #expect(weeks[0].metres == 0)
    }

    @Test func weeksStartOnMonday() {
        let weeks = RunWeeks.make([], weeks: 1, now: now, calendar: calendar)
        #expect(calendar.component(.weekday, from: weeks[0].start) == 2)
    }

    @Test func runsOlderThanTheWindowAreLeftOut() {
        let weeks = RunWeeks.make([run(daysAgo: 60, km: 5)], weeks: 4, now: now, calendar: calendar)
        #expect(weeks.allSatisfy { $0.metres == 0 })
    }
}
