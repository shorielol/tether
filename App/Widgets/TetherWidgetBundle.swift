import SwiftUI
import TetherSnapshot
import WidgetKit

/// Tether's widgets: Now (lock screen and home), Tonight, Charge (ring, date line, orb), last night's sleep
/// and resting heart rate for under the clock, and the recording and workout Live Activities. The morning
/// numbers show once the phone has seen the night end, and dashes from 04:00 until the next night is scored.
@main
struct TetherWidgetBundle: WidgetBundle {
    var body: some Widget {
        NowWidget()
        TonightWidget()
        ChargeWidget()
        SleepWidget()
        RestingWidget()
        RecordingLiveActivity()
        WorkoutLiveActivity()
        ChargingLiveActivity()
        TetherCanvasWidgets().body
        StartWorkoutControl()
        BreatheControl()
        SyncStrapControl()
    }
}

// MARK: - Timeline

struct MorningProvider: TimelineProvider {
    static let sample = MorningSnapshot(wakeDay: WakeDay.key(for: .now), savedAt: 0, sleepMin: 377, rest: 81,
                                        charge: 76, baselineNights: 6, restingHR: 51)

    func placeholder(in context: Context) -> MorningEntry {
        MorningEntry(date: .now, snapshot: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (MorningEntry) -> Void) {
        let stored = SnapshotStore.shared()?.read()
        completion(MorningEntry(date: .now, snapshot: context.isPreview && stored == nil ? Self.sample : stored))
    }

    /// Now, then dashes at the next 04:00. The app reloads the timeline when it publishes a new morning.
    func getTimeline(in context: Context, completion: @escaping (Timeline<MorningEntry>) -> Void) {
        let now = Date()
        let stored = SnapshotStore.shared()?.read()
        let boundary = WakeDay.nextBoundary(after: now)
        let entries = [MorningEntry(date: now, snapshot: stored), MorningEntry(date: boundary, snapshot: stored)]
        completion(Timeline(entries: entries, policy: .after(boundary)))
    }
}

// MARK: - Widgets

struct ChargeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.charge", provider: MorningProvider()) { entry in
            ChargeWidgetBody(entry: entry).widgetURL(URL(string: "tether://today"))
        }
        .configurationDisplayName("Charge")
        .description("This morning's Charge, once you're up.")
        .supportedFamilies([.accessoryCircular, .accessoryInline, .systemSmall])
    }
}

private struct ChargeWidgetBody: View {
    let entry: MorningEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        ChargeFace(snapshot: entry.fresh, family: family)
            .containerBackground(for: .widget) {
                if family == .systemSmall {
                    AuroraWidgetBackground(tint: WidgetPalette.zone(WidgetPalette.zoneName(entry.fresh?.charge.map { Int($0.rounded()) })))
                }
            }
    }
}

struct SleepWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.sleep", provider: MorningProvider()) { entry in
            SleepFace(snapshot: entry.fresh)
                .containerBackground(for: .widget) {}
                .widgetURL(URL(string: "tether://sleep"))
        }
        .configurationDisplayName("Sleep")
        .description("How long you slept last night.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct RestingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.resting", provider: MorningProvider()) { entry in
            RestingFace(snapshot: entry.fresh)
                .containerBackground(for: .widget) {}
                .widgetURL(URL(string: "tether://health"))
        }
        .configurationDisplayName("Resting heart rate")
        .description("Last night's resting heart rate.")
        .supportedFamilies([.accessoryCircular])
    }
}

// MARK: - Previews

#Preview("Charge", as: .systemSmall) { ChargeWidget() } timeline: {
    MorningEntry(date: .now, snapshot: MorningProvider.sample)
}
#Preview("Charge ring", as: .accessoryCircular) { ChargeWidget() } timeline: {
    MorningEntry(date: .now, snapshot: MorningProvider.sample)
}
