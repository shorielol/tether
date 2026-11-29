import ActivityKit
import SwiftUI
import TetherSnapshot
import WidgetKit

/// The strap on its charger, on the lock screen and in the Dynamic Island: a small battery that fills,
/// "58% charging" and when it'll be full.
struct ChargingLiveActivity: Widget {
    static let green = Color(red: 127 / 255, green: 214 / 255, blue: 168 / 255)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ChargingAttributes.self) { context in
            HStack(spacing: 14) {
                StrapBatteryGlyph(fraction: context.state.fraction).frame(width: 46, height: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.headline).font(.headline).monospacedDigit()
                    Self.fullLine(context.state).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(16)
            .activityBackgroundTint(WidgetPalette.ink)
            .activitySystemActionForegroundColor(WidgetPalette.text)
            .foregroundStyle(WidgetPalette.text)
            .widgetURL(URL(string: "tether://charging"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    StrapBatteryGlyph(fraction: context.state.fraction).frame(width: 44, height: 23).padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(context.state.headline).font(.headline).monospacedDigit()
                        Self.fullLine(context.state).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: "bolt.fill").foregroundStyle(Self.green)
            } compactTrailing: {
                Text(context.state.percent.map { "\($0)%" } ?? "–").monospacedDigit().foregroundStyle(Self.green)
            } minimal: {
                Image(systemName: "bolt.fill").foregroundStyle(Self.green)
            }
            .widgetURL(URL(string: "tether://charging"))
            .keylineTint(Self.green)
        }
    }

    static func fullLine(_ status: ChargingStatus) -> Text {
        if status.isFull { return Text("Back on your wrist when you're ready") }
        guard let full = status.fullAt else { return Text("Strap on its charger") }
        return Text("Full around ") + Text(full, style: .time)
    }
}

/// A battery outline with the charge as a green fill.
struct StrapBatteryGlyph: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width - 4, h = geo.size.height
            HStack(spacing: 1.5) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: h * 0.3).strokeBorder(Color.white.opacity(0.55), lineWidth: 1.6)
                    RoundedRectangle(cornerRadius: h * 0.2).fill(ChargingLiveActivity.green)
                        .frame(width: max(0, (w - 6) * fraction))
                        .padding(3)
                }
                .frame(width: w)
                RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.55)).frame(width: 2.5, height: h * 0.4)
            }
        }
        .accessibilityHidden(true)
    }
}
