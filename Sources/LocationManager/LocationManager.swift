import CoreLocation
import os

/// The device's location through Core Location: permission asked just in time, one-shot fixes and continuous
/// updates as `AsyncStream`s.
///
/// Creating one never prompts and never starts the GPS. Each ``currentLocation(desiredAccuracy:timeout:)`` call and
/// each ``updates(configuration:)`` stream drives its own `CLLocationManager`, so they can overlap freely.
@MainActor
public final class LocationManager: LocationProviding {
    private let makeHardware: @MainActor @Sendable () -> any LocationHardware
    private lazy var statusHardware = makeHardware()
    private lazy var statusDelegate = LocationDelegate()
    private var waiters: [CheckedContinuation<LocationAuthorization, Never>] = []
    private var answerTimer: Task<Void, Never>?

    /// A manager backed by Core Location. Safe to create from any context.
    public nonisolated convenience init() {
        self.init(makeHardware: { CLLocationManager() })
    }

    nonisolated init(makeHardware: @escaping @MainActor @Sendable () -> any LocationHardware) {
        self.makeHardware = makeHardware
    }

    /// Where the permission stands now, without asking.
    public var authorizationStatus: LocationAuthorization {
        LocationAuthorization(statusHardware.authorizationStatus)
    }

    public func authorization() -> LocationAuthorization {
        authorizationStatus
    }

    @discardableResult
    public func requestWhenInUse(timeout: Duration) async -> LocationAuthorization {
        await requestAuthorization(timeout: timeout, always: false)
    }

    /// Asks for Always permission, from never asked or from When-In-Use, and returns the answer. Geofencing on iOS
    /// needs it. When the person keeps When-In-Use the system may not answer at all, so the wait ends at `timeout`.
    @discardableResult
    public func requestAlways(timeout: Duration = .seconds(60)) async -> LocationAuthorization {
        await requestAuthorization(timeout: timeout, always: true)
    }

    public func currentLocation(
        desiredAccuracy: CLLocationAccuracy,
        timeout: Duration
    ) async throws(LocationError) -> CLLocation {
        let request = OneShotRequest(hardware: makeHardware(), desiredAccuracy: desiredAccuracy)
        return try await request.run(timeout: timeout).get()
    }

    public nonisolated func updates(configuration: LocationUpdateConfiguration) -> AsyncStream<LocationEvent> {
        let (stream, continuation) = AsyncStream<LocationEvent>.makeStream(bufferingPolicy: .bufferingNewest(100))
        let starter = Task { @MainActor in
            let session = UpdatesSession(hardware: makeHardware(), configuration: configuration, continuation: continuation)
            session.start()
            return session
        }
        continuation.onTermination = { _ in
            Task { @MainActor in await starter.value.stop() }
        }
        return stream
    }

    private func requestAuthorization(timeout: Duration, always: Bool) async -> LocationAuthorization {
        let current = authorizationStatus
        guard current == .notDetermined || (always && current == .whenInUse) else { return current }
        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
            guard waiters.count == 1 else { return }
            Logger.location.info("Requesting \(always ? "Always" : "When-In-Use", privacy: .public) location permission")
            statusDelegate.onAuthorization = { [weak self] status in
                guard status != .notDetermined, LocationAuthorization(status) != current else { return }
                self?.answer()
            }
            statusHardware.delegate = statusDelegate
            if always {
                statusHardware.requestAlwaysAuthorization()
            } else {
                statusHardware.requestWhenInUseAuthorization()
            }
            answerTimer = Task { [weak self] in
                try? await Task.sleep(for: timeout)
                guard !Task.isCancelled else { return }
                self?.answer()
            }
        }
    }

    func answer() {
        answerTimer?.cancel()
        answerTimer = nil
        let status = authorizationStatus
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume(returning: status) }
    }
}
