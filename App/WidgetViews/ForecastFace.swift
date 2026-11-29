import SwiftUI
import TetherSnapshot
import WidgetKit

/// Body forecast: how alert you'll be each hour from now, laid out like the weather. The medium size shows
/// seven hours, the small one three.
struct ForecastFace: View {
    let entry: CanvasEntry
    let family: WidgetFamily

    static let amber = Color(red: 242 / 255, green: 184 / 255, blue: 75 / 255)

    var body: some View {
        let forecast = ForecastHours.make(plan: entry.todayPlan, now: entry.now, count: family == .systemMedium ? 7 : 3)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Eyebrow(text: "Body forecast", tint: Self.amber)
                    Text(headline(forecast.headline)).font(.system(size: family == .systemMedium ? 15 : 13, weight: .bold))
                        .foregroundStyle(WidgetPalette.text).lineLimit(2).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 6)
                if family == .systemMedium, let now = forecast.hours.first?.value {
                    Text("\(now)").font(.system(size: 28, weight: .heavy, design: .rounded)).monospacedDigit()
                        .foregroundStyle(WidgetPalette.text)
                }
            }
            Spacer(minLength: 6)
            if forecast.hours.isEmpty {
                Text("Open Tether to plan today").font(.footnote).foregroundStyle(WidgetPalette.sub)
            } else {
                HStack(spacing: 0) {
                    ForEach(Array(forecast.hours.enumerated()), id: \.element.at) { index, hour in
                        column(hour, first: index == 0).frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Body forecast. \(headline(forecast.headline))")
    }

    private func column(_ hour: ForecastHours.Hour, first: Bool) -> some View {
        VStack(spacing: 5) {
            Text(first ? "Now" : WidgetClock.shortHour(hour.at)).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(WidgetPalette.text.opacity(0.7))
            icon(hour.icon).font(.system(size: 18)).frame(height: 22)
            Text(hour.value.map(String.init) ?? "–").font(.system(size: 14, weight: .heavy, design: .rounded))
                .monospacedDigit().foregroundStyle(WidgetPalette.text)
        }
    }

    @ViewBuilder private func icon(_ icon: ForecastHours.Icon) -> some View {
        switch icon {
        case .sun: Image(systemName: "sun.max.fill").foregroundStyle(Self.amber)
        case .partly: Image(systemName: "cloud.sun.fill").symbolRenderingMode(.palette)
            .foregroundStyle(Color(white: 0.8), Self.amber)
        case .cloud: Image(systemName: "cloud.fill").foregroundStyle(Color(white: 0.6))
        case .moon: Image(systemName: "moon.fill").foregroundStyle(WidgetPalette.duskLight)
        }
    }

    private func headline(_ headline: ForecastHours.Headline) -> String {
        switch headline {
        case .ahead(let high, let highAt, let dipAt):
            let peak = highAt <= entry.now + 3_600 ? "Peak now, \(high)" : "High \(high) at \(WidgetClock.hour(highAt))"
            return dipAt.map { "\(peak) · dip \(WidgetClock.time($0))" } ?? peak
        case .windDown(let bed): return "Winding down · bed \(WidgetClock.time(bed))"
        case .night(let alarm): return alarm.map { "Night · alarm \(WidgetClock.time($0))" } ?? "Night"
        case .empty: return "No forecast yet"
        }
    }
}
