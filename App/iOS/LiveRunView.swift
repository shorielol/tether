import SwiftUI
import TetherCore

/// Kind and clock on the left; hide and pause on the right. Shared by every live workout screen.
struct WorkoutHeader: View {
    @Environment(AppModel.self) private var model
    let live: LiveWorkout

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 0) {
                Text(live.kind.name + (live.isPaused ? " · paused" : ""))
                    .font(.caption.weight(.bold)).textCase(.uppercase).tracking(1.4)
                    .foregroundStyle(TetherBrand.zone(max(live.currentZone ?? 0, 3)))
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
}

/// The run screen, direction A from the design canvas: distance first, pace now and on average, heart
/// rate with its zone, a small map and time in zones. Swipe for the full map or the zone dial.
struct LiveRunView: View {
    enum Page: String, CaseIterable { case numbers = "Numbers", map = "Map", dial = "Dial" }

    @Environment(AppModel.self) private var model
    @Environment(\.calmMotion) private var calm
    let live: LiveWorkout
    let track: RunTrack

    @State private var page = Page.numbers
    @State private var shownSplit: RunSplit?

    private var zone: Int { live.currentZone ?? 0 }
    private var autoPaused: Bool { !live.isPaused && track.isAutoPaused(at: Date().timeIntervalSince1970) }

    var body: some View {
        VStack(spacing: 14) {
            WorkoutHeader(live: live)
            PagePicker(page: $page)
            TabView(selection: $page) {
                numbers.tag(Page.numbers)
                RouteMap(runs: track.zoneRuns(maxHR: live.maxHR))
                    .clipShape(.rect(cornerRadius: 24)).tag(Page.map)
                ZoneDial(bpm: live.isPaused ? nil : live.currentBPM, maxHR: live.maxHR, effort: model.today?.effort, target: nil)
                    .overlay(alignment: .bottom) { PaceLine(track: track) }
                    .tag(Page.dial)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .opacity(autoPaused ? 0.45 : 1)
            SlideToEnd(label: "Slide to end \(live.kind.name.lowercased())") {
                Task { await model.workout.end() }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .overlay(alignment: .top) { moments }
        .background { glow }
        .haptic(.impact(weight: .medium), trigger: zone)
        .haptic(.success, trigger: track.splits.count)
        .onChange(of: track.splits.count) { _, _ in showLatestSplit() }
        .animation(calm ? .easeInOut(duration: 0.2) : Motion.reveal, value: shownSplit)
        .animation(Motion.fade, value: autoPaused)
    }

    private var numbers: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(RunFormat.kilometres(track.distance))
                    .font(.system(size: 112, weight: .heavy, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                Text("kilometres").font(.subheadline).foregroundStyle(TetherBrand.sub)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 0) {
                PaceStat(seconds: track.currentPace, label: "pace now /km")
                Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1, height: 40)
                PaceStat(seconds: track.averagePace, label: "average /km")
            }
            .padding(.vertical, 12)
            .overlay(alignment: .top) { Divider().overlay(Color.white.opacity(0.1)) }
            .overlay(alignment: .bottom) { Divider().overlay(Color.white.opacity(0.1)) }
            HeartChip(bpm: live.isPaused ? nil : live.currentBPM, zone: zone)
            RouteMap(runs: track.zoneRuns(maxHR: live.maxHR), follows: true)
                .frame(minHeight: 150)
                .clipShape(.rect(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(TetherBrand.cardStroke))
                .onTapGesture { page = .map }
            ZoneStrip(seconds: live.zoneSeconds)
        }
    }

    @ViewBuilder private var moments: some View {
        VStack(spacing: 8) {
            if let split = shownSplit {
                SplitCard(split: split, before: track.splits.dropLast().last?.seconds)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if autoPaused {
                StatusChip(text: "Auto-paused · move to resume", symbol: "pause.fill", tint: TetherBrand.headsUp)
            } else if case .weak(let metres) = model.workout.location.signal {
                StatusChip(text: "GPS weak · ±\(Int(metres)) m", symbol: "location.slash", tint: TetherBrand.headsUp)
            } else if model.workout.location.signal == .denied {
                StatusChip(text: "Location is off for Tether · heart rate still records", symbol: "location.slash",
                           tint: TetherBrand.headsUp)
            }
        }
        .padding(.top, 70)
        .padding(.horizontal, 20)
    }

    private var glow: some View {
        Circle().fill(TetherBrand.zone(zone).opacity(0.3))
            .frame(width: 420, height: 420).blur(radius: 80).offset(y: -160)
            .animation(calm ? nil : .easeInOut(duration: 1.2), value: zone)
            .ignoresSafeArea()
    }

    private func showLatestSplit() {
        guard let latest = track.splits.last else { return }
        shownSplit = latest
        Task {
            try? await Task.sleep(for: .seconds(6))
            if shownSplit == latest { shownSplit = nil }
        }
    }
}

private struct PagePicker: View {
    @Binding var page: LiveRunView.Page

    var body: some View {
        HStack(spacing: 4) {
            ForEach(LiveRunView.Page.allCases, id: \.self) { item in
                Button(item.rawValue) { withAnimation(Motion.quick) { page = item } }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .frame(minHeight: 32)
                    .background(page == item ? Color.white.opacity(0.14) : .clear, in: .capsule)
                    .foregroundStyle(page == item ? TetherBrand.text : TetherBrand.sub)
                    .accessibilityAddTraits(page == item ? .isSelected : [])
            }
        }
        .buttonStyle(.plain)
        .padding(4)
        .background(TetherBrand.cardFill, in: .capsule)
        .overlay(Capsule().strokeBorder(TetherBrand.cardStroke))
    }
}

private struct PaceStat: View {
    let seconds: Double?
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(RunFormat.pace(seconds))
                .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText())
            Text(label).font(.caption).foregroundStyle(TetherBrand.sub)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label.replacingOccurrences(of: " /km", with: "")): \(RunFormat.spokenPace(seconds))")
    }
}

private struct HeartChip: View {
    let bpm: Int?
    let zone: Int

    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(TetherBrand.zone(max(zone, 1))).frame(width: 14, height: 14)
            Text(bpm.map(String.init) ?? "–").font(.title2.weight(.bold)).monospacedDigit()
            Text("bpm").font(.subheadline).foregroundStyle(TetherBrand.sub)
            Spacer()
            Text("Zone \(zone) · \(TetherBrand.zoneNames[min(zone, 5)])")
                .font(.caption.weight(.bold)).textCase(.uppercase).tracking(1.2)
                .foregroundStyle(TetherBrand.zone(max(zone, 1)))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(TetherBrand.zone(max(zone, 1)).opacity(0.08), in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(TetherBrand.zone(max(zone, 1)).opacity(0.22)))
        .accessibilityElement(children: .combine)
    }
}

/// Pace under the zone dial on the Dial page.
private struct PaceLine: View {
    let track: RunTrack

    var body: some View {
        Text("\(RunFormat.pace(track.currentPace)) /km · \(RunFormat.kilometres(track.distance)) km")
            .font(.title3.weight(.bold)).monospacedDigit()
            .padding(.bottom, 8)
    }
}

/// Drops in from the top when a kilometre closes.
private struct SplitCard: View {
    let split: RunSplit
    let before: Double?

    var body: some View {
        HStack(spacing: 14) {
            Text("\(split.index)").font(.headline.weight(.heavy)).foregroundStyle(TetherBrand.bone)
                .frame(width: 44, height: 44).background(TetherBrand.bone.opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                Text("Km \(split.index) done").font(.footnote).foregroundStyle(TetherBrand.sub)
                Text("\(RunFormat.pace(split.seconds)) /km" + (split.averageBPM.map { " · \($0) bpm" } ?? ""))
                    .font(.title3.weight(.bold)).monospacedDigit()
            }
            Spacer(minLength: 0)
            if let change = RunFormat.splitChange(now: split.seconds, before: before) {
                Text(change).font(.footnote.weight(.bold))
                    .foregroundStyle(change.hasSuffix("faster") ? TetherBrand.good : TetherBrand.sub)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(.ultraThinMaterial, in: .rect(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.16)))
        .accessibilityElement(children: .combine)
    }
}

private struct StatusChip: View {
    let text: String
    let symbol: String
    let tint: Color

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(tint.opacity(0.14), in: .capsule)
            .overlay(Capsule().strokeBorder(tint.opacity(0.4)))
    }
}
