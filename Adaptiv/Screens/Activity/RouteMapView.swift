import AdaptivKit
import MapKit
import SwiftUI

/// The recorded GPS track on a map, as a still picture so that it never catches a scroll.
struct RouteMapView: View {
    let route: RouteGeo

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            map
            legend
        }
    }

    private var map: some View {
        Map(initialPosition: .region(region), interactionModes: []) {
            // One line per recorded stretch: a gap stays a gap.
            ForEach(route.lines.indices, id: \.self) { index in
                MapPolyline(coordinates: route.lines[index].map(\.location))
                    .stroke(
                        Theme.structureText,
                        style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
            Annotation("Start", coordinate: route.start.location) { dot(Theme.cRun) }
                .annotationTitles(.hidden)
            Annotation("Finish", coordinate: route.end.location) { dot(Theme.danger) }
                .annotationTitles(.hidden)
        }
        // A reloaded track is framed anew.
        .id(route.pointCount)
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Route map")
        .accessibilityAddTraits(.isImage)
    }

    private var region: MKCoordinateRegion {
        let south = route.southWest
        let north = route.northEast
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: (south.latitude + north.latitude) / 2,
                longitude: (south.longitude + north.longitude) / 2),
            // A margin around the track, and never closer than a few streets.
            span: MKCoordinateSpan(
                latitudeDelta: max((north.latitude - south.latitude) * 1.3, 0.004),
                longitudeDelta: max((north.longitude - south.longitude) * 1.3, 0.004)))
    }

    private func dot(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .stroke(Theme.bg, lineWidth: 2)
            .frame(width: 14, height: 14)
    }

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                marks
                Spacer()
                source
            }
            VStack(alignment: .leading, spacing: 4) {
                marks
                source
            }
        }
        .font(.app(.caption))
        .foregroundStyle(Theme.muted)
    }

    @ViewBuilder private var marks: some View {
        mark("Start", color: Theme.cRun)
        mark("Finish", color: Theme.danger)
    }

    private func mark(_ label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(label)
        }
    }

    private var source: some View {
        Text("Source: Garmin GPS")
    }
}

extension RouteGeo.Coordinate {
    fileprivate var location: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
