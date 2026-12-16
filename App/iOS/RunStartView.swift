import SwiftUI
import TetherCore

/// Before a run, walk, hike or ride: the map finds you, two checks say whether GPS and the strap are
/// ready, and Start counts down 3, 2, 1. Starting before GPS is ready is allowed and says so.
struct RunStartView: View {
    @Environment(AppModel.self) private var model
    let kind: Workout.Kind

    @State private var count: Int?

    private var signal: LocationRecorder.Signal { model.workout.location.signal }
    private var gpsReady: Bool { if case .good = signal { true } else { false } }
    private var bpm: Int? { model.liveHeartRate }

    var body: some View {
        ZStack(alignment: .bottom) {
            RouteMap(runs: [], follows: true).ignoresSafeArea()
            panel.padding(12)
            if let count { countdown(count) }
        }
        .overlay(alignment: .top) { topBar }
        .sensoryFeedback(.impact(weight: .heavy), trigger: count)
    }

    private var topBar: some View {
        HStack {
            Button { model.workout.cancelPending() } label: {
                Image(systemName: "chevron.left").font(.body.weight(.semibold)).frame(width: 44, height: 44)
                    .background(TetherBrand.ink.opacity(0.94), in: .circle)
            }
            .accessibilityLabel("Back")
            Spacer()
            Text(kind.name).font(.caption.weight(.bold)).textCase(.uppercase).tracking(1.4)
                .foregroundStyle(TetherBrand.bone)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(TetherBrand.ink.opacity(0.94), in: .capsule)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Ready when you are").font(.title2.weight(.bold))
                if let low = model.dayPlan?.targetLow, let high = model.dayPlan?.targetHigh {
                    Text("Today's target is Effort \(low)–\(high).").font(.subheadline).foregroundStyle(TetherBrand.sub)
                }
            }
            HStack(spacing: 10) {
                ReadyChip(title: gpsTitle, detail: gpsDetail, symbol: "location.fill", ready: gpsReady)
                ReadyChip(title: bpm == nil ? "No strap" : "Strap linked",
                          detail: bpm.map { "\($0) bpm" } ?? "Pace only", symbol: "heart.fill", ready: bpm != nil)
            }
            PrimaryButton(gpsReady ? "Start \(kind.name.lowercased())" : "Start anyway") { countDown() }
                .disabled(count != nil || signal == .denied)
            if !gpsReady, signal != .denied {
                Text("Distance starts at the first good GPS fix.")
                    .font(.footnote).foregroundStyle(TetherBrand.sub).frame(maxWidth: .infinity)
            }
        }
        .padding(18)
        .background(TetherBrand.ink.opacity(0.88), in: .rect(cornerRadius: 32))
        .overlay(RoundedRectangle(cornerRadius: 32).strokeBorder(TetherBrand.cardStroke))
    }

    private var gpsTitle: String {
        switch signal {
        case .good: "GPS ready"
        case .weak: "GPS weak"
        case .denied: "Location off"
        case .off, .searching: "Finding GPS"
        }
    }

    private var gpsDetail: String {
        switch signal {
        case .good(let metres), .weak(let metres): "±\(Int(metres)) m"
        case .denied: "Allow it in Settings"
        case .off, .searching: "Stay outside"
        }
    }

    private func countdown(_ value: Int) -> some View {
        ZStack {
            TetherBrand.ink.opacity(0.85).ignoresSafeArea()
            Text("\(value)")
                .font(.system(size: 160, weight: .heavy, design: .rounded))
                .foregroundStyle(value == 1 ? TetherBrand.ember : TetherBrand.text)
                .contentTransition(.numericText(countsDown: true))
        }
        .accessibilityLabel("Starting in \(value)")
    }

    private func countDown() {
        Task {
            for value in [3, 2, 1] {
                withAnimation(Motion.quick) { count = value }
                try? await Task.sleep(for: .seconds(1))
            }
            count = nil
            model.workout.start(kind)
        }
    }
}

private struct ReadyChip: View {
    let title: String
    let detail: String
    let symbol: String
    let ready: Bool

    var body: some View {
        let tint = ready ? TetherBrand.good : TetherBrand.headsUp
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.caption).foregroundStyle(TetherBrand.sub).monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(tint.opacity(0.1), in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(tint.opacity(0.35)))
        .accessibilityElement(children: .combine)
    }
}
