import CoreLocation

/// What ``LocationProviding/updates(configuration:)`` streams.
public enum LocationEvent: Sendable {
    /// New fixes, oldest first, already filtered by the configuration's accuracy limit.
    case locations([CLLocation])
    /// Location is not allowed, at start or because it was turned off in Settings. Updates resume on their own if it
    /// is allowed again while the stream is open.
    case authorizationDenied
    /// Core Location reported a failure. The stream stays open; a lost fix is common under trees and bridges.
    case failed(LocationError)
}
