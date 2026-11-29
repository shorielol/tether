import Foundation

/// When to ask "Workout 6:00–6:42 PM · 155 avg. Football?" and which answers to offer.
///
/// Only asked when Tether couldn't name the workout (it would show as plain "Workout"): anything it can
/// name, guessed or learned from you, is logged without a question. Asked once per workout, 10 minutes
/// after it ends (so it has really ended), within 3 hours, and never between 11 PM and 7 AM. Workouts you
/// named or added yourself are never asked about.
public enum WorkoutPrompt {
    static let settleSeconds = 600
    static let maxAgeSeconds = 3 * 3_600
    static let quietFromHour = 23
    static let quietUntilHour = 7
    public static let quickReplies = 3
    /// Offered when there's nothing better to suggest.
    static let fallbacks: [Workout.Kind] = [.run, .walk, .strength, .ballSport]

    /// The newest workout worth asking about now, if any.
    public static func due(_ workouts: [Workout], now: Int, asked: Set<Int>, calendar: Calendar = .current) -> Workout? {
        let hour = calendar.component(.hour, from: Date(timeIntervalSince1970: TimeInterval(now)))
        guard hour >= quietUntilHour, hour < quietFromHour else { return nil }
        return workouts
            .filter { $0.kind == .other && $0.sport == nil }
            .filter { !$0.kindIsYours && !$0.isManual && !asked.contains($0.start) }
            .filter { now - $0.end >= settleSeconds && now - $0.end <= maxAgeSeconds }
            .max { $0.end < $1.end }
    }

    /// Tether's guess first, then what the nearest of your named workouts were, then sports you name often.
    public static func choices(for workout: Workout, learner: WorkoutLearner) -> [Sport] {
        let guess = workout.sport ?? workout.kind.rawValue
        let ids = [guess] + (workout.signature.map { learner.ranked($0) } ?? []) + learner.recentLabels()
            + fallbacks.map(\.rawValue)
        var seen = Set<String>()
        return ids.filter { $0 != Workout.Kind.other.rawValue && seen.insert($0).inserted }
            .compactMap(Sport.lookup)
            .prefix(quickReplies).map { $0 }
    }

    public static func title(_ workout: Workout, calendar: Calendar = .current) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .shortened, locale: calendar.locale ?? .current,
                                     calendar: calendar, timeZone: calendar.timeZone)
        let from = Date(timeIntervalSince1970: TimeInterval(workout.start)).formatted(style)
        let to = Date(timeIntervalSince1970: TimeInterval(workout.end)).formatted(style)
        return "Workout \(from)–\(to)" + (workout.averageBPM > 0 ? " · \(workout.averageBPM) avg" : "")
    }

    public static func body(_ workout: Workout) -> String {
        workout.kind == .other && workout.sport == nil ? "What was it?" : "\(workout.name)?"
    }
}
