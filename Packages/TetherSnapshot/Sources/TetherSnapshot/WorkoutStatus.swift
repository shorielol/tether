import Foundation

/// What the workout Live Activity shows: heart rate, zone, today's Effort against its target, and a
/// clock that keeps time on its own (the lock screen can't be updated every second).
public struct WorkoutStatus: Codable, Hashable, Sendable {
    public let bpm: Int?
    /// 0 (below zone 1) to 5.
    public let zone: Int?
    public let effort: Double?
    public let targetLow: Int?
    public let targetHigh: Int?
    public let startedAt: Date
    /// Time spent paused so far, so the clock leaves it out.
    public let pausedSeconds: Int
    /// While paused: the elapsed seconds to show, frozen.
    public let pausedFor: Int?
    /// Outdoor workouts only: GPS distance so far, and the pace of the last 30 s in seconds per km.
    /// Both nil on an indoor workout, and in states saved before runs existed.
    public let metres: Double?
    public let paceSeconds: Double?

    public init(bpm: Int?, zone: Int?, effort: Double?, targetLow: Int?, targetHigh: Int?, startedAt: Date,
                pausedSeconds: Int, pausedFor: Int?, metres: Double? = nil, paceSeconds: Double? = nil) {
        self.metres = metres
        self.paceSeconds = paceSeconds
        self.bpm = bpm
        self.zone = zone
        self.effort = effort
        self.targetLow = targetLow
        self.targetHigh = targetHigh
        self.startedAt = startedAt
        self.pausedSeconds = pausedSeconds
        self.pausedFor = pausedFor
    }

    /// Where a running clock counts from: the start, moved later by the time spent paused.
    public var clockStart: Date { startedAt.addingTimeInterval(TimeInterval(pausedSeconds)) }

    public var isRoute: Bool { metres != nil }

    /// Kilometres with two decimals, "4.82".
    public var distanceText: String { String(format: "%.2f", (metres ?? 0) / 1000) }

    /// Minutes and seconds per km, "5:37"; a dash before there's a pace or when standing still.
    public var paceText: String {
        guard let pace = paceSeconds, pace > 0, pace < Self.slowestPace else { return "–:––" }
        let seconds = Int(pace.rounded())
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// Slower than 30 min/km is standing about, not a pace.
    static let slowestPace: Double = 30 * 60

    public var effortFraction: Double { min(max((effort ?? 0) / 100, 0), 1) }

    static let zoneNames = ["Below zones", "Easy", "Steady", "Aerobic", "Threshold", "Max"]

    public static func zoneLabel(_ zone: Int?) -> String {
        guard let zone, zoneNames.indices.contains(zone) else { return "–" }
        return zone == 0 ? zoneNames[0] : "Zone \(zone) · \(zoneNames[zone])"
    }
}

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// The workout Live Activity, shared by the app (starts and updates it) and the widget (draws it).
public struct WorkoutAttributes: ActivityAttributes, Sendable {
    public typealias ContentState = WorkoutStatus
    /// "Run", "Walk"…
    public let kind: String

    public init(kind: String) {
        self.kind = kind
    }
}
#endif
