import Foundation
import Testing
@preconcurrency import WhoopProtocol
@testable import TetherCore

/// Walks found from the strap's step flags, even when heart rate never climbs 30 above resting.
@Suite("Step walks")
struct StepWalkTests {
    private let t0 = 1_700_000_000

    /// A reading every 10 s with the given flag, adding `perMinute` steps a minute while walking.
    private func stretch(from start: Int, minutes: Int, flag: Int, perMinute: Int, counter: inout Int) -> [StepSample] {
        (0..<(minutes * 6)).map { tick in
            if flag != 0 { counter += perMinute / 6 }
            return StepSample(ts: start + tick * 10, counter: counter, activityClass: flag)
        }
    }

    private func walk(minutes: Int, perMinute: Int = 108) -> [StepSample] {
        var counter = 500
        return stretch(from: t0, minutes: minutes, flag: 1, perMinute: perMinute, counter: &counter)
    }

    private func calmHR(minutes: Int) -> [HRSample] {
        (0..<(minutes * 60)).map { HRSample(ts: t0 + $0, bpm: 84) }
    }

    @Test func halfAnHourOfWalkingIsAWalk() throws {
        let found = StepWalkFinder.find(steps: walk(minutes: 35), hr: calmHR(minutes: 35), alreadyFound: [],
                                        restingHR: 60, maxHR: 196, sex: "male")
        let walk = try #require(found.first)
        #expect(found.count == 1)
        #expect(walk.kind == .walk)
        #expect(walk.fromSteps)
        #expect(abs(walk.durationMin - 35) <= 1)
        #expect(walk.averageBPM == 84)
    }

    @Test func aWalkUnderHalfAnHourIsNot() {
        #expect(StepWalkFinder.find(steps: walk(minutes: 25), hr: calmHR(minutes: 25), alreadyFound: [],
                                    restingHR: 60, maxHR: 196, sex: "male").isEmpty)
    }

    @Test func aSlowShuffleIsNot() {
        #expect(StepWalkFinder.find(steps: walk(minutes: 25, perMinute: 30), hr: calmHR(minutes: 25), alreadyFound: [],
                                    restingHR: 60, maxHR: 196, sex: "male").isEmpty)
    }

    @Test func aShortStopIsBridged() throws {
        var counter = 500
        let steps = stretch(from: t0, minutes: 16, flag: 1, perMinute: 108, counter: &counter)
            + stretch(from: t0 + 960, minutes: 1, flag: 0, perMinute: 0, counter: &counter)
            + stretch(from: t0 + 1_020, minutes: 16, flag: 1, perMinute: 108, counter: &counter)
        let found = StepWalkFinder.find(steps: steps, hr: calmHR(minutes: 33), alreadyFound: [],
                                        restingHR: 60, maxHR: 196, sex: "male")
        #expect(found.count == 1)
        #expect(abs((try #require(found.first)).durationMin - 33) <= 1)
    }

    @Test func aLongStopSplitsIt() {
        var counter = 500
        let steps = stretch(from: t0, minutes: 20, flag: 1, perMinute: 108, counter: &counter)
            + stretch(from: t0 + 1_200, minutes: 5, flag: 0, perMinute: 0, counter: &counter)
            + stretch(from: t0 + 1_500, minutes: 20, flag: 1, perMinute: 108, counter: &counter)
        #expect(StepWalkFinder.find(steps: steps, hr: calmHR(minutes: 45), alreadyFound: [],
                                    restingHR: 60, maxHR: 196, sex: "male").isEmpty)
    }

    @Test func aWalkInsideAHeartRateWorkoutIsNotCountedTwice() {
        let run = Workout(start: t0 + 300, end: t0 + 900, averageBPM: 150, peakBPM: 170, kind: .run,
                          kindIsYours: false, effort: 8, isManual: false)
        #expect(StepWalkFinder.find(steps: walk(minutes: 35), hr: calmHR(minutes: 35), alreadyFound: [run],
                                    restingHR: 60, maxHR: 196, sex: "male").isEmpty)
    }
}
