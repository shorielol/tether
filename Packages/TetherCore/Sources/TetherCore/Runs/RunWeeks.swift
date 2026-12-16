import Foundation

/// Distance and run count per calendar week, oldest first, ending with this week. Weeks with no
/// runs are kept at zero, so a chart shows the gaps.
public struct RunWeeks: Equatable, Sendable {
    public let start: Date
    public let metres: Double
    public let runs: Int

    public static func make(_ runs: [(start: Int, metres: Double)], weeks: Int, now: Date,
                            calendar: Calendar = .current) -> [RunWeeks] {
        guard weeks > 0, let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        return (0..<weeks).reversed().compactMap { back in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -back, to: thisWeek),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            let inWeek = runs.filter {
                let date = Date(timeIntervalSince1970: TimeInterval($0.start))
                return date >= start && date < end
            }
            return RunWeeks(start: start, metres: inWeek.reduce(0) { $0 + $1.metres }, runs: inWeek.count)
        }
    }
}
