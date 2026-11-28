import Foundation
import Testing
@testable import TetherCore

@Suite("Wear streak: days in a row with the strap on")
struct WearStreakTests {
    @Test func countsFullDaysEndingYesterday() {
        let streak = WearStreak(pastHours: [20, 17, 18], todayHours: 3)
        #expect(streak.days == 3)
        #expect(!streak.todayCounted)
    }

    @Test func todayJoinsOnceItHasSixteenHours() {
        let streak = WearStreak(pastHours: [20, 17, 18], todayHours: 16)
        #expect(streak.days == 4)
        #expect(streak.todayCounted)
    }

    @Test func aShortDayBreaksIt() {
        #expect(WearStreak(pastHours: [20, 10, 18, 19], todayHours: 0).days == 2)
        #expect(WearStreak(pastHours: [20, 18, 9], todayHours: 5).days == 0)
    }

    @Test func aShortTodayDoesNotBreakItYet() {
        #expect(WearStreak(pastHours: [18, 18], todayHours: 0).days == 2)
    }

    @Test func nothingRecordedIsZero() {
        #expect(WearStreak(pastHours: [], todayHours: 0).days == 0)
    }

    @Test func dayWindowsRunMidnightToMidnightOldestFirst() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        let midnight = Int(try #require(cal.date(from: DateComponents(year: 2026, month: 11, day: 29))).timeIntervalSince1970)
        let windows = WearStreak.dayWindows(endingAt: midnight + 9 * 3_600, pastDays: 2, calendar: cal)
        #expect(windows == [midnight - 2 * 86_400...midnight - 86_400 - 1,
                            midnight - 86_400...midnight - 1,
                            midnight...midnight + 9 * 3_600])
    }
}
