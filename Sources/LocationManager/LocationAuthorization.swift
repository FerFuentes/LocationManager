import CoreLocation

/// Where the app's location permission stands.
public enum LocationAuthorization: Sendable, Equatable {
    /// The person was never asked.
    case notDetermined
    /// Location is blocked by parental controls or device management; the person cannot change it.
    case restricted
    /// The person turned location down, or Location Services are off.
    case denied
    /// Location may be read while the app is in use.
    case whenInUse
    /// Location may be read at any time.
    case always

    /// Whether location may be read now.
    public var isAuthorized: Bool { self == .whenInUse || self == .always }

    /// The status Core Location reports, in this package's terms.
    public init(_ status: CLAuthorizationStatus) {
        switch status {
        case .restricted: self = .restricted
        case .denied: self = .denied
        case .authorizedAlways: self = .always
        case .authorizedWhenInUse: self = .whenInUse
        default: self = .notDetermined
        }
    }
}
