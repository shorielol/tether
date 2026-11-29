import Foundation
@preconcurrency import WhoopProtocol

/// Finds workouts as a sharp rise in heart rate while you're moving, so a stressful day (a high heart
/// rate sitting still, or walking about while already wound up) isn't logged as exercise.
///
/// Replaces NOOP's "30 above resting" rule for finding workouts. On a real week of stressful days with no
/// exercise, that rule logged 5–14 hour "workouts" almost daily, and no moving stretch began with a rise of
/// more than about 20 bpm. Exercise lifts heart rate 30+ within minutes of starting.
public enum MovingEffortFinder {
    public struct Found: Sendable, Equatable {
        public let start: Int
        public let end: Int
        public let avgBpm: Int
        public let peakBpm: Int
    }

    /// The strap's gravity-removed movement, in g. Walking minutes sit around 0.5; most of a day is below 0.1.
    static let movingAcceleration = 0.5
    /// Stops this long or shorter don't end a stretch.
    static let maxStopMinutes = 2
    static let minMinutes = 12
    static let minMovingShare = 0.7
    /// The heart rate before is the median of this many seconds before the stretch.
    static let baselineSeconds = 600
    /// Fewer heart-rate readings than this before the stretch and the baseline is resting + `restingLift`.
    static let minBaselineReadings = 60
    static let restingLift = 20
    /// Within the first `riseWithinMinutes`, a minute's heart rate must reach the baseline + `minRise`.
    static let riseWithinMinutes = 10
    static let minRise = 30.0
    /// The stretch's median heart rate must stay at least this far above the baseline.
    static let minHeldRise = 20.0

    private struct Minute {
        var accelerationSum = 0.0
        var accelerationCount = 0
        var flagged = 0
        var onFoot = 0

        var isMoving: Bool {
            if accelerationCount > 0, accelerationSum / Double(accelerationCount) >= movingAcceleration { return true }
            return flagged > 0 && onFoot * 2 > flagged
        }
    }

    public static func find(hr: [HRSample], gravity: [GravitySample], steps: [StepSample], restingHR: Int) -> [Found] {
        let sorted = hr.sorted { $0.ts < $1.ts }
        guard !sorted.isEmpty else { return [] }
        let minutes = movementByMinute(gravity: gravity, steps: steps)
        return stretches(minutes).compactMap { range -> Found? in
            let start = range.lowerBound * 60
            let end = (range.upperBound + 1) * 60
            let inside = sorted.filter { $0.ts >= start && $0.ts < end }.map { Double($0.bpm) }
            guard !inside.isEmpty else { return nil }
            let before = sorted.filter { $0.ts >= start - baselineSeconds && $0.ts < start }.map { Double($0.bpm) }
            let baseline = before.count >= minBaselineReadings ? median(before) : Double(restingHR + restingLift)
            let early = sorted.filter { $0.ts >= start && $0.ts < start + riseWithinMinutes * 60 }
            let earlyMinutes = Dictionary(grouping: early, by: { $0.ts / 60 }).values
                .map { Double($0.reduce(0) { $0 + $1.bpm }) / Double($0.count) }
            guard let highest = earlyMinutes.max(), highest >= baseline + minRise,
                  median(inside) >= baseline + minHeldRise else { return nil }
            return Found(start: start, end: end, avgBpm: Int((inside.reduce(0, +) / Double(inside.count)).rounded()),
                         peakBpm: Int(inside.max() ?? 0))
        }
    }

    private static func movementByMinute(gravity: [GravitySample], steps: [StepSample]) -> [Int: Minute] {
        var minutes: [Int: Minute] = [:]
        for sample in gravity {
            guard let acceleration = sample.dynAccel else { continue }
            minutes[sample.ts / 60, default: Minute()].accelerationSum += acceleration
            minutes[sample.ts / 60, default: Minute()].accelerationCount += 1
        }
        for sample in steps {
            guard let flag = sample.activityClass else { continue }
            minutes[sample.ts / 60, default: Minute()].flagged += 1
            if flag == 1 || flag == 2 { minutes[sample.ts / 60, default: Minute()].onFoot += 1 }
        }
        return minutes
    }

    /// Runs of moving minutes, joined across stops of up to `maxStopMinutes`, long enough and mostly moving.
    private static func stretches(_ minutes: [Int: Minute]) -> [ClosedRange<Int>] {
        let moving = minutes.filter { $0.value.isMoving }.keys.sorted()
        var runs: [(range: ClosedRange<Int>, count: Int)] = []
        for minute in moving {
            if let last = runs.last, minute - last.range.upperBound <= maxStopMinutes + 1 {
                runs[runs.count - 1] = (last.range.lowerBound...minute, last.count + 1)
            } else {
                runs.append((minute...minute, 1))
            }
        }
        return runs.filter { $0.range.count >= minMinutes && Double($0.count) / Double($0.range.count) >= minMovingShare }
            .map(\.range)
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        return sorted.count % 2 == 0 ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}
