import Foundation
@preconcurrency import WhoopStore

/// Days in a row the strap was worn: a day counts once it holds `hoursForADay` hours of heart rate.
/// Today can join the streak but never breaks it, since the day isn't over.
public struct WearStreak: Equatable, Sendable {
    /// Two hours off allows for a charge and a shower.
    public static let hoursForADay = 16.0
    /// How far back to look. A longer streak still shows, as this many days.
    public static let lookbackDays = 60

    public let days: Int
    public let todayCounted: Bool
    public let todayHours: Double

    /// `pastHours` runs oldest first and ends with yesterday.
    public init(pastHours: [Double], todayHours: Double) {
        let full = pastHours.reversed().prefix { $0 >= Self.hoursForADay }.count
        todayCounted = todayHours >= Self.hoursForADay
        self.todayHours = todayHours
        days = full + (todayCounted ? 1 : 0)
    }

    /// Midnight-to-midnight windows for the `pastDays` before `now`'s day, oldest first, then today so far.
    public static func dayWindows(endingAt now: Int, pastDays: Int, calendar: Calendar = .current) -> [ClosedRange<Int>] {
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(now)))
        let past: [ClosedRange<Int>] = (1...max(pastDays, 1)).reversed().compactMap { back in
            guard let start = calendar.date(byAdding: .day, value: -back, to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
            return Int(start.timeIntervalSince1970)...Int(end.timeIntervalSince1970) - 1
        }
        return Array(past.suffix(pastDays)) + [Int(today.timeIntervalSince1970)...now]
    }

    /// The streak from heart-rate hours per window, as `dayWindows` lays them out.
    public init(hours: [Double]) {
        self.init(pastHours: Array(hours.dropLast()), todayHours: hours.last ?? 0)
    }
}

extension WhoopStoreSink {
    /// Hours of heart rate in each window (one reading a second), counted in SQLite without reading rows.
    public func wearHours(in windows: [ClosedRange<Int>]) async throws -> [Double] {
        let store = try await openStore()
        var hours: [Double] = []
        for window in windows {
            let count = try await store.hrFingerprint(deviceId: Self.deviceId, from: window.lowerBound, to: window.upperBound).count
            hours.append(Double(count) / 3_600)
        }
        return hours
    }

    /// How many heart-rate readings a window holds and the newest one's time: changes when a sync adds any.
    public func hrFingerprint(from: Int, to: Int) async throws -> (count: Int, maxTs: Int) {
        try await openStore().hrFingerprint(deviceId: Self.deviceId, from: from, to: to)
    }
}
