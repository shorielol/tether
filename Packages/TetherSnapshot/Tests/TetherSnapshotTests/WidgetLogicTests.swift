import Foundation
import Testing
@testable import TetherSnapshot

@Suite("New widgets: what each one shows")
struct WidgetLogicTests {
    static let midnight = DayPlanTests.midnight
    static func at(_ hour: Int, _ minute: Int = 0) -> Int { DayPlanTests.at(hour, minute) }

    static func plan(bed: Int? = at(22, 15), alarm: Int? = at(31), charge: Int? = 76) -> DayPlan {
        DayPlan(day: "2026-11-23", dayStart: midnight, chargePercent: charge, zoneName: "Green", advice: nil, sleepMin: 377,
                targetLow: 55, targetHigh: 75, sharpest: 10 * 60 + 30...13 * 60, dipMinute: 15 * 60 + 10,
                coffeeByMinute: nil, napWindow: nil,
                energy: [40, 55, 66, 72, 74, 70, 62, 55, 52, 50, 58, 66, 72, 70, 62, 52, 40, 30, 25],
                bedtimeAt: bed, needMin: 520, alarmAt: alarm, alarmConfirmed: true,
                needBaseMin: 480, needDebtMin: 25, needEffortMin: 15)
    }

    static func canvas(effort: Double? = 48, heardAt: Int? = at(14), recording: Bool = true,
                       stress: [Double?] = []) -> DayCanvas {
        DayCanvas(day: "2026-11-23", dayStart: midnight, heart: Array(repeating: 70, count: 60),
                  sleep: [.init(start: at(-1), end: at(2), kind: "light"), .init(start: at(2), end: at(3), kind: "deep"),
                          .init(start: at(3, 2), end: at(6, 30), kind: "rem"), .init(start: at(6, 30), end: at(6, 40), kind: "wake")],
                  workouts: [.init(start: at(17, 30), end: at(18, 5), kind: "run")], stress: stress, effort: effort,
                  targetLow: 55, targetHigh: 75, heardAt: heardAt, recording: recording, history: [])
    }

    // MARK: Effort budget

    @Test func theBudgetCountsDownThenTicksThenGoesOver() {
        #expect(EffortBudget(effort: 43.2, low: 55, high: 75).ringText == ("12", "TO GO"))
        #expect(EffortBudget(effort: 61, low: 55, high: 75).ringText == ("✓", "EFFORT"))
        #expect(EffortBudget(effort: 83.4, low: 55, high: 75).ringText == ("+8", "OVER"))
        #expect(EffortBudget(effort: nil, low: 55, high: 75).state == .unknown)
        #expect(EffortBudget(effort: 150, low: 55, high: 75).fraction == 1)
        #expect(EffortBudget(effort: 54.9, low: 55, high: 75).state == .toGo(1), "never says 0 to go")
    }

    // MARK: Bedtime

    @Test func bedtimeMovesFromThePlanToACountdownToWindDown() {
        let plan = Self.plan()
        let bed = Self.at(22, 15)
        #expect(BedtimeCue.at(Self.at(15), plan: plan) == .plan(bed: bed))
        #expect(BedtimeCue.at(Self.at(20, 15), plan: plan) == .countdown(bed: bed))
        #expect(BedtimeCue.at(Self.at(21, 30), plan: plan) == .windDown(bed: bed))
        #expect(BedtimeCue.at(Self.at(23), plan: plan) == .past(bed: bed))
        #expect(BedtimeCue.at(Self.at(31), plan: plan) == .none, "gone once the alarm rings")
        #expect(BedtimeCue.at(Self.at(15), plan: nil) == .none)
    }

    @Test func bedtimeTimelineChangesExactlyAtEachPhase() {
        let times = BedtimeCue.changes(after: Self.at(12), plan: Self.plan())
        #expect(times == [Self.at(20, 15), Self.at(21, 15), Self.at(22, 15), Self.at(31)])
        #expect(BedtimeCue.sleepIfNow(Self.at(23, 45), plan: Self.plan()) == 435)
    }

    // MARK: Sleep bank

    @Test func theSleepBankShowsTheCoachsParts() throws {
        let bank = try #require(SleepBank(plan: Self.plan()))
        #expect(bank.totalMin == 520)
        #expect(bank.parts == ["8 h base", "+25 m owed", "+15 m for effort"])
        #expect(SleepBank(plan: nil) == nil)
        #expect(Durations.text(520) == "8 h 40 m")
        #expect(Durations.text(45) == "45 m")
    }

    // MARK: Night

    @Test func atNightTheStrapIsRecordingOrQuiet() {
        #expect(NightStatus.at(Self.at(14, 5), canvas: Self.canvas()) == .recording(bpm: 70))
        #expect(NightStatus.at(Self.at(15), canvas: Self.canvas()) == .quietSince(Self.at(14)))
        #expect(NightStatus.at(Self.at(15), canvas: nil) == .noStrap)
    }

    // MARK: Day dial

    @Test func theDialPutsMidnightAtTheTopAndNoonAtTheBottom() {
        #expect(DialLayout.angle(of: Self.at(0), dayStart: Self.midnight) == 0)
        #expect(DialLayout.angle(of: Self.at(6), dayStart: Self.midnight) == 90)
        #expect(DialLayout.angle(of: Self.at(12), dayStart: Self.midnight) == 180)
        #expect(DialLayout.angle(of: Self.at(-1), dayStart: Self.midnight) == -15, "last night's start stays one arc")
    }

    @Test func theDialMergesSleepLeavesOutWakeAndMarksStress() {
        let dial = DialLayout.make(canvas: Self.canvas(stress: [nil, 0.4, 1.6, 3]), plan: Self.plan())
        #expect(dial.sleep == [.init(from: -15, to: 97.5)], "a 2-minute gap is closed, the wake stretch dropped")
        #expect(dial.deep == [.init(from: 30, to: 45)])
        #expect(dial.workouts == [.init(from: 262.5, to: 271.25)])
        #expect(dial.sharpest == .init(from: 157.5, to: 195))
        #expect(dial.stress.map(\.angle) == [37.5, 52.5])
        #expect(dial.stress.last?.strength == 1)
        #expect(dial.bedtime == 333.75)
    }

    // MARK: Body forecast

    @Test func theForecastReadsLikeTheWeather() {
        let forecast = ForecastHours.make(plan: Self.plan(), now: Self.at(9, 20))
        #expect(forecast.hours.count == 7)
        #expect(forecast.hours.first?.at == Self.at(9))
        #expect(forecast.hours.map(\.value) == [72, 74, 70, 62, 55, 52, 50])
        #expect(forecast.hours[1].icon == .sun, "inside the sharpest window")
        #expect(forecast.hours[6].icon == .cloud, "the dip hour")
        #expect(forecast.headline == .ahead(high: 74, highAt: Self.at(10), dipAt: Self.at(15, 10)))
    }

    @Test func theForecastWindsDownThenSaysNight() {
        let evening = ForecastHours.make(plan: Self.plan(), now: Self.at(21))
        #expect(evening.headline == .windDown(bed: Self.at(22, 15)))
        #expect(evening.hours.allSatisfy { $0.icon == .moon })
        #expect(ForecastHours.make(plan: Self.plan(), now: Self.at(23)).headline == .night(alarm: Self.at(31)))
        #expect(ForecastHours.make(plan: nil, now: Self.at(9)).headline == .empty)
    }

    // MARK: Aura

    @Test func auraDrawsTheSameDayTheSameWayEveryTime() {
        let heart: [Int?] = (0..<64).map { 55 + ($0 % 9) * 6 }
        let first = AuraRecipe.make(day: "2026-11-23", heart: heart, stress: [2, nil, 2.5], zoneName: "Green")
        let again = AuraRecipe.make(day: "2026-11-23", heart: heart, stress: [2, nil, 2.5], zoneName: "Green")
        let other = AuraRecipe.make(day: "2026-11-24", heart: heart, stress: [2, nil, 2.5], zoneName: "Green")
        #expect(first == again)
        #expect(first != other, "another day sways differently")
        #expect(first.ribbons.count == AuraRecipe.ribbonCount)
        #expect(first.ribbons[0].points.count == 16, "drawn up to the last hour with data")
        #expect(first.grain.count == 12, "grain from the two stressed hours")
        #expect(first.ribbons.allSatisfy { $0.points.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) } })
    }

    @Test func auraIsEmptyWithoutHeartRate() {
        #expect(AuraRecipe.make(day: "d", heart: [], stress: [], zoneName: nil).ribbons.isEmpty)
    }

    // MARK: Companion

    @Test func theCompanionsMoodFollowsTheDayInOrder() {
        let plan = Self.plan()
        #expect(CompanionMood.at(Self.at(23), plan: plan, canvas: Self.canvas(heardAt: Self.at(22, 58))) == .asleep)
        #expect(CompanionMood.at(Self.at(21, 30), plan: plan, canvas: Self.canvas(heardAt: Self.at(21, 29))) == .sleepy)
        #expect(CompanionMood.at(Self.at(17), plan: plan, canvas: Self.canvas(heardAt: Self.at(14))) == .outOfTouch)
        #expect(CompanionMood.at(Self.at(14, 5), plan: plan,
                                 canvas: Self.canvas(stress: Array(repeating: nil, count: 13) + [2.4])) == .tense)
        #expect(CompanionMood.at(Self.at(14, 5), plan: plan, canvas: Self.canvas(effort: 80)) == .pushing)
        #expect(CompanionMood.at(Self.at(14, 5), plan: plan, canvas: Self.canvas(effort: 60)) == .inTheZone)
        #expect(CompanionMood.at(Self.at(9), plan: plan, canvas: Self.canvas(heardAt: Self.at(8, 59))) == .bright)
        #expect(CompanionMood.at(Self.at(14, 5), plan: Self.plan(charge: nil), canvas: Self.canvas()) == .learning)
        #expect(CompanionMood.at(Self.at(14, 5), plan: plan, canvas: Self.canvas()) == .steady)
    }

    @Test func theCompanionSaysOnePlainLine() {
        let clock: (Int) -> String = { _ in "7:00 AM" }
        #expect(CompanionMood.steady.line(now: Self.at(14), plan: Self.plan(), canvas: Self.canvas(), clock: clock)
                == "7 more Effort reaches today's target.")
        #expect(CompanionMood.asleep.line(now: Self.at(23), plan: Self.plan(), canvas: nil, clock: clock)
                == "Recording your night. Alarm 7:00 AM.")
    }
}
