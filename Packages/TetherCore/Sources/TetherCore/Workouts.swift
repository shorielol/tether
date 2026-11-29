import Foundation
import StrandAnalytics
@preconcurrency import WhoopProtocol

/// One workout: found from your heart rate (12 minutes or more clearly above resting) or added by you.
public struct Workout: Sendable, Equatable, Identifiable {
    public enum Kind: String, Sendable, Codable, CaseIterable {
        case walk, hike, run, cycle, strength, intervals, ballSport, machine, ski, other

        public var name: String {
            switch self {
            case .walk: "Walk"
            case .hike: "Hike"
            case .run: "Run"
            case .cycle: "Ride"
            case .strength: "Strength"
            case .intervals: "Intervals"
            case .ballSport: "Ball sport"
            case .machine: "Cardio machine"
            case .ski: "Ski"
            case .other: "Workout"
            }
        }
    }

    public let start: Int
    public let end: Int
    public let averageBPM: Int
    public let peakBPM: Int
    public let kind: Kind
    /// True when you set the type, false when it's Tether's guess.
    public let kindIsYours: Bool
    /// 0–100 on the same scale as the day's Effort, for this workout alone.
    public let effort: Double?
    public let isManual: Bool
    /// True for a walk found from the strap's step flags rather than from heart rate.
    public let fromSteps: Bool
    /// The workout's shape for `WorkoutLearner`, when there was heart rate to measure it from.
    public let signature: [Double]?
    /// Set when the type was learned from workouts you named: how many carry that name.
    public let learnedFrom: Int?
    /// A sport id (see `Sport`) more specific than `kind`, such as "football", or nil.
    public let sport: String?

    public var name: String { sport.flatMap(Sport.lookup)?.name ?? kind.name }
    public var symbol: String { (sport.flatMap(Sport.lookup) ?? Sport.builtIn(kind)).symbol }
    public var durationMin: Int { (end - start) / 60 }

    public init(start: Int, end: Int, averageBPM: Int, peakBPM: Int, kind: Kind, kindIsYours: Bool, effort: Double?,
                isManual: Bool, fromSteps: Bool = false, signature: [Double]? = nil, learnedFrom: Int? = nil,
                sport: String? = nil) {
        self.start = start
        self.end = end
        self.averageBPM = averageBPM
        self.peakBPM = peakBPM
        self.kind = kind
        self.kindIsYours = kindIsYours
        self.effort = effort
        self.isManual = isManual
        self.fromSteps = fromSteps
        self.signature = signature
        self.learnedFrom = learnedFrom
        self.sport = sport
    }

    /// The same workout under another type.
    func retyped(_ sport: Sport, yours: Bool, learnedFrom: Int? = nil) -> Workout {
        Workout(start: start, end: end, averageBPM: averageBPM, peakBPM: peakBPM, kind: sport.kind, kindIsYours: yours,
                effort: effort, isManual: isManual, fromSteps: fromSteps, signature: signature,
                learnedFrom: learnedFrom, sport: sport.isBuiltIn ? nil : sport.id)
    }
    public var id: Int { start }
}

/// Your changes to workouts, kept on this phone: a type you chose, ones you deleted, ones you added.
public final class WorkoutEdits: @unchecked Sendable {
    struct Manual: Codable, Equatable {
        let start: Int
        let end: Int
        let kind: Workout.Kind
        var sport: String? = nil
    }

    let defaults: UserDefaults
    /// What the workouts you named have taught Tether.
    public let learner: WorkoutLearner
    private static let kindsKey = "tether.workouts.kinds"
    private static let deletedKey = "tether.workouts.deleted"
    private static let manualKey = "tether.workouts.manual"
    private static let sportsKey = "tether.workouts.sports"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        learner = WorkoutLearner(defaults: defaults)
    }

    func kind(for start: Int) -> Workout.Kind? {
        ((defaults.dictionary(forKey: Self.kindsKey) as? [String: String]) ?? [:])[String(start)].flatMap(Workout.Kind.init)
    }

    /// The sport you set for a workout, built-in types included.
    func sport(for start: Int) -> Sport? {
        let key = String(start)
        if let id = ((defaults.dictionary(forKey: Self.sportsKey) as? [String: String]) ?? [:])[key],
           let sport = Sport.lookup(id) { return sport }
        return kind(for: start).map(Sport.builtIn)
    }

    /// Sets a workout's type. With its `signature`, the choice also teaches `learner`.
    public func setKind(_ kind: Workout.Kind, for start: Int, signature: [Double]? = nil) {
        setSport(.builtIn(kind), for: start, signature: signature)
    }

    /// Sets a workout's sport (and with it the type). With its `signature`, the choice also teaches `learner`.
    public func setSport(_ sport: Sport, for start: Int, signature: [Double]? = nil) {
        if let signature { learner.learn(sport.id, signature: signature, start: start) }
        let key = String(start)
        var kinds = (defaults.dictionary(forKey: Self.kindsKey) as? [String: String]) ?? [:]
        kinds[key] = sport.kind.rawValue
        defaults.set(kinds, forKey: Self.kindsKey)
        var sports = (defaults.dictionary(forKey: Self.sportsKey) as? [String: String]) ?? [:]
        sports[key] = sport.isBuiltIn ? nil : sport.id
        defaults.set(sports, forKey: Self.sportsKey)
        var manual = self.manual
        if let index = manual.firstIndex(where: { $0.start == start }) {
            manual[index] = Manual(start: start, end: manual[index].end, kind: sport.kind,
                                   sport: sport.isBuiltIn ? nil : sport.id)
            self.manual = manual
        }
    }

    public func isDeleted(_ start: Int) -> Bool {
        ((defaults.array(forKey: Self.deletedKey) as? [Int]) ?? []).contains(start)
    }

    public func delete(_ start: Int) {
        var deleted = Set((defaults.array(forKey: Self.deletedKey) as? [Int]) ?? [])
        deleted.insert(start)
        defaults.set(deleted.sorted(), forKey: Self.deletedKey)
        manual.removeAll { $0.start == start }
    }

    public func add(start: Int, end: Int, kind: Workout.Kind) {
        add(start: start, end: end, sport: .builtIn(kind))
    }

    public func add(start: Int, end: Int, sport: Sport) {
        guard end > start else { return }
        let added = Manual(start: start, end: end, kind: sport.kind, sport: sport.isBuiltIn ? nil : sport.id)
        manual = (manual.filter { $0.start != start } + [added]).sorted { $0.start < $1.start }
    }

    var manual: [Manual] {
        get { defaults.data(forKey: Self.manualKey).flatMap { try? JSONDecoder().decode([Manual].self, from: $0) } ?? [] }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.manualKey) }
    }
}

/// Finds the day's workouts with `MovingEffortFinder` (a sharp rise in heart rate while moving), guesses each one's type with its
/// `WorkoutTypeClassifier`, and scores each with the same Effort scorer as the day.
public enum WorkoutFinder {
    /// A walk counts as a workout only from this long, so everyday walking between places stays out.
    public static let minWalkMinutes = 30

    public static func find(hr: [HRSample], gravity: [GravitySample], steps: [StepSample], restingHR: Int,
                            maxHR: Int, sex: String) -> [Workout] {
        let sorted = hr.sorted { $0.ts < $1.ts }
        return MovingEffortFinder.find(hr: sorted, gravity: gravity, steps: steps, restingHR: restingHR).compactMap { found in
            let features = WorkoutTypeFeatureExtractor.extract(hr: sorted, gravity: gravity, steps: steps,
                                                               start: found.start, end: found.end,
                                                               restingHR: Double(restingHR), maxHR: Double(maxHR))
            let kind = features.map { WorkoutTyper.kind($0, restingHR: restingHR, maxHR: maxHR) } ?? .other
            guard kind != .walk || (found.end - found.start) / 60 >= minWalkMinutes else { return nil }
            return Workout(start: found.start, end: found.end, averageBPM: found.avgBpm, peakBPM: found.peakBpm,
                           kind: kind,
                           kindIsYours: false,
                           effort: effort(sorted, found.start, found.end, restingHR, maxHR, sex), isManual: false,
                           signature: features.map(WorkoutLearner.signature))
        }
    }

    /// The workouts to show: detected ones you haven't deleted, with your type where you set one, plus
    /// the ones you added, each measured from the heart rate in its window.
    public static func apply(_ edits: WorkoutEdits, to detected: [Workout], hr: [HRSample], restingHR: Int,
                             maxHR: Int, sex: String) -> [Workout] {
        let kept = detected.filter { !edits.isDeleted($0.start) }.map { workout in
            if let mine = edits.sport(for: workout.start) { return workout.retyped(mine, yours: true) }
            guard let signature = workout.signature,
                  let learned = edits.learner.match(signature, excluding: workout.start),
                  let sport = Sport.lookup(learned.label) else { return workout }
            return workout.retyped(sport, yours: false, learnedFrom: learned.examples)
        }
        let sorted = hr.sorted { $0.ts < $1.ts }
        let added = edits.manual.filter { !edits.isDeleted($0.start) }.compactMap { manual -> Workout? in
            let inside = sorted.filter { $0.ts >= manual.start && $0.ts <= manual.end }.map(\.bpm)
            guard !inside.isEmpty else {
                return Workout(start: manual.start, end: manual.end, averageBPM: 0, peakBPM: 0, kind: manual.kind,
                               kindIsYours: true, effort: nil, isManual: true, sport: manual.sport)
            }
            return Workout(start: manual.start, end: manual.end,
                           averageBPM: Int((Double(inside.reduce(0, +)) / Double(inside.count)).rounded()),
                           peakBPM: inside.max() ?? 0, kind: manual.kind, kindIsYours: true,
                           effort: effort(sorted, manual.start, manual.end, restingHR, maxHR, sex), isManual: true,
                           sport: manual.sport)
        }
        return (kept + added).sorted { $0.start < $1.start }
    }

    static func effort(_ hr: [HRSample], _ start: Int, _ end: Int, _ resting: Int, _ maxHR: Int,
                               _ sex: String) -> Double? {
        StrainScorer.strain(hr.filter { $0.ts >= start && $0.ts <= end }, maxHR: Double(maxHR),
                            restingHR: Double(resting), sex: sex)
    }
}
