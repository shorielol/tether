import Foundation

/// Up to four goals for the week, each started from your own numbers: sleep a night, in bed by a time,
/// days that reach the day's Effort target, and steps a day. Codable, kept on the phone.
public struct WeekGoals: Codable, Equatable, Sendable {
    public var sleepHours: Double
    /// Minutes after midnight; a bedtime after midnight is a small number (00:30 is 30).
    public var bedByMinute: Int
    public var effortDays: Int
    public var dailySteps: Int

    /// A bedtime this much past the goal still counts.
    public static let bedGraceMinutes = 30
    public static let defaultSteps = 8_000
    public static let defaultEffortDays = 4
    static let defaultSleepHours = 8.0
    static let defaultBedMinute = 23 * 60 + 30

    public init(sleepHours: Double, bedByMinute: Int, effortDays: Int, dailySteps: Int) {
        self.sleepHours = sleepHours
        self.bedByMinute = bedByMinute
        self.effortDays = effortDays
        self.dailySteps = dailySteps
    }

    /// Sleep from the sleep coach's need (to the nearest half hour), bedtime from its suggestion (to the
    /// nearest quarter hour, so it reads as a time you'd pick).
    public static func defaults(needMinutes: Double?, bedtimeMinute: Int?) -> WeekGoals {
        let bed = bedtimeMinute.map { Int((Double($0) / 15).rounded()) * 15 % 1_440 } ?? defaultBedMinute
        return WeekGoals(sleepHours: needMinutes.map { ($0 / 30).rounded() / 2 } ?? defaultSleepHours,
                         bedByMinute: bed, effortDays: defaultEffortDays, dailySteps: defaultSteps)
    }

    public struct Week: Equatable, Sendable {
        /// "yyyy-MM-dd", Monday first.
        public let days: [String]
        /// Including today.
        public let daysLeft: Int
    }

    /// The ISO week (Monday to Sunday) holding `now`.
    public static func week(containing now: Date, calendar: Calendar = .current) -> Week {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = calendar.timeZone
        let start = iso.dateInterval(of: .weekOfYear, for: now)?.start ?? iso.startOfDay(for: now)
        let days = (0..<7).compactMap { iso.date(byAdding: .day, value: $0, to: start) }
        let todayIndex = days.lastIndex { $0 <= now } ?? 0
        return Week(days: days.map { key($0, iso) }, daysLeft: 7 - todayIndex)
    }

    public func progress(nights: [NightSummary], todayEffort: Double?, stepsByDay: [String: Int],
                         now: Date, calendar: Calendar = .current) -> [GoalProgress] {
        let week = Self.week(containing: now, calendar: calendar)
        let inWeek = nights.filter { week.days.contains($0.day) }
        let today = Self.key(now, calendar)
        let sleep = inWeek.filter { ($0.totalSleepMin ?? 0) >= sleepHours * 60 }.count
        let bed = inWeek.filter { night in
            guard let start = night.sleepStart else { return false }
            return Self.eveningMinutes(start, calendar) <= Self.shifted(bedByMinute) + Self.bedGraceMinutes
        }.count
        let effort = week.days.filter { day in
            let night = inWeek.first { $0.day == day }
            let value = day == today ? (todayEffort ?? night?.effort) : night?.effort
            guard let value, let charge = night?.charge else { return false }
            return value >= EffortTarget.band(for: ChargeZone(charge: charge)).low
        }.count
        let steps = week.days.filter { (stepsByDay[$0] ?? 0) >= dailySteps }.count
        return [GoalProgress(kind: .sleep, done: sleep, of: 7), GoalProgress(kind: .bedtime, done: bed, of: 7),
                GoalProgress(kind: .effort, done: effort, of: effortDays), GoalProgress(kind: .steps, done: steps, of: 7)]
    }

    /// Whether each of the last `count` nights started by the bedtime goal (with its grace), oldest first.
    public func recentBedtimes(_ nights: [NightSummary], count: Int = 4, calendar: Calendar = .current) -> [Bool] {
        nights.filter { $0.sleepStart != nil }.sorted { $0.day < $1.day }.suffix(count).map { night in
            Self.eveningMinutes(night.sleepStart ?? 0, calendar) <= Self.shifted(bedByMinute) + Self.bedGraceMinutes
        }
    }

    /// Minutes counted from noon, so 23:55 (1435) sits before 00:10 (1450).
    static func eveningMinutes(_ epoch: Int, _ calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: TimeInterval(epoch)))
        return shifted((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    static func shifted(_ minute: Int) -> Int { minute < 12 * 60 ? minute + 1_440 : minute }

    static func key(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

public struct GoalProgress: Equatable, Sendable, Identifiable {
    public enum Kind: String, Sendable, CaseIterable { case sleep, bedtime, effort, steps }
    public let kind: Kind
    public let done: Int
    public let of: Int
    public var id: Kind { kind }
    public var fraction: Double { of == 0 ? 0 : min(Double(done) / Double(of), 1) }

    public init(kind: Kind, done: Int, of: Int) {
        self.kind = kind
        self.done = done
        self.of = of
    }
}
