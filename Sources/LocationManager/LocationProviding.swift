import CoreLocation

/// Reads the device's location. ``LocationManager`` is the real one; tests pass a fake that conforms.
///
/// Nothing here prompts unless asked: call ``requestWhenInUse(timeout:)`` at the moment location is first needed.
public protocol LocationProviding: Sendable {
    /// Where the permission stands now, without asking.
    func authorization() async -> LocationAuthorization

    /// Asks for When-In-Use permission if it was never asked, and returns the answer.
    ///
    /// With Location Services off no answer ever comes, so the wait gives up after `timeout` and returns the status
    /// as it stands.
    @discardableResult
    func requestWhenInUse(timeout: Duration) async -> LocationAuthorization

    /// One fix: returns as soon as a recent fix is within `desiredAccuracy` metres, or at `timeout` with the best fix
    /// seen. Never prompts.
    ///
    /// - Throws: ``LocationError/notDetermined``, ``LocationError/denied`` or ``LocationError/restricted`` when
    ///   location is not allowed, ``LocationError/timeout`` when no fix arrived, ``LocationError/cancelled``.
    func currentLocation(desiredAccuracy: CLLocationAccuracy, timeout: Duration) async throws(LocationError) -> CLLocation

    /// Continuous fixes until the stream's consumer stops iterating or its task is cancelled. Never prompts; when
    /// location is not allowed the stream yields ``LocationEvent/authorizationDenied`` and waits.
    func updates(configuration: LocationUpdateConfiguration) -> AsyncStream<LocationEvent>
}

extension LocationProviding {
    /// Asks for When-In-Use permission, waiting up to a minute for the answer.
    @discardableResult
    public func requestWhenInUse() async -> LocationAuthorization {
        await requestWhenInUse(timeout: .seconds(60))
    }

    /// One fix within 100 m, waiting up to 15 seconds.
    public func currentLocation(
        desiredAccuracy: CLLocationAccuracy = kCLLocationAccuracyHundredMeters,
        timeout: Duration = .seconds(15)
    ) async throws(LocationError) -> CLLocation {
        try await currentLocation(desiredAccuracy: desiredAccuracy, timeout: timeout)
    }

    /// Continuous fixes with ``LocationUpdateConfiguration/standard``.
    public func updates() -> AsyncStream<LocationEvent> {
        updates(configuration: .standard)
    }
}
