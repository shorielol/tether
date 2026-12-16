import Foundation
import Testing
@testable import TetherCore

/// Synthetic tracks with known answers. One degree of latitude is πR/180 metres on the mean-radius
/// sphere the haversine uses, so "n metres north" is exact.
enum Tracks {
    static let start = 1_765_870_000.0
    static let lat0 = 28.5245
    static let lon0 = 77.1855
    static let metresPerDegree = Double.pi * Geo.earthRadius / 180

    static func point(northOf metres: Double, at ts: Double, accuracy: Double = 5,
                      altitude: Double? = nil, bpm: Int? = nil) -> TrackPoint {
        TrackPoint(ts: ts, lat: lat0 + metres / metresPerDegree, lon: lon0, altitude: altitude,
                   accuracy: accuracy, bpm: bpm)
    }

    /// Running north at `speed` m/s with one fix a second.
    static func run(seconds: Int, speed: Double, from metres: Double = 0, at ts: Double = start,
                    bpm: Int? = nil) -> [TrackPoint] {
        (0...seconds).map { point(northOf: metres + Double($0) * speed, at: ts + Double($0), bpm: bpm) }
    }

    static func track(_ points: [TrackPoint]) -> RunTrack {
        points.reduce(RunTrack()) { $0.adding($1) }
    }
}

@Suite("Run track: distance, filtering, pace, splits")
struct RunTrackTests {
    @Test func aStraightKilometreMeasuresAKilometre() {
        let track = Tracks.track(Tracks.run(seconds: 333, speed: 3.0))
        #expect(abs(track.distance - 999) < 1)
        #expect(abs(track.movingSeconds - 333) < 1)
    }

    @Test func aFixWithPoorAccuracyIsDropped() {
        var points = Tracks.run(seconds: 20, speed: 3)
        points.insert(Tracks.point(northOf: 400, at: Tracks.start + 10.5, accuracy: 65), at: 11)
        let track = Tracks.track(points)
        #expect(abs(track.distance - 60) < 0.5)
    }

    @Test func aSpikeFasterThanARunnerIsDropped() {
        var points = Tracks.run(seconds: 20, speed: 3)
        // A good-accuracy fix 200 m away half a second later: 400 m/s, so it can't be real.
        points.insert(Tracks.point(northOf: 230, at: Tracks.start + 10.5), at: 11)
        let track = Tracks.track(points)
        #expect(abs(track.distance - 60) < 0.5)
    }

    @Test func standingStillWithJitterAddsAlmostNothingAndAutoPauses() {
        let moving = Tracks.run(seconds: 60, speed: 3)
        let jitter = (1...60).map { s in
            Tracks.point(northOf: 180 + (s.isMultiple(of: 2) ? 1.5 : -1.5), at: Tracks.start + 60 + Double(s))
        }
        let track = Tracks.track(moving + jitter)
        #expect(track.distance < 185)
        #expect(abs(track.movingSeconds - 60) < 2)
        #expect(track.isAutoPaused(at: Tracks.start + 120))
        #expect(!Tracks.track(moving).isAutoPaused(at: Tracks.start + 61))
    }

    @Test func currentPaceReadsTheLastThirtySeconds() {
        let slow = Tracks.run(seconds: 120, speed: 2.5)
        let fast = Tracks.run(seconds: 60, speed: 3.5, from: 300, at: Tracks.start + 121)
        let track = Tracks.track(slow + fast)
        let pace = try! #require(track.currentPace)
        #expect(abs(pace - 1000 / 3.5) < 3)
        let average = try! #require(track.averagePace)
        #expect(average > pace)
    }

    @Test func noPaceUntilThereIsDistance() {
        #expect(RunTrack().currentPace == nil)
        #expect(RunTrack().averagePace == nil)
    }

    @Test func eachKilometreBecomesASplitWithItsHeartRate() {
        let first = Tracks.run(seconds: 400, speed: 2.5, bpm: 140)
        let second = Tracks.run(seconds: 400, speed: 2.5, from: 1000, at: Tracks.start + 401, bpm: 160)
        let track = Tracks.track(first + second)
        #expect(track.splits.count == 2)
        #expect(abs(track.splits[0].seconds - 400) < 2)
        #expect(track.splits[0].averageBPM == 140)
        #expect(track.splits[1].averageBPM == 160)
        #expect(track.splits[1].index == 2)
    }

    @Test func climbIgnoresAltitudeNoise() {
        let points = (0...200).map { s -> TrackPoint in
            let noise = s.isMultiple(of: 2) ? 0.8 : -0.8
            return Tracks.point(northOf: Double(s) * 3, at: Tracks.start + Double(s),
                                altitude: 100 + Double(s) * 0.1 + noise)
        }
        let track = Tracks.track(points)
        #expect(abs(track.elevationGain - 20) < 3)
    }

    @Test func fastestWindowFindsTheQuickKilometre() {
        let slow = Tracks.run(seconds: 400, speed: 2.5)
        let fast = Tracks.run(seconds: 250, speed: 4, from: 1000, at: Tracks.start + 401)
        let track = Tracks.track(slow + fast)
        let best = try! #require(track.fastest(metres: 1000))
        #expect(abs(best - 250) < 3)
        #expect(track.fastest(metres: 5000) == nil)
    }

    @Test func aTrackSurvivesBeingSavedAndRestored() throws {
        let track = Tracks.track(Tracks.run(seconds: 50, speed: 3, bpm: 150))
        let restored = try JSONDecoder().decode(RunTrack.self, from: JSONEncoder().encode(track))
        #expect(restored == track)
        #expect(restored.adding(Tracks.point(northOf: 156, at: Tracks.start + 52)).distance > track.distance)
    }

    @Test func zoneRunsGroupThePointsByHeartRate() {
        let easy = Tracks.run(seconds: 30, speed: 3, bpm: 120)
        let hard = Tracks.run(seconds: 30, speed: 3, from: 93, at: Tracks.start + 31, bpm: 175)
        let runs = Tracks.track(easy + hard).zoneRuns(maxHR: 196)
        #expect(runs.count == 2)
        #expect(runs[0].zone == TodayAnalytics.zone(bpm: 120, maxHR: 196))
        #expect(runs[1].zone == TodayAnalytics.zone(bpm: 175, maxHR: 196))
        // Consecutive runs share their joining point, so the line has no gaps.
        #expect(runs[0].points.last == runs[1].points.first)
    }
}

@Suite("Personal bests across runs")
struct PersonalBestsTests {
    @Test func bestsComeFromTheRightRuns() {
        let a = Tracks.track(Tracks.run(seconds: 2100, speed: 3))      // 6.3 km at 3 m/s
        let b = Tracks.track(Tracks.run(seconds: 400, speed: 4))       // 1.6 km at 4 m/s
        let bests = PersonalBests(runs: [(start: 100, track: a), (start: 200, track: b)])
        #expect(bests.oneK?.start == 200)
        #expect(abs((bests.oneK?.seconds ?? 0) - 250) < 2)
        #expect(bests.fiveK?.start == 100)
        #expect(bests.tenK == nil)
        #expect(bests.longest?.start == 100)
    }

    @Test func aRunThatBeatsAnEarlierOneEarnsThatBest() {
        let slow = Tracks.track(Tracks.run(seconds: 2100, speed: 3))   // 6.3 km
        let quick = Tracks.track(Tracks.run(seconds: 400, speed: 4))   // 1.6 km, faster 1K
        let runs = [(start: 100, track: slow), (start: 200, track: quick)]
        #expect(PersonalBests.newBests(for: 200, in: runs) == [.oneK])
        // No earlier 5K to beat, so only Longest counts.
        #expect(PersonalBests.newBests(for: 100, in: runs) == [.longest])
    }

    @Test func aFirstRunBeatsNothing() {
        let only = Tracks.track(Tracks.run(seconds: 400, speed: 4))
        #expect(PersonalBests.newBests(for: 100, in: [(start: 100, track: only)]).isEmpty)
    }

    @Test func noRunsMeansNoBests() {
        let bests = PersonalBests(runs: [])
        #expect(bests.oneK == nil && bests.longest == nil)
    }
}

@Suite("GPX export")
struct GPXWriterTests {
    @Test func writesEveryPointWithTimeAndHeartRate() {
        let track = Tracks.track(Tracks.run(seconds: 9, speed: 3, bpm: 150))
        let gpx = GPXWriter.gpx(track, name: "Morning run")
        #expect(gpx.hasPrefix("<?xml"))
        #expect(gpx.components(separatedBy: "<trkpt ").count - 1 == track.points.count)
        #expect(gpx.contains("<gpxtpx:hr>150</gpxtpx:hr>"))
        #expect(gpx.contains("<time>2025-12-16T"))
        #expect(gpx.contains("<name>Morning run</name>"))
    }

    @Test func escapesTheName() {
        let gpx = GPXWriter.gpx(RunTrack(), name: "Tom & Jerry <run>")
        #expect(gpx.contains("Tom &amp; Jerry &lt;run&gt;"))
    }
}

@Suite("GPX is well-formed XML")
struct GPXParseTests {
    @Test func aParserReadsEveryTrackPoint() {
        let track = Tracks.track((0...30).map {
            Tracks.point(northOf: Double($0) * 3, at: Tracks.start + Double($0), altitude: 210, bpm: 140 + $0)
        })
        let data = Data(GPXWriter.gpx(track, name: "Run & done").utf8)
        let counter = TrackPointCounter()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.delegate = counter
        #expect(parser.parse())
        #expect(counter.points == track.points.count)
        #expect(counter.heartRates == track.points.count)
    }
}

final class TrackPointCounter: NSObject, XMLParserDelegate {
    var points = 0
    var heartRates = 0
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        if name == "trkpt", namespaceURI == "http://www.topografix.com/GPX/1/1" { points += 1 }
        if name == "hr", namespaceURI == "http://www.garmin.com/xmlschemas/TrackPointExtension/v1" { heartRates += 1 }
    }
}
