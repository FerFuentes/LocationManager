import CoreLocation
import os

/// Continuous updates for one stream: follows the permission, filters fixes and stops the GPS when the stream ends.
@MainActor
final class UpdatesSession {
    private enum State { case idle, running, denied }

    private let hardware: any LocationHardware
    private let delegate = LocationDelegate()
    private let configuration: LocationUpdateConfiguration
    private let continuation: AsyncStream<LocationEvent>.Continuation
    private var state = State.idle
    private var endBackgroundActivity: (@MainActor () -> Void)?

    init(
        hardware: any LocationHardware,
        configuration: LocationUpdateConfiguration,
        continuation: AsyncStream<LocationEvent>.Continuation
    ) {
        self.hardware = hardware
        self.configuration = configuration
        self.continuation = continuation
    }

    var isRunning: Bool { state == .running }

    func start() {
        delegate.onAuthorization = { [weak self] in self?.authorizationChanged($0) }
        delegate.onLocations = { [weak self] in self?.receive($0) }
        delegate.onError = { [weak self] in self?.fail($0) }
        hardware.apply(configuration)
        hardware.delegate = delegate
        authorizationChanged(hardware.authorizationStatus)
    }

    func stop() {
        hardware.stopUpdatingLocation()
        hardware.delegate = nil
        endBackgroundActivity?()
        endBackgroundActivity = nil
        state = .idle
    }

    func authorizationChanged(_ status: CLAuthorizationStatus) {
        switch LocationAuthorization(status) {
        case .whenInUse, .always:
            guard state != .running else { return }
            state = .running
            hardware.startUpdatingLocation()
            if configuration.allowsBackgroundUpdates, endBackgroundActivity == nil {
                endBackgroundActivity = hardware.beginBackgroundActivity()
            }
        case .denied, .restricted:
            guard state != .denied else { return }
            if state == .running { hardware.stopUpdatingLocation() }
            state = .denied
            continuation.yield(.authorizationDenied)
        case .notDetermined:
            break
        }
    }

    func receive(_ locations: [CLLocation]) {
        let kept = configuration.maximumHorizontalAccuracy.map { locations.accurate(within: $0) }
            ?? locations.filter(\.hasValidCoordinate)
        guard !kept.isEmpty else { return }
        continuation.yield(.locations(kept))
    }

    func fail(_ error: any Error) {
        let mapped = LocationError(error)
        Logger.location.debug("Location updates error: \(String(describing: mapped), privacy: .public)")
        switch mapped {
        case .locationUnknown: return
        case .denied: authorizationChanged(.denied)
        default: continuation.yield(.failed(mapped))
        }
    }
}
