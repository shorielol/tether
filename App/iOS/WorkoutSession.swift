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
    /// The saved route, for outdoor kinds long enough to keep: the summary becomes the run summary.
    var run: SavedRun? = nil
}

/// The workout in progress: started from the + bar, fed the strap's live heart rate every second,
/// with Effort and steps re-read every 15 seconds and the Live Activity every 10. Saved as a workout
/// when you slide to end. Kept in UserDefaults, so it carries on if the app is closed.
@MainActor
@Observable
final class WorkoutSession {
    private(set) var live: LiveWorkout? { didSet { save(force: oldValue?.isPaused != live?.isPaused || live == nil) } }
    /// The phone's GPS, running while an outdoor workout is live.
    let location = LocationRecorder()
    /// An outdoor workout waiting on the GPS start screen.
    private(set) var pending: Workout.Kind?
    private(set) var summary: WorkoutSummary?
    var isShowing = false

    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let activity = WorkoutActivityController()
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastSavedAt = 0

    private static let key = "tether.workout.live"
    static let refreshSeconds = 15
    static let activitySeconds = 10
    /// Anything shorter is let go rather than saved.
    static let shortestSaved = 60
    static let fallbackMaxHR = 190
    /// With a route, the workout is written to disk at most this often (seconds), not on every fix.
    static let routeSaveSeconds = 10

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        live = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(LiveWorkout.self, from: $0) }
    }

    /// Hooks up to the model, and picks a workout back up if one was running when the app closed.
    func attach(_ model: AppModel) {
        self.model = model
        if live != nil { run() }
        if live?.track != nil { startGPS() }
    }

    /// From the Start activity menu: outdoor kinds open the GPS start screen first, the rest start now.
    func choose(_ kind: Workout.Kind) {
        guard live == nil else { return }
        guard kind.tracksRoute else { start(kind); return }
        pending = kind
        summary = nil
        isShowing = true
        location.start(inBackground: false)
    }

    func cancelPending() {
        pending = nil
        location.stop()
        isShowing = false
    }

    func start(_ kind: Workout.Kind) {
        guard live == nil, let model else { return }
        pending = nil
        let now = Self.now
        live = LiveWorkout(kind: kind, start: now, maxHR: model.today?.maxHR ?? model.profile?.maxHR ?? Self.fallbackMaxHR,
                           effortAtStart: model.today?.effort, stepsAtStart: model.steps?.total,
                           tracksRoute: kind.tracksRoute)
        summary = nil
        isShowing = true
        activity.start(kind: kind.name, status: status(now: now))
        run()
        if kind.tracksRoute { startGPS() }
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
        location.stop()
        let now = Self.now
        await refresh()
        let seconds = finished.elapsed(at: now)
        let keep = seconds >= Self.shortestSaved
        let run = finished.track.flatMap { track in
            keep && track.points.count > 1
                ? SavedRun(start: finished.start, kind: finished.kind,
                           name: SavedRun.defaultName(kind: finished.kind, start: finished.start), track: track)
                : nil
        }
        summary = WorkoutSummary(kind: finished.kind, seconds: seconds, averageBPM: finished.averageBPM,
                                 peakBPM: finished.peakBPM, zoneSeconds: finished.zoneSeconds,
                                 effortAdded: finished.effortAdded(now: model.today?.effort),
                                 steps: finished.stepsTaken(now: model.steps?.total), saved: keep, run: run)
        live = nil
        if keep { model.editWorkouts { $0.add(start: finished.start, end: now, kind: finished.kind) } }
        if let run { await model.saveRun(run) }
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
                             startedAt: start, pausedSeconds: paused, pausedFor: live?.isPaused == true ? elapsed : nil,
                             metres: live?.track?.distance, paceSeconds: live?.track?.currentPace)
    }

    private func startGPS() {
        location.onFix = { [weak self] fix in
            guard let self, let live = self.live else { return }
            self.live = live.adding(fix: fix)
        }
        location.start(inBackground: true)
    }

    /// Writes the live workout so it survives the app closing. A route grows every second, so with
    /// one it's written every `routeSaveSeconds` unless `force` (pause, resume, end).
    private func save(force: Bool) {
        let now = Self.now
        if !force, live?.track != nil, now - lastSavedAt < Self.routeSaveSeconds { return }
        lastSavedAt = now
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

    /// Two synthetic loops in Saket, an older slower one and today's quicker one, so the summary
    /// shows a new best. Debug only: they're saved like real runs on the Simulator.
    private func showDebugRunSummary() async {
        guard let model else { return }
        let today = Self.now - 40 * 60
        let older = SavedRun(start: today - 3 * 86_400, kind: .run, name: "Evening run",
                             track: Self.debugLoop(start: today - 3 * 86_400, speed: 2.7))
        let newer = SavedRun(start: today, kind: .run, name: SavedRun.defaultName(kind: .run, start: today),
                             track: Self.debugLoop(start: today, speed: 3.1))
        await model.saveRun(older)
        await model.saveRun(newer)
        summary = WorkoutSummary(kind: .run, seconds: Int(newer.track.movingSeconds) + 40, averageBPM: 151, peakBPM: 178,
                                 zoneSeconds: [0, 60, 240, 900, 420, 80], effortAdded: 12.4, steps: 5_210, saved: true,
                                 run: newer)
        isShowing = true
    }

    /// About 5.3 km: four laps of a 1.3 km rectangle, with a hill on the east side and heart rate that
    /// climbs as the run goes on.
    private static func debugLoop(start: Int, speed: Double) -> RunTrack {
        let corners = [(28.5245, 77.1855), (28.5275, 77.1855), (28.5275, 77.1880), (28.5245, 77.1880)]
        var track = RunTrack()
        var ts = Double(start)
        for lap in 0..<4 {
            for side in 0..<4 {
                let (a, b) = (corners[side], corners[(side + 1) % 4])
                let from = TrackPoint(ts: 0, lat: a.0, lon: a.1, altitude: nil, accuracy: 5, bpm: nil)
                let to = TrackPoint(ts: 0, lat: b.0, lon: b.1, altitude: nil, accuracy: 5, bpm: nil)
                let steps = Int(Geo.distance(from, to) / speed)
                for step in 0..<steps {
                    let f = Double(step) / Double(steps)
                    let progress = (ts - Double(start)) / 1_800
                    let bpm = Int(128 + 40 * min(progress, 1) + 6 * sin(ts / 40)) + (side == 2 ? 6 : 0)
                    let altitude = 220 + (side == 1 ? 12 * f : side == 2 ? 12 : side == 3 ? 12 * (1 - f) : 0)
                    track = track.adding(TrackPoint(ts: ts, lat: a.0 + (b.0 - a.0) * f, lon: a.1 + (b.1 - a.1) * f,
                                                    altitude: altitude, accuracy: 5, bpm: bpm))
                    ts += 1 + (lap == 2 && side == 0 ? 0.15 : 0)
                }
            }
        }
        return track
    }

    /// `-tether.debugWorkout run` opens a running workout; `summary` opens a finished one.
    func startDebugIfAsked() {
        guard let mode = UserDefaults.standard.string(forKey: "tether.debugWorkout") else { return }
        // `gps` starts a real run, for the Simulator's simulated routes (Features › Location › City Run).
        if mode == "start" {
            live = nil
            choose(.run)
            return
        }
        if mode == "runsummary" {
            Task { await showDebugRunSummary() }
            return
        }
        if mode == "gps" {
            if live == nil { start(.run) }
            // `-tether.debugEndAfter 40` ends it by itself, to check what gets saved.
            let seconds = UserDefaults.standard.integer(forKey: "tether.debugEndAfter")
            if seconds > 0 {
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(seconds))
                    await self?.end()
                }
            }
            return
        }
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
