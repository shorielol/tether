import Foundation
import Testing
@testable import TetherCore

@Suite("Weekly goals: progress this week")
struct WeekGoalsTests {
    static let calendar: Calendar = {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return cal
    }()
    /// Thursday 26 Nov 2026, noon. The ISO week started Monday 23 Nov.
    static let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 12))!

    static func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Int {
        Int(calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!.timeIntervalSince1970)
    }

    static func night(_ day: Int, slept: Double, bed: Int, bedMinute: Int = 0, charge: Double = 76, effort: Double? = nil) -> NightSummary {
        let start = bed >= 12 ? at(day - 1, bed, bedMinute) : at(day, bed, bedMinute)
        return NightSummary(day: String(format: "2026-11-%02d", day), sleepStart: start, sleepEnd: start + Int(slept * 3_600),
                            totalSleepMin: slept * 60, efficiency: 0.9, deepMin: nil, remMin: nil, lightMin: nil,
                            disturbances: nil, restingHR: 52, hrv: 80, respRate: 15, charge: charge, rest: nil, drivers: [],
                            stages: [], effort: effort)
    }

    static let goals = WeekGoals(sleepHours: 8, bedByMinute: 23 * 60 + 30, effortDays: 4, dailySteps: 8_000)

    @Test func theWeekRunsMondayToSundayWithDaysLeft() {
        let week = WeekGoals.week(containing: Self.now, calendar: Self.calendar)
        #expect(week.days.first == "2026-11-23")
        #expect(week.days.last == "2026-11-29")
        #expect(week.daysLeft == 4)   // Thursday to Sunday
    }

    @Test func sleepCountsNightsAtTheTarget() {
        let nights = [Self.night(23, slept: 8.2, bed: 23), Self.night(24, slept: 7.5, bed: 23), Self.night(25, slept: 8, bed: 23),
                      Self.night(22, slept: 9, bed: 23)]  // last week, left out
        let progress = Self.goals.progress(nights: nights, todayEffort: nil, stepsByDay: [:], now: Self.now, calendar: Self.calendar)
        #expect(progress.first { $0.kind == .sleep } == GoalProgress(kind: .sleep, done: 2, of: 7))
    }

    @Test func bedtimeAllowsHalfAnHourAndHandlesAfterMidnight() {
        let nights = [Self.night(23, slept: 8, bed: 23, bedMinute: 55),   // 23:55: within 30 min of 23:30
                      Self.night(24, slept: 8, bed: 0, bedMinute: 10),    // 00:10: 40 min late
                      Self.night(25, slept: 8, bed: 22, bedMinute: 40)]   // early counts
        let progress = Self.goals.progress(nights: nights, todayEffort: nil, stepsByDay: [:], now: Self.now, calendar: Self.calendar)
        #expect(progress.first { $0.kind == .bedtime } == GoalProgress(kind: .bedtime, done: 2, of: 7))
    }

    @Test func anEffortDayReachesThatDaysTarget() {
        // Green Charge sets a 55–75 target; red sets a lower one, so the same Effort can count.
        let nights = [Self.night(23, slept: 8, bed: 23, charge: 80, effort: 60), Self.night(24, slept: 8, bed: 23, charge: 80, effort: 40),
                      Self.night(25, slept: 8, bed: 23, charge: 20, effort: 40)]
        let progress = Self.goals.progress(nights: nights, todayEffort: 70, stepsByDay: [:], now: Self.now, calendar: Self.calendar)
        let red = EffortTarget.band(for: .red)
        #expect(red.low <= 40)
        // 23rd yes, 24th no, 25th yes (red), and today's 70 against Thursday's night (none) uses no target, so no.
        #expect(progress.first { $0.kind == .effort } == GoalProgress(kind: .effort, done: 2, of: 4))
    }

    @Test func stepsCountDaysOverTheGoal() {
        let steps = ["2026-11-23": 9_000, "2026-11-24": 7_999, "2026-11-25": 8_000, "2026-11-20": 12_000]
        let progress = Self.goals.progress(nights: [], todayEffort: nil, stepsByDay: steps, now: Self.now, calendar: Self.calendar)
        #expect(progress.first { $0.kind == .steps } == GoalProgress(kind: .steps, done: 2, of: 7))
    }

    @Test func defaultsComeFromYourOwnNumbers() {
        let goals = WeekGoals.defaults(needMinutes: 545, bedtimeMinute: 21 * 60 + 23)
        #expect(goals.sleepHours == 9)
        #expect(goals.bedByMinute == 21 * 60 + 30)   // rounded to the quarter hour
        #expect(WeekGoals.defaults(needMinutes: nil, bedtimeMinute: 23 * 60 + 55).bedByMinute == 0)
        #expect(goals.effortDays == 4)
        #expect(goals.dailySteps == 8_000)
        #expect(WeekGoals.defaults(needMinutes: nil, bedtimeMinute: nil).sleepHours == 8)
    }

    @Test func goalsSurviveARelaunch() throws {
        let data = try JSONEncoder().encode(Self.goals)
        #expect(try JSONDecoder().decode(WeekGoals.self, from: data) == Self.goals)
    }

    @Test func theLastFourBedtimesOldestFirst() {
        let nights = [Self.night(22, slept: 8, bed: 1), Self.night(23, slept: 8, bed: 23, bedMinute: 55),
                      Self.night(24, slept: 8, bed: 0, bedMinute: 10), Self.night(25, slept: 8, bed: 22, bedMinute: 40),
                      Self.night(26, slept: 8, bed: 23)]
        #expect(Self.goals.recentBedtimes(nights, calendar: Self.calendar) == [true, false, true, true])
        #expect(Self.goals.recentBedtimes([], calendar: Self.calendar).isEmpty)
    }
}
