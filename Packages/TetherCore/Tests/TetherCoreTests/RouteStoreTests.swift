import Foundation
import Testing
@testable import TetherCore

@Suite("Saved runs on the phone")
struct RouteStoreTests {
    private func store() -> RouteStore {
        RouteStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("routes-\(UUID().uuidString)"))
    }

    private func run(start: Int, metres: Int = 300) -> SavedRun {
        SavedRun(start: start, kind: .run, name: "Morning run",
                 track: Tracks.track(Tracks.run(seconds: metres / 3, speed: 3, at: Double(start))))
    }

    @Test func aRunSavesAndLoadsBack() throws {
        let store = store()
        let saved = run(start: 1_765_870_000)
        try store.save(saved)
        #expect(store.load(start: saved.start) == saved)
    }

    @Test func allRunsComeNewestFirst() throws {
        let store = store()
        try store.save(run(start: 100))
        try store.save(run(start: 300))
        try store.save(run(start: 200))
        #expect(store.all().map(\.start) == [300, 200, 100])
    }

    @Test func aDamagedFileIsSkippedNotFatal() throws {
        let store = store()
        try store.save(run(start: 100))
        try Data("not json".utf8).write(to: store.directory.appendingPathComponent("200.json"))
        #expect(store.all().map(\.start) == [100])
    }

    @Test func deletingARunRemovesIt() throws {
        let store = store()
        try store.save(run(start: 100))
        try store.delete(start: 100)
        #expect(store.load(start: 100) == nil)
        #expect(store.all().isEmpty)
    }

    @Test func anEmptyStoreHasNoRuns() {
        #expect(store().all().isEmpty)
    }

    @Test func theGPXGoesInAYearAndMonthFolder() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        // 2025-12-16 07:26 UTC is 12:56 in India.
        #expect(SavedRun.gpxPath(start: 1_765_870_000, calendar: calendar) == "routes/2025/12/1765870000.gpx")
    }

    @Test func defaultNamesFollowTheTimeOfDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let midnight = 1_765_843_200 // 2025-12-16 00:00 UTC
        #expect(SavedRun.defaultName(kind: .run, start: midnight + 6 * 3600, calendar: calendar) == "Morning run")
        #expect(SavedRun.defaultName(kind: .cycle, start: midnight + 14 * 3600, calendar: calendar) == "Afternoon ride")
        #expect(SavedRun.defaultName(kind: .walk, start: midnight + 19 * 3600, calendar: calendar) == "Evening walk")
        #expect(SavedRun.defaultName(kind: .run, start: midnight + 23 * 3600, calendar: calendar) == "Night run")
    }
}
