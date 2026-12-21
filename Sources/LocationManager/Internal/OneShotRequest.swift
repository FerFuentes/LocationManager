import CoreLocation
import os

/// One fix: runs the GPS until a recent fix meets the accuracy goal or the timeout passes, then stops it.
@MainActor
final class OneShotRequest {
    /// How old a fix may be and still end the request early; Core Location often delivers a cached fix first.
    static let freshness: TimeInterval = 60

    private let hardware: any LocationHardware
    private let delegate = LocationDelegate()
    private let goal: CLLocationAccuracy
    private var best: CLLocation?
    private var continuation: CheckedContinuation<Result<CLLocation, LocationError>, Never>?
    private var timer: Task<Void, Never>?

    init(hardware: any LocationHardware, desiredAccuracy: CLLocationAccuracy) {
        self.hardware = hardware
        self.goal = desiredAccuracy
    }

    func run(timeout: Duration) async -> Result<CLLocation, LocationError> {
        if let denial = LocationError(LocationAuthorization(hardware.authorizationStatus)) {
            return .failure(denial)
        }
        if Task.isCancelled { return .failure(.cancelled) }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                self.continuation = continuation
                delegate.onLocations = { [weak self] in self?.receive($0) }
                delegate.onError = { [weak self] in self?.fail($0) }
                delegate.onAuthorization = { [weak self] in self?.authorizationChanged($0) }
                hardware.delegate = delegate
                hardware.desiredAccuracy = goal
                hardware.startUpdatingLocation()
                timer = Task { [weak self] in
                    try? await Task.sleep(for: timeout)
                    guard !Task.isCancelled else { return }
                    self?.timedOut()
                }
            }
        } onCancel: {
            Task { @MainActor in self.finish(.failure(.cancelled)) }
        }
    }

    func receive(_ locations: [CLLocation]) {
        guard let candidate = locations.mostAccurate() else { return }
        if best.map({ candidate.horizontalAccuracy <= $0.horizontalAccuracy }) ?? true {
            best = candidate
        }
        if candidate.isAccurate(within: goal), candidate.isFresh(maximumAge: Self.freshness) {
            finish(.success(candidate))
        }
    }

    func fail(_ error: any Error) {
        let mapped = LocationError(error)
        Logger.location.debug("One-shot fix error: \(String(describing: mapped), privacy: .public)")
        guard mapped != .locationUnknown else { return }
        finish(.failure(mapped))
    }

    func authorizationChanged(_ status: CLAuthorizationStatus) {
        if let denial = LocationError(LocationAuthorization(status)), denial != .notDetermined {
            finish(.failure(denial))
        }
    }

    func timedOut() {
        finish(best.map { .success($0) } ?? .failure(.timeout))
    }

    private func finish(_ result: Result<CLLocation, LocationError>) {
        guard let continuation else { return }
        self.continuation = nil
        timer?.cancel()
        hardware.stopUpdatingLocation()
        hardware.delegate = nil
        continuation.resume(returning: result)
    }
}
