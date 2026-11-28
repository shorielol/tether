import Foundation
import Testing
@testable import TetherCore

@Suite("VO₂ max: a rough estimate from peak and resting heart rate")
struct VO2MaxTests {
    static let resting = [52, 50, 51, 53, 49, 51, 51]

    @Test func peakOverRestingTimesFifteenPointThree() {
        // Age 17: predicted max 196.1, so a minute at 167 or more unlocks it.
        #expect(VO2Max.reading(peakMinute: 178, restingHRs: Self.resting, age: 17)
                == .estimate(value: 53.4, peakHR: 178, restingHR: 51))
    }

    @Test func itStaysLockedUntilOneHardMinute() {
        #expect(VO2Max.reading(peakMinute: 160, restingHRs: Self.resting, age: 17) == .locked(unlockBPM: 167))
        #expect(VO2Max.reading(peakMinute: nil, restingHRs: Self.resting, age: 17) == .locked(unlockBPM: 167))
    }

    @Test func aPeakAboveWhatsPlausibleIsCapped() {
        // Predicted max + 10 = 206.1: a 230 can't lift the estimate past that.
        guard case .estimate(let value, let peak, _) = VO2Max.reading(peakMinute: 230, restingHRs: Self.resting, age: 17) else {
            Issue.record("expected an estimate")
            return
        }
        #expect(peak == 206)
        #expect(value == 61.8)
    }

    @Test func itNeedsAFewNightsOfRestingHeartRate() {
        #expect(VO2Max.reading(peakMinute: 178, restingHRs: [52, 50], age: 17) == .needsNights(have: 2))
    }

    @Test func restingHeartRateIsTheMedianOfTheLastFourteenNights() {
        let old = Array(repeating: 80, count: 10)
        let recent = Array(repeating: 50, count: 14)
        #expect(VO2Max.restingHR(old + recent) == 50)
        #expect(VO2Max.restingHR([50, 52, 54, 56]) == 53)
    }

    @Test func theWeeklySeriesUsesTheLastNineWeeksOfPeaks() {
        let peaks: [Double?] = [180, nil, nil, nil, nil, nil, nil, nil, nil, 170]
        let resting = Array(repeating: Self.resting, count: peaks.count)
        let series = VO2Max.series(weekPeaks: peaks, restingByWeek: resting, age: 17)
        #expect(series.count == 10)
        #expect(series[0] == 54.0)
        #expect(series[8] == 54.0)   // the 180 still inside the window
        #expect(series[9] == 51.0)   // 180 has dropped out; 170 / 51 now
    }

    @Test func theChangeIsTheLastTwoWeeks() {
        #expect(VO2Max.change([nil, 50.2, 51.4]).map { ($0 * 10).rounded() / 10 } == 1.2)
        #expect(VO2Max.change([nil, 51.4]) == nil)
    }
}
