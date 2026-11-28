import Foundation

/// The Now card on Today: the same moment the Now widget shows, said in one title and one line.
/// Built from `NowView`, so the app and the widget never disagree about what's next.
public struct NowSummary: Equatable, Sendable {
    public enum Moment: String, Sendable {
        case morning = "Morning", afternoon = "Afternoon", evening = "Evening", night = "Tonight"
    }

    /// The screen a tap on the card opens.
    public enum Opens: Sendable { case charge, energy, sleep }

    public let moment: Moment
    public let title: String
    public let detail: String?
    public let opens: Opens

    static let afternoonFromHour = 12
    static let eveningFromHour = 17

    /// Nil when there's nothing to say: no plan yet, or yesterday's plan has run out.
    public static func make(at now: Int, plan: DayPlan?, calendar: Calendar = .current) -> NowSummary? {
        guard let plan else { return nil }
        let words = Words(calendar: calendar)
        switch NowView.at(now, plan: plan, calendar: calendar) {
        case .morning:
            return morning(plan, words)
        case .day(let event):
            return day(event, plan, moment: moment(at: now, calendar), words)
        case .evening:
            guard let bed = plan.bedtimeAt else { return nil }
            let need = plan.needMin.map { "You need \(words.duration($0)) tonight" }
            let alarm = plan.alarmAt.map { "alarm \(words.time($0))" }
            return NowSummary(moment: .evening, title: "Bed by \(words.time(bed))",
                              detail: [need, alarm].compactMap { $0 }.joined(separator: " · ").nonEmpty, opens: .sleep)
        case .night:
            let title = plan.alarmAt.map { "Alarm \(words.time($0))" + (plan.alarmConfirmed ? ", set on your strap" : ", not on your strap yet") }
            return NowSummary(moment: .night, title: title ?? "Sleep well", detail: "Charge is ready when you wake", opens: .sleep)
        case .empty:
            return nil
        }
    }

    private static func morning(_ plan: DayPlan, _ words: Words) -> NowSummary {
        let charge = plan.chargePercent.map { "Charge \($0)%" } ?? "Charge"
        let advice = plan.advice.map { " · " + $0.prefix(1).lowercased() + $0.dropFirst() } ?? ""
        let target = target(plan).map { "Aim for \($0)." }
        let sharpest = plan.sharpest.map {
            "Sharpest from \(words.time(plan.time($0.lowerBound))) to \(words.time(plan.time($0.upperBound)))."
        }
        return NowSummary(moment: .morning, title: charge + advice,
                          detail: [target, sharpest].compactMap { $0 }.joined(separator: " ").nonEmpty, opens: .charge)
    }

    private static func day(_ event: NowView.Event?, _ plan: DayPlan, moment: Moment, _ words: Words) -> NowSummary? {
        let bed = plan.bedtimeAt.map { "bed by \(words.time($0))" }
        guard let event else {
            if let target = target(plan) {
                return NowSummary(moment: moment, title: "\(target) today", detail: bed.map(capitalised), opens: .energy)
            }
            return bed.map { NowSummary(moment: moment, title: capitalised($0), detail: nil, opens: .sleep) }
        }
        return NowSummary(moment: moment, title: headline(event, words),
                          detail: [target(plan), bed].compactMap { $0 }.joined(separator: " · ").nonEmpty, opens: .energy)
    }

    static func headline(_ event: NowView.Event, _ words: Words) -> String {
        let time = words.time(event.at)
        return switch event.kind {
        case .sharpestFrom: "Sharpest from \(time)"
        case .sharpestTill: "Sharpest till \(time)"
        case .dip: "Dip around \(time)"
        case .coffee: "Last coffee by \(time)"
        case .napFrom: "Nap window from \(time)"
        case .napTill: "Nap till \(time)"
        }
    }

    static func moment(at now: Int, _ calendar: Calendar) -> Moment {
        let hour = calendar.component(.hour, from: Date(timeIntervalSince1970: TimeInterval(now)))
        return hour < afternoonFromHour ? .morning : hour < eveningFromHour ? .afternoon : .evening
    }

    static func target(_ plan: DayPlan) -> String? {
        guard let low = plan.targetLow, let high = plan.targetHigh else { return nil }
        return "Effort \(low)–\(high)"
    }

    private static func capitalised(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    /// Times and durations in the calendar's own time zone and locale.
    struct Words {
        let calendar: Calendar

        func time(_ epoch: Int) -> String {
            var style = Date.FormatStyle(date: .omitted, time: .shortened)
            style.timeZone = calendar.timeZone
            style.locale = calendar.locale ?? .current
            // Newer formatters put a narrow no-break space before AM/PM; a plain space reads the same.
            return Date(timeIntervalSince1970: TimeInterval(epoch)).formatted(style).replacingOccurrences(of: "\u{202F}", with: " ")
        }

        func duration(_ minutes: Double) -> String {
            let total = Int(minutes.rounded())
            return "\(total / 60) h \(total % 60) m"
        }
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
