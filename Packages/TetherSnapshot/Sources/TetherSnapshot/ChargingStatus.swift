import Foundation

/// What the charging Live Activity shows: the strap's charge and when it'll be full.
public struct ChargingStatus: Codable, Hashable, Sendable {
    public let percent: Int?
    /// Nil until there's a rate to estimate from.
    public let fullAt: Date?
    public let isFull: Bool

    public init(percent: Int?, fullAt: Date?, isFull: Bool) {
        self.percent = percent
        self.fullAt = fullAt
        self.isFull = isFull
    }

    /// "58% charging", "Full", "Charging".
    public var headline: String {
        if isFull { return "Strap full" }
        return percent.map { "\($0)% charging" } ?? "Charging"
    }

    public var fraction: Double { min(max(Double(percent ?? 0) / 100, 0), 1) }
}

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// The charging Live Activity, shared by the app (starts and updates it) and the widget (draws it).
public struct ChargingAttributes: ActivityAttributes, Sendable {
    public typealias ContentState = ChargingStatus

    public init() {}
}
#endif
