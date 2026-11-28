import Foundation
import Observation
import TetherCore
import TetherSnapshot

/// What the summary shows once you slide to end.
struct WorkoutSummary: Equatable {
    let kind: Workout.Kind
    let seconds: Int
    let averageBPM: Int?
    let peakBPM: Int?
    let zoneSeconds: [Int]
    let effortAdded: Double?
    let steps: Int?
    /// False when it was too short to keep.
    let saved: Bool
}

/// The workout in progress: started from the + bar, fed the strap's live heart rate every second,
/// with Effort and steps re-read every 15 seconds and the Live Activity every 10. Saved as a workout
/// when you slide to end. Kept in UserDefaults, so it carries on if the app is closed.
@MainActor
@Observable
final class WorkoutSession {
    private(set) var live: LiveWorkout? { didSet { save() } }
    private(set) var summary: WorkoutSummary?
    var isShowing = false

    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let activity = WorkoutActivityController()
    @ObservationIgnored private let defaults: UserDefaults

    private static let key = "tether.workout.live"
    static let refreshSeconds = 15
    static let activitySeconds = 10
    /// Anything shorter is let go rather than saved.
    static let shortestSaved = 60
    static let fallbackMaxHR = 190

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        live = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(LiveWorkout.self, from: $0) }
    }

    /// Hooks up to the model, and picks a workout back up if one was running when the app closed.
    func attach(_ model: AppModel) {
        self.model = model
        if live != nil { run() }
    }

    func start(_ kind: Workout.Kind) {
        guard live == nil, let model else { return }
        let now = Self.now
        live = LiveWorkout(kind: kind, start: now, maxHR: model.today?.maxHR ?? model.profile?.maxHR ?? Self.fallbackMaxHR,
                           effortAtStart: model.today?.effort, stepsAtStart: model.steps?.total)
        summary = nil
        isShowing = true
        activity.start(kind: kind.name, status: status(now: now))
        run()
    }

    func togglePause() {
        guard let live else { return }
        self.live = live.isPaused ? live.resumed(at: Self.now) : live.paused(at: Self.now)
        Task { await pushActivity() }
    }

    /// Ends it, saves it as a workout if it ran a minute or more, and shows the summary.
    func end() async {
        guard let finished = live, let model else { return }
        loop?.cancel()
        let now = Self.now
        await refresh()
        let seconds = finished.elapsed(at: now)
        let keep = seconds >= Self.shortestSaved
        summary = WorkoutSummary(kind: finished.kind, seconds: seconds, averageBPM: finished.averageBPM,
                                 peakBPM: finished.peakBPM, zoneSeconds: finished.zoneSeconds,
                                 effortAdded: finished.effortAdded(now: model.today?.effort),
                                 steps: finished.stepsTaken(now: model.steps?.total), saved: keep)
        live = nil
        if keep { model.editWorkouts { $0.add(start: finished.start, end: now, kind: finished.kind) } }
        await activity.end()
        await model.refreshVO2(force: true)
    }

    func close() {
        isShowing = false
        summary = nil
    }

    // MARK: Running

    private func run() {
        loop?.cancel()
        loop = Task { [weak self] in
            var second = 0
            while !Task.isCancelled {
                self?.read()
                if second % Self.refreshSeconds == 0 { await self?.refresh() }
                if second % Self.activitySeconds == 0 { await self?.pushActivity() }
                second += 1
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func read() {
        guard let model, let live else { return }
        var bpm = model.liveHeartRate
        var ts = model.collector.lastSampleAt ?? Self.now
        #if DEBUG
        if DebugFixture.isOn {
            ts = Self.now
            bpm = Self.fixtureBPM(at: ts)
        }
        #endif
        guard let bpm else { return }
        self.live = live.adding(ts: ts, bpm: bpm)
    }

    private func refresh() async {
        #if DEBUG
        if DebugFixture.isOn { return }
        #endif
        await model?.refreshToday()
    }

    private func pushActivity() async {
        guard live != nil else { return }
        await activity.update(status(now: Self.now))
    }

    private func status(now: Int) -> WorkoutStatus {
        let start = Date(timeIntervalSince1970: TimeInterval(live?.start ?? now))
        let elapsed = live?.elapsed(at: now) ?? 0
        let paused = (now - (live?.start ?? now)) - elapsed
        return WorkoutStatus(bpm: live?.currentBPM, zone: live?.currentZone, effort: model?.today?.effort,
                             targetLow: model?.dayPlan?.targetLow, targetHigh: model?.dayPlan?.targetHigh,
                             startedAt: start, pausedSeconds: paused, pausedFor: live?.isPaused == true ? elapsed : nil)
    }

    private func save() {
        if let live, let data = try? JSONEncoder().encode(live) {
            defaults.set(data, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }

    static var now: Int { Int(Date().timeIntervalSince1970) }

    #if DEBUG
    /// A heart rate that drifts between zones 3 and 5, for screenshot runs without a strap.
    static func fixtureBPM(at ts: Int) -> Int {
        150 + Int((sin(Double(ts) / 9) * 14).rounded())
    }

    /// `-tether.debugWorkout run` opens a running workout; `summary` opens a finished one.
    func startDebugIfAsked() {
        guard let mode = UserDefaults.standard.string(forKey: "tether.debugWorkout") else { return }
        live = nil
        let now = Self.now - 23 * 60 - 41
        var workout = LiveWorkout(kind: .run, start: now, maxHR: 196, effortAtStart: 41.7, stepsAtStart: 3_120)
        for second in 0..<(23 * 60 + 41) { workout = workout.adding(ts: now + second, bpm: Self.fixtureBPM(at: now + second)) }
        if mode == "summary" {
            summary = WorkoutSummary(kind: .run, seconds: 23 * 60 + 41, averageBPM: workout.averageBPM, peakBPM: workout.peakBPM,
                                     zoneSeconds: workout.zoneSeconds, effortAdded: 14.2, steps: 2_846, saved: true)
        } else {
            live = workout
            run()
        }
        isShowing = true
    }
    #endif
}
