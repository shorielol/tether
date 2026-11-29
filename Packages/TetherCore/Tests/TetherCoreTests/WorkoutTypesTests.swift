import Foundation
import StrandAnalytics
import Testing
@testable import TetherCore

/// Tether's wider workout types, from what 1 Hz motion, the strap's gait flags and heart rate can tell apart.
@Suite("Workout types")
struct WorkoutTypesTests {
    private func features(minutes: Double, hrr: Double?, cv: Double, still: Double = 0, walk: Double = 0,
                          run: Double = 0, coverage: Double = 0, motionVariance: Double = 0.05,
                          motionCV: Double = 0.5, peak: Int = 150) -> WorkoutClassFeatures {
        WorkoutClassFeatures(durationSec: minutes * 60, meanHR: 140, peakHR: peak, meanHRRPct: hrr, hrCV: cv,
                             stillFraction: still, walkFraction: walk, runFraction: run, tickCoverage: coverage,
                             motionVariance: motionVariance, motionCV: motionCV, kcalPerMin: nil)
    }

    private func kind(_ f: WorkoutClassFeatures) -> Workout.Kind {
        WorkoutTyper.kind(f, restingHR: 60, maxHR: 196)
    }

    @Test func aLongClimbingWalkIsAHike() {
        #expect(kind(features(minutes: 75, hrr: 40, cv: 0.06, walk: 0.85, coverage: 0.9)) == .hike)
    }

    @Test func anEasyWalkStaysAWalk() {
        #expect(kind(features(minutes: 75, hrr: 20, cv: 0.05, walk: 0.85, coverage: 0.9)) == .walk)
        #expect(kind(features(minutes: 25, hrr: 40, cv: 0.05, walk: 0.85, coverage: 0.9)) == .walk)
    }

    @Test func runFlagsMakeARun() {
        #expect(kind(features(minutes: 30, hrr: 66, cv: 0.03, run: 0.9, coverage: 1)) == .run)
    }

    @Test func stopStartRunningWithAJumpyHeartRateIsABallSport() {
        #expect(kind(features(minutes: 60, hrr: 60, cv: 0.13, still: 0.3, walk: 0.35, run: 0.35, coverage: 1,
                              motionVariance: 0.2, motionCV: 1.1, peak: 188)) == .ballSport)
    }

    @Test func sawToothHeartRateReachingNearMaxIsIntervals() {
        #expect(kind(features(minutes: 25, hrr: 62, cv: 0.14, motionVariance: 0.1, peak: 186)) == .intervals)
    }

    @Test func steadyEffortWithAStillWristIsACardioMachine() {
        #expect(kind(features(minutes: 40, hrr: 55, cv: 0.03, still: 0.95, coverage: 1,
                              motionVariance: 0.002, motionCV: 0.3)) == .machine)
    }

    @Test func noMotionDataIsNeverCalledAMachine() {
        #expect(kind(features(minutes: 40, hrr: 55, cv: 0.03, motionVariance: 0, motionCV: 0)) != .machine)
    }

    @Test func skiIsOnlyEverYourChoice() {
        let skiLike = features(minutes: 90, hrr: 50, cv: 0.15, still: 0.9, coverage: 1, motionVariance: 0.3,
                               motionCV: 0.9, peak: 160)
        #expect(WorkoutTypeClassifier.classify(skiLike).predictedClass == .ski)
        #expect(kind(skiLike) != .ski)
    }
}
