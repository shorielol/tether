import Foundation

/// One finished kilometre.
public struct RunSplit: Codable, Equatable, Sendable {
    /// 1 for the first kilometre.
    public let index: Int
    /// Moving seconds for this kilometre, which is also its pace in seconds per km.
    public let seconds: Double
    public let averageBPM: Int?
}

/// A moment of the run, for charts.
public struct RunSample: Equatable, Sendable {
    /// Clock seconds since the first fix.
    public let elapsed: Double
    public let metres: Double
    /// Seconds per km over the 30 s before; nil at the start and when standing still.
    public let pace: Double?
    public let bpm: Int?
    public let point: TrackPoint
}

/// A stretch of route in one heart-rate zone, for drawing the line in that zone's colour.
public struct ZoneRun: Equatable, Sendable {
    public let zone: Int
    public let points: [TrackPoint]
}

/// A run's GPS track: filtered fixes, distance, moving time, splits and climb. A value type like
/// `LiveWorkout`: `adding` returns a new copy. Codable, so a run in progress survives the app closing.
public struct RunTrack: Codable, Equatable, Sendable {
    /// Fixes less accurate than this (metres) are dropped.
    public static let worstAccuracy = 20.0
    /// Faster than this (m/s) between two fixes is a GPS jump, not a runner.
    public static let fastestSpeed = 12.0
    /// A fix closer than this (metres) to the last kept one is jitter; it waits for real movement.
    public static let smallestStep = 3.0
    /// Slower than this (m/s) over a step doesn't count as moving time.
    public static let movingSpeed = 0.5
    /// No real movement for this long (seconds) and the run is auto-paused.
    public static let autoPauseAfter = 10.0
    /// Current pace reads this many seconds back.
    public static let paceWindow = 30.0
    /// A climb counts once smoothed altitude has risen this far (metres).
    public static let climbStep = 2.0
    static let splitMetres = 1_000.0
    static let altitudeSmoothing = 0.2
    /// Floating-point slack so a fix that lands on a kilometre still closes it.
    static let epsilon = 0.01

    struct Mark: Codable, Equatable, Sendable {
        /// Metres and moving seconds up to this fix.
        let d: Double
        let t: Double
    }

    public private(set) var points: [TrackPoint] = []
    private(set) var marks: [Mark] = []
    public private(set) var distance = 0.0
    public private(set) var movingSeconds = 0.0
    public private(set) var elevationGain = 0.0
    public private(set) var splits: [RunSplit] = []
    private var splitStart = 0.0
    private var splitBPMTotal = 0
    private var splitBPMCount = 0
    private var smoothedAltitude: Double?
    private var climbBase: Double?
    /// Set by `resumed()`: the next fix starts a fresh stretch, so ground covered while paused isn't counted.
    private var breakBeforeNext = false

    public init() {}

    /// Seconds per km over the whole run, once there's enough distance to mean something.
    public var averagePace: Double? {
        distance >= 10 ? movingSeconds / distance * Self.splitMetres : nil
    }

    /// Seconds per km over the last `paceWindow` seconds.
    public var currentPace: Double? {
        points.isEmpty ? nil : pace(endingAt: points.count - 1)
    }

    /// Seconds per km over the `paceWindow` seconds up to fix `end`; nil until 10 m are covered.
    func pace(endingAt end: Int) -> Double? {
        let last = points[end]
        guard let first = points.firstIndex(where: { $0.ts >= last.ts - Self.paceWindow }), first < end else { return nil }
        let metres = marks[end].d - marks[first].d
        let seconds = last.ts - points[first].ts
        return metres >= 10 ? seconds / metres * Self.splitMetres : nil
    }

    /// One fix every `step` seconds of clock time, with its pace, heart rate and climb: the
    /// summary's chart, and where the scrub marker sits on the map.
    public func samples(every step: Double) -> [RunSample] {
        guard let start = points.first?.ts else { return [] }
        var out: [RunSample] = []
        var due = 0.0
        for index in points.indices where points[index].ts - start >= due {
            let point = points[index]
            out.append(RunSample(elapsed: point.ts - start, metres: marks[index].d, pace: pace(endingAt: index),
                                 bpm: point.bpm, point: point))
            due = (point.ts - start) + step
        }
        return out
    }

    /// True once nothing has moved for `autoPauseAfter` seconds.
    public func isAutoPaused(at now: Double) -> Bool {
        guard let last = points.last else { return false }
        return now - last.ts >= Self.autoPauseAfter
    }

    /// One fix. Dropped if it's inaccurate, out of order or impossibly far; held back if it's jitter.
    public func adding(_ point: TrackPoint) -> RunTrack {
        guard point.accuracy > 0, point.accuracy <= Self.worstAccuracy else { return self }
        guard let last = points.last else { return firstFix(point) }
        let dt = point.ts - last.ts
        guard dt > 0 else { return self }
        let metres = Geo.distance(last, point)
        var next = self
        if breakBeforeNext {
            next.breakBeforeNext = false
            next.countHeartRate(point.bpm)
            next.points.append(point)
            next.marks.append(Mark(d: distance, t: movingSeconds))
            return next
        }
        guard metres / dt <= Self.fastestSpeed else { return self }
        if metres + Self.epsilon < Self.smallestStep {
            next.countHeartRate(point.bpm)
            return next
        }
        let moving = metres / dt >= Self.movingSpeed ? dt : 0
        next.closeSplits(adding: metres, over: moving)
        next.countHeartRate(point.bpm)
        next.distance += metres
        next.movingSeconds += moving
        next.climb(to: point.altitude)
        next.points.append(point)
        next.marks.append(Mark(d: next.distance, t: next.movingSeconds))
        return next
    }

    /// After a manual pause: the next fix joins without adding the ground between.
    public func resumed() -> RunTrack {
        guard !points.isEmpty else { return self }
        var next = self
        next.breakBeforeNext = true
        return next
    }

    /// The quickest stretch of `metres`, in moving seconds, or nil if the run is shorter.
    public func fastest(metres target: Double) -> Double? {
        guard distance + Self.epsilon >= target else { return nil }
        var best: Double?
        var i = 0
        for j in marks.indices {
            while i + 1 < j, marks[j].d - marks[i + 1].d + Self.epsilon >= target { i += 1 }
            let span = marks[j].d - marks[i].d
            guard span + Self.epsilon >= target, i + 1 <= j else { continue }
            let first = marks[i], second = marks[i + 1]
            let length = second.d - first.d
            let startT = length > 0 ? first.t + (second.t - first.t) * min(1, (span - target) / length) : first.t
            let seconds = marks[j].t - startT
            best = min(best ?? seconds, seconds)
        }
        return best
    }

    /// The route split wherever the heart-rate zone changes. Neighbouring runs share their joining fix.
    public func zoneRuns(maxHR: Int) -> [ZoneRun] {
        var runs: [ZoneRun] = []
        var current: [TrackPoint] = []
        var zone = 0
        for point in points {
            let here = point.bpm.map { TodayAnalytics.zone(bpm: $0, maxHR: maxHR) } ?? zone
            if !current.isEmpty, here != zone {
                runs.append(ZoneRun(zone: zone, points: current + [point]))
                current = []
            }
            zone = here
            current.append(point)
        }
        if current.count > 1 || (runs.isEmpty && !current.isEmpty) { runs.append(ZoneRun(zone: zone, points: current)) }
        return runs
    }

    // MARK: Building

    private func firstFix(_ point: TrackPoint) -> RunTrack {
        var next = self
        next.points = [point]
        next.marks = [Mark(d: 0, t: 0)]
        next.countHeartRate(point.bpm)
        next.climb(to: point.altitude)
        return next
    }

    private mutating func countHeartRate(_ bpm: Int?) {
        guard let bpm, bpm > 0 else { return }
        splitBPMTotal += bpm
        splitBPMCount += 1
    }

    /// Closes every kilometre this step crosses, timing each crossing by interpolating along the step.
    private mutating func closeSplits(adding metres: Double, over seconds: Double) {
        var boundary = Double(splits.count + 1) * Self.splitMetres
        while distance + metres + Self.epsilon >= boundary {
            let fraction = metres > 0 ? max(0, min(1, (boundary - distance) / metres)) : 1
            let crossedAt = movingSeconds + seconds * fraction
            let average = splitBPMCount > 0 ? Int((Double(splitBPMTotal) / Double(splitBPMCount)).rounded()) : nil
            splits.append(RunSplit(index: splits.count + 1, seconds: crossedAt - splitStart, averageBPM: average))
            splitStart = crossedAt
            splitBPMTotal = 0
            splitBPMCount = 0
            boundary += Self.splitMetres
        }
    }

    /// Smooths altitude, then counts a climb only once it has risen `climbStep` above the last low.
    private mutating func climb(to altitude: Double?) {
        guard let altitude else { return }
        let smoothed = smoothedAltitude.map { $0 + (altitude - $0) * Self.altitudeSmoothing } ?? altitude
        smoothedAltitude = smoothed
        guard let base = climbBase else { climbBase = smoothed; return }
        if smoothed - base >= Self.climbStep {
            elevationGain += smoothed - base
            climbBase = smoothed
        } else if base - smoothed >= Self.climbStep {
            climbBase = smoothed
        }
    }
}

extension Workout.Kind {
    /// Outdoor kinds record a GPS route; the rest record heart rate only.
    public var tracksRoute: Bool {
        switch self {
        case .run, .walk, .hike, .cycle: true
        default: false
        }
    }
}
