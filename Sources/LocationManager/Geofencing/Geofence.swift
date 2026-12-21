import CoreLocation
import Foundation

/// A place to watch for arrivals and departures.
public struct Geofence: Sendable, Hashable {
    /// What is watched.
    public enum Area: Sendable, Hashable {
        /// A circle around a coordinate, `radius` metres wide.
        case circle(latitude: CLLocationDegrees, longitude: CLLocationDegrees, radius: CLLocationDistance)
        /// An iBeacon, narrowed by `major` and `minor` when given. Not available on Mac Catalyst.
        case beacon(uuid: UUID, major: UInt16?, minor: UInt16?)
    }

    /// The identifier events carry back; adding a geofence with an identifier already watched replaces it.
    public let identifier: String
    /// What is watched.
    public let area: Area

    /// A geofence over any area.
    public init(identifier: String, area: Area) {
        self.identifier = identifier
        self.area = area
    }

    /// A circular geofence around `center`.
    public static func circle(
        _ identifier: String,
        center: CLLocationCoordinate2D,
        radius: CLLocationDistance
    ) -> Geofence {
        Geofence(identifier: identifier, area: .circle(latitude: center.latitude, longitude: center.longitude, radius: radius))
    }

    /// A beacon geofence.
    public static func beacon(_ identifier: String, uuid: UUID, major: UInt16? = nil, minor: UInt16? = nil) -> Geofence {
        Geofence(identifier: identifier, area: .beacon(uuid: uuid, major: major, minor: minor))
    }

    /// Whether this geofence watches a beacon rather than a place.
    public var presenceType: PresenceType {
        if case .beacon = area { return .beacon }
        return .geofencing
    }
}

/// An arrival at, or departure from, a ``Geofence``.
public struct TransitionEvent: Sendable, Equatable {
    /// The geofence's identifier.
    public let identifier: String
    /// Arrival or departure.
    public let transitionType: TransitionType
    /// Whether the geofence watches a place or a beacon.
    public let presenceType: PresenceType
    /// When Core Location saw the change.
    public let date: Date

    /// An event, mostly useful for tests and fakes.
    public init(identifier: String, transitionType: TransitionType, presenceType: PresenceType, date: Date) {
        self.identifier = identifier
        self.transitionType = transitionType
        self.presenceType = presenceType
        self.date = date
    }
}

/// Arrival or departure.
public enum TransitionType: String, Sendable, Codable {
    case entry
    case exit
}

/// Whether a geofence watches a place or a beacon.
public enum PresenceType: String, Sendable, Codable {
    case geofencing
    case beacon
}
