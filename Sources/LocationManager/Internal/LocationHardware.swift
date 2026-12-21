import CoreLocation

/// The slice of `CLLocationManager` this package drives, so tests can stand in for the GPS.
@MainActor
protocol LocationHardware: AnyObject {
    var delegate: (any CLLocationManagerDelegate)? { get set }
    var authorizationStatus: CLAuthorizationStatus { get }
    var desiredAccuracy: CLLocationAccuracy { get set }
    func apply(_ configuration: LocationUpdateConfiguration)
    func requestWhenInUseAuthorization()
    func requestAlwaysAuthorization()
    func startUpdatingLocation()
    func stopUpdatingLocation()
    /// Starts a background activity session where the platform has one, returning what ends it.
    func beginBackgroundActivity() -> (@MainActor () -> Void)?
}

extension CLLocationManager: LocationHardware {
    func apply(_ configuration: LocationUpdateConfiguration) {
        activityType = configuration.activityType
        desiredAccuracy = configuration.desiredAccuracy
        distanceFilter = configuration.distanceFilter
        #if os(iOS) || os(watchOS)
        allowsBackgroundLocationUpdates = configuration.allowsBackgroundUpdates
        #endif
        #if os(iOS)
        pausesLocationUpdatesAutomatically = !configuration.allowsBackgroundUpdates
        showsBackgroundLocationIndicator = configuration.allowsBackgroundUpdates
        #endif
    }

    func beginBackgroundActivity() -> (@MainActor () -> Void)? {
        #if os(iOS) || os(watchOS)
        let session = CLBackgroundActivitySession()
        return { session.invalidate() }
        #else
        return nil
        #endif
    }
}

/// Forwards Core Location's delegate calls to closures on the main actor. Core Location calls back on the thread that
/// created the manager, which is always the main thread here.
@MainActor
final class LocationDelegate: NSObject, CLLocationManagerDelegate {
    var onAuthorization: ((CLAuthorizationStatus) -> Void)?
    var onLocations: (([CLLocation]) -> Void)?
    var onError: ((any Error) -> Void)?

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated { onAuthorization?(status) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated { onLocations?(locations) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        MainActor.assumeIsolated { onError?(error) }
    }
}
