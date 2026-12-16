import Foundation
import Testing
@testable import TetherCore

@Suite("Live workout with a GPS route")
struct LiveRunTests {
    static func run() -> LiveWorkout {
        LiveWorkout(kind: .run, start: Int(Tracks.start), maxHR: 196, effortAtStart: nil, stepsAtStart: nil, tracksRoute: true)
    }

    private func feed(_ workout: LiveWorkout, _ points: [TrackPoint]) -> LiveWorkout {
        points.reduce(workout) { $0.adding(fix: $1) }
    }

    @Test func outdoorKindsTrackARouteAndOthersDont() {
        #expect(Workout.Kind.run.tracksRoute)
        #expect(Workout.Kind.walk.tracksRoute)
        #expect(Workout.Kind.hike.tracksRoute)
        #expect(Workout.Kind.cycle.tracksRoute)
        #expect(!Workout.Kind.strength.tracksRoute)
        #expect(!Workout.Kind.machine.tracksRoute)
    }

    @Test func fixesBuildTheRouteAndCarryTheLatestHeartRate() {
        var w = Self.run().adding(ts: Int(Tracks.start), bpm: 150)
        w = feed(w, Tracks.run(seconds: 100, speed: 3))
        let track = try! #require(w.track)
        #expect(abs(track.distance - 300) < 1)
        #expect(track.points.last?.bpm == 150)
    }

    @Test func aWorkoutWithoutARouteIgnoresFixes() {
        let w = LiveWorkout(kind: .strength, start: Int(Tracks.start), maxHR: 196, effortAtStart: nil, stepsAtStart: nil)
        #expect(feed(w, Tracks.run(seconds: 10, speed: 3)).track == nil)
    }

    @Test func distanceWalkedDuringAPauseIsNotCounted() {
        var w = feed(Self.run(), Tracks.run(seconds: 100, speed: 3))
        w = w.paused(at: Int(Tracks.start) + 100)
        w = feed(w, Tracks.run(seconds: 60, speed: 3, from: 300, at: Tracks.start + 101))
        w = w.resumed(at: Int(Tracks.start) + 161)
        // 180 m further on after the pause, then 100 more seconds of running.
        w = feed(w, Tracks.run(seconds: 100, speed: 3, from: 480, at: Tracks.start + 162))
        let track = try! #require(w.track)
        #expect(abs(track.distance - 600) < 2)
    }

    @Test func aWorkoutSavedBeforeRoutesStillRestores() throws {
        let old = #"{"kind":"run","start":1765870000,"maxHR":196,"zoneSeconds":[0,0,0,0,0,0],"readings":0,"bpmTotal":0,"pausedSeconds":0}"#
        let w = try JSONDecoder().decode(LiveWorkout.self, from: Data(old.utf8))
        #expect(w.track == nil)
        #expect(w.kind == .run)
    }
}
