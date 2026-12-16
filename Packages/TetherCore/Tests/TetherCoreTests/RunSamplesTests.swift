import Foundation
import Testing
@testable import TetherCore

@Suite("Run samples: the summary's pace and heart-rate chart")
struct RunSamplesTests {
    @Test func aSteadyRunHasASteadyPaceEveryTenSeconds() throws {
        let track = Tracks.track(Tracks.run(seconds: 120, speed: 3.0, bpm: 150))
        let samples = track.samples(every: 10)
        #expect(samples.count == 13)
        #expect(samples.first?.elapsed == 0)
        #expect(samples.last?.elapsed == 120)
        let pace = try #require(samples.last?.pace)
        #expect(abs(pace - 333.3) < 1)
        #expect(samples.allSatisfy { $0.bpm == 150 })
    }

    @Test func theFirstFewSecondsHaveNoPaceYet() {
        let samples = Tracks.track(Tracks.run(seconds: 30, speed: 3.0)).samples(every: 1)
        #expect(samples.first?.pace == nil)
    }

    @Test func anEmptyTrackHasNoSamples() {
        #expect(RunTrack().samples(every: 10).isEmpty)
    }
}
