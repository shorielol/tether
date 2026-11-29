import Foundation
import Testing
@testable import TetherCore

@Suite("How often to sync the strap")
struct HistoryCadenceTests {
    static let now = 1_795_000_000

    private func interval(charging: Bool = false, heard: Int? = 10, rose: Int? = nil) -> Int {
        HistoryCadence.interval(charging: charging, lastHeartAt: heard.map { Self.now - $0 },
                                batteryRoseAt: rose.map { Self.now - $0 }, now: Self.now)
    }

    @Test func onYourWristItSyncsEveryFiveMinutes() {
        #expect(interval() == 5 * 60)
        #expect(interval(heard: nil) == 5 * 60, "never heard: nothing to go on")
    }

    @Test func onTheChargerItSyncsEveryMinute() {
        #expect(interval(charging: true) == 60)
    }

    @Test func aRisingBatteryLevelSyncsFastForTenMinutes() {
        #expect(interval(rose: 9 * 60) == 60)
        #expect(interval(rose: 11 * 60) == 5 * 60)
    }

    @Test func heartRateStoppingSyncsFastForHalfAnHour() {
        #expect(interval(heard: 90) == 5 * 60, "a short gap is just a gap")
        #expect(interval(heard: 2 * 60) == 60)
        #expect(interval(heard: 30 * 60) == 60)
        #expect(interval(heard: 31 * 60) == 5 * 60, "a strap left on a desk goes back to normal")
    }
}
