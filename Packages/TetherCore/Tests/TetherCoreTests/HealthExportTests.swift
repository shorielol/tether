import Foundation
import Testing
@testable import TetherCore

@Suite("Apple Health export: what Tether writes")
struct HealthExportTests {
    static let wake = 1_764_390_000
    static func night(stages: [NightSummary.Stage] = HealthExportTests.stages, start: Int? = wake - 8 * 3_600,
                      sdnn: Double? = 71.5) -> NightSummary {
        NightSummary(day: "2026-11-29", sleepStart: start, sleepEnd: wake, totalSleepMin: 470, efficiency: 0.94,
                     deepMin: 90, remMin: 100, lightMin: 280, disturbances: 3, restingHR: 52, hrv: 84, respRate: 15.2,
                     charge: 76, rest: nil, drivers: [], stages: stages, hrvSDNN: sdnn)
    }
    static let stages: [NightSummary.Stage] = [
        .init(start: wake - 8 * 3_600, end: wake - 7 * 3_600, kind: .light),
        .init(start: wake - 7 * 3_600, end: wake - 6 * 3_600, kind: .deep),
        .init(start: wake - 6 * 3_600, end: wake - 6 * 3_600 + 600, kind: .wake),
        .init(start: wake - 6 * 3_600 + 600, end: wake, kind: .rem)
    ]

    @Test func stagesBecomeAppleSleepValues() throws {
        let export = try #require(HealthExport.night(Self.night()))
        #expect(export.sleep.map(\.value) == [.core, .deep, .awake, .rem])
        #expect(export.sleep.first?.start == Self.wake - 8 * 3_600)
        #expect(export.sleep.last?.end == Self.wake)
    }

    @Test func aNightWithoutStagesIsOneAsleepSpan() throws {
        let export = try #require(HealthExport.night(Self.night(stages: [])))
        #expect(export.sleep == [.init(start: Self.wake - 8 * 3_600, end: Self.wake, value: .asleep)])
    }

    @Test func noSleepWindowMeansNothingToWrite() {
        #expect(HealthExport.night(Self.night(start: nil)) == nil)
    }

    @Test func nightlyNumbersAreStampedAtWaking() throws {
        let export = try #require(HealthExport.night(Self.night()))
        #expect(export.restingHR == .init(start: Self.wake, end: Self.wake, value: 52))
        #expect(export.hrvSDNN == .init(start: Self.wake, end: Self.wake, value: 71.5))
        #expect(export.respiratoryRate == .init(start: Self.wake, end: Self.wake, value: 15.2))
    }

    @Test func rmssdIsNeverWrittenAsAppleHRV() throws {
        let export = try #require(HealthExport.night(Self.night(sdnn: nil)))
        #expect(export.hrvSDNN == nil)
    }

    @Test func theFingerprintMovesOnlyWhenTheNightDoes() throws {
        let a = try #require(HealthExport.night(Self.night()))
        let b = try #require(HealthExport.night(Self.night()))
        let c = try #require(HealthExport.night(Self.night(sdnn: 70)))
        #expect(a.fingerprint == b.fingerprint)
        #expect(a.fingerprint != c.fingerprint)
    }

    @Test func heartRateIsAveragedPerMinute() {
        let start = 1_764_400_020  // 07:07:00 UTC, on a minute
        let first = (0..<60).map { (ts: start + $0, bpm: $0.isMultiple(of: 2) ? 60 : 62) }
        let second = (60..<90).map { (ts: start + $0, bpm: 90) }
        let spans = HealthExport.minuteHeartRate(first + second)
        #expect(spans == [.init(start: start, end: start + 60, value: 61), .init(start: start + 60, end: start + 120, value: 90)])
    }

    @Test func aMinuteWithFewReadingsIsLeftOut() {
        let start = 1_764_400_020
        let sparse = (0..<5).map { (ts: start + $0 * 10, bpm: 70) }
        #expect(HealthExport.minuteHeartRate(sparse).isEmpty)
    }

    @Test func hourWindowsAreWholeHoursOldestFirstEndingNow() {
        let hour = 1_764_399_600  // on the hour
        let now = hour + 25 * 60
        #expect(HealthExport.hourWindows(endingAt: now, hours: 2) == [hour - 3_600...hour - 1, hour...now])
    }

    @Test func workoutFingerprintFollowsWhatHealthShows() {
        let w = Workout(start: 100, end: 1_900, averageBPM: 140, peakBPM: 171, kind: .run, kindIsYours: true, effort: 12, isManual: false)
        let same = Workout(start: 100, end: 1_900, averageBPM: 140, peakBPM: 171, kind: .run, kindIsYours: false, effort: 12, isManual: false)
        let changed = Workout(start: 100, end: 1_900, averageBPM: 140, peakBPM: 171, kind: .walk, kindIsYours: true, effort: 12, isManual: false)
        #expect(HealthExport.fingerprint(w) == HealthExport.fingerprint(same))
        #expect(HealthExport.fingerprint(w) != HealthExport.fingerprint(changed))
    }
}
