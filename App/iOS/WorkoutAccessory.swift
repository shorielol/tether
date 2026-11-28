import SwiftUI
import TetherCore

/// The bar above the tab bar. With no workout running it's a + menu (start an activity, the quick check
/// up, a breather); during one it's a live strip that opens the workout.
struct WorkoutAccessory: View {
    @Environment(AppModel.self) private var model
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let checkUp: () -> Void
    let breathe: () -> Void
    let ask: () -> Void

    var body: some View {
        if let live = model.workout.live {
            Button { model.workout.isShowing = true } label: { strip(live) }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the workout")
        } else {
            Menu {
                Section("Start activity") {
                    ForEach(Workout.Kind.allCases, id: \.self) { kind in
                        Button(kind.name, systemImage: kind.symbol) { model.workout.start(kind) }
                    }
                }
                Button("Quick check up", systemImage: "checklist", action: checkUp)
                Button("Breathe", systemImage: "wind", action: breathe)
                Button("Ask about your numbers", systemImage: "sparkles", action: ask)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(TetherBrand.ember)
                    Text("Start activity").font(.subheadline.weight(.semibold))
                    Spacer(minLength: 4)
                    if placement != .inline, let target {
                        Text("target \(target)").font(.caption).foregroundStyle(TetherBrand.sub).monospacedDigit()
                    }
                }
                .padding(.horizontal, 16)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private var target: String? {
        guard let low = model.dayPlan?.targetLow, let high = model.dayPlan?.targetHigh else { return nil }
        return "\(low)–\(high)"
    }

    private func strip(_ live: LiveWorkout) -> some View {
        HStack(spacing: 10) {
            HeartBeat(bpm: live.isPaused ? nil : live.currentBPM).foregroundStyle(TetherBrand.zone(live.currentZone ?? 0))
            Text(live.currentBPM.map(String.init) ?? "–").font(.subheadline.weight(.bold)).monospacedDigit()
                .contentTransition(.numericText())
            if placement != .inline {
                Text(TetherBrand.zoneNames[live.currentZone ?? 0]).font(.caption.weight(.semibold))
                    .foregroundStyle(TetherBrand.zone(live.currentZone ?? 0))
            }
            Spacer(minLength: 4)
            WorkoutClock(workout: live).font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .contentShape(.rect)
        .animation(Motion.quick, value: live.currentBPM)
    }
}

/// Elapsed time, ticking once a second, frozen while paused.
struct WorkoutClock: View {
    let workout: LiveWorkout

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(Self.format(workout.elapsed(at: Int(context.date.timeIntervalSince1970))))
                .monospacedDigit()
        }
    }

    static func format(_ seconds: Int) -> String {
        seconds >= 3_600 ? String(format: "%d:%02d:%02d", seconds / 3_600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

extension Workout.Kind {
    var symbol: String {
        switch self {
        case .run: "figure.run"
        case .walk: "figure.walk"
        case .strength: "dumbbell.fill"
        case .cycle: "figure.outdoor.cycle"
        case .ski: "figure.skiing.downhill"
        case .other: "figure.mixed.cardio"
        }
    }
}
