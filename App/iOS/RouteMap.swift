import MapKit
import SwiftUI
import TetherCore

/// The route on a dark, muted map, one line per heart-rate zone in that zone's colour, over a dark
/// outline so it reads across roads. Follows you while live; frames the whole route afterwards.
struct RouteMap: View {
    let runs: [ZoneRun]
    let follows: Bool
    let showsYou: Bool
    /// A point to mark, such as where the summary chart is scrubbed.
    let marker: TrackPoint?

    @State private var position: MapCameraPosition

    init(runs: [ZoneRun], follows: Bool = true, showsYou: Bool = true, marker: TrackPoint? = nil) {
        self.runs = runs
        self.follows = follows
        self.showsYou = showsYou
        self.marker = marker
        _position = State(initialValue: follows ? .userLocation(fallback: .automatic) : Self.fitted(runs))
    }

    var body: some View {
        Map(position: $position, interactionModes: follows ? [.zoom, .pan] : .all) {
            ForEach(runs.indices, id: \.self) { index in
                MapPolyline(coordinates: runs[index].points.map(\.coordinate))
                    .stroke(TetherBrand.ink.opacity(0.9), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            }
            ForEach(runs.indices, id: \.self) { index in
                MapPolyline(coordinates: runs[index].points.map(\.coordinate))
                    .stroke(TetherBrand.zone(max(runs[index].zone, 1)),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if let first = runs.first?.points.first {
                Annotation("Start", coordinate: first.coordinate) {
                    Circle().strokeBorder(TetherBrand.text, lineWidth: 2).background(Circle().fill(TetherBrand.ink))
                        .frame(width: 12, height: 12)
                }
                .annotationTitles(.hidden)
            }
            if let marker {
                Annotation("Here", coordinate: marker.coordinate) {
                    Circle().fill(TetherBrand.text).frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(TetherBrand.ink, lineWidth: 2))
                }
                .annotationTitles(.hidden)
            }
            if showsYou { UserAnnotation() }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControlVisibility(.hidden)
        .environment(\.colorScheme, .dark)
        .accessibilityLabel("Route map, coloured by heart-rate zone")
    }

    /// The route's bounding box with a margin, so a finished run fills the map.
    private static func fitted(_ runs: [ZoneRun]) -> MapCameraPosition {
        let points = runs.flatMap(\.points)
        guard let first = points.first else { return .automatic }
        var (south, north, west, east) = (first.lat, first.lat, first.lon, first.lon)
        for point in points {
            south = min(south, point.lat); north = max(north, point.lat)
            west = min(west, point.lon); east = max(east, point.lon)
        }
        let center = CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2)
        let span = MKCoordinateSpan(latitudeDelta: max((north - south) * Self.margin, Self.smallestSpan),
                                    longitudeDelta: max((east - west) * Self.margin, Self.smallestSpan))
        return .region(MKCoordinateRegion(center: center, span: span))
    }

    private static let margin = 1.6
    /// About 300 m, so a tiny route doesn't zoom to street furniture.
    private static let smallestSpan = 0.003
}

extension TrackPoint {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}
