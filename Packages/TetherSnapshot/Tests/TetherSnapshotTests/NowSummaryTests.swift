import Foundation
import Testing
@testable import TetherSnapshot

@Suite("Now card: the words for each moment")
struct NowSummaryTests {
    static let calendar: Calendar = {
        var cal = DayPlanTests.calendar
        cal.locale = Locale(identifier: "en_US")
        return cal
    }()

    private func now(_ hour: Int, _ minute: Int = 0, _ plan: DayPlan? = DayPlanTests.plan()) -> NowSummary? {
        NowSummary.make(at: DayPlanTests.at(hour, minute), plan: plan, calendar: Self.calendar)
    }

    @Test func theMorningLeadsWithChargeAndTheTarget() throws {
        let summary = try #require(now(8))
        #expect(summary.moment == .morning)
        #expect(summary.title == "Charge 76% · ready for a harder day")
        #expect(summary.detail == "Aim for Effort 55–75. Sharpest from 4:30 PM to 6:15 PM.")
        #expect(summary.opens == .charge)
    }

    @Test func theAfternoonNamesTheNextThingOnThePlan() throws {
        let summary = try #require(now(13))
        #expect(summary.moment == .afternoon)
        #expect(summary.title == "Dip around 1:45 PM")
        #expect(summary.detail == "Effort 55–75 · bed by 10:15 PM")
        #expect(summary.opens == .energy)
    }

    @Test func insideTheSharpestWindowItSaysWhenItEnds() throws {
        let summary = try #require(now(17))
        #expect(summary.title == "Sharpest till 6:15 PM")
    }

    @Test func withNothingLeftTheTargetLeads() throws {
        let summary = try #require(now(19))
        #expect(summary.moment == .evening)
        #expect(summary.title == "Effort 55–75 today")
        #expect(summary.detail == "Bed by 10:15 PM")
    }

    @Test func theEveningIsAboutBedtime() throws {
        let summary = try #require(now(21))
        #expect(summary.moment == .evening)
        #expect(summary.title == "Bed by 10:15 PM")
        #expect(summary.detail == "You need 9 h 20 m tonight · alarm 7:00 AM")
        #expect(summary.opens == .sleep)
    }

    @Test func atNightItShowsTheAlarm() throws {
        let summary = try #require(now(23))
        #expect(summary.moment == .night)
        #expect(summary.title == "Alarm 7:00 AM, set on your strap")
        #expect(summary.detail == "Charge is ready when you wake")
    }

    @Test func withoutAPlanThereIsNoCard() {
        #expect(now(8, 0, nil) == nil)
    }

    @Test func withoutChargeTheMorningShowsTheDay() throws {
        let summary = try #require(now(8, 0, DayPlanTests.plan(charge: nil)))
        #expect(summary.moment == .morning)
        #expect(summary.title == "Dip around 1:45 PM")
    }
}
