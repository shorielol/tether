import XCTest
import WhoopProtocol
@testable import WhoopStore

/// tether: the best one-minute average heart rate in a window, for the VO2 max estimate.
final class HRPeakMinuteTests: XCTestCase {
    private func store(with samples: [HRSample]) async throws -> WhoopStore {
        let store = try await WhoopStore.inMemory()
        try await store.upsertDevice(id: "dev1", mac: nil, name: "Strap")
        _ = try await store.insert(Streams(hr: samples), deviceId: "dev1")
        return store
    }

    func testTheHardestFullMinuteWins() async throws {
        let easy = (0..<60).map { HRSample(ts: 6_000 + $0, bpm: 120) }
        let hard = (0..<60).map { HRSample(ts: 6_060 + $0, bpm: 170) }
        let store = try await store(with: easy + hard)
        let peak = try await store.hrPeakMinute(deviceId: "dev1", from: 6_000, to: 6_200, minReadings: 30)
        XCTAssertEqual(peak, 170)
    }

    func testASpikeInAThinMinuteIsIgnored() async throws {
        let steady = (0..<60).map { HRSample(ts: 6_000 + $0, bpm: 130) }
        let spike = [HRSample(ts: 6_065, bpm: 220), HRSample(ts: 6_066, bpm: 221)]
        let store = try await store(with: steady + spike)
        let peak = try await store.hrPeakMinute(deviceId: "dev1", from: 6_000, to: 6_200, minReadings: 30)
        XCTAssertEqual(peak, 130)
    }

    func testAnEmptyWindowIsNil() async throws {
        let store = try await store(with: [])
        let peak = try await store.hrPeakMinute(deviceId: "dev1", from: 0, to: 100, minReadings: 30)
        XCTAssertNil(peak)
    }
}
