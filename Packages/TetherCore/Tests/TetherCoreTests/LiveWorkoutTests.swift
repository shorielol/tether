import Foundation
import Testing
@testable import TetherCore

@Suite("Live workout: zones, pauses, what it added")
struct LiveWorkoutTests {
    static let start = 1_764_400_000
    /// Age 17: max HR 196, so zone 1 starts near 98 and zone 4 near 157.
    static func workout() -> LiveWorkout {
        LiveWorkout(kind: .run, start: start, maxHR: 196, effortAtStart: 47.1, stepsAtStart: 4_000)
    }

    private func feed(_ workout: LiveWorkout, from: Int, seconds: Int, bpm: Int) -> LiveWorkout {
        (0..<seconds).reduce(workout) { $0.adding(ts: from + $1, bpm: bpm) }
    }

    @Test func secondsLandInTheirZones() {
        var w = feed(Self.workout(), from: Self.start, seconds: 60, bpm: 120)
        w = feed(w, from: Self.start + 60, seconds: 30, bpm: 170)
        let easy = TodayAnalytics.zone(bpm: 120, maxHR: 196)
        let hard = TodayAnalytics.zone(bpm: 170, maxHR: 196)
        #expect(w.zoneSeconds[easy] == 60)
        #expect(w.zoneSeconds[hard] == 30)
        #expect(w.zoneSeconds.reduce(0, +) == 90)
    }

    @Test func averageAndPeakFollowTheReadings() {
        var w = feed(Self.workout(), from: Self.start, seconds: 10, bpm: 140)
        w = feed(w, from: Self.start + 10, seconds: 10, bpm: 160)
        #expect(w.averageBPM == 150)
        #expect(w.peakBPM == 160)
        #expect(w.currentBPM == 160)
    }

    @Test func aRepeatedOrOldReadingIsIgnored() {
        let w = Self.workout().adding(ts: Self.start + 5, bpm: 140).adding(ts: Self.start + 5, bpm: 190).adding(ts: Self.start + 2, bpm: 190)
        #expect(w.peakBPM == 140)
        #expect(w.zoneSeconds.reduce(0, +) == 1)
    }

    @Test func aGapInTheReadingsIsNotCountedAsTime() {
        let w = Self.workout().adding(ts: Self.start, bpm: 140).adding(ts: Self.start + 600, bpm: 140)
        #expect(w.zoneSeconds.reduce(0, +) <= 1 + LiveWorkout.maxGapSeconds)
    }

    @Test func pausedTimeIsLeftOutOfTheClockAndTheZones() {
        var w = feed(Self.workout(), from: Self.start, seconds: 60, bpm: 140)
        w = w.paused(at: Self.start + 60)
        w = feed(w, from: Self.start + 60, seconds: 120, bpm: 140)
        w = w.resumed(at: Self.start + 180)
        #expect(w.elapsed(at: Self.start + 240) == 120)
        #expect(w.zoneSeconds.reduce(0, +) == 60)
        #expect(w.isPaused == false)
    }

    @Test func effortAndStepsAreCountedFromTheStart() {
        let w = Self.workout()
        #expect(w.effortAdded(now: 61.3).map { ($0 * 10).rounded() / 10 } == 14.2)
        #expect(w.stepsTaken(now: 6_846) == 2_846)
        #expect(w.stepsTaken(now: nil) == nil)
        #expect(w.stepsTaken(now: 3_000) == 0)
    }

    @Test func itSurvivesARelaunch() throws {
        let w = feed(Self.workout(), from: Self.start, seconds: 30, bpm: 150)
        let data = try JSONEncoder().encode(w)
        #expect(try JSONDecoder().decode(LiveWorkout.self, from: data) == w)
    }

    @Test func theCoachLineSaysWhereEffortSits() {
        #expect(LiveWorkout.coachLine(effort: 61.3, target: 55...75) == "Inside today's target. Effort 61.3 sits in 55–75.")
        #expect(LiveWorkout.coachLine(effort: 50.2, target: 55...75) == "4.8 to go to reach today's target of 55–75.")
        #expect(LiveWorkout.coachLine(effort: 78, target: 55...75) == "Past today's target of 55–75. Ease off if you want to keep it there.")
        #expect(LiveWorkout.coachLine(effort: nil, target: 55...75) == "Effort fills in after the first few minutes.")
        #expect(LiveWorkout.coachLine(effort: 60, target: nil) == "Effort 60.0 so far today.")
    }
}
