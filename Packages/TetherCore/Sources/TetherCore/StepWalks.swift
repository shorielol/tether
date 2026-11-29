import Foundation
@preconcurrency import WhoopProtocol

/// Walks found from the strap's own step flags, so a long easy walk counts even when heart rate
/// never climbs 30 above resting.
///
/// The strap tags each step reading 0 (still), 1 (walking) or 2 (running). A minute counts as walking
/// when most of its readings say so. Walking minutes join into one walk across short stops, and the walk
/// is kept when it's long enough, mostly walking, and brisk enough to be more than pottering about.
public enum StepWalkFinder {
    static let minMinutes = WorkoutFinder.minWalkMinutes
    /// Stops this long or shorter (a crossing, a door) don't split a walk.
    static let maxStopMinutes = 2
    static let minWalkingShare = 0.7
    static let minStepsPerMinute = 60.0

    private struct Minute {
        var readings = 0
        var walking = 0
        var steps = 0
    }

    public static func find(steps: [StepSample], hr: [HRSample], alreadyFound: [Workout], restingHR: Int,
                            maxHR: Int, sex: String) -> [Workout] {
        let minutes = perMinute(steps.sorted { $0.ts < $1.ts })
        let sortedHR = hr.sorted { $0.ts < $1.ts }
        return stretches(minutes).compactMap { range -> Workout? in
            let inside = range.compactMap { minutes[$0] }
            let readings = inside.reduce(0) { $0 + $1.readings }
            let walking = inside.reduce(0) { $0 + $1.walking }
            let stepCount = inside.reduce(0) { $0 + $1.steps }
            let length = range.count
            guard length >= minMinutes, readings > 0,
                  Double(walking) / Double(readings) >= minWalkingShare,
                  Double(stepCount) / Double(length) >= minStepsPerMinute else { return nil }
            let start = range.lowerBound * 60
            let end = (range.upperBound + 1) * 60
            guard !alreadyFound.contains(where: { $0.start < end && $0.end > start }) else { return nil }
            let bpm = sortedHR.filter { $0.ts >= start && $0.ts < end }.map(\.bpm)
            let average = bpm.isEmpty ? 0 : Int((Double(bpm.reduce(0, +)) / Double(bpm.count)).rounded())
            return Workout(start: start, end: end, averageBPM: average, peakBPM: bpm.max() ?? 0, kind: .walk,
                           kindIsYours: false,
                           effort: WorkoutFinder.effort(sortedHR, start, end, restingHR, maxHR, sex),
                           isManual: false, fromSteps: true)
        }
    }

    /// Readings, walking readings and steps added, keyed by minute since 1970. A drop in the counter is a
    /// restart, and a jump faster than anyone walks is skipped, as in `DailySteps`.
    private static func perMinute(_ sorted: [StepSample]) -> [Int: Minute] {
        var minutes: [Int: Minute] = [:]
        var previous: StepSample?
        for sample in sorted {
            defer { previous = sample }
            let key = sample.ts / 60
            var minute = minutes[key] ?? Minute()
            minute.readings += 1
            if sample.activityClass == 1 { minute.walking += 1 }
            if let previous {
                let added = sample.counter >= previous.counter ? sample.counter - previous.counter : sample.counter
                if added > 0, Double(added) <= DailySteps.maxStepsPerSecond * Double(max(1, sample.ts - previous.ts)) {
                    minute.steps += added
                }
            }
            minutes[key] = minute
        }
        return minutes
    }

    /// Runs of walking minutes (most readings flagged walking), joined across stops of up to
    /// `maxStopMinutes`.
    private static func stretches(_ minutes: [Int: Minute]) -> [ClosedRange<Int>] {
        let walkingMinutes = minutes.filter { $0.value.walking * 2 > $0.value.readings }.keys.sorted()
        var runs: [ClosedRange<Int>] = []
        for minute in walkingMinutes {
            if let last = runs.last, minute - last.upperBound <= maxStopMinutes + 1 {
                runs[runs.count - 1] = last.lowerBound...minute
            } else {
                runs.append(minute...minute)
            }
        }
        return runs
    }
}
