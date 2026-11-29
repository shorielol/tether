import Foundation
import Testing
@preconcurrency import WhoopProtocol
@testable import TetherCore

/// Workouts are a sharp rise in heart rate while you're moving, not a high heart rate on its own.
@Suite("Finding workouts from a rise while moving")
struct MovingEffortTests {
    private let t0 = 1_700_000_000

    private func hr(_ bpm: Int, from start: Int, seconds: Int) -> [HRSample] {
        (0..<seconds).map { HRSample(ts: start + $0, bpm: bpm) }
    }

    /// Heart rate climbing linearly from `from` to `to` over `seconds`.
    private func climb(_ from: Int, _ to: Int, start: Int, seconds: Int) -> [HRSample] {
        (0..<seconds).map { HRSample(ts: start + $0, bpm: from + (to - from) * $0 / seconds) }
    }

    private func motion(_ g: Double, from start: Int, seconds: Int) -> [GravitySample] {
        (0..<seconds).map { GravitySample(ts: start + $0, x: 0, y: 0, z: 1, dynAccel: g) }
    }

    private func find(_ hr: [HRSample], _ gravity: [GravitySample], steps: [StepSample] = []) -> [MovingEffortFinder.Found] {
        MovingEffortFinder.find(hr: hr, gravity: gravity, steps: steps, restingHR: 55)
    }

    @Test func aStressedStillAfternoonIsNotAWorkout() {
        let day = hr(120, from: t0, seconds: 3 * 3_600)
        #expect(find(day, motion(0.05, from: t0, seconds: 3 * 3_600)).isEmpty)
    }

    @Test func walkingWhileAlreadyStressedIsNot() {
        let day = hr(125, from: t0, seconds: 1_800) + hr(128, from: t0 + 1_800, seconds: 1_800)
        let moves = motion(0.05, from: t0, seconds: 1_800) + motion(0.9, from: t0 + 1_800, seconds: 1_800)
        #expect(find(day, moves).isEmpty)
    }

    @Test func aRunFromRestIsOne() throws {
        let day = hr(80, from: t0, seconds: 1_800) + climb(80, 150, start: t0 + 1_800, seconds: 240)
            + hr(150, from: t0 + 2_040, seconds: 1_560) + hr(85, from: t0 + 3_600, seconds: 1_800)
        let moves = motion(0.05, from: t0, seconds: 1_800) + motion(1.2, from: t0 + 1_800, seconds: 1_800)
            + motion(0.05, from: t0 + 3_600, seconds: 1_800)
        let found = find(day, moves)
        let run = try #require(found.first)
        #expect(found.count == 1)
        #expect(abs((run.end - run.start) / 60 - 30) <= 1)
        #expect(run.peakBpm == 150)
    }

    @Test func exerciseStartingFromAStressedHeartRateStillCounts() {
        let day = hr(115, from: t0, seconds: 1_800) + climb(115, 150, start: t0 + 1_800, seconds: 300)
            + hr(150, from: t0 + 2_100, seconds: 1_500)
        let moves = motion(0.1, from: t0, seconds: 1_800) + motion(1.0, from: t0 + 1_800, seconds: 1_800)
        #expect(find(day, moves).count == 1)
    }

    @Test func anEightMinuteBurstIsNot() {
        let day = hr(80, from: t0, seconds: 1_800) + hr(150, from: t0 + 1_800, seconds: 480)
            + hr(85, from: t0 + 2_280, seconds: 1_800)
        let moves = motion(0.05, from: t0, seconds: 1_800) + motion(1.2, from: t0 + 1_800, seconds: 480)
            + motion(0.05, from: t0 + 2_280, seconds: 1_800)
        #expect(find(day, moves).isEmpty)
    }

    @Test func itEndsWhenTheMovingStops() throws {
        let day = hr(80, from: t0, seconds: 1_800) + hr(150, from: t0 + 1_800, seconds: 3_600)
        let moves = motion(0.05, from: t0, seconds: 1_800) + motion(1.2, from: t0 + 1_800, seconds: 1_200)
            + motion(0.05, from: t0 + 3_000, seconds: 2_400)
        let found = try #require(find(day, moves).first)
        #expect(abs((found.end - found.start) / 60 - 20) <= 1)
    }

    @Test func theStrapsRunningFlagsCountAsMovingWithoutAcceleration() {
        let day = hr(80, from: t0, seconds: 1_800) + hr(150, from: t0 + 1_800, seconds: 1_800)
        var counter = 0
        let steps = (0..<1_800).map { second -> StepSample in
            counter += 3
            return StepSample(ts: t0 + 1_800 + second, counter: counter, activityClass: 2)
        }
        #expect(find(day, [], steps: steps).count == 1)
    }
}
