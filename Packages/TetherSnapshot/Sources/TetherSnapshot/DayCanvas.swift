import Foundation

/// Today drawn as data, for the home-screen widgets that picture the day (Day dial, Aura, the companion,
/// Strap tank). Widgets can't open Tether's database, so the phone app publishes this to the App Group
/// next to the plan. Times are epoch seconds; a nil means "no data" and is never drawn as zero.
public struct DayCanvas: Codable, Sendable, Equatable {
    /// A stretch of sleep (`kind` is the stage: wake, rem, light, deep) or a workout (`kind` is its type).
    public struct Span: Codable, Sendable, Equatable {
        public let start: Int
        public let end: Int
        public let kind: String

        public init(start: Int, end: Int, kind: String) {
            self.start = start
            self.end = end
            self.kind = kind
        }
    }

    /// A finished day, kept small for Aura's row of past days.
    public struct Sketch: Codable, Sendable, Equatable {
        public let day: String
        public let chargePercent: Int?
        public let zoneName: String?
        public let heart: [Int?]

        public init(day: String, chargePercent: Int?, zoneName: String?, heart: [Int?]) {
            self.day = day
            self.chargePercent = chargePercent
            self.zoneName = zoneName
            self.heart = heart
        }
    }

    /// Quarter hours in a day, and the seconds in each.
    public static let slots = 96
    public static let slotSeconds = 900
    /// Past days kept for Aura's large size.
    public static let historyDays = 6
    /// The strap counts as "heard" for this long after its last reading.
    public static let heardForSeconds = 10 * 60

    public let day: String
    public let dayStart: Int
    /// Average heart rate in each quarter hour from midnight, `slots` long.
    public let heart: [Int?]
    public let sleep: [Span]
    public let workouts: [Span]
    /// Stress 0–3 by hour of the day, 24 long.
    public let stress: [Double?]
    public let effort: Double?
    public let targetLow: Int?
    public let targetHigh: Int?
    /// When the strap's last reading arrived.
    public let heardAt: Int?
    /// The strap is linked and sending.
    public let recording: Bool
    /// Up to `historyDays` finished days, oldest first.
    public let history: [Sketch]
    /// The strap's battery, whether it's on the charger, and when it'll be full. Nil when not known;
    /// canvases saved before these existed read them as nil.
    public let battery: Int?
    public let charging: Bool?
    public let fullAt: Int?

    public init(day: String, dayStart: Int, heart: [Int?], sleep: [Span], workouts: [Span], stress: [Double?],
                effort: Double?, targetLow: Int?, targetHigh: Int?, heardAt: Int?, recording: Bool,
                history: [Sketch], battery: Int? = nil, charging: Bool? = nil, fullAt: Int? = nil) {
        self.day = day
        self.dayStart = dayStart
        self.heart = Self.padded(heart, to: Self.slots)
        self.sleep = sleep
        self.workouts = workouts
        self.stress = Self.padded(stress, to: 24)
        self.effort = effort
        self.targetLow = targetLow
        self.targetHigh = targetHigh
        self.heardAt = heardAt
        self.recording = recording
        self.history = Array(history.suffix(Self.historyDays))
        self.battery = battery
        self.charging = charging
        self.fullAt = fullAt
    }

    /// Averages minute readings into quarter hours from `dayStart`. Readings outside the day are left out.
    public static func quarterHours(_ readings: [(ts: Int, bpm: Double)], dayStart: Int) -> [Int?] {
        var sums = [Double](repeating: 0, count: slots), counts = [Int](repeating: 0, count: slots)
        for reading in readings {
            let slot = (reading.ts - dayStart) / slotSeconds
            guard reading.ts >= dayStart, slot < slots else { continue }
            sums[slot] += reading.bpm
            counts[slot] += 1
        }
        return (0..<slots).map { counts[$0] > 0 ? Int((sums[$0] / Double(counts[$0])).rounded()) : nil }
    }

    /// The saved days with today's sketch added or replaced, oldest first, at most `historyDays + 1` long.
    public static func rolled(_ saved: [Sketch], with today: Sketch) -> [Sketch] {
        let kept = saved.filter { $0.day != today.day } + [today]
        return Array(kept.sorted { $0.day < $1.day }.suffix(historyDays + 1))
    }

    /// The strap sent something in the last `heardForSeconds`.
    public func heardRecently(at now: Int) -> Bool {
        guard let heardAt else { return false }
        return now - heardAt <= Self.heardForSeconds
    }

    /// Where today's Effort sits against the target.
    public enum TargetState: String, Sendable { case unknown, below, inside, over }

    public var targetState: TargetState {
        guard let effort, let low = targetLow, let high = targetHigh else { return .unknown }
        if effort < Double(low) { return .below }
        return effort <= Double(high) ? .inside : .over
    }

    /// Everything a widget draws, coarsely: when this changes, a reload is worth it.
    public func shownKey(at now: Int) -> String {
        let filled = heart.lazy.filter { $0 != nil }.count
        let stressed = stress.lazy.filter { $0 != nil }.count
        let effortText = effort.map { String(Int($0)) } ?? "-"
        let batteryText = battery.map { String($0 / 5) } ?? "-"
        return "\(urgentKey(at: now))|e\(effortText)|q\(filled)|s\(stressed)|b\(batteryText)"
    }

    /// Changes a widget should show straight away: a new day, night or workout, the target, the strap's link.
    public func urgentKey(at now: Int) -> String {
        "\(day)|n\(sleep.count)|w\(workouts.count)|t\(targetState.rawValue)|r\(recording)|h\(heardRecently(at: now))|c\(charging == true)"
    }

    private static func padded<T>(_ values: [T?], to count: Int) -> [T?] {
        Array((values + Array(repeating: nil, count: max(0, count - values.count))).prefix(count))
    }
}

/// Decides when the app reloads widget timelines. Tether publishes every 30 s, but WidgetKit allows only a
/// few dozen reloads a day, so a reload happens only when something shown changed, and at most every 15
/// minutes unless the change is urgent (a new day, night or workout, the target crossed, the strap's link).
public struct WidgetReloadGate: Codable, Sendable, Equatable {
    public static let minimumGapSeconds = 15 * 60

    public let reloadedAt: Int?
    public let shownKey: String?
    public let urgentKey: String?

    public init(reloadedAt: Int? = nil, shownKey: String? = nil, urgentKey: String? = nil) {
        self.reloadedAt = reloadedAt
        self.shownKey = shownKey
        self.urgentKey = urgentKey
    }

    /// The gate after a reload, or nil when this pass should not reload.
    public func reload(shown: String, urgent: String, now: Int) -> WidgetReloadGate? {
        guard shown != shownKey else { return nil }
        let due = reloadedAt.map { now - $0 >= Self.minimumGapSeconds } ?? true
        guard due || urgent != urgentKey else { return nil }
        return WidgetReloadGate(reloadedAt: now, shownKey: shown, urgentKey: urgent)
    }
}
