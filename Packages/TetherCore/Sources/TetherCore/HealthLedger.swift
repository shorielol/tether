import Foundation

/// What Tether last wrote to Apple Health, by key ("night.<day>", "hr.<hour start>", "workout.<start>"),
/// as a fingerprint. Unchanged things are skipped; a changed one is deleted and written again.
public final class HealthLedger: @unchecked Sendable {
    private let defaults: UserDefaults
    private static let key = "tether.health.ledger"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var entries: [String: String] {
        get { defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: Self.key) }
    }

    public func needsWrite(_ key: String, fingerprint: String) -> Bool {
        entries[key] != fingerprint
    }

    public func wrote(_ key: String, fingerprint: String) {
        entries = entries.merging([key: fingerprint]) { _, new in new }
    }

    public func forget(_ key: String) {
        entries = entries.filter { $0.key != key }
    }

    public func keys(prefix: String) -> [String] {
        entries.keys.filter { $0.hasPrefix(prefix) }.sorted()
    }

    /// For when Apple Health is turned off: next time it's on, everything is written again.
    public func reset() {
        defaults.removeObject(forKey: Self.key)
    }
}
