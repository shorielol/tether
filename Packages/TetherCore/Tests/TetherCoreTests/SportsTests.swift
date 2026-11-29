import Foundation
import StrandAnalytics
import Testing
@testable import TetherCore

/// The sport list, names you type, and asking after a workout what it was.
@Suite("Sports and the workout question")
struct SportsTests {
    private func defaults() -> UserDefaults {
        let name = "sports-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    private var gmt: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "GMT")!
        c.locale = Locale(identifier: "en_US")
        return c
    }

    /// 2023-11-14 18:00 GMT.
    private let sixPM = 1_699_984_800

    private let shape = WorkoutLearner.signature(WorkoutClassFeatures(
        durationSec: 3_600, meanHR: 150, peakHR: 188, meanHRRPct: 60, hrCV: 0.13, stillFraction: 0.3,
        walkFraction: 0.35, runFraction: 0.35, tickCoverage: 1, motionVariance: 0.2, motionCV: 1.1, kcalPerMin: nil))

    private func game(start: Int, kind: Workout.Kind = .ballSport, yours: Bool = false) -> Workout {
        Workout(start: start, end: start + 2_520, averageBPM: 155, peakBPM: 188, kind: kind, kindIsYours: yours,
                effort: 11, isManual: false, signature: shape)
    }

    @Test func theListIsBroadAndEveryIdIsUnique() {
        #expect(Sport.catalog.count >= 40)
        #expect(Set(Sport.catalog.map(\.id)).count == Sport.catalog.count)
        for kind in Workout.Kind.allCases { #expect(Sport.lookup(kind.rawValue)?.kind == kind) }
    }

    @Test func aTypedNameFindsTheListedSportOrBecomesYourOwn() throws {
        #expect(Sport.named(" football ").id == "football")
        let own = Sport.named("Kabaddi")
        #expect(own.name == "Kabaddi")
        #expect(own.kind == .other)
        #expect(try #require(Sport.lookup(own.id)).name == "Kabaddi")
    }

    @Test func aSportYouPickIsShownAndTeaches() throws {
        let edits = WorkoutEdits(defaults: defaults())
        let football = try #require(Sport.lookup("football"))
        edits.setSport(football, for: 1_000, signature: shape)
        edits.setSport(football, for: 2_000, signature: shape)
        let shown = WorkoutFinder.apply(edits, to: [game(start: 1_000), game(start: 50_000, kind: .other)], hr: [],
                                        restingHR: 60, maxHR: 196, sex: "male")
        #expect(shown[0].name == "Football")
        #expect(shown[0].kind == .ballSport)
        #expect(shown[0].kindIsYours)
        #expect(shown[1].name == "Football")
        #expect(shown[1].learnedFrom == 2)
        #expect(!shown[1].kindIsYours)
    }

    @Test func itAsksTenMinutesAfterAWorkoutItCannotName() throws {
        let workout = game(start: sixPM, kind: .other)
        let ended = workout.end
        #expect(WorkoutPrompt.due([workout], now: ended + 300, asked: [], calendar: gmt) == nil)
        #expect(try #require(WorkoutPrompt.due([workout], now: ended + 700, asked: [], calendar: gmt)).start == sixPM)
    }

    @Test func itAsksOnceAndNeverAboutOnesYouNamedOrOldOnes() {
        let workout = game(start: sixPM, kind: .other)
        #expect(WorkoutPrompt.due([workout], now: workout.end + 700, asked: [sixPM], calendar: gmt) == nil)
        #expect(WorkoutPrompt.due([game(start: sixPM, kind: .other, yours: true)], now: workout.end + 700, asked: [],
                                  calendar: gmt) == nil)
        #expect(WorkoutPrompt.due([workout], now: workout.end + 4 * 3_600, asked: [], calendar: gmt) == nil)
    }

    @Test func itStaysQuietWhenItCanNameTheWorkout() {
        let named = game(start: sixPM)
        #expect(WorkoutPrompt.due([named], now: named.end + 700, asked: [], calendar: gmt) == nil)
        let learned = Workout(start: sixPM, end: sixPM + 2_520, averageBPM: 155, peakBPM: 188, kind: .ballSport,
                              kindIsYours: false, effort: 11, isManual: false, signature: shape, learnedFrom: 3,
                              sport: "football")
        #expect(WorkoutPrompt.due([learned], now: learned.end + 700, asked: [], calendar: gmt) == nil)
    }

    @Test func itStaysQuietAtNight() {
        let late = game(start: sixPM + 4 * 3_600, kind: .other)   // 22:00, ends 22:42
        #expect(WorkoutPrompt.due([late], now: late.end + 1_200, asked: [], calendar: gmt) == nil)   // 23:02
    }

    @Test func theQuickRepliesLeadWithTheGuessThenWhatYouPlay() {
        let learner = WorkoutLearner(defaults: defaults())
        learner.learn("cricket", signature: shape, start: 1)
        let choices = WorkoutPrompt.choices(for: game(start: sixPM, kind: .other), learner: learner)
        #expect(choices.map(\.id) == ["cricket", "run", "walk"])
        #expect(WorkoutPrompt.title(game(start: sixPM), calendar: gmt).hasPrefix("Workout 6:00"))
        #expect(WorkoutPrompt.body(game(start: sixPM)) == "Ball sport?")
        #expect(WorkoutPrompt.body(game(start: sixPM, kind: .other)) == "What was it?")
    }
}
