import Foundation

/// One GPS fix from the phone, with the strap's heart rate at that moment when there was one.
public struct TrackPoint: Codable, Equatable, Sendable {
    /// Seconds since 1970, with the fraction the phone gave.
    public let ts: Double
    public let lat: Double
    public let lon: Double
    /// Metres above sea level, when the phone had a vertical fix.
    public let altitude: Double?
    /// Horizontal accuracy in metres: the radius the true position is likely inside.
    public let accuracy: Double
    public let bpm: Int?

    public init(ts: Double, lat: Double, lon: Double, altitude: Double?, accuracy: Double, bpm: Int?) {
        self.ts = ts
        self.lat = lat
        self.lon = lon
        self.altitude = altitude
        self.accuracy = accuracy
        self.bpm = bpm
    }

    /// The same fix with a heart rate attached.
    public func with(bpm: Int?) -> TrackPoint {
        TrackPoint(ts: ts, lat: lat, lon: lon, altitude: altitude, accuracy: accuracy, bpm: bpm)
    }
}

public enum Geo {
    /// The mean Earth radius in metres (IUGG), the usual choice for haversine distances.
    public static let earthRadius = 6_371_008.8

    /// Great-circle distance in metres between two fixes.
    public static func distance(_ a: TrackPoint, _ b: TrackPoint) -> Double {
        let lat1 = a.lat * .pi / 180
        let lat2 = b.lat * .pi / 180
        let dLat = lat2 - lat1
        let dLon = (b.lon - a.lon) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(h)))
    }
}
