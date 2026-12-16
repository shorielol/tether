import Foundation

/// A finished outdoor workout with its route. `start` is the workout's id, as everywhere in Tether.
public struct SavedRun: Codable, Equatable, Sendable, Identifiable {
    public let start: Int
    public let kind: Workout.Kind
    public let name: String
    public let track: RunTrack

    public var id: Int { start }

    public init(start: Int, kind: Workout.Kind, name: String, track: RunTrack) {
        self.start = start
        self.kind = kind
        self.name = name
        self.track = track
    }

    /// Where its .gpx goes in the shared folder: by the year and month it started, in local time.
    public static func gpxPath(start: Int, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month], from: Date(timeIntervalSince1970: TimeInterval(start)))
        return String(format: "routes/%04d/%02d/%d.gpx", parts.year ?? 0, parts.month ?? 0, start)
    }

    /// "Morning run", "Evening ride": the time of day, then the kind.
    public static func defaultName(kind: Workout.Kind, start: Int, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: Date(timeIntervalSince1970: TimeInterval(start)))
        let part = switch hour {
        case 5..<12: "Morning"
        case 12..<17: "Afternoon"
        case 17..<21: "Evening"
        default: "Night"
        }
        return "\(part) \(kind.name.lowercased())"
    }
}

/// Saved runs on this phone, one JSON file each, named by the run's start. The phone's copy is the
/// source of truth; the shared folder gets a .gpx of each.
public struct RouteStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Application Support/Runs, which iOS backs up with the phone.
    public static func onThisPhone() -> RouteStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return RouteStore(directory: base.appendingPathComponent("Runs", isDirectory: true))
    }

    public func save(_ run: SavedRun) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(run).write(to: file(run.start), options: .atomic)
    }

    public func load(start: Int) -> SavedRun? {
        (try? Data(contentsOf: file(start))).flatMap { try? JSONDecoder().decode(SavedRun.self, from: $0) }
    }

    /// Every saved run, newest first. A file that won't decode is skipped rather than failing the list.
    public func all() -> [SavedRun] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { (try? Data(contentsOf: $0)).flatMap { try? JSONDecoder().decode(SavedRun.self, from: $0) } }
            .sorted { $0.start > $1.start }
    }

    public func delete(start: Int) throws {
        let url = file(start)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private func file(_ start: Int) -> URL {
        directory.appendingPathComponent("\(start).json")
    }
}
