import Foundation

/// The Effort budget ring and the Strap tank: how much of today's target is done, in words that fit a ring.
public struct EffortBudget: Equatable, Sendable {
    public enum State: Equatable, Sendable { case unknown, toGo(Int), inside, over(Int) }

    public let state: State
    /// How full the ring or tank is, 0…1, against the top of the target.
    public let fraction: Double

    public init(effort: Double?, low: Int?, high: Int?) {
        guard let effort, let low, let high, high > 0 else {
            state = .unknown
            fraction = 0
            return
        }
        fraction = min(max(effort / Double(high), 0), 1)
        if effort < Double(low) {
            state = .toGo(max(1, Int((Double(low) - effort).rounded(.up))))
        } else if effort <= Double(high) {
            state = .inside
        } else {
            state = .over(max(1, Int((effort - Double(high)).rounded())))
        }
    }

    /// The big line and the small line inside the ring: "12" / "TO GO", "✓" / "EFFORT", "+8" / "OVER".
    public var ringText: (top: String, bottom: String) {
        switch state {
        case .unknown: ("–", "EFFORT")
        case .toGo(let left): ("\(left)", "TO GO")
        case .inside: ("✓", "EFFORT")
        case .over(let extra): ("+\(extra)", "OVER")
        }
    }

    /// One short line for the tank: "12 to go", "✓ in target", "+8 over".
    public var note: String {
        switch state {
        case .unknown: "No target yet"
        case .toGo(let left): "\(left) to go"
        case .inside: "✓ in target"
        case .over(let extra): "+\(extra) over"
        }
    }
}

/// The Bedtime countdown's moment: the plan during the day, a live countdown from two hours before bed,
/// a wind-down cue from one hour before, then "bed now" until the alarm.
public enum BedtimeCue: Equatable, Sendable {
    case none
    case plan(bed: Int)
    case countdown(bed: Int)
    case windDown(bed: Int)
    case past(bed: Int)

    public static let countdownLeadSeconds = 2 * 3_600
    public static let windDownLeadSeconds = 3_600
    /// Without an alarm, "bed now" lasts this long past bedtime.
    public static let pastForSeconds = 4 * 3_600

    public static func at(_ now: Int, plan: DayPlan?) -> BedtimeCue {
        guard let bed = plan?.bedtimeAt else { return .none }
        if now >= end(plan: plan, bed: bed) { return .none }
        if now >= bed { return .past(bed: bed) }
        if now >= bed - windDownLeadSeconds { return .windDown(bed: bed) }
        if now >= bed - countdownLeadSeconds { return .countdown(bed: bed) }
        return .plan(bed: bed)
    }

    /// When the cue changes after `now`, for the widget's timeline.
    public static func changes(after now: Int, plan: DayPlan?) -> [Int] {
        guard let bed = plan?.bedtimeAt else { return [] }
        return [bed - countdownLeadSeconds, bed - windDownLeadSeconds, bed, end(plan: plan, bed: bed)]
            .filter { $0 > now }.sorted()
    }

    /// Sleep you'd get by going to bed now, until the alarm. Nil without an alarm.
    public static func sleepIfNow(_ now: Int, plan: DayPlan?) -> Double? {
        guard let alarm = plan?.alarmAt, alarm > now else { return nil }
        return Double(alarm - now) / 60
    }

    private static func end(plan: DayPlan?, bed: Int) -> Int {
        if let alarm = plan?.alarmAt, alarm > bed { return min(alarm, bed + 12 * 3_600) }
        return bed + pastForSeconds
    }
}

/// The Sleep bank: tonight's need and what it's made of, from the coach's own breakdown.
public struct SleepBank: Equatable, Sendable {
    public let totalMin: Double
    /// "8 h base", "+25 m owed", "+15 m for effort"; parts under a minute are left out.
    public let parts: [String]

    public init?(plan: DayPlan?) {
        guard let total = plan?.needMin else { return nil }
        totalMin = total
        var parts: [String] = []
        if let base = plan?.needBaseMin { parts.append("\(Durations.text(base)) base") }
        if let debt = plan?.needDebtMin, debt >= 1 { parts.append("+\(Durations.text(debt)) owed") }
        if let effort = plan?.needEffortMin, effort >= 1 { parts.append("+\(Durations.text(effort)) for effort") }
        self.parts = parts
    }
}

/// StandBy at night: the alarm, and whether the strap is recording.
public enum NightStatus: Equatable, Sendable {
    case recording(bpm: Int?)
    /// The strap hasn't been heard since this time.
    case quietSince(Int)
    case noStrap

    public static func at(_ now: Int, canvas: DayCanvas?) -> NightStatus {
        guard let canvas, let heard = canvas.heardAt else { return .noStrap }
        if canvas.recording, canvas.heardRecently(at: now) {
            let slot = (now - canvas.dayStart) / DayCanvas.slotSeconds
            let bpm = (0...max(0, min(slot, DayCanvas.slots - 1))).reversed().lazy.compactMap { canvas.heart[$0] }.first
            return .recording(bpm: bpm)
        }
        return .quietSince(heard)
    }
}

/// Short durations the way Tether writes them: "8 h 40 m", "8 h", "45 m".
public enum Durations {
    public static func text(_ minutes: Double) -> String {
        let total = max(0, Int(minutes.rounded()))
        let hours = total / 60, rest = total % 60
        if hours == 0 { return "\(rest) m" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) m"
    }
}
