import Foundation

/// Port of `domain/activities/route-geo.ts`: the GPS track for a map.
public struct RouteGeo: Sendable, Equatable {
    /// Degrees.
    public struct Coordinate: Sendable, Equatable {
        public let latitude: Double
        public let longitude: Double

        public init(latitude: Double, longitude: Double) {
            self.latitude = latitude
            self.longitude = longitude
        }
    }

    /// The track as lines: a sample without a position ends one and the next starts a new one.
    public let lines: [[Coordinate]]
    public let start: Coordinate
    public let end: Coordinate
    public let southWest: Coordinate
    public let northEast: Coordinate
    /// Every valid position, lone ones included (they draw no line).
    public let pointCount: Int

    /// Nil with fewer than two valid positions.
    public init?(latitudes: [Double?], longitudes: [Double?]) {
        var runs: [[Coordinate]] = []
        var run: [Coordinate] = []
        for index in 0..<Swift.min(latitudes.count, longitudes.count) {
            guard let latitude = latitudes[index], latitude.isFinite,
                let longitude = longitudes[index], longitude.isFinite
            else {
                if !run.isEmpty { runs.append(run) }
                run = []
                continue
            }
            run.append(Coordinate(latitude: latitude, longitude: longitude))
        }
        if !run.isEmpty { runs.append(run) }

        let count = runs.reduce(0) { $0 + $1.count }
        guard count >= 2, let first = runs.first?.first, let last = runs.last?.last else { return nil }
        var south = first.latitude, north = first.latitude
        var west = first.longitude, east = first.longitude
        for line in runs {
            for point in line {
                south = Swift.min(south, point.latitude)
                north = Swift.max(north, point.latitude)
                west = Swift.min(west, point.longitude)
                east = Swift.max(east, point.longitude)
            }
        }
        lines = runs.filter { $0.count > 1 }
        start = first
        end = last
        southWest = Coordinate(latitude: south, longitude: west)
        northEast = Coordinate(latitude: north, longitude: east)
        pointCount = count
    }

    /// Nil without a track.
    public init?(samples: ActivitySamples) {
        guard let lat = samples.lat, let lon = samples.lon else { return nil }
        self.init(latitudes: lat, longitudes: lon)
    }
}
