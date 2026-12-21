import CoreLocation
@testable import LocationManager

/// A stand-in for the GPS that records what the package asked of it and replays delegate calls.
@MainActor
final class FakeHardware: LocationHardware {
    weak var delegate: (any CLLocationManagerDelegate)?
    var authorizationStatus: CLAuthorizationStatus
    var desiredAccuracy: CLLocationAccuracy = 0
    var applied: LocationUpdateConfiguration?
    var whenInUseRequests = 0
    var alwaysRequests = 0
    var starts = 0
    var stops = 0
    var backgroundActivities = 0
    var endedBackgroundActivities = 0

    init(status: CLAuthorizationStatus = whenInUseStatus) {
        authorizationStatus = status
    }

    func apply(_ configuration: LocationUpdateConfiguration) { applied = configuration }
    func requestWhenInUseAuthorization() { whenInUseRequests += 1 }
    func requestAlwaysAuthorization() { alwaysRequests += 1 }
    func startUpdatingLocation() { starts += 1 }
    func stopUpdatingLocation() { stops += 1 }
    func beginBackgroundActivity() -> (@MainActor () -> Void)? {
        backgroundActivities += 1
        return { [weak self] in self?.endedBackgroundActivities += 1 }
    }

    private var forwarder: LocationDelegate? { delegate as? LocationDelegate }

    func send(_ locations: [CLLocation]) { forwarder?.onLocations?(locations) }
    func send(error: any Error) { forwarder?.onError?(error) }
    func change(to status: CLAuthorizationStatus) {
        authorizationStatus = status
        forwarder?.onAuthorization?(status)
    }
}

func fix(accuracy: CLLocationAccuracy, age: TimeInterval = 0, latitude: Double = 19.43) -> CLLocation {
    CLLocation(
        coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: -99.13),
        altitude: 0,
        horizontalAccuracy: accuracy,
        verticalAccuracy: 5,
        timestamp: Date().addingTimeInterval(-age)
    )
}

/// Lets queued main-actor work run.
@MainActor
func settle() async {
    for _ in 0..<20 { await Task.yield() }
}

/// `.authorizedWhenInUse`, which the macOS SDK marks unavailable although Core Location reports it there too.
let whenInUseStatus = CLAuthorizationStatus(rawValue: 4)!
