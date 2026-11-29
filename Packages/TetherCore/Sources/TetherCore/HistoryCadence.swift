import Foundation

/// How often to read the strap's history while it's connected. Normally every five minutes. Every minute
/// while it may be on its charger, because the charging bit only reaches Tether in the strap's battery
/// reports, and those only arrive with a history sync.
public enum HistoryCadence {
    public static let normalSeconds = 5 * 60
    public static let chargingSeconds = 60
    /// Heart rate stopping with the link still up is the first sign the strap left your wrist: from this
    /// long after the last reading…
    public static let quietAfterSeconds = 2 * 60
    /// …until this long after it, sync fast. After that a strap left on a desk goes back to normal.
    public static let quietForSeconds = 30 * 60
    /// The live battery level rising means it's charging; sync fast for this long after.
    public static let roseForSeconds = 10 * 60

    public static func interval(charging: Bool, lastHeartAt: Int?, batteryRoseAt: Int?, now: Int) -> Int {
        if charging { return chargingSeconds }
        if let rose = batteryRoseAt, now - rose <= roseForSeconds { return chargingSeconds }
        if let heard = lastHeartAt, (quietAfterSeconds...quietForSeconds).contains(now - heard) {
            return chargingSeconds
        }
        return normalSeconds
    }
}
