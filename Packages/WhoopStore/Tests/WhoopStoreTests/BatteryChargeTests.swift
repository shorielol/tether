import XCTest
import WhoopProtocol
@testable import WhoopStore

/// tether: battery readings with the charging bit, for the strap charging estimate.
final class BatteryChargeTests: XCTestCase {
    func testReadingsKeepTheChargingBitInTimeOrder() async throws {
        let store = try await WhoopStore.inMemory()
        try await store.upsertDevice(id: "dev1", mac: nil, name: "Strap")
        var streams = Streams()
        streams.battery = [BatterySample(ts: 2_000, soc: 61, mv: 4_000, charging: true),
                           BatterySample(ts: 1_000, soc: 54, mv: 3_900, charging: false),
                           BatterySample(ts: 9_000, soc: 99, mv: 4_200, charging: true)]
        _ = try await store.insert(streams, deviceId: "dev1")
        let readings = try await store.batteryCharge(deviceId: "dev1", from: 0, to: 5_000, limit: 10)
        XCTAssertEqual(readings.map(\.ts), [1_000, 2_000])
        XCTAssertEqual(readings.map(\.charging), [false, true])
        XCTAssertEqual(readings.last?.soc, 61)
    }
}
