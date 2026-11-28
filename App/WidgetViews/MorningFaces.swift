import SwiftUI
import TetherSnapshot
import WidgetKit

struct MorningEntry: TimelineEntry {
    let date: Date
    let snapshot: MorningSnapshot?

    /// The snapshot only while it belongs to this wake day; yesterday's numbers never show as today's.
    var fresh: MorningSnapshot? {
        guard let snapshot, snapshot.isFresh(at: date) else { return nil }
        return snapshot
    }
}

private let dash = "–"

/// Charge: a ring for under the clock, a line in the date row, or the orb on the home screen.
struct ChargeFace: View {
    let snapshot: MorningSnapshot?
    let family: WidgetFamily

    private var charge: Int? { snapshot?.charge.map { Int($0.rounded()) } }
    private var zone: String? { WidgetPalette.zoneName(charge) }

    var body: some View {
        switch family {
        case .accessoryInline: inline
        case .systemSmall: orb
        default: circular
        }
    }

    private var circular: some View {
        Gauge(value: gaugeValue) {
            Image(systemName: "bolt.fill")
        } currentValueLabel: {
            VStack(spacing: -1) {
                Text(centre).font(.system(size: learning ? 13 : 19, weight: .bold, design: .rounded)).monospacedDigit()
                Text("Charge").font(.system(size: 7, weight: .heavy)).textCase(.uppercase)
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
        .accessibilityLabel(accessibility)
    }

    private var inline: some View {
        Label(charge.map { "Charge \($0)% · \(zone?.lowercased() ?? "")" } ?? "Charge after you wake", systemImage: "bolt.fill")
    }

    private var orb: some View {
        let tint = WidgetPalette.zone(zone)
        return ZStack {
            Circle().fill(Color.white.opacity(0.06)).overlay(Circle().strokeBorder(Color.white.opacity(0.16)))
                .padding(4)
            Circle().inset(by: 14).stroke(WidgetPalette.track, lineWidth: 9)
            Circle().inset(by: 14).trim(from: 0, to: gaugeValue)
                .stroke(tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(centre).font(.system(size: learning ? 24 : 36, weight: .bold, design: .rounded)).monospacedDigit()
                    if charge != nil { Text("%").font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(WidgetPalette.sub) }
                }
                .foregroundStyle(WidgetPalette.text)
                Eyebrow(text: charge == nil ? (learning ? "learning" : "after you wake") : "Charge", tint: tint)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
    }

    private var learning: Bool { charge == nil && snapshot != nil }

    private var gaugeValue: Double {
        if let charge { return Double(charge) / 100 }
        return snapshot?.chargeProgress ?? 0
    }

    private var centre: String {
        if let charge { return "\(charge)" }
        guard let snapshot else { return dash }
        let needed = MorningSnapshot.chargeNightsNeeded
        return "\(min(snapshot.baselineNights, needed))/\(needed)"
    }

    private var accessibility: String {
        if let charge, let zone { return "Charge \(charge) percent, \(zone)" }
        return learning ? "Charge is learning" : "Charge shows after you wake"
    }
}

/// Last night's sleep for under the clock: a moon and the hours.
struct SleepFace: View {
    let snapshot: MorningSnapshot?

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: "moon.fill").font(.system(size: 11, weight: .semibold)).widgetAccentable()
                Text(snapshot?.sleepMin.map(Self.clock) ?? dash).font(.system(size: 16, weight: .bold, design: .rounded))
                    .monospacedDigit().minimumScaleFactor(0.7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(snapshot?.sleepMin.map { "Slept \(Self.clock($0))" } ?? "No night yet")
    }

    static func clock(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Last night's resting heart rate for under the clock.
struct RestingFace: View {
    let snapshot: MorningSnapshot?

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: "heart.fill").font(.system(size: 10, weight: .semibold)).widgetAccentable()
                Text(snapshot?.restingHR.map(String.init) ?? dash).font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("RHR").font(.system(size: 7, weight: .heavy))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(snapshot?.restingHR.map { "Resting heart rate \($0)" } ?? "No resting heart rate yet")
    }
}
