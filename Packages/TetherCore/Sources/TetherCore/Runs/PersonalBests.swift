import Foundation

/// Your fastest 1K, 5K and 10K and your longest run, across every saved run.
public struct PersonalBests: Equatable, Sendable {
    public struct Time: Equatable, Sendable {
        /// The start of the run it came from, which is also that workout's id.
        public let start: Int
        public let seconds: Double
    }

    public struct Distance: Equatable, Sendable {
        public let start: Int
        public let metres: Double
    }

    public let oneK: Time?
    public let fiveK: Time?
    public let tenK: Time?
    public let longest: Distance?

    public init(runs: [(start: Int, track: RunTrack)]) {
        oneK = Self.fastest(1_000, in: runs)
        fiveK = Self.fastest(5_000, in: runs)
        tenK = Self.fastest(10_000, in: runs)
        longest = runs
            .filter { $0.track.distance > 0 }
            .max { $0.track.distance < $1.track.distance }
            .map { Distance(start: $0.start, metres: $0.track.distance) }
    }

    public enum Kind: String, CaseIterable, Sendable {
        case oneK = "1K", fiveK = "5K", tenK = "10K", longest = "Longest"
    }

    /// Which run holds this best, if any run does.
    public func holder(_ kind: Kind) -> Int? {
        switch kind {
        case .oneK: oneK?.start
        case .fiveK: fiveK?.start
        case .tenK: tenK?.start
        case .longest: longest?.start
        }
    }

    /// The bests this run took from an earlier one. A best nobody held before isn't news, so a
    /// first run, or a first 10K, earns nothing here.
    public static func newBests(for start: Int, in runs: [(start: Int, track: RunTrack)]) -> [Kind] {
        let with = PersonalBests(runs: runs)
        let without = PersonalBests(runs: runs.filter { $0.start != start })
        return Kind.allCases.filter { with.holder($0) == start && without.holder($0) != nil }
    }

    private static func fastest(_ metres: Double, in runs: [(start: Int, track: RunTrack)]) -> Time? {
        runs
            .compactMap { run in run.track.fastest(metres: metres).map { Time(start: run.start, seconds: $0) } }
            .min { $0.seconds < $1.seconds }
    }
}
