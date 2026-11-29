import Foundation
import StrandAnalytics

/// Learns your own sports from the workouts you name, so the next one shaped like them gets that name.
///
/// Each named workout is kept as a short signature (its length, effort, how jumpy the heart rate was, the
/// strap's gait mix and the motion's shape), each scaled to 0–1. A new workout takes a learned name when
/// at least 2 of its 3 nearest named workouts share it and sit close enough, and that name has been used
/// at least twice. Kept on this phone in UserDefaults.
public final class WorkoutLearner: @unchecked Sendable {
    public struct Example: Codable, Equatable, Sendable {
        public let start: Int
        public let label: String
        public let signature: [Double]
    }

    public struct Match: Equatable, Sendable {
        public let label: String
        /// How many of your workouts carry this name.
        public let examples: Int
    }

    static let key = "tether.workouts.learned"
    public static let capacity = 200
    static let neighbours = 3
    static let minAgreeing = 2
    static let minExamples = 2
    /// Root-mean-square gap between signatures, on the 0–1 scale, beyond which a workout isn't "like" it.
    static let maxDistance = 0.12

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var examples: [Example] {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Example].self, from: $0) } ?? []
    }

    /// Remembers that the workout starting at `start` is `label`, replacing anything it taught before.
    public func learn(_ label: String, signature: [Double], start: Int) {
        let kept = examples.filter { $0.start != start } + [Example(start: start, label: label, signature: signature)]
        let newest = kept.sorted { $0.start < $1.start }.suffix(Self.capacity)
        defaults.set(try? JSONEncoder().encode(Array(newest)), forKey: Self.key)
    }

    public func match(_ signature: [Double], excluding start: Int? = nil) -> Match? {
        let all = examples.filter { $0.start != start && $0.signature.count == signature.count }
        let near = all.map { (example: $0, distance: Self.distance($0.signature, signature)) }
            .sorted { $0.distance < $1.distance }
            .prefix(Self.neighbours)
            .filter { $0.distance <= Self.maxDistance }
        let votes = Dictionary(grouping: near, by: \.example.label).mapValues(\.count)
        guard let (label, count) = votes.max(by: { $0.value < $1.value }), count >= Self.minAgreeing else { return nil }
        let total = all.filter { $0.label == label }.count
        guard total >= Self.minExamples else { return nil }
        return Match(label: label, examples: total)
    }

    /// Your names, nearest workout first, among those reasonably like this one.
    public func ranked(_ signature: [Double]) -> [String] {
        var seen = Set<String>()
        return examples.filter { $0.signature.count == signature.count }
            .map { (label: $0.label, distance: Self.distance($0.signature, signature)) }
            .filter { $0.distance <= Self.maxDistance * 2 }
            .sorted { $0.distance < $1.distance }
            .map(\.label)
            .filter { seen.insert($0).inserted }
    }

    /// Your names, most recently used first.
    public func recentLabels() -> [String] {
        var seen = Set<String>()
        return examples.sorted { $0.start > $1.start }.map(\.label).filter { seen.insert($0).inserted }
    }

    /// A workout's shape, each part scaled to 0–1.
    public static func signature(_ f: WorkoutClassFeatures) -> [Double] {
        [
            clamp(f.durationSec / 7_200),
            clamp((f.meanHRRPct ?? 50) / 100),
            clamp(f.hrCV / 0.25),
            clamp(f.stillFraction),
            clamp(f.walkFraction),
            clamp(f.runFraction),
            clamp(f.motionVariance / 0.4),
            clamp(f.motionCV / 2),
        ]
    }

    static func distance(_ a: [Double], _ b: [Double]) -> Double {
        guard !a.isEmpty, a.count == b.count else { return .infinity }
        return (zip(a, b).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) } / Double(a.count)).squareRoot()
    }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
}
