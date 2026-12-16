import Foundation
import Testing
@testable import TetherSnapshot

@Suite("Workout Live Activity: what the lock screen shows")
struct WorkoutStatusTests {
    @Test func theClockStartsLaterByThePausedTime() {
        let start = Date(timeIntervalSince1970: 1_000)
        let status = WorkoutStatus(bpm: 158, zone: 4, effort: 61.3, targetLow: 55, targetHigh: 75,
                                   startedAt: start, pausedSeconds: 90, pausedFor: nil)
        #expect(status.clockStart == Date(timeIntervalSince1970: 1_090))
    }

    @Test func zonesHaveShortNames() {
        #expect(WorkoutStatus.zoneLabel(4) == "Zone 4 · Threshold")
        #expect(WorkoutStatus.zoneLabel(0) == "Below zones")
        #expect(WorkoutStatus.zoneLabel(nil) == "–")
    }

    @Test func effortSitsOnATrackOfOneHundred() {
        let status = WorkoutStatus(bpm: nil, zone: nil, effort: 61.3, targetLow: 55, targetHigh: 75,
                                   startedAt: .now, pausedSeconds: 0, pausedFor: nil)
        #expect(status.effortFraction == 0.613)
        #expect(WorkoutStatus(bpm: nil, zone: nil, effort: 140, targetLow: nil, targetHigh: nil,
                              startedAt: .now, pausedSeconds: 0, pausedFor: nil).effortFraction == 1)
    }

    @Test func aRunShowsDistanceAndPace() {
        let status = WorkoutStatus(bpm: 150, zone: 3, effort: nil, targetLow: nil, targetHigh: nil, startedAt: .now,
                                   pausedSeconds: 0, pausedFor: nil, metres: 4_823, paceSeconds: 337)
        #expect(status.isRoute)
        #expect(status.distanceText == "4.82")
        #expect(status.paceText == "5:37")
    }

    @Test func noPaceYetShowsADash() {
        let status = WorkoutStatus(bpm: nil, zone: nil, effort: nil, targetLow: nil, targetHigh: nil, startedAt: .now,
                                   pausedSeconds: 0, pausedFor: nil, metres: 0, paceSeconds: nil)
        #expect(status.paceText == "–:––")
        #expect(status.distanceText == "0.00")
    }

    @Test func aStateSavedBeforeRunsStillDecodesAsNotARoute() throws {
        let old = WorkoutStatus(bpm: 150, zone: 3, effort: 40, targetLow: nil, targetHigh: nil,
                                startedAt: Date(timeIntervalSince1970: 1_000), pausedSeconds: 0, pausedFor: nil)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
        json.removeValue(forKey: "metres")
        json.removeValue(forKey: "paceSeconds")
        let decoded = try JSONDecoder().decode(WorkoutStatus.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(!decoded.isRoute)
    }
}
