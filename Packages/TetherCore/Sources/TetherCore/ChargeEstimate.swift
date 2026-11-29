import Foundation

/// The strap on its charger: whether it's charging, how fast, when it'll be full, and how charging usually
/// goes. The strap reports a battery event with its charge and a charging bit every few minutes; this reads
/// those and nothing else. A value it can't work out honestly is nil, never a guess.
public struct ChargeEstimate: Equatable, Sendable {
    public struct Reading: Equatable, Sendable {
        public let ts: Int
        /// 0–100.
        public let percent: Double?
        public let charging: Bool?

        public init(ts: Int, percent: Double?, charging: Bool?) {
            self.ts = ts
            self.percent = percent
            self.charging = charging
        }
    }

    public let charging: Bool
    /// The charge to show: the live Bluetooth level when there is one, else the last event's.
    public let percent: Int?
    /// Percent gained per hour over the last `rateWindowSeconds`, nil until two rising readings exist.
    public let percentPerHour: Double?
    /// Percent gained in the last `rateWindowSeconds`.
    public let gainedInWindow: Double?
    public let fullAt: Int?
    /// When the last finished charge ended.
    public let lastChargeEndedAt: Int?
    /// Median length of finished charges, in minutes.
    public let typicalTopUpMin: Double?

    /// A charging event older than this no longer says the strap is on the charger.
    public static let staleSeconds = 20 * 60
    public static let rateWindowSeconds = 20 * 60
    /// Two readings closer than this are too close to measure a rate from.
    static let minimumSpanSeconds = 4 * 60
    /// Charging events further apart than this are separate charges.
    static let sessionGapSeconds = 30 * 60
    /// Shorter charges are left out of the typical top-up.
    static let shortestSessionSeconds = 10 * 60
    /// "Full around" is only given when it's within this.
    static let longestEstimateSeconds = 6 * 3_600
    public static let fullPercent = 99.5

    /// `liveRoseAt` is when the live Bluetooth level last went up: it only rises on the charger, so it
    /// says "charging" minutes before the strap's next battery report does.
    public static func make(readings: [Reading], livePercent: Int?, now: Int, liveRoseAt: Int? = nil) -> ChargeEstimate {
        let sorted = readings.filter { $0.ts <= now }.sorted { $0.ts < $1.ts }
        let flagged = sorted.filter { $0.charging != nil }
        let latest = flagged.last
        let reported = latest?.charging == true && now - (latest?.ts ?? 0) <= staleSeconds
        let rising = liveRoseAt.map { rose in
            now - rose <= staleSeconds && !flagged.contains { $0.ts > rose && $0.charging == false }
        } ?? false
        let charging = reported || rising
        let lastPercent = sorted.last(where: { $0.percent != nil })?.percent
        let percent = livePercent ?? lastPercent.map { Int($0.rounded()) }
        let sessions = Self.sessions(flagged)
        let finished = charging ? Array(sessions.dropLast()) : sessions
        let lengths = finished.map { $0.end - $0.start }.filter { $0 >= shortestSessionSeconds }.sorted()
        let typical = Self.median(lengths).map { $0 / 60 }

        var rate: Double?, gained: Double?, fullAt: Int?
        if charging {
            let run = currentRun(flagged).filter { now - $0.ts <= rateWindowSeconds && $0.percent != nil }
            if let first = run.first, let last = run.last, let from = first.percent, let to = last.percent,
               last.ts - first.ts >= minimumSpanSeconds, to > from {
                rate = (to - from) / Double(last.ts - first.ts) * 3_600
                gained = to - from
                if to < fullPercent, let rate {
                    let eta = last.ts + Int((100 - to) / rate * 3_600)
                    if eta - now <= longestEstimateSeconds { fullAt = max(eta, now) }
                }
            }
        }
        return ChargeEstimate(charging: charging, percent: percent, percentPerHour: rate, gainedInWindow: gained,
                              fullAt: fullAt, lastChargeEndedAt: finished.last?.end, typicalTopUpMin: typical)
    }

    public var isFull: Bool { (percent.map(Double.init) ?? 0) >= Self.fullPercent }

    static func median(_ sorted: [Int]) -> Double? {
        guard !sorted.isEmpty else { return nil }
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? Double(sorted[mid - 1] + sorted[mid]) / 2 : Double(sorted[mid])
    }

    /// The trailing readings that all say charging, oldest first.
    static func currentRun(_ flagged: [Reading]) -> [Reading] {
        Array(flagged.reversed().prefix { $0.charging == true }.reversed())
    }

    /// Charges as (start, end): runs of charging events with no long gap and no "not charging" between.
    static func sessions(_ flagged: [Reading]) -> [(start: Int, end: Int)] {
        var sessions: [(start: Int, end: Int)] = []
        var open: (start: Int, end: Int)?
        for reading in flagged {
            if reading.charging == true {
                if let current = open, reading.ts - current.end <= sessionGapSeconds {
                    open = (current.start, reading.ts)
                } else {
                    if let current = open { sessions.append(current) }
                    open = (reading.ts, reading.ts)
                }
            } else if let current = open {
                sessions.append((current.start, reading.ts))
                open = nil
            }
        }
        if let current = open { sessions.append(current) }
        return sessions
    }
}
