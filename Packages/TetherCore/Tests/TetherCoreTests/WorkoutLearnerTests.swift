import Foundation
import StrandAnalytics
import Testing
@testable import TetherCore

/// The workouts you name teach Tether, so the next one like them gets the same name.
@Suite("Learning your sports")
struct WorkoutLearnerTests {
    private func defaults() -> UserDefaults {
        let name = "learner-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    private func football(_ jitter: Double = 0) -> [Double] {
        WorkoutLearner.signature(WorkoutClassFeatures(
            durationSec: 3_600 + jitter * 600, meanHR: 150, peakHR: 188, meanHRRPct: 60 + jitter * 3,
            hrCV: 0.13, stillFraction: 0.3, walkFraction: 0.35 - jitter * 0.03, runFraction: 0.35 + jitter * 0.03,
            tickCoverage: 1, motionVariance: 0.2, motionCV: 1.1, kcalPerMin: nil))
    }

    private var run: [Double] {
        WorkoutLearner.signature(WorkoutClassFeatures(
            durationSec: 1_800, meanHR: 160, peakHR: 172, meanHRRPct: 70, hrCV: 0.03, stillFraction: 0,
            walkFraction: 0.05, runFraction: 0.95, tickCoverage: 1, motionVariance: 0.25, motionCV: 0.4,
            kcalPerMin: nil))
    }

    @Test func threeNamedGamesTeachIt() throws {
        let learner = WorkoutLearner(defaults: defaults())
        learner.learn("football", signature: football(0), start: 1)
        learner.learn("football", signature: football(1), start: 2)
        learner.learn("football", signature: football(-1), start: 3)
        let match = try #require(learner.match(football(0.5)))
        #expect(match.label == "football")
        #expect(match.examples == 3)
    }

    @Test func aRunDoesNotBecomeFootball() {
        let learner = WorkoutLearner(defaults: defaults())
        for start in 1...3 { learner.learn("football", signature: football(Double(start - 2)), start: start) }
        #expect(learner.match(run) == nil)
    }

    @Test func oneExampleIsNotEnough() {
        let learner = WorkoutLearner(defaults: defaults())
        learner.learn("football", signature: football(), start: 1)
        #expect(learner.match(football(0.2)) == nil)
    }

    @Test func renamingAWorkoutReplacesWhatItTaught() {
        let learner = WorkoutLearner(defaults: defaults())
        learner.learn("football", signature: football(), start: 1)
        learner.learn("football", signature: football(0.5), start: 2)
        learner.learn("hockey", signature: football(0.5), start: 2)
        #expect(learner.match(football(0.2)) == nil)
    }

    @Test func aWorkoutIsNotMatchedAgainstItself() {
        let learner = WorkoutLearner(defaults: defaults())
        learner.learn("football", signature: football(), start: 1)
        learner.learn("football", signature: football(0.4), start: 2)
        #expect(learner.match(football(), excluding: 1) == nil)
    }

    @Test func itKeepsTheNewest200() {
        let learner = WorkoutLearner(defaults: defaults())
        for start in 0..<210 { learner.learn("football", signature: football(), start: start) }
        #expect(learner.examples.count == WorkoutLearner.capacity)
        #expect(learner.examples.map(\.start).min() == 10)
    }

    @Test func aNamedWorkoutTeachesTheNextOneThroughEdits() throws {
        let edits = WorkoutEdits(defaults: defaults())
        edits.setKind(.ballSport, for: 1, signature: football(0))
        edits.setKind(.ballSport, for: 2, signature: football(1))
        let guess = Workout(start: 10_000, end: 13_600, averageBPM: 150, peakBPM: 188, kind: .other,
                            kindIsYours: false, effort: 10, isManual: false, signature: football(0.5))
        let shown = try #require(WorkoutFinder.apply(edits, to: [guess], hr: [], restingHR: 60, maxHR: 196,
                                                     sex: "male").first)
        #expect(shown.kind == .ballSport)
        #expect(shown.learnedFrom == 2)
        #expect(!shown.kindIsYours)
    }
}
