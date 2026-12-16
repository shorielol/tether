import Foundation

/// Writes a run as GPX 1.1, with heart rate per point in Garmin's TrackPointExtension, which Strava,
/// Garmin Connect and most other apps read.
public enum GPXWriter {
    public static func gpx(_ track: RunTrack, name: String, type: String = "running") -> String {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        iso.timeZone = TimeZone(identifier: "UTC")
        func time(_ ts: Double) -> String { iso.string(from: Date(timeIntervalSince1970: ts)) }

        var lines = [
            #"<?xml version="1.0" encoding="UTF-8"?>"#,
            #"<gpx version="1.1" creator="Tether" xmlns="http://www.topografix.com/GPX/1/1" "#
                + #"xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">"#,
        ]
        if let first = track.points.first { lines.append("  <metadata><time>\(time(first.ts))</time></metadata>") }
        lines.append("  <trk><name>\(escape(name))</name><type>\(escape(type))</type><trkseg>")
        for point in track.points {
            var inner = ""
            if let altitude = point.altitude { inner += String(format: "<ele>%.1f</ele>", altitude) }
            inner += "<time>\(time(point.ts))</time>"
            if let bpm = point.bpm {
                inner += "<extensions><gpxtpx:TrackPointExtension><gpxtpx:hr>\(bpm)</gpxtpx:hr>"
                    + "</gpxtpx:TrackPointExtension></extensions>"
            }
            lines.append(String(format: #"    <trkpt lat="%.7f" lon="%.7f">"#, point.lat, point.lon) + inner + "</trkpt>")
        }
        lines.append("  </trkseg></trk>")
        lines.append("</gpx>")
        return lines.joined(separator: "\n") + "\n"
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
