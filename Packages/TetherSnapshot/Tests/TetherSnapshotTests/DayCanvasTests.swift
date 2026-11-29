import Foundation
import Testing
@testable import TetherSnapshot

@Suite("Day canvas and the reload gate")
struct DayCanvasTests {
    static let start = 1_795_000_000

    static func canvas(effort: Double? = 40, workouts: Int = 0, recording: Bool = true, heardAt: Int? = start + 3_600,
                       heart: [Int?] = [60, 62]) -> DayCanvas {
        DayCanvas(day: "2026-11-29", dayStart: start, heart: heart, sleep: [.init(start: start, end: start + 25_000, kind: "deep")],
                  workouts: (0..<workouts).map { .init(start: start + $0 * 4_000, end: start + $0 * 4_000 + 1_800, kind: "run") },
                  stress: [nil, 1.2], effort: effort, targetLow: 55, targetHigh: 75, heardAt: heardAt,
                  recording: recording, history: [])
    }

    @Test func quarterHoursAverageEachFifteenMinutesAndLeaveGapsEmpty() {
        let readings: [(ts: Int, bpm: Double)] = [(Self.start, 50), (Self.start + 60, 54), (Self.start + 1_800, 90),
                                                   (Self.start - 60, 200), (Self.start + 86_400, 200)]
        let slots = DayCanvas.quarterHours(readings, dayStart: Self.start)
        #expect(slots.count == 96)
        #expect(slots[0] == 52)
        #expect(slots[1] == nil, "no readings: no data, not zero")
        #expect(slots[2] == 90)
        #expect(slots.compactMap { $0 }.count == 2, "readings outside the day are left out")
    }

    @Test func shortArraysArePaddedToTheirFullLength() {
        let canvas = Self.canvas()
        #expect(canvas.heart.count == 96)
        #expect(canvas.stress.count == 24)
        #expect(canvas.stress[1] == 1.2)
    }

    @Test func historyKeepsTheLatestDaysAndReplacesToday() {
        let days = (20...28).map { (date: Int) in DayCanvas.Sketch(day: "2026-11-\(date)", chargePercent: date, zoneName: nil, heart: []) }
        let today = DayCanvas.Sketch(day: "2026-11-28", chargePercent: 99, zoneName: "Green", heart: [])
        let rolled = DayCanvas.rolled(days, with: today)
        #expect(rolled.count == 7)
        #expect(rolled.first?.day == "2026-11-22")
        #expect(rolled.last?.chargePercent == 99, "today's sketch replaces the older copy")
    }

    @Test func effortIsReadAgainstTheTarget() {
        #expect(Self.canvas(effort: 40).targetState == .below)
        #expect(Self.canvas(effort: 60).targetState == .inside)
        #expect(Self.canvas(effort: 80).targetState == .over)
        #expect(Self.canvas(effort: nil).targetState == .unknown)
    }

    @Test func theStrapCountsAsHeardForTenMinutes() {
        let canvas = Self.canvas(heardAt: Self.start)
        #expect(canvas.heardRecently(at: Self.start + 600))
        #expect(!canvas.heardRecently(at: Self.start + 601))
        #expect(!Self.canvas(heardAt: nil).heardRecently(at: Self.start))
    }

    @Test func theGateReloadsTheFirstTimeAndThenWaitsFifteenMinutes() {
        let now = Self.start + 7_200
        let first = WidgetReloadGate().reload(shown: "a", urgent: "u", now: now)
        #expect(first != nil)
        #expect(first?.reload(shown: "a", urgent: "u", now: now + 5_000) == nil, "nothing changed")
        #expect(first?.reload(shown: "b", urgent: "u", now: now + 60) == nil, "a small change waits")
        #expect(first?.reload(shown: "b", urgent: "u", now: now + 900) != nil, "and goes out after 15 minutes")
        #expect(first?.reload(shown: "b", urgent: "v", now: now + 60) != nil, "an urgent change goes straight away")
    }

    @Test func smallEffortChangesAreNotUrgentButANewWorkoutIs() {
        let now = Self.start + 3_700
        let before = Self.canvas(effort: 40.2), after = Self.canvas(effort: 41.6)
        #expect(before.shownKey(at: now) != after.shownKey(at: now))
        #expect(before.urgentKey(at: now) == after.urgentKey(at: now))
        #expect(before.urgentKey(at: now) != Self.canvas(effort: 40.2, workouts: 1).urgentKey(at: now))
        #expect(before.urgentKey(at: now) != Self.canvas(effort: 60).urgentKey(at: now), "crossing into the target")
    }

    @Test func theCanvasRoundTripsThroughTheStore() throws {
        let defaults = UserDefaults(suiteName: "canvas-\(UUID().uuidString)")!
        let store = SnapshotStore(defaults: defaults)
        try store.writeCanvas(Self.canvas())
        #expect(store.readCanvas() == Self.canvas())
    }

    @Test func chargingIsUrgentAndBatteryMovesInFivePercentSteps() {
        let now = Self.start + 3_700
        func canvas(_ battery: Int?, _ charging: Bool?) -> DayCanvas {
            DayCanvas(day: "d", dayStart: Self.start, heart: [], sleep: [], workouts: [], stress: [], effort: nil,
                      targetLow: nil, targetHigh: nil, heardAt: nil, recording: false, history: [],
                      battery: battery, charging: charging)
        }
        #expect(canvas(50, false).urgentKey(at: now) != canvas(50, true).urgentKey(at: now))
        #expect(canvas(51, false).shownKey(at: now) == canvas(54, false).shownKey(at: now))
        #expect(canvas(54, false).shownKey(at: now) != canvas(55, false).shownKey(at: now))
    }

    @Test func canvasesSavedBeforeTheBatteryStillRead() throws {
        let canvas = Self.canvas()
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(canvas)) as! [String: Any]
        json["battery"] = nil
        json["charging"] = nil
        let decoded = try JSONDecoder().decode(DayCanvas.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.battery == nil)
        #expect(decoded.charging == nil)
    }

    @Test func chargingStatusSaysWhatTheIslandShows() {
        #expect(ChargingStatus(percent: 58, fullAt: nil, isFull: false).headline == "58% charging")
        #expect(ChargingStatus(percent: 100, fullAt: nil, isFull: true).headline == "Strap full")
        #expect(ChargingStatus(percent: nil, fullAt: nil, isFull: false).fraction == 0)
    }

    @Test func oldPlansWithoutTheNeedPartsStillRead() throws {
        let plan = DayPlanTests.plan()
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(plan)) as! [String: Any]
        json["needBaseMin"] = nil
        let decoded = try JSONDecoder().decode(DayPlan.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.needBaseMin == nil)
        #expect(decoded.needMin == plan.needMin)
    }
}
