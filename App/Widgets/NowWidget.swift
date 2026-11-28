import SwiftUI
import TetherSnapshot
import WidgetKit

/// One widget that changes with the day: Charge in the morning, the next thing on today's plan, bedtime for
/// the two hours before it, then the strap alarm. Its timeline holds an entry for every change, so it moves on
/// by itself; the app only reloads it when the plan changes.
struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.now", provider: NowProvider()) { entry in
            NowWidgetBody(entry: entry)
                .widgetURL(URL(string: entry.link))
        }
        .configurationDisplayName("Now")
        .description("Charge in the morning, your plan through the day, bedtime in the evening.")
        .supportedFamilies([.accessoryRectangular, .systemSmall, .systemMedium])
    }
}

private struct NowWidgetBody: View {
    let entry: NowEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        NowFace(entry: entry, family: family)
            .containerBackground(for: .widget) {
                if family != .accessoryRectangular {
                    AuroraWidgetBackground(tint: NowContent(entry: entry).tint == WidgetPalette.text
                                           ? WidgetPalette.zone(entry.zoneName) : NowContent(entry: entry).tint)
                }
            }
    }
}

/// Tonight: the bedtime, how long it buys, and how the last four nights went against the goal.
struct TonightWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.tonight", provider: NowProvider()) { entry in
            TonightFace(plan: entry.plan)
                .containerBackground(for: .widget) { AuroraWidgetBackground(tint: WidgetPalette.dusk, second: WidgetPalette.duskLight) }
                .widgetURL(URL(string: "tether://sleep"))
        }
        .configurationDisplayName("Tonight")
        .description("Your bedtime and how the last few nights went.")
        .supportedFamilies([.systemSmall])
    }
}

struct NowProvider: TimelineProvider {
    static let sample = DayPlan(day: WakeDay.key(for: .now), dayStart: Int(Calendar.current.startOfDay(for: .now).timeIntervalSince1970),
                                chargePercent: 76, zoneName: "Green", advice: "Ready for a harder day", sleepMin: 377,
                                targetLow: 55, targetHigh: 75, sharpest: 630...780, dipMinute: 910, coffeeByMinute: 820,
                                napWindow: nil, energy: [40, 55, 66, 72, 74, 70, 62, 55, 52, 58, 66, 72, 74, 70, 62, 52, 40, 30, 22],
                                bedtimeAt: Int(Calendar.current.startOfDay(for: .now).timeIntervalSince1970) + 23 * 3_600 + 1_200,
                                needMin: 490, alarmAt: nil, alarmConfirmed: false, recentBedtimes: [true, true, false, true])

    func placeholder(in context: Context) -> NowEntry { NowEntry(date: .now, plan: Self.sample, morning: nil) }

    func getSnapshot(in context: Context, completion: @escaping (NowEntry) -> Void) {
        let store = SnapshotStore.shared()
        let plan = store?.readPlan()
        completion(NowEntry(date: .now, plan: context.isPreview && plan == nil ? Self.sample : plan, morning: store?.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowEntry>) -> Void) {
        let store = SnapshotStore.shared()
        let plan = store?.readPlan(), morning = store?.read()
        let now = Date()
        let changes = NowView.changes(after: Int(now.timeIntervalSince1970), plan: plan).prefix(12)
            .map { Date(timeIntervalSince1970: TimeInterval($0)) }
        let boundary = WakeDay.nextBoundary(after: now)
        let dates = [now] + changes + (changes.contains(boundary) ? [] : [boundary])
        let entries = dates.sorted().map { NowEntry(date: $0, plan: plan, morning: morning) }
        completion(Timeline(entries: entries, policy: .after(entries.last?.date ?? boundary)))
    }
}

#Preview("Now", as: .systemMedium) { NowWidget() } timeline: {
    NowEntry(date: .now, plan: NowProvider.sample, morning: nil)
}
#Preview("Now", as: .accessoryRectangular) { NowWidget() } timeline: {
    NowEntry(date: .now, plan: NowProvider.sample, morning: nil)
}
#Preview("Tonight", as: .systemSmall) { TonightWidget() } timeline: {
    NowEntry(date: .now, plan: NowProvider.sample, morning: nil)
}
