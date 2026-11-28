import Foundation

/// What Tether writes to Apple Health, worked out without HealthKit so it can be tested. The app's
/// `HealthSync` turns these into HealthKit samples. Each night, hour of heart rate and workout carries a
/// fingerprint; when it changes (a night rescored, an hour filled in by a later strap sync), the app
/// deletes what it wrote for that night, hour or workout and writes it again, so Health never doubles up.
public enum HealthExport {
    /// Apple's sleep values. `asleep` is "asleep, unspecified", for a night without stages.
    public enum SleepValue: String, Sendable { case awake, core, deep, rem, asleep }

    public struct SleepSpan: Equatable, Sendable {
        public let start: Int
        public let end: Int
        public let value: SleepValue
        public init(start: Int, end: Int, value: SleepValue) {
            self.start = start
            self.end = end
            self.value = value
        }
    }

    /// One number over a stretch of time (start == end for a single reading).
    public struct Span: Equatable, Sendable {
        public let start: Int
        public let end: Int
        public let value: Double
        public init(start: Int, end: Int, value: Double) {
            self.start = start
            self.end = end
            self.value = value
        }
    }

    public struct Night: Equatable, Sendable {
        public let day: String
        public let sleep: [SleepSpan]
        /// bpm
        public let restingHR: Span?
        /// SDNN, ms
        public let hrvSDNN: Span?
        /// breaths a minute
        public let respiratoryRate: Span?

        public var fingerprint: String {
            let stages = sleep.map { "\($0.start)-\($0.end)-\($0.value.rawValue)" }.joined(separator: ",")
            let numbers = [restingHR, hrvSDNN, respiratoryRate].map { $0.map { "\($0.value)" } ?? "-" }.joined(separator: ",")
            return "\(stages)|\(numbers)"
        }
    }

    /// A minute needs this many seconds of heart rate to be written.
    public static let minSecondsPerMinute = 20

    /// Nil when the night has no sleep window. Nightly numbers are stamped at the moment you woke.
    public static func night(_ night: NightSummary) -> Night? {
        guard let start = night.sleepStart, let end = night.sleepEnd, start < end else { return nil }
        let staged = night.stages.filter { $0.end > $0.start }.map { SleepSpan(start: $0.start, end: $0.end, value: value($0.kind)) }
        let at = { (value: Double?) in value.map { Span(start: end, end: end, value: $0) } }
        return Night(day: night.day,
                     sleep: staged.isEmpty ? [SleepSpan(start: start, end: end, value: .asleep)] : staged,
                     restingHR: at(night.restingHR.map(Double.init)), hrvSDNN: at(night.hrvSDNN),
                     respiratoryRate: at(night.respRate))
    }

    static func value(_ kind: NightSummary.Stage.Kind) -> SleepValue {
        switch kind {
        case .wake: .awake
        case .light: .core
        case .deep: .deep
        case .rem: .rem
        }
    }

    /// One heart rate a minute, the mean of that minute's readings, so Health isn't flooded at one a second.
    public static func minuteHeartRate(_ samples: [(ts: Int, bpm: Int)]) -> [Span] {
        let byMinute = Dictionary(grouping: samples) { $0.ts - (($0.ts % 60) + 60) % 60 }
        return byMinute.compactMap { minute, readings -> Span? in
            guard readings.count >= minSecondsPerMinute else { return nil }
            let mean = Double(readings.reduce(0) { $0 + $1.bpm }) / Double(readings.count)
            return Span(start: minute, end: minute + 60, value: (mean * 10).rounded() / 10)
        }
        .sorted { $0.start < $1.start }
    }

    /// The last `hours` whole hours and the current one up to now, oldest first.
    public static func hourWindows(endingAt now: Int, hours: Int) -> [ClosedRange<Int>] {
        let thisHour = now - ((now % 3_600) + 3_600) % 3_600
        let past = (0..<max(hours - 1, 0)).reversed().map { back -> ClosedRange<Int> in
            let start = thisHour - (back + 1) * 3_600
            return start...start + 3_599
        }
        return past + [thisHour...now]
    }

    /// What Health shows of a workout: when, what kind, and its heart rate.
    public static func fingerprint(_ workout: Workout) -> String {
        "\(workout.start)-\(workout.end)-\(workout.kind.rawValue)-\(workout.averageBPM)-\(workout.peakBPM)"
    }
}
