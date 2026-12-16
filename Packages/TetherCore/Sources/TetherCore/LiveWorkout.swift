import Foundation

/// A workout in progress: started from the + button, fed each live heart-rate reading, and saved as a
/// workout when you slide to end. A value type: each reading returns a new copy. Codable, so a workout
/// in progress survives the app being closed.
public struct LiveWorkout: Codable, Equatable, Sendable {
    /// A longer gap between readings (the strap dropped out) counts as this many seconds, not the gap.
    public static let maxGapSeconds = 5

    public let kind: Workout.Kind
    public let start: Int
    public let maxHR: Int
    /// Today's Effort and step count when it started, so the screen can say what this one added.
    public let effortAtStart: Double?
    public let stepsAtStart: Int?

    /// Seconds in each zone, index 0 (below zone 1) to 5.
    public private(set) var zoneSeconds: [Int] = Array(repeating: 0, count: 6)
    public private(set) var currentBPM: Int?
    public private(set) var peakBPM: Int?
    private var readings = 0
    private var bpmTotal = 0
    private var lastReadingAt: Int?
    private var pausedSeconds = 0
    private var pausedAt: Int?
    /// The GPS route, for outdoor kinds. Optional, so workouts saved before routes still decode.
    public private(set) var track: RunTrack?

    public init(kind: Workout.Kind, start: Int, maxHR: Int, effortAtStart: Double?, stepsAtStart: Int?,
                tracksRoute: Bool = false) {
        self.kind = kind
        self.start = start
        self.maxHR = maxHR
        self.effortAtStart = effortAtStart
        self.stepsAtStart = stepsAtStart
        self.track = tracksRoute ? RunTrack() : nil
    }

    /// One GPS fix, tagged with the latest heart rate. Ignored while paused or without a route.
    public func adding(fix: TrackPoint) -> LiveWorkout {
        guard !isPaused, let track else { return self }
        var next = self
        next.track = track.adding(fix.with(bpm: currentBPM))
        return next
    }

    public var isPaused: Bool { pausedAt != nil }
    public var averageBPM: Int? { readings == 0 ? nil : Int((Double(bpmTotal) / Double(readings)).rounded()) }
    public var currentZone: Int? { currentBPM.map { TodayAnalytics.zone(bpm: $0, maxHR: maxHR) } }

    /// One reading. Ignored while paused, before the start, or if it isn't newer than the last one.
    public func adding(ts: Int, bpm: Int) -> LiveWorkout {
        guard !isPaused, ts >= start, lastReadingAt.map({ ts > $0 }) ?? true, bpm > 0 else { return self }
        var next = self
        let seconds = lastReadingAt.map { min(ts - $0, Self.maxGapSeconds) } ?? 1
        let zone = TodayAnalytics.zone(bpm: bpm, maxHR: maxHR)
        next.zoneSeconds[zone] += seconds
        next.currentBPM = bpm
        next.peakBPM = max(peakBPM ?? 0, bpm)
        next.readings += 1
        next.bpmTotal += bpm
        next.lastReadingAt = ts
        return next
    }

    public func paused(at time: Int) -> LiveWorkout {
        guard !isPaused else { return self }
        var next = self
        next.pausedAt = time
        return next
    }

    public func resumed(at time: Int) -> LiveWorkout {
        guard let pausedAt else { return self }
        var next = self
        next.pausedSeconds += max(time - pausedAt, 0)
        next.pausedAt = nil
        next.track = track?.resumed()
        // The next reading starts a fresh run of seconds rather than spanning the pause.
        next.lastReadingAt = nil
        return next
    }

    /// Seconds on the clock: from the start, less any pauses (including one still going).
    public func elapsed(at now: Int) -> Int {
        let pausing = pausedAt.map { max(now - $0, 0) } ?? 0
        return max(now - start - pausedSeconds - pausing, 0)
    }

    public func effortAdded(now effort: Double?) -> Double? {
        guard let effort, let effortAtStart else { return nil }
        return max(effort - effortAtStart, 0)
    }

    public func stepsTaken(now steps: Int?) -> Int? {
        guard let steps, let stepsAtStart else { return nil }
        return max(steps - stepsAtStart, 0)
    }

    /// One plain sentence about today's Effort against its target, for under the dial.
    public static func coachLine(effort: Double?, target: ClosedRange<Double>?) -> String {
        guard let effort else { return "Effort fills in after the first few minutes." }
        let value = String(format: "%.1f", effort)
        guard let target else { return "Effort \(value) so far today." }
        let range = "\(Int(target.lowerBound))–\(Int(target.upperBound))"
        if effort < target.lowerBound {
            return String(format: "%.1f to go to reach today's target of %@.", target.lowerBound - effort, range)
        }
        if effort > target.upperBound { return "Past today's target of \(range). Ease off if you want to keep it there." }
        return "Inside today's target. Effort \(value) sits in \(range)."
    }
}
