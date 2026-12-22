import CoreLocation
import Foundation

/// The way back to where a hike started: how far it is retracing the recorded track, how far in a straight line, and
/// which way the start lies.
public struct BackToStart: Sendable, Equatable {
    /// Metres back to the start along the track: to the nearest point of the track, then back along it.
    public let distanceAlongTrack: CLLocationDistance
    /// Metres to the start in a straight line.
    public let straightLineDistance: CLLocationDistance
    /// Degrees clockwise from true north toward the start, from 0 up to 360.
    public let bearing: CLLocationDirection
}

/// A line of points to walk or that was walked: a GPX route to follow, or the track recorded so far. It answers how
/// long the line is, how much it climbs, how far a position is from it, and how to get back to its start.
///
/// Distances are geodesic between points and, for nearness to the line, measured on a local flat projection around
/// the position, which is exact to well under a metre over the few hundred metres that matter for an off-route check.
public struct RoutePath: Sendable, Equatable {
    /// The points, in walking order.
    public let points: [GPXPoint]

    /// A path through these points.
    public init(points: [GPXPoint]) {
        self.points = points
    }

    /// The path a GPX file describes: its tracks, or its routes when it has no tracks (``GPXDocument/path``).
    public init(_ document: GPXDocument) {
        self.init(points: document.path)
    }

    /// The path recorded from these fixes, with their altitude where it is valid.
    public init(locations: [CLLocation]) {
        self.init(points: locations.map {
            GPXPoint(
                latitude: $0.coordinate.latitude,
                longitude: $0.coordinate.longitude,
                elevation: $0.verticalAccuracy >= 0 ? $0.altitude : nil,
                time: $0.timestamp
            )
        })
    }

    /// The length of the path in metres.
    public var distance: CLLocationDistance {
        zip(points, points.dropFirst()).reduce(0) { $0 + Self.distance($1.0, $1.1) }
    }

    /// The climb and descent along the path, from the points that have an elevation, counted with hysteresis.
    /// - Parameter hysteresis: Metres the elevation must move before a change counts; 3 m by default.
    public func elevation(hysteresis: Double = 3) -> ElevationTally {
        ElevationTally(altitudes: points.compactMap(\.elevation), hysteresis: hysteresis)
    }

    /// Metres from the coordinate to the nearest point on the path, between its points as well as at them; `nil` for
    /// an empty path.
    public func distance(from coordinate: CLLocationCoordinate2D) -> CLLocationDistance? {
        nearest(to: coordinate)?.distance
    }

    /// Whether the coordinate is more than `threshold` metres from the path. An empty path is never left.
    /// - Parameters:
    ///   - coordinate: Where the hiker is.
    ///   - threshold: How far off counts as off route; 50 m allows for GPS error under trees.
    public func isOffRoute(_ coordinate: CLLocationCoordinate2D, threshold: CLLocationDistance = 50) -> Bool {
        guard let distance = distance(from: coordinate) else { return false }
        return distance > threshold
    }

    /// The way back from the coordinate to the path's first point; `nil` for an empty path. Pass the track recorded
    /// so far and the current position.
    public func backToStart(from coordinate: CLLocationCoordinate2D) -> BackToStart? {
        guard let start = points.first, let nearest = nearest(to: coordinate) else { return nil }
        var along = nearest.distance
        if nearest.index + 1 < points.count {
            along += nearest.fraction * Self.distance(points[nearest.index], points[nearest.index + 1])
        }
        along += zip(points, points.dropFirst()).prefix(nearest.index).reduce(0) { $0 + Self.distance($1.0, $1.1) }
        let here = GPXPoint(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return BackToStart(
            distanceAlongTrack: along,
            straightLineDistance: Self.distance(here, start),
            bearing: Self.bearing(from: coordinate, to: start.coordinate)
        )
    }

    /// Degrees clockwise from true north of the great-circle course from one coordinate to another, 0 up to 360.
    public static func bearing(from origin: CLLocationCoordinate2D, to target: CLLocationCoordinate2D) -> CLLocationDirection {
        let lat1 = origin.latitude * .pi / 180
        let lat2 = target.latitude * .pi / 180
        let deltaLon = (target.longitude - origin.longitude) * .pi / 180
        let y = sin(deltaLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(deltaLon)
        let degrees = atan2(y, x) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }

    /// The nearest place on the path: the segment it lies on (from point `index`), how far along that segment from 0
    /// to 1, and its distance in metres.
    private func nearest(to coordinate: CLLocationCoordinate2D) -> (index: Int, fraction: Double, distance: Double)? {
        guard let first = points.first else { return nil }
        guard points.count > 1 else {
            return (0, 0, Self.distance(GPXPoint(latitude: coordinate.latitude, longitude: coordinate.longitude), first))
        }
        var best = (index: 0, fraction: 0.0, distance: Double.infinity)
        for index in points.indices.dropLast() {
            let start = Self.project(points[index], around: coordinate)
            let end = Self.project(points[index + 1], around: coordinate)
            let dx = end.x - start.x
            let dy = end.y - start.y
            let lengthSquared = dx * dx + dy * dy
            let fraction = lengthSquared > 0 ? min(1, max(0, -(start.x * dx + start.y * dy) / lengthSquared)) : 0
            let distance = hypot(start.x + fraction * dx, start.y + fraction * dy)
            if distance < best.distance { best = (index, fraction, distance) }
        }
        return best
    }

    /// The point in metres east and north of the origin, on a flat projection centred there.
    private static func project(_ point: GPXPoint, around origin: CLLocationCoordinate2D) -> (x: Double, y: Double) {
        let metersPerDegree = 6_371_008.8 * .pi / 180
        var deltaLon = point.longitude - origin.longitude
        if deltaLon > 180 { deltaLon -= 360 }
        if deltaLon < -180 { deltaLon += 360 }
        return (
            deltaLon * metersPerDegree * cos(origin.latitude * .pi / 180),
            (point.latitude - origin.latitude) * metersPerDegree
        )
    }

    private static func distance(_ from: GPXPoint, _ to: GPXPoint) -> CLLocationDistance {
        CLLocation(latitude: from.latitude, longitude: from.longitude)
            .distance(from: CLLocation(latitude: to.latitude, longitude: to.longitude))
    }
}
