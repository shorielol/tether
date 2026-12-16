import ActivityKit
import SwiftUI
import TetherSnapshot
import WidgetKit

/// A workout in progress on the lock screen and in the Dynamic Island: heart rate, zone, clock, and
/// today's Effort against its target. Opens the workout screen.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { context in
            WorkoutBanner(kind: context.attributes.kind, status: context.state)
                .activityBackgroundTint(WorkoutPalette.card.opacity(0.92))
                .activitySystemActionForegroundColor(WorkoutPalette.text)
                .widgetURL(URL(string: "tether://workout"))
        } dynamicIsland: { context in
            let status = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.kind, systemImage: "figure.run")
                        .font(.subheadline.weight(.semibold)).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    WorkoutClock(status: status).font(.subheadline.weight(.semibold)).padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if status.isRoute {
                        HStack(alignment: .firstTextBaseline) {
                            RouteStat(value: status.distanceText, unit: "km").font(.system(size: 34, weight: .bold, design: .rounded))
                            Spacer()
                            RouteStat(value: status.paceText, unit: "/km").font(.system(size: 22, weight: .semibold, design: .rounded))
                            Spacer()
                            WorkoutBPM(bpm: status.bpm, zone: status.zone).font(.system(size: 22, weight: .semibold))
                        }
                        .padding(.horizontal, 4)
                    } else {
                    HStack(alignment: .firstTextBaseline) {
                        WorkoutBPM(bpm: status.bpm, zone: status.zone).font(.system(size: 34, weight: .bold))
                        Spacer()
                        Text(WorkoutStatus.zoneLabel(status.zone)).font(.subheadline.weight(.semibold))
                            .foregroundStyle(WorkoutPalette.zone(status.zone))
                    }
                    .padding(.horizontal, 4)
                    }
                }
            } compactLeading: {
                if status.isRoute {
                    RouteStat(value: status.distanceText, unit: "km").font(.caption.weight(.semibold))
                } else {
                    WorkoutBPM(bpm: status.bpm, zone: status.zone).font(.caption.weight(.semibold))
                }
            } compactTrailing: {
                if status.isRoute {
                    Text(status.paceText).font(.caption.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(WorkoutPalette.ember).frame(maxWidth: 52)
                } else {
                    WorkoutClock(status: status).font(.caption.weight(.semibold)).frame(maxWidth: 52)
                }
            } minimal: {
                Image(systemName: "heart.fill").foregroundStyle(WorkoutPalette.zone(status.zone))
            }
            .keylineTint(WorkoutPalette.ember)
            .widgetURL(URL(string: "tether://workout"))
        }
    }
}

private struct WorkoutBanner: View {
    let kind: String
    let status: WorkoutStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(kind).font(.subheadline.weight(.semibold))
                    + Text(" · ").foregroundStyle(WorkoutPalette.sub)
                    + Text(status.pausedFor == nil ? "" : "Paused · ").foregroundStyle(WorkoutPalette.sub)
                WorkoutClock(status: status).font(.subheadline.weight(.semibold))
                Spacer()
                Text(WorkoutStatus.zoneLabel(status.zone)).font(.subheadline.weight(.semibold))
                    .foregroundStyle(WorkoutPalette.zone(status.zone))
            }
            if status.isRoute {
                HStack(alignment: .firstTextBaseline) {
                    RouteStat(value: status.distanceText, unit: "km").font(.system(size: 40, weight: .heavy, design: .rounded))
                    Spacer()
                    RouteStat(value: status.paceText, unit: "/km").font(.system(size: 24, weight: .bold, design: .rounded))
                    Spacer()
                    WorkoutBPM(bpm: status.bpm, zone: status.zone).font(.system(size: 24, weight: .bold))
                }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    WorkoutBPM(bpm: status.bpm, zone: status.zone).font(.system(size: 36, weight: .bold))
                    Text("bpm").font(.subheadline).foregroundStyle(WorkoutPalette.sub)
                    Spacer()
                    Text("Effort " + (status.effort.map { String(format: "%.1f", $0) } ?? "–"))
                        .font(.headline).monospacedDigit()
                }
            }
            EffortTrack(status: status)
        }
        .padding(16)
        .foregroundStyle(WorkoutPalette.text)
    }
}

/// Today's Effort on a 0–100 track, the target band outlined.
private struct EffortTrack: View {
    let status: WorkoutStatus

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                if let low = status.targetLow, let high = status.targetHigh {
                    Capsule().strokeBorder(WorkoutPalette.green.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                        .frame(width: geo.size.width * Double(high - low) / 100)
                        .offset(x: geo.size.width * Double(low) / 100)
                }
                Capsule().fill(LinearGradient(colors: [WorkoutPalette.dusk, WorkoutPalette.ember], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(geo.size.width * status.effortFraction, 8))
            }
        }
        .frame(height: 8)
    }
}

private struct WorkoutBPM: View {
    let bpm: Int?
    let zone: Int?

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "heart.fill").font(.caption).foregroundStyle(WorkoutPalette.zone(zone))
            Text(bpm.map(String.init) ?? "–").monospacedDigit().foregroundStyle(WorkoutPalette.zone(zone))
        }
    }
}

/// A number with its unit in smaller, dimmer type: "4.82 km", "5:37 /km".
private struct RouteStat: View {
    let value: String
    let unit: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).monospacedDigit()
            Text(unit).font(.caption.weight(.semibold)).foregroundStyle(WorkoutPalette.sub)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Counts on its own while running; frozen while paused.
private struct WorkoutClock: View {
    let status: WorkoutStatus

    var body: some View {
        if let paused = status.pausedFor {
            Text(String(format: "%d:%02d", paused / 60, paused % 60)).monospacedDigit()
        } else {
            Text(timerInterval: status.clockStart...Date.distantFuture, countsDown: false).monospacedDigit()
        }
    }
}

enum WorkoutPalette {
    static let text = Color(red: 242 / 255, green: 244 / 255, blue: 247 / 255)
    static let sub = Color(red: 163 / 255, green: 169 / 255, blue: 181 / 255)
    static let ember = Color(red: 1, green: 138 / 255, blue: 76 / 255)
    static let dusk = Color(red: 140 / 255, green: 155 / 255, blue: 1)
    static let green = Color(red: 127 / 255, green: 214 / 255, blue: 168 / 255)
    static let card = Color(red: 20 / 255, green: 23 / 255, blue: 32 / 255)

    /// The app's zone colours: cool and calm up to warm and hot.
    static func zone(_ zone: Int?) -> Color {
        switch zone ?? 0 {
        case 1: dusk
        case 2: Color(red: 187 / 255, green: 188 / 255, blue: 231 / 255)
        case 3: Color(red: 233 / 255, green: 225 / 255, blue: 207 / 255)
        case 4: Color(red: 244 / 255, green: 180 / 255, blue: 140 / 255)
        case 5: ember
        default: text
        }
    }
}

#Preview("Banner", as: .content, using: WorkoutAttributes(kind: "Run")) {
    WorkoutLiveActivity()
} contentStates: {
    WorkoutStatus(bpm: 158, zone: 4, effort: 61.3, targetLow: 55, targetHigh: 75,
                  startedAt: .now.addingTimeInterval(-1_421), pausedSeconds: 0, pausedFor: nil)
    WorkoutStatus(bpm: 148, zone: 3, effort: 52.0, targetLow: 55, targetHigh: 75,
                  startedAt: .now.addingTimeInterval(-1_626), pausedSeconds: 0, pausedFor: nil, metres: 4_823, paceSeconds: 337)
}
