import Foundation

/// The Day dial: a 24-hour face with midnight at the top, turning clockwise. Angles are degrees from the
/// top; a span that started before midnight has a negative start angle, so it still draws as one arc.
public struct DialLayout: Equatable, Sendable {
    public struct Arc: Equatable, Sendable {
        public let from: Double
        public let to: Double
        public init(from: Double, to: Double) {
            self.from = from
            self.to = to
        }
    }

    public struct Tick: Equatable, Sendable {
        public let angle: Double
        /// 0…1, how strong the stress was.
        public let strength: Double
    }

    /// Asleep (light and REM together), with deep sleep drawn over it.
    public let sleep: [Arc]
    public let deep: [Arc]
    public let workouts: [Arc]
    public let sharpest: Arc?
    public let stress: [Tick]
    public let bedtime: Double?

    /// Stress from this level (0–3) up gets a tick.
    public static let stressFloor = 1.5
    /// Stretches closer than this are drawn as one.
    public static let mergeGapSeconds = 5 * 60

    public static func angle(of time: Int, dayStart: Int) -> Double {
        Double(time - dayStart) / 86_400 * 360
    }

    public static func make(canvas: DayCanvas?, plan: DayPlan?) -> DialLayout {
        let dayStart = canvas?.dayStart ?? plan?.dayStart ?? 0
        func arcs(_ spans: [DayCanvas.Span]) -> [Arc] {
            merge(spans).map { Arc(from: angle(of: $0.start, dayStart: dayStart), to: angle(of: $0.end, dayStart: dayStart)) }
        }
        let asleep = canvas?.sleep.filter { $0.kind != "wake" } ?? []
        let sharpest = plan?.sharpest.map { Arc(from: Double($0.lowerBound) / 4, to: Double($0.upperBound) / 4) }
        let ticks = (canvas?.stress ?? []).enumerated().compactMap { hour, level -> Tick? in
            guard let level, level >= stressFloor else { return nil }
            return Tick(angle: (Double(hour) + 0.5) * 15, strength: min(level / 3, 1))
        }
        return DialLayout(sleep: arcs(asleep), deep: arcs(asleep.filter { $0.kind == "deep" }),
                          workouts: arcs(canvas?.workouts ?? []), sharpest: sharpest, stress: ticks,
                          bedtime: plan?.bedtimeAt.map { angle(of: $0, dayStart: dayStart) })
    }

    /// Spans in time order with small gaps closed. Kinds are dropped; callers filter first.
    public static func merge(_ spans: [DayCanvas.Span]) -> [(start: Int, end: Int)] {
        var merged: [(start: Int, end: Int)] = []
        for span in spans.sorted(by: { $0.start < $1.start }) where span.end > span.start {
            if let last = merged.last, span.start - last.end <= mergeGapSeconds {
                merged[merged.count - 1].end = max(last.end, span.end)
            } else {
                merged.append((span.start, span.end))
            }
        }
        return merged
    }
}
