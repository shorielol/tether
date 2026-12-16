import Foundation

/// How run numbers read on screen, on the lock screen and to VoiceOver, so every surface agrees.
public enum RunFormat {
    /// Slower than this (seconds per km) shows as no pace: you're standing, not running.
    public static let slowestPace = 30.0 * 60

    /// "5:37", or "–:––" when there's no pace to show.
    public static func pace(_ secondsPerKm: Double?) -> String {
        guard let seconds = secondsPerKm, seconds > 0, seconds < slowestPace else { return "–:––" }
        let whole = Int(seconds.rounded())
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    /// "4.82": kilometres to two places, without the unit.
    public static func kilometres(_ metres: Double) -> String {
        String(format: "%.2f", max(metres, 0) / 1_000)
    }

    /// "23:46", or "1:02:05" past an hour.
    public static func duration(_ seconds: Int) -> String {
        let s = max(seconds, 0)
        return s >= 3_600
            ? String(format: "%d:%02d:%02d", s / 3_600, s / 60 % 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// "5 minutes 37 seconds per kilometre", for VoiceOver.
    public static func spokenPace(_ secondsPerKm: Double?) -> String {
        guard let seconds = secondsPerKm, seconds > 0, seconds < slowestPace else { return "No pace yet" }
        let whole = Int(seconds.rounded())
        let minutes = "\(whole / 60) minute\(whole / 60 == 1 ? "" : "s")"
        let rest = whole % 60
        return rest == 0 ? "\(minutes) per kilometre" : "\(minutes) \(rest) second\(rest == 1 ? "" : "s") per kilometre"
    }

    /// "9 s faster" than the kilometre before, "Same pace" within a second, or nil for the first one.
    public static func splitChange(now: Double, before: Double?) -> String? {
        guard let before else { return nil }
        let difference = Int((before - now).rounded())
        if difference == 0 { return "Same pace" }
        return difference > 0 ? "\(difference) s faster" : "\(-difference) s slower"
    }
}
