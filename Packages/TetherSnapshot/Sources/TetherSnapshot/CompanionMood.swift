import Foundation

/// The Tether companion: the two linked rings as a little character whose mood follows your day.
/// Rules run in order and the first that fits wins.
public enum CompanionMood: String, Equatable, Sendable, CaseIterable {
    case asleep, sleepy, outOfTouch, tense, pushing, inTheZone, bright, learning, steady

    /// The strap counts as out of touch after this long without a reading.
    public static let outOfTouchSeconds = 2 * 3_600
    /// Stress from this level (0–3) makes it tense.
    public static let tenseLevel = 2.0
    public static let sleepyLeadSeconds = 3_600

    public static func at(_ now: Int, plan: DayPlan?, canvas: DayCanvas?) -> CompanionMood {
        let bed = plan?.bedtimeAt
        if let bed, now >= bed, case .past = BedtimeCue.at(now, plan: plan),
           let canvas, canvas.recording, canvas.heardRecently(at: now) { return .asleep }
        if let bed, now >= bed - sleepyLeadSeconds, now < bed { return .sleepy }
        guard let canvas else { return plan?.chargePercent == nil ? .learning : .steady }
        if canvas.heardAt.map({ now - $0 > outOfTouchSeconds }) ?? true { return .outOfTouch }
        let hour = max(0, min(23, (now - canvas.dayStart) / 3_600))
        let recent = [canvas.stress[hour], hour > 0 ? canvas.stress[hour - 1] : nil].compactMap { $0 }
        if recent.contains(where: { $0 >= tenseLevel }) { return .tense }
        switch canvas.targetState {
        case .over: return .pushing
        case .inside: return .inTheZone
        default: break
        }
        guard let charge = plan?.chargePercent else { return .learning }
        if now < canvas.dayStart + 12 * 3_600, charge >= 67 { return .bright }
        return .steady
    }

    /// One plain line for the mood. `clock` formats an epoch time ("10:20 PM").
    public func line(now: Int, plan: DayPlan?, canvas: DayCanvas?, clock: (Int) -> String) -> String {
        switch self {
        case .asleep:
            return plan?.alarmAt.map { "Recording your night. Alarm \(clock($0))." } ?? "Recording your night."
        case .sleepy:
            return plan?.bedtimeAt.map { "Wind down. Bed by \(clock($0))." } ?? "Wind down soon."
        case .outOfTouch:
            return canvas?.heardAt.map { "Haven't heard your strap since \(clock($0))." } ?? "Open Tether to link your strap."
        case .tense:
            return "Busy hour. Three slow breaths?"
        case .pushing:
            return "Past today's target. Ease off and recover."
        case .inTheZone:
            return "Right in today's Effort target."
        case .bright:
            return plan?.chargePercent.map { "Charge \($0)%. Today can take a push." } ?? "Today can take a push."
        case .learning:
            return "Still learning you. Wear me tonight."
        case .steady:
            let budget = EffortBudget(effort: canvas?.effort, low: plan?.targetLow, high: plan?.targetHigh)
            if case .toGo(let left) = budget.state { return "\(left) more Effort reaches today's target." }
            return "Steady day so far."
        }
    }
}
