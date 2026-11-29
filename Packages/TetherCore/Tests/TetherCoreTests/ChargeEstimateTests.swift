import Foundation
import Testing
@testable import TetherCore

@Suite("Strap charging")
struct ChargeEstimateTests {
    static let now = 1_795_000_000

    static func reading(_ minutesAgo: Int, _ percent: Double?, _ charging: Bool?) -> ChargeEstimate.Reading {
        .init(ts: now - minutesAgo * 60, percent: percent, charging: charging)
    }

    @Test func twoRisingReadingsGiveARateAndAFullTime() throws {
        let estimate = ChargeEstimate.make(readings: [Self.reading(16, 52, true), Self.reading(8, 56, true),
                                                      Self.reading(0, 60, true)],
                                           livePercent: 61, now: Self.now)
        #expect(estimate.charging)
        #expect(estimate.percent == 61, "the live level wins")
        #expect(try #require(estimate.percentPerHour) == 30)
        #expect(estimate.gainedInWindow == 8)
        #expect(estimate.fullAt == Self.now + 80 * 60, "40% left at 30% an hour")
    }

    @Test func oneReadingIsChargingButHasNoEstimate() {
        let estimate = ChargeEstimate.make(readings: [Self.reading(2, 40, true)], livePercent: nil, now: Self.now)
        #expect(estimate.charging)
        #expect(estimate.percent == 40)
        #expect(estimate.percentPerHour == nil)
        #expect(estimate.fullAt == nil, "a dash until two readings exist")
    }

    @Test func anOldChargingEventNoLongerCounts() {
        let estimate = ChargeEstimate.make(readings: [Self.reading(21, 70, true)], livePercent: 70, now: Self.now)
        #expect(!estimate.charging)
    }

    @Test func aFallingOrFlatChargeGivesNoRate() {
        let falling = ChargeEstimate.make(readings: [Self.reading(10, 60, true), Self.reading(0, 59, true)],
                                          livePercent: nil, now: Self.now)
        #expect(falling.charging)
        #expect(falling.percentPerHour == nil)
        #expect(falling.fullAt == nil)
    }

    @Test func theRateOnlyUsesThisChargeAndTheLastTwentyMinutes() {
        let estimate = ChargeEstimate.make(readings: [Self.reading(40, 10, true), Self.reading(25, 30, false),
                                                      Self.reading(12, 40, true), Self.reading(0, 46, true)],
                                           livePercent: nil, now: Self.now)
        #expect(estimate.percentPerHour == 30, "the reading before it came off the charger is left out")
    }

    @Test func aFullStrapHasNoFullTime() {
        let estimate = ChargeEstimate.make(readings: [Self.reading(10, 98, true), Self.reading(0, 100, true)],
                                           livePercent: 100, now: Self.now)
        #expect(estimate.isFull)
        #expect(estimate.fullAt == nil)
    }

    @Test func aFarOffFullTimeIsNotGiven() {
        let estimate = ChargeEstimate.make(readings: [Self.reading(10, 10, true), Self.reading(0, 10.5, true)],
                                           livePercent: nil, now: Self.now)
        #expect(estimate.percentPerHour == 3)
        #expect(estimate.fullAt == nil, "30 hours away is no estimate")
    }

    @Test func aRisingLiveLevelSaysChargingBeforeTheNextReport() {
        let rose = ChargeEstimate.make(readings: [Self.reading(15, 40, false)], livePercent: 41, now: Self.now,
                                       liveRoseAt: Self.now - 60)
        #expect(rose.charging)
        let unplugged = ChargeEstimate.make(readings: [Self.reading(1, 60, false)], livePercent: 60, now: Self.now,
                                            liveRoseAt: Self.now - 300)
        #expect(!unplugged.charging, "a later report saying not charging wins")
        let old = ChargeEstimate.make(readings: [], livePercent: 70, now: Self.now, liveRoseAt: Self.now - 21 * 60)
        #expect(!old.charging)
    }

    @Test func pastChargesGiveTheLastChargeAndATypicalTopUp() {
        let day = 24 * 60
        let readings = [
            Self.reading(6 * day, 30, true), Self.reading(6 * day - 25, 55, true), Self.reading(6 * day - 50, 80, true), Self.reading(6 * day - 90, 100, false),
            Self.reading(3 * day, 40, true), Self.reading(3 * day - 60, 100, false),
            Self.reading(2 * day, 90, true), Self.reading(2 * day - 3, 92, false),
            Self.reading(4, 50, true), Self.reading(0, 52, true),
        ]
        let estimate = ChargeEstimate.make(readings: readings, livePercent: nil, now: Self.now)
        #expect(estimate.charging)
        #expect(estimate.lastChargeEndedAt == Self.now - (2 * day - 3) * 60)
        #expect(estimate.typicalTopUpMin == 75, "the middle of 60 and 90 minutes; the 3-minute top-up is left out")
    }
}
