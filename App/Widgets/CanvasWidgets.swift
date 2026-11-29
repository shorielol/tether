import SwiftUI
import TetherSnapshot
import WidgetKit

/// The widgets that picture the day from the app's published canvas and plan: Day dial, Body forecast, Strap
/// tank, Aura and the companion on the home screen; Effort budget, Bedtime countdown and Sleep bank on the
/// lock screen; and the night view for StandBy.
struct TetherCanvasWidgets: WidgetBundle {
    var body: some Widget {
        DialWidget()
        ForecastWidget()
        TankWidget()
        AuraWidget()
        CompanionWidget()
        EffortBudgetWidget()
        BedtimeWidget()
        SleepBankWidget()
        NightWidget()
        BatteryWidget()
    }
}

// MARK: - Timeline

/// Entries every quarter hour for the next six hours, plus each bedtime change, so dials, forecasts and the
/// companion move on by themselves. The app reloads through `WidgetReloadGate` when the day itself changes.
struct CanvasProvider: TimelineProvider {
    enum Relevance { case day, evening }

    var relevance: Relevance = .day

    static let quarters = 24

    func placeholder(in context: Context) -> CanvasEntry { CanvasSample.entry(at: .now) }

    func getSnapshot(in context: Context, completion: @escaping (CanvasEntry) -> Void) {
        let store = SnapshotStore.shared()
        let plan = store?.readPlan(), canvas = store?.readCanvas()
        if context.isPreview, plan == nil || canvas == nil { return completion(CanvasSample.entry(at: .now)) }
        completion(entry(at: .now, plan: plan, canvas: canvas))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CanvasEntry>) -> Void) {
        let store = SnapshotStore.shared()
        let plan = store?.readPlan(), canvas = store?.readCanvas()
        let now = Int(Date().timeIntervalSince1970)
        let quarter = now / DayCanvas.slotSeconds * DayCanvas.slotSeconds
        let horizon = quarter + Self.quarters * DayCanvas.slotSeconds
        let quarters = (1...Self.quarters).map { quarter + $0 * DayCanvas.slotSeconds }
        let bedtime = BedtimeCue.changes(after: now, plan: plan).filter { $0 <= horizon }
        let times = Array(Set([now] + quarters + bedtime)).sorted()
        let entries = times.map { entry(at: Date(timeIntervalSince1970: TimeInterval($0)), plan: plan, canvas: canvas) }
        completion(Timeline(entries: entries, policy: .after(Date(timeIntervalSince1970: TimeInterval(horizon)))))
    }

    private func entry(at date: Date, plan: DayPlan?, canvas: DayCanvas?) -> CanvasEntry {
        CanvasEntry(date: date, plan: plan, canvas: canvas, relevance: score(at: Int(date.timeIntervalSince1970), plan: plan))
    }

    /// The Smart Stack brings the bedtime and night widgets forward in the evening and overnight.
    private func score(at now: Int, plan: DayPlan?) -> TimelineEntryRelevance? {
        guard relevance == .evening else { return nil }
        switch BedtimeCue.at(now, plan: plan) {
        case .countdown, .windDown: return TimelineEntryRelevance(score: 80)
        case .past: return TimelineEntryRelevance(score: 100)
        case .plan, .none: return TimelineEntryRelevance(score: 5)
        }
    }
}

// MARK: - Home screen

struct DialWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.dial", provider: CanvasProvider()) { entry in
            HomeBody(entry: entry, tint: WidgetPalette.zone(entry.todayPlan?.zoneName), link: "tether://today") { family in
                DialFace(entry: entry, family: family)
            }
        }
        .configurationDisplayName("Day dial")
        .description("Your whole day on a 24-hour face: sleep, your sharpest hours, workouts, stress and bedtime.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct ForecastWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.forecast", provider: CanvasProvider()) { entry in
            HomeBody(entry: entry, tint: ForecastFace.amber, link: "tether://today") { family in
                ForecastFace(entry: entry, family: family)
            }
        }
        .configurationDisplayName("Body forecast")
        .description("How alert you'll be each hour, like the weather.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TankWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.tank", provider: CanvasProvider()) { entry in
            HomeBody(entry: entry, tint: WidgetPalette.ember, link: "tether://today") { family in
                TankFace(entry: entry, family: family)
            }
        }
        .configurationDisplayName("Strap tank")
        .description("Today's Effort filling the strap, with your target marked.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct AuraWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.aura", provider: CanvasProvider()) { entry in
            AuraBody(entry: entry).widgetURL(URL(string: "tether://today"))
        }
        .configurationDisplayName("Aura")
        .description("Today drawn from your heart rate, stress and Charge. No two days look alike.")
        .supportedFamilies([.systemSmall, .systemLarge])
        .contentMarginsDisabled()
    }
}

private struct AuraBody: View {
    let entry: CanvasEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        AuraFace(entry: entry, family: family).containerBackground(WidgetPalette.ink, for: .widget)
    }
}

struct CompanionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.companion", provider: CanvasProvider()) { entry in
            CompanionFace(entry: entry)
                .containerBackground(for: .widget) { WidgetPalette.ink }
                .widgetURL(URL(string: "tether://today"))
        }
        .configurationDisplayName("Tether")
        .description("Your strap as a little companion whose mood follows your day.")
        .supportedFamilies([.systemSmall])
    }
}

/// A home-screen face on the Aurora backdrop.
private struct HomeBody<Face: View>: View {
    let entry: CanvasEntry
    let tint: Color
    let link: String
    @ViewBuilder let face: (WidgetFamily) -> Face
    @Environment(\.widgetFamily) private var family

    var body: some View {
        face(family)
            .containerBackground(for: .widget) { AuroraWidgetBackground(tint: tint) }
            .widgetURL(URL(string: link))
    }
}

struct BatteryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.battery", provider: CanvasProvider()) { entry in
            HomeBody(entry: entry, tint: BatteryFace.green, link: entry.canvas?.charging == true ? "tether://charging" : "tether://strap") { _ in
                BatteryFace(entry: entry)
            }
        }
        .configurationDisplayName("Strap battery")
        .description("Your strap's charge, and when it'll be full while it's on the charger.")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: - Lock screen and StandBy

struct EffortBudgetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.effortBudget", provider: CanvasProvider()) { entry in
            EffortBudgetFace(entry: entry)
                .containerBackground(for: .widget) { AccessoryWidgetBackground() }
                .widgetURL(URL(string: "tether://today"))
        }
        .configurationDisplayName("Effort budget")
        .description("How much Effort is left to reach today's target.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct BedtimeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.bedtime", provider: CanvasProvider(relevance: .evening)) { entry in
            BedtimeFace(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
                .widgetURL(URL(string: "tether://sleep"))
        }
        .configurationDisplayName("Bedtime countdown")
        .description("Tonight's bedtime, then a live countdown and a wind-down cue.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct SleepBankWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.sleepBank", provider: CanvasProvider(relevance: .evening)) { entry in
            SleepBankFace(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
                .widgetURL(URL(string: "tether://sleep"))
        }
        .configurationDisplayName("Sleep bank")
        .description("Tonight's sleep need and what it's made of.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct NightWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tether.night", provider: CanvasProvider(relevance: .evening)) { entry in
            NightFace(entry: entry)
                .containerBackground(for: .widget) { Color.black }
                .widgetURL(URL(string: "tether://sleep"))
        }
        .configurationDisplayName("Night")
        .description("For StandBy: your alarm, big and quiet, and whether the strap is recording.")
        .supportedFamilies([.systemSmall])
    }
}

#Preview("Dial", as: .systemMedium) { DialWidget() } timeline: { CanvasSample.entry(at: .now) }
#Preview("Aura", as: .systemLarge) { AuraWidget() } timeline: { CanvasSample.entry(at: .now) }
