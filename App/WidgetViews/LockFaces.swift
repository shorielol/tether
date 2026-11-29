import SwiftUI
import TetherSnapshot
import WidgetKit

/// Effort budget (lock screen, circular): a ring that fills with today's Effort up to the top of the target.
struct EffortBudgetFace: View {
    let entry: CanvasEntry

    var body: some View {
        let budget = EffortBudget(effort: entry.today?.effort, low: entry.targetLow, high: entry.targetHigh)
        let text = budget.ringText
        Gauge(value: budget.fraction) {
            Text("Effort")
        } currentValueLabel: {
            VStack(spacing: 0) {
                Text(text.top).font(.system(size: 19, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6)
                Text(text.bottom).font(.system(size: 7, weight: .heavy)).tracking(0.4)
            }
            .monospacedDigit()
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Effort: \(budget.note)")
    }
}

/// Bedtime countdown (lock screen, rectangular): the plan by day, a live countdown from two hours before,
/// a wind-down cue from one hour before, then "bed now" with what's left before the alarm.
struct BedtimeFace: View {
    let entry: CanvasEntry

    var body: some View {
        let plan = entry.todayPlan ?? entry.plan
        let cue = BedtimeCue.at(entry.now, plan: plan)
        VStack(alignment: .leading, spacing: 1) {
            Text(eyebrow(cue)).font(.system(size: 10, weight: .heavy)).tracking(0.6).lineLimit(1)
            headline(cue).font(.system(size: 19, weight: .heavy, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
            detail(cue, plan: plan).font(.system(size: 11)).opacity(0.85).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func eyebrow(_ cue: BedtimeCue) -> String {
        switch cue {
        case .windDown: "WIND DOWN"
        case .past: "PAST BEDTIME"
        default: "BEDTIME"
        }
    }

    @ViewBuilder private func headline(_ cue: BedtimeCue) -> some View {
        switch cue {
        case .none: Text("–")
        case .plan(let bed): Text(WidgetClock.date(bed), style: .time)
        case .countdown(let bed), .windDown(let bed):
            Text("Bed in ") + Text(timerInterval: entry.date...WidgetClock.date(bed), countsDown: true)
        case .past: Text("Bed now")
        }
    }

    private func detail(_ cue: BedtimeCue, plan: DayPlan?) -> Text {
        let alarm = plan?.alarmAt.map { "alarm \(WidgetClock.time($0))\(plan?.alarmConfirmed == true ? " ✓" : "")" }
        switch cue {
        case .none:
            return Text("Open Tether to plan tonight")
        case .plan, .countdown:
            let need = plan?.needMin.map { "for \(Durations.text($0))" }
            return Text([need, alarm].compactMap { $0 }.joined(separator: " · "))
        case .windDown:
            return Text(["screens off soon", alarm].compactMap { $0 }.joined(separator: " · "))
        case .past:
            if let left = BedtimeCue.sleepIfNow(entry.now, plan: plan) {
                return Text("\(Durations.text(left)) if you sleep now")
            }
            return Text(alarm ?? "sleep soon")
        }
    }
}

/// Sleep bank (lock screen, rectangular): tonight's need and what it's made of.
struct SleepBankFace: View {
    let entry: CanvasEntry

    var body: some View {
        let bank = SleepBank(plan: entry.todayPlan ?? entry.plan)
        VStack(alignment: .leading, spacing: 1) {
            Text("SLEEP BANK").font(.system(size: 10, weight: .heavy)).tracking(0.6)
            Text(bank.map { "Tonight \(Durations.text($0.totalMin))" } ?? "Tonight –")
                .font(.system(size: 18, weight: .heavy, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(bank.map { $0.parts.joined(separator: " · ") } ?? "Needs a few nights first")
                .font(.system(size: 11)).opacity(0.85).lineLimit(2).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// StandBy at night (small): the alarm big and quiet, and whether the strap is recording.
struct NightFace: View {
    let entry: CanvasEntry
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let plan = entry.todayPlan ?? entry.plan
        let status = NightStatus.at(entry.now, canvas: entry.canvas)
        let colour = renderingMode == .fullColor
        VStack(alignment: .leading, spacing: 2) {
            Text(plan?.alarmAt != nil ? "ALARM" : "BEDTIME").font(.system(size: 11, weight: .heavy)).tracking(1)
                .foregroundStyle(colour ? WidgetPalette.duskLight : .primary)
            Group {
                if let time = plan?.alarmAt ?? plan?.bedtimeAt {
                    Text(WidgetClock.date(time), style: .time)
                } else {
                    Text("–")
                }
            }
            .font(.system(size: 40, weight: .heavy, design: .rounded)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.5)
            if plan?.alarmConfirmed == true {
                Text("✓ on your strap").font(.system(size: 12, weight: .semibold)).opacity(0.85)
            }
            Spacer(minLength: 4)
            statusLine(status, colour: colour)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func statusLine(_ status: NightStatus, colour: Bool) -> some View {
        switch status {
        case .recording(let bpm):
            HStack(spacing: 5) {
                Circle().fill(colour ? WidgetPalette.ember : .primary).frame(width: 7, height: 7)
                Text(bpm.map { "Recording · \($0) bpm" } ?? "Recording")
            }
            .font(.system(size: 13, weight: .bold))
            .lineLimit(1).minimumScaleFactor(0.7)
        case .quietSince(let heard):
            Text("Strap quiet since \(WidgetClock.time(heard))").font(.system(size: 12, weight: .semibold))
                .foregroundStyle(colour ? WidgetPalette.ember : .primary)
        case .noStrap:
            Text("No strap linked").font(.system(size: 12, weight: .semibold)).opacity(0.8)
        }
    }
}
