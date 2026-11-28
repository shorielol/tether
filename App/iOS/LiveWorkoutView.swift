import SwiftUI
import TetherCore

/// The workout screen: a running workout's dial, or the summary once it ends.
struct LiveWorkoutScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let summary = model.workout.summary {
                WorkoutSummaryView(summary: summary)
            } else if let live = model.workout.live {
                LiveWorkoutView(live: live)
            } else {
                Color.clear.onAppear { model.workout.close() }
            }
        }
        .background(TetherBrand.ink)
        .foregroundStyle(TetherBrand.text)
        .motionGate()
    }
}

/// The chosen design: the zone dial with the marker at your heart rate and today's Effort round the
/// outside, four numbers, one line of coaching, time in zones, and slide to end.
private struct LiveWorkoutView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.calmMotion) private var calm
    let live: LiveWorkout

    private var zone: Int { live.currentZone ?? 0 }
    private var target: ClosedRange<Double>? {
        guard let low = model.dayPlan?.targetLow, let high = model.dayPlan?.targetHigh else { return nil }
        return Double(low)...Double(high)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 8)
            ZoneDial(bpm: live.isPaused ? nil : live.currentBPM, maxHR: live.maxHR, effort: model.today?.effort, target: target)
            Spacer(minLength: 8)
            stats
            Text(LiveWorkout.coachLine(effort: model.today?.effort, target: target))
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(TetherBrand.good.opacity(0.1), in: .rect(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(TetherBrand.good.opacity(0.25)))
                .padding(.top, 14)
            ZoneStrip(seconds: live.zoneSeconds).padding(.top, 16)
            Spacer(minLength: 16)
            SlideToEnd(label: "Slide to end \(live.kind.name.lowercased())") {
                Task { await model.workout.end() }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .background {
            Circle().fill(TetherBrand.zone(zone).opacity(0.35))
                .frame(width: 420, height: 420).blur(radius: 80).offset(y: -120)
                .animation(calm ? nil : .easeInOut(duration: 1.2), value: zone)
                .ignoresSafeArea()
        }
        .haptic(.impact(weight: .medium), trigger: zone)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 0) {
                Text(live.kind.name + (live.isPaused ? " · paused" : ""))
                    .font(.caption.weight(.bold)).textCase(.uppercase).tracking(1.4)
                    .foregroundStyle(TetherBrand.zone(max(zone, 3)))
                WorkoutClock(workout: live).font(.system(size: 30, weight: .bold))
            }
            Spacer()
            Button { model.workout.isShowing = false } label: {
                Image(systemName: "chevron.down").font(.body.weight(.semibold)).frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.1), in: .circle)
            }
            .accessibilityLabel("Hide, keep recording")
            Button { model.workout.togglePause() } label: {
                Image(systemName: live.isPaused ? "play.fill" : "pause.fill").font(.body).frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.1), in: .circle)
            }
            .accessibilityLabel(live.isPaused ? "Resume" : "Pause")
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
    }

    private var stats: some View {
        let steps = live.stepsTaken(now: model.steps?.total)
        return HStack(spacing: 0) {
            stat(model.today?.effort.map { String(format: "%.1f", $0) } ?? "–", "Effort today")
            divider
            stat(live.effortAdded(now: model.today?.effort).map { String(format: "+%.1f", $0) } ?? "–", "this \(live.kind.name.lowercased())",
                 tint: TetherBrand.zone(4))
            divider
            stat(steps.map { $0.formatted() } ?? "–", "steps")
            divider
            stat(live.averageBPM.map(String.init) ?? "–", "avg bpm")
        }
    }

    private var divider: some View { Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1, height: 34) }

    private func stat(_ value: String, _ label: String, tint: Color = TetherBrand.text) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText())
            Text(label).font(.caption2).foregroundStyle(TetherBrand.sub)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Five zone arcs round 270°, a marker that swings to the heart rate, and today's Effort on the outer arc
/// with the target band in green.
struct ZoneDial: View {
    let bpm: Int?
    let maxHR: Int
    let effort: Double?
    let target: ClosedRange<Double>?
    @Environment(\.calmMotion) private var calm

    static let size: CGFloat = 320
    private static let sweep = 0.75
    private static let inset: CGFloat = 30
    /// Trim starts at 3 o'clock; turning by 135° starts the dial at about 7:30.
    private static let turn = Angle.degrees(135)

    private var bounds: [(zone: Int, low: Double, high: Double)] { ZoneBounds.make(maxHR: maxHR) }
    private var low: Double { (bounds.first?.low ?? 100) - 10 }
    private var high: Double { Double(maxHR) + 5 }

    private func fraction(_ value: Double) -> Double { min(max((value - low) / (high - low), 0), 1) }

    var body: some View {
        let zone = bpm.map { TodayAnalytics.zone(bpm: $0, maxHR: maxHR) } ?? 0
        ZStack {
            effortArc
            ForEach(bounds, id: \.zone) { band in
                Circle().inset(by: Self.inset)
                    .trim(from: fraction(band.low) * Self.sweep + 0.004, to: fraction(band.high) * Self.sweep - 0.004)
                    .stroke(TetherBrand.zone(band.zone), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(Self.turn)
                    .opacity(band.zone == zone || bpm == nil ? 1 : 0.55)
                Text("Z\(band.zone)").font(.caption2.weight(.bold)).foregroundStyle(TetherBrand.zone(band.zone).opacity(0.8))
                    .offset(y: -(Self.size / 2 - Self.inset - 28))
                    .rotationEffect(.degrees(-135 + fraction((band.low + band.high) / 2) * 270))
            }
            marker(zone)
            VStack(spacing: 2) {
                Text(bpm.map(String.init) ?? "–")
                    .font(.system(size: 78, weight: .heavy, design: .rounded)).monospacedDigit()
                    .contentTransition(.numericText(value: Double(bpm ?? 0)))
                Text("bpm").font(.subheadline).foregroundStyle(TetherBrand.sub)
                Text(zone == 0 ? "Warming up" : "Zone \(zone) · \(TetherBrand.zoneNames[zone])")
                    .font(.footnote.weight(.bold)).textCase(.uppercase).tracking(1)
                    .foregroundStyle(TetherBrand.zone(max(zone, 1)))
                    .padding(.top, 6)
            }
            .animation(calm ? nil : Motion.reveal, value: bpm)
        }
        .frame(width: Self.size, height: Self.size)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bpm.map { "Heart rate \($0), " + (zone == 0 ? "below zone 1" : "zone \(zone)") } ?? "No heart rate")
    }

    private var effortArc: some View {
        ZStack {
            Circle().trim(from: 0, to: Self.sweep).stroke(Color.white.opacity(0.1), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            if let target {
                Circle().trim(from: target.lowerBound / 100 * Self.sweep, to: target.upperBound / 100 * Self.sweep)
                    .stroke(TetherBrand.good.opacity(0.45), style: StrokeStyle(lineWidth: 9, lineCap: .round))
            }
            Circle().trim(from: 0, to: min(max((effort ?? 0) / 100, 0), 1) * Self.sweep)
                .stroke(TetherBrand.text.opacity(0.6), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        .rotationEffect(Self.turn)
        .padding(4)
    }

    /// A white bead at the heart rate, swinging there with a little overshoot.
    private func marker(_ zone: Int) -> some View {
        let angle = -135 + fraction(Double(bpm ?? Int(low))) * 270
        return Circle().fill(TetherBrand.text)
            .frame(width: 18, height: 18)
            .overlay(Circle().stroke(TetherBrand.ink, lineWidth: 4))
            .shadow(color: TetherBrand.zone(max(zone, 1)), radius: 9)
            .offset(y: -(Self.size / 2 - Self.inset))
            .rotationEffect(.degrees(angle))
            .opacity(bpm == nil ? 0 : 1)
            .animation(calm ? nil : .spring(duration: 0.8, bounce: 0.35), value: angle)
    }
}

/// Where each zone starts and stops for a max heart rate, found from the same zone function as the app.
enum ZoneBounds {
    static func make(maxHR: Int) -> [(zone: Int, low: Double, high: Double)] {
        var result: [(zone: Int, low: Double, high: Double)] = []
        var current: (zone: Int, low: Int)?
        let top = maxHR + 5
        for bpm in 60...top {
            let zone = TodayAnalytics.zone(bpm: bpm, maxHR: maxHR)
            guard zone != current?.zone else { continue }
            if let current, current.zone > 0 { result.append((current.zone, Double(current.low), Double(bpm))) }
            current = (zone, bpm)
        }
        if let current, current.zone > 0 { result.append((current.zone, Double(current.low), Double(top))) }
        return result
    }
}

/// Time in each zone as one thin bar, with the minutes underneath.
struct ZoneStrip: View {
    let seconds: [Int]

    var body: some View {
        let zones = (1...5).filter { seconds.indices.contains($0) && seconds[$0] > 0 }
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                HStack(spacing: 3) {
                    if zones.isEmpty {
                        Capsule().fill(TetherBrand.track)
                    }
                    ForEach(zones, id: \.self) { zone in
                        Capsule().fill(TetherBrand.zone(zone))
                            .frame(width: max((geo.size.width - CGFloat(zones.count - 1) * 3) * share(zone), 4))
                    }
                }
            }
            .frame(height: 8)
            HStack {
                Text("Time in zones")
                Spacer()
                Text(top.map { "Z\($0) \(max(seconds[$0] / 60, 1)) m" }.joined(separator: " · ")).monospacedDigit()
            }
            .font(.caption).foregroundStyle(TetherBrand.sub)
        }
        .accessibilityElement(children: .combine)
    }

    private var total: Int { (1...5).reduce(0) { $0 + (seconds.indices.contains($1) ? seconds[$1] : 0) } }
    private func share(_ zone: Int) -> Double { total == 0 ? 0 : Double(seconds[zone]) / Double(total) }
    /// The three zones with the most time, most first.
    private var top: [Int] { (1...5).filter { seconds[$0] >= 30 }.sorted { seconds[$0] > seconds[$1] }.prefix(3).map { $0 } }
}

/// Drag the knob to the end to finish, so a pocket tap can't. VoiceOver gets a plain action.
struct SlideToEnd: View {
    let label: String
    let action: () -> Void
    @State private var drag: CGFloat = 0
    @State private var done = false

    var body: some View {
        GeometryReader { geo in
            let travel = geo.size.width - 64
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.07)).overlay(Capsule().strokeBorder(Color.white.opacity(0.1)))
                Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(TetherBrand.sub)
                    .frame(maxWidth: .infinity).padding(.leading, 40)
                    .opacity(travel > 0 ? 1 - Double(drag / travel) : 1)
                Circle().fill(TetherBrand.ember).frame(width: 52, height: 52)
                    .overlay(Image(systemName: "chevron.right").font(.body.weight(.bold)).foregroundStyle(TetherBrand.onEmber))
                    .padding(6)
                    .offset(x: drag)
                    .gesture(DragGesture()
                        .onChanged { value in if !done { drag = min(max(0, value.translation.width), travel) } }
                        .onEnded { _ in
                            if drag > travel * 0.85 {
                                done = true
                                withAnimation(.snappy) { drag = travel }
                                action()
                            } else {
                                withAnimation(.spring(duration: 0.5, bounce: 0.4)) { drag = 0 }
                            }
                        })
            }
        }
        .frame(height: 64)
        .haptic(.success, trigger: done)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}

/// After the slide: what the workout came to.
private struct WorkoutSummaryView: View {
    @Environment(AppModel.self) private var model
    let summary: WorkoutSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(summary.kind.name) · \(summary.saved ? "saved" : "too short to save")")
                    .font(.caption.weight(.bold)).textCase(.uppercase).tracking(1.4)
                    .foregroundStyle(summary.saved ? TetherBrand.zone(4) : TetherBrand.sub)
                Text(summary.saved ? "Nice work" : "Under a minute").font(.largeTitle.weight(.bold))
            }
            .padding(.top, 24)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), spacing: 16) {
                cell("Time", WorkoutClock.format(summary.seconds))
                cell("Avg", summary.averageBPM.map(String.init) ?? "–")
                cell("Peak", summary.peakBPM.map(String.init) ?? "–")
                cell("Effort", summary.effortAdded.map { String(format: "+%.1f", $0) } ?? "–")
                cell("Z4–5", "\((summary.zoneSeconds[4] + summary.zoneSeconds[5]) / 60) m")
                cell("Steps", summary.steps.map { $0.formatted() } ?? "–")
            }
            .padding(18)
            .glass(cornerRadius: 22)
            ZoneStrip(seconds: summary.zoneSeconds)
            if let vo2 = model.vo2 { VO2Card(reading: vo2, series: model.vo2Series) }
            if summary.saved {
                Text("It's in today's workouts and counts toward Effort.")
                    .font(.footnote).foregroundStyle(TetherBrand.sub)
            }
            Spacer()
            PrimaryButton("Done") { model.workout.close() }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .background {
            Circle().fill(TetherBrand.ember.opacity(0.25)).frame(width: 420, height: 420).blur(radius: 90)
                .offset(x: -120, y: -260).ignoresSafeArea()
        }
    }

    private func cell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2.weight(.bold)).textCase(.uppercase).tracking(1).foregroundStyle(TetherBrand.sub)
            Text(value).font(.title2.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}
