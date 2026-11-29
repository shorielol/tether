import SwiftUI
import TetherSnapshot
import WidgetKit

/// One moment for the widgets that picture the day: the plan, today's canvas, and when.
struct CanvasEntry: TimelineEntry {
    let date: Date
    let plan: DayPlan?
    let canvas: DayCanvas?
    var relevance: TimelineEntryRelevance?

    var now: Int { Int(date.timeIntervalSince1970) }

    /// The canvas only while it's for this wake day, so yesterday's Effort never passes as today's.
    var today: DayCanvas? {
        guard let canvas, canvas.day == WakeDay.key(for: date) else { return nil }
        return canvas
    }

    /// The plan only while it's for this wake day.
    var todayPlan: DayPlan? {
        guard let plan, plan.day == WakeDay.key(for: date) else { return nil }
        return plan
    }

    var targetLow: Int? { todayPlan?.targetLow ?? today?.targetLow }
    var targetHigh: Int? { todayPlan?.targetHigh ?? today?.targetHigh }
}

/// Numbers for the widget picker's preview, before the app has published anything.
enum CanvasSample {
    static func entry(at date: Date) -> CanvasEntry {
        let start = Int(Calendar.current.startOfDay(for: date).timeIntervalSince1970)
        let plan = DayPlan(day: WakeDay.key(for: date), dayStart: start, chargePercent: 76, zoneName: "Green", advice: nil,
                           sleepMin: 437, targetLow: 55, targetHigh: 75, sharpest: 630...780, dipMinute: 910,
                           coffeeByMinute: 820, napWindow: nil,
                           energy: [40, 55, 66, 72, 74, 70, 62, 55, 52, 58, 66, 72, 74, 70, 62, 52, 40, 30, 22],
                           bedtimeAt: start + 23 * 3_600 + 1_200, needMin: 520, alarmAt: start + 31 * 3_600,
                           alarmConfirmed: true, needBaseMin: 480, needDebtMin: 25, needEffortMin: 15)
        let heart: [Int?] = (0..<DayCanvas.slots).map { slot in
            let hour = Double(slot) / 4
            return Int(58 + 22 * max(0, sin((hour - 6) / 16 * .pi)) + (hour > 17.5 && hour < 18.2 ? 70 : 0))
        }
        let canvas = DayCanvas(day: plan.day, dayStart: start, heart: heart,
                               sleep: [.init(start: start - 2_400, end: start + 23_700, kind: "light"),
                                       .init(start: start + 5_400, end: start + 9_400, kind: "deep")],
                               workouts: [.init(start: start + 63_000, end: start + 65_200, kind: "run")],
                               stress: [nil, nil, nil, nil, nil, nil, nil, nil, nil, 1.6, nil, 2.4, nil, 1.8, nil, 2.6],
                               effort: 48, targetLow: 55, targetHigh: 75, heardAt: Int(date.timeIntervalSince1970) - 30,
                               recording: true, history: [])
        return CanvasEntry(date: date, plan: plan, canvas: canvas)
    }
}

/// Times and dates the way the widgets print them.
enum WidgetClock {
    static func date(_ epoch: Int) -> Date { Date(timeIntervalSince1970: TimeInterval(epoch)) }

    /// "10:20 PM"
    static func time(_ epoch: Int) -> String { date(epoch).formatted(date: .omitted, time: .shortened) }

    /// "3P", "12A": the forecast's column heads.
    static func shortHour(_ epoch: Int) -> String {
        let hour = Calendar.current.component(.hour, from: date(epoch))
        let twelve = hour % 12 == 0 ? 12 : hour % 12
        return "\(twelve)\(hour < 12 ? "A" : "P")"
    }

    /// "10 AM"
    static func hour(_ epoch: Int) -> String { date(epoch).formatted(.dateTime.hour()) }
}
