import Foundation

/// A sport you can name a workout: the built-in types plus common sports, and any name you type.
///
/// Each one counts as a built-in `Workout.Kind` for Effort and Apple Health. The built-ins use the kind's
/// own raw value as their id, so a type saved before sports existed still reads back.
public struct Sport: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    /// An SF Symbol name.
    public let symbol: String
    public let kind: Workout.Kind

    public var isBuiltIn: Bool { Workout.Kind(rawValue: id) != nil }

    static let customPrefix = "custom:"
    static let customSymbol = "figure.mixed.cardio"

    public static func builtIn(_ kind: Workout.Kind) -> Sport {
        Sport(id: kind.rawValue, name: kind.name, symbol: builtInSymbols[kind] ?? customSymbol, kind: kind)
    }

    private static let builtInSymbols: [Workout.Kind: String] = [
        .walk: "figure.walk", .hike: "figure.hiking", .run: "figure.run", .cycle: "figure.outdoor.cycle",
        .strength: "dumbbell.fill", .intervals: "figure.highintensity.intervaltraining",
        .ballSport: "sportscourt.fill", .machine: "figure.elliptical", .ski: "figure.skiing.downhill",
        .other: "figure.mixed.cardio",
    ]

    /// Common sports, by the built-in type each counts as.
    private static let named: [(String, String, String, Workout.Kind)] = [
        ("football", "Football", "figure.soccer", .ballSport),
        ("basketball", "Basketball", "figure.basketball", .ballSport),
        ("cricket", "Cricket", "figure.cricket", .ballSport),
        ("badminton", "Badminton", "figure.badminton", .ballSport),
        ("tennis", "Tennis", "figure.tennis", .ballSport),
        ("tableTennis", "Table tennis", "figure.table.tennis", .ballSport),
        ("volleyball", "Volleyball", "figure.volleyball", .ballSport),
        ("hockey", "Hockey", "figure.hockey", .ballSport),
        ("rugby", "Rugby", "figure.rugby", .ballSport),
        ("squash", "Squash", "figure.squash", .ballSport),
        ("pickleball", "Pickleball", "figure.pickleball", .ballSport),
        ("baseball", "Baseball", "figure.baseball", .ballSport),
        ("americanFootball", "American football", "figure.american.football", .ballSport),
        ("handball", "Handball", "figure.handball", .ballSport),
        ("swimming", "Swimming", "figure.pool.swim", .other),
        ("yoga", "Yoga", "figure.yoga", .other),
        ("pilates", "Pilates", "figure.pilates", .other),
        ("boxing", "Boxing", "figure.boxing", .intervals),
        ("martialArts", "Martial arts", "figure.martial.arts", .intervals),
        ("dance", "Dance", "figure.dance", .other),
        ("climbing", "Climbing", "figure.climbing", .other),
        ("rowing", "Rowing", "figure.rower", .machine),
        ("spin", "Spin class", "figure.indoor.cycle", .cycle),
        ("stairs", "Stair climber", "figure.stair.stepper", .machine),
        ("crossTraining", "Cross training", "figure.cross.training", .intervals),
        ("jumpRope", "Skipping", "figure.jumprope", .intervals),
        ("skateboarding", "Skateboarding", "figure.skateboarding", .other),
        ("surfing", "Surfing", "figure.surfing", .other),
        ("golf", "Golf", "figure.golf", .walk),
        ("track", "Track and field", "figure.track.and.field", .run),
        ("skating", "Skating", "figure.skating", .other),
        ("kayaking", "Kayaking", "oar.2.crossed", .other),
        ("gymnastics", "Gymnastics", "figure.gymnastics", .other),
        ("stretching", "Stretching", "figure.flexibility", .other),
        ("functional", "Functional training", "figure.strengthtraining.functional", .strength),
        ("snowboarding", "Snowboarding", "figure.snowboarding", .ski),
    ]

    /// Every listed sport: the built-in types first, then the rest by name.
    public static let catalog: [Sport] = Workout.Kind.allCases.filter { $0 != .other }.map(builtIn)
        + named.map { Sport(id: $0.0, name: $0.1, symbol: $0.2, kind: $0.3) }.sorted { $0.name < $1.name }
        + [builtIn(.other)]

    private static let byId = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })

    /// The sport with this id, including one you named yourself.
    public static func lookup(_ id: String) -> Sport? {
        if let listed = byId[id] { return listed }
        guard id.hasPrefix(customPrefix) else { return nil }
        let name = String(id.dropFirst(customPrefix.count))
        return name.isEmpty ? nil : Sport(id: id, name: name, symbol: customSymbol, kind: .other)
    }

    /// A typed name: the listed sport it matches, or a new one of your own.
    public static func named(_ typed: String) -> Sport {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if let listed = catalog.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return listed }
        return Sport(id: customPrefix + name, name: name, symbol: customSymbol, kind: .other)
    }
}
