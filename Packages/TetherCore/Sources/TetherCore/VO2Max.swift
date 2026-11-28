import Foundation
@preconcurrency import WhoopStore

/// VO₂ max, roughly: the Uth–Sørensen ratio, 15.3 × peak heart rate ÷ resting heart rate (ml/kg/min).
/// It needs nothing but the strap. The formula comes from studies of adults and the peak is the best
/// minute you've actually done, not a lab maximum, so the number is always shown as rough (± about 5)
/// and the trend matters more than the value.
public enum VO2Max {
    public static let factor = 15.3
    /// A minute at this share of age-predicted max unlocks the estimate.
    public static let unlockShare = 0.85
    public static let uncertainty = 5
    public static let restingNights = 14
    public static let minRestingNights = 3
    /// About 60 days of peaks.
    public static let peakWeeks = 9
    /// A minute needs this many readings to count toward the peak.
    public static let minReadingsPerMinute = 30
    /// Above age-predicted max by more than this, a peak is treated as an artefact and capped.
    static let peakAllowance = 10.0

    public enum Reading: Equatable, Sendable {
        case estimate(value: Double, peakHR: Int, restingHR: Int)
        /// No minute hard enough yet: one at `unlockBPM` or more unlocks it.
        case locked(unlockBPM: Int)
        /// Not enough nights of resting heart rate yet.
        case needsNights(have: Int)
    }

    /// Tanaka: 208 − 0.7 × age.
    public static func predictedMax(age: Int) -> Double { 208 - 0.7 * Double(age) }

    public static func reading(peakMinute: Double?, restingHRs: [Int], age: Int) -> Reading {
        let recent = restingHRs.suffix(restingNights)
        guard recent.count >= minRestingNights, let resting = restingHR(restingHRs), resting > 0 else {
            return .needsNights(have: recent.count)
        }
        let predicted = predictedMax(age: age)
        let unlock = Int((predicted * unlockShare).rounded(.up))
        guard let peakMinute, peakMinute >= Double(unlock) else { return .locked(unlockBPM: unlock) }
        let peak = min(peakMinute, predicted + peakAllowance)
        let value = (factor * peak / Double(resting) * 10).rounded() / 10
        return .estimate(value: value, peakHR: Int(peak), restingHR: resting)
    }

    /// The median of the last 14 nights' resting heart rate (oldest first in, most recent last).
    public static func restingHR(_ nights: [Int]) -> Int? {
        let recent = nights.suffix(restingNights).sorted()
        guard !recent.isEmpty else { return nil }
        let middle = recent.count / 2
        let median = recent.count.isMultiple(of: 2) ? Double(recent[middle - 1] + recent[middle]) / 2 : Double(recent[middle])
        return Int(median.rounded())
    }

    /// One estimate a week, oldest first. Each week uses the best minute in the nine weeks up to it and the
    /// resting heart rate known by its end.
    public static func series(weekPeaks: [Double?], restingByWeek: [[Int]], age: Int) -> [Double?] {
        weekPeaks.indices.map { week in
            let window = weekPeaks[max(0, week - peakWeeks + 1)...week].compactMap { $0 }
            let resting = restingByWeek.indices.contains(week) ? restingByWeek[week] : []
            guard case .estimate(let value, _, _) = reading(peakMinute: window.max(), restingHRs: resting, age: age) else {
                return nil
            }
            return value
        }
    }

    /// The latest week against the one before, when both have an estimate.
    public static func change(_ series: [Double?]) -> Double? {
        guard series.count >= 2, let last = series[series.count - 1], let previous = series[series.count - 2] else { return nil }
        return last - previous
    }
}

extension WhoopStoreSink {
    /// The best one-minute average heart rate in a window, counting only well-filled minutes.
    public func peakMinuteHR(from: Int, to: Int) async throws -> Double? {
        try await openStore().hrPeakMinute(deviceId: Self.deviceId, from: from, to: to,
                                           minReadings: VO2Max.minReadingsPerMinute)
    }
}
