import Testing
@testable import TetherCore

@Suite("How run numbers read")
struct RunFormatTests {
    @Test func paceReadsAsMinutesAndSeconds() {
        #expect(RunFormat.pace(337) == "5:37")
        #expect(RunFormat.pace(359.6) == "6:00")
        #expect(RunFormat.pace(nil) == "–:––")
        // Slower than a walk is no pace worth showing.
        #expect(RunFormat.pace(60 * 60) == "–:––")
    }

    @Test func distanceReadsInKilometresToTwoPlaces() {
        #expect(RunFormat.kilometres(4_823) == "4.82")
        #expect(RunFormat.kilometres(0) == "0.00")
        #expect(RunFormat.kilometres(12_345) == "12.35")
    }

    @Test func durationGrowsAnHourWhenItNeedsOne() {
        #expect(RunFormat.duration(1_426) == "23:46")
        #expect(RunFormat.duration(3_725) == "1:02:05")
    }

    @Test func paceIsSpokenInWords() {
        #expect(RunFormat.spokenPace(337) == "5 minutes 37 seconds per kilometre")
        #expect(RunFormat.spokenPace(300) == "5 minutes per kilometre")
        #expect(RunFormat.spokenPace(nil) == "No pace yet")
    }

    @Test func aSplitComparesWithTheOneBefore() {
        #expect(RunFormat.splitChange(now: 342, before: 351) == "9 s faster")
        #expect(RunFormat.splitChange(now: 351, before: 342) == "9 s slower")
        #expect(RunFormat.splitChange(now: 342, before: 342.4) == "Same pace")
        #expect(RunFormat.splitChange(now: 342, before: nil) == nil)
    }
}
