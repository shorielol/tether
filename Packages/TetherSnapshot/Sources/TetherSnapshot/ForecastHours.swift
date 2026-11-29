import Foundation

/// The Body forecast: alertness hour by hour from now, read like the weather.
public struct ForecastHours: Equatable, Sendable {
    public enum Icon: String, Equatable, Sendable { case sun, partly, cloud, moon }

    public struct Hour: Equatable, Sendable {
        /// The hour's start, epoch seconds.
        public let at: Int
        public let value: Int?
        public let icon: Icon
    }

    public enum Headline: Equatable, Sendable {
        /// The rest of the day: its high and when, and the dip if it's still ahead.
        case ahead(high: Int, highAt: Int, dipAt: Int?)
        case windDown(bed: Int)
        case night(alarm: Int?)
        case empty
    }

    public let hours: [Hour]
    public let headline: Headline

    /// The forecast's first hour (`DayPlan.energy[0]` is 06:00).
    static let firstHour = 6
    /// The bottom third of the day's range reads as cloud.
    static let cloudShare = 0.34

    public static func make(plan: DayPlan?, now: Int, count: Int = 7) -> ForecastHours {
        guard let plan, !plan.energy.isEmpty else { return ForecastHours(hours: [], headline: .empty) }
        let thisHour = plan.dayStart + (now - plan.dayStart) / 3_600 * 3_600
        let starts = (0..<count).map { thisHour + $0 * 3_600 }
        let low = plan.energy.min() ?? 0, high = plan.energy.max() ?? 0
        let cloudBelow = Double(low) + Double(high - low) * cloudShare
        let hours = starts.map { start -> Hour in
            let value = level(plan, at: start)
            return Hour(at: start, value: value, icon: icon(plan, at: start, value: value, cloudBelow: cloudBelow))
        }
        return ForecastHours(hours: hours, headline: headline(plan, now: now))
    }

    static func level(_ plan: DayPlan, at time: Int) -> Int? {
        let index = (time - plan.dayStart) / 3_600 - firstHour
        return plan.energy.indices.contains(index) ? plan.energy[index] : nil
    }

    static func icon(_ plan: DayPlan, at time: Int, value: Int?, cloudBelow: Double) -> Icon {
        // An hour that runs into wind-down (the hour before bed) is already night.
        if let bed = plan.bedtimeAt, time + 3_600 > bed - 3_600 { return .moon }
        guard let value else { return .moon }
        let minute = (time - plan.dayStart) / 60
        if let sharp = plan.sharpest, sharp.overlaps(minute...(minute + 59)) { return .sun }
        if let dip = plan.dipMinute, (minute...(minute + 59)).contains(dip) { return .cloud }
        return Double(value) <= cloudBelow ? .cloud : .partly
    }

    static func headline(_ plan: DayPlan, now: Int) -> Headline {
        if let bed = plan.bedtimeAt {
            if now >= bed { return .night(alarm: plan.alarmAt) }
            if now >= bed - 2 * 3_600 { return .windDown(bed: bed) }
        }
        let end = plan.bedtimeAt ?? plan.dayStart + 86_400
        let ahead = (0..<plan.energy.count).map { plan.dayStart + (firstHour + $0) * 3_600 }
            .filter { $0 + 3_600 > now && $0 < end }
        guard let best = ahead.max(by: { (level(plan, at: $0) ?? 0) < (level(plan, at: $1) ?? 0) }),
              let high = level(plan, at: best) else { return .empty }
        let dip = plan.dipMinute.map { plan.dayStart + $0 * 60 }.flatMap { $0 > now ? $0 : nil }
        return .ahead(high: high, highAt: max(best, now), dipAt: dip)
    }
}
