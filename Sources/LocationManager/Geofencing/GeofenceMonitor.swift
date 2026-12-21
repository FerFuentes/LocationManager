#if os(iOS) || os(macOS)
import CoreLocation
import os

/// Watches geofences. ``GeofenceMonitor`` is the real one; tests pass a fake that conforms.
public protocol GeofenceMonitoring: Sendable {
    /// Starts watching `geofences`, replacing any already watched with the same identifier.
    func startMonitoring(_ geofences: [Geofence]) async
    /// Stops watching the geofences with these identifiers.
    func stopMonitoring(identifiers: [String]) async
    /// Watches exactly `geofences`: stops the ones not listed and starts the new ones.
    func replaceMonitoring(with geofences: [Geofence]) async
    /// The identifiers being watched, including ones kept from earlier launches.
    func monitoredIdentifiers() async -> [String]
    /// Arrivals and departures. Only the latest stream receives events; asking again ends the previous one.
    func transitions() async -> AsyncStream<TransitionEvent>
}

/// Geofencing on `CLMonitor`, which keeps its geofences across launches under its name.
///
/// On iOS it needs Always permission for events in the background; ask for it with
/// ``LocationManager/requestAlways(timeout:)`` when the person turns the feature on. Geofencing is not available on
/// watchOS.
public actor GeofenceMonitor: GeofenceMonitoring {
    private let name: String
    private var monitor: CLMonitor?
    private var listener: Task<Void, Never>?

    /// A monitor whose geofences persist under `name`. Two monitors must not share a name.
    public init(name: String = "LocationManager.geofences") {
        self.name = name
    }

    public func startMonitoring(_ geofences: [Geofence]) async {
        let monitor = await resolvedMonitor()
        for geofence in geofences {
            guard let condition = Self.condition(for: geofence) else {
                Logger.geofencing.error("Skipping unsupported geofence \(geofence.identifier, privacy: .public)")
                continue
            }
            await monitor.add(condition, identifier: geofence.identifier)
            Logger.geofencing.info("Watching \(geofence.identifier, privacy: .public)")
        }
    }

    public func stopMonitoring(identifiers: [String]) async {
        let monitor = await resolvedMonitor()
        for identifier in identifiers {
            await monitor.remove(identifier)
            Logger.geofencing.info("Stopped watching \(identifier, privacy: .public)")
        }
    }

    public func replaceMonitoring(with geofences: [Geofence]) async {
        let change = Self.plan(current: await monitoredIdentifiers(), wanted: geofences)
        await stopMonitoring(identifiers: change.stop)
        await startMonitoring(change.start)
    }

    public func monitoredIdentifiers() async -> [String] {
        await resolvedMonitor().identifiers
    }

    public func transitions() async -> AsyncStream<TransitionEvent> {
        let monitor = await resolvedMonitor()
        listener?.cancel()
        let (stream, continuation) = AsyncStream<TransitionEvent>.makeStream()
        listener = Task {
            do {
                for try await event in await monitor.events {
                    guard let transition = TransitionType(event.state) else { continue }
                    let record = await monitor.record(for: event.identifier)
                    let presence: PresenceType = record.map { Self.presenceType(of: $0.condition) } ?? .geofencing
                    continuation.yield(TransitionEvent(
                        identifier: event.identifier,
                        transitionType: transition,
                        presenceType: presence,
                        date: event.date
                    ))
                }
            } catch {
                Logger.geofencing.error("Geofence events ended: \(error.localizedDescription, privacy: .public)")
            }
            continuation.finish()
        }
        continuation.onTermination = { [weak self] _ in
            Task { await self?.cancelListener() }
        }
        return stream
    }

    private func cancelListener() {
        listener?.cancel()
        listener = nil
    }

    private func resolvedMonitor() async -> CLMonitor {
        if let monitor { return monitor }
        let created = await CLMonitor(name)
        monitor = created
        return created
    }

    /// What to stop and start so that exactly `wanted` is watched.
    static func plan(current: [String], wanted: [Geofence]) -> (stop: [String], start: [Geofence]) {
        let wantedIDs = Set(wanted.map(\.identifier))
        let currentIDs = Set(current)
        return (current.filter { !wantedIDs.contains($0) }, wanted.filter { !currentIDs.contains($0.identifier) })
    }

    /// The `CLMonitor` condition for a geofence, or `nil` when the platform cannot watch it.
    static func condition(for geofence: Geofence) -> (any CLCondition)? {
        switch geofence.area {
        case let .circle(latitude, longitude, radius):
            return CLMonitor.CircularGeographicCondition(
                center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                radius: radius
            )
        case let .beacon(uuid, major, minor):
            #if targetEnvironment(macCatalyst)
            return nil
            #else
            switch (major, minor) {
            case let (major?, minor?): return CLMonitor.BeaconIdentityCondition(uuid: uuid, major: major, minor: minor)
            case let (major?, nil): return CLMonitor.BeaconIdentityCondition(uuid: uuid, major: major)
            default: return CLMonitor.BeaconIdentityCondition(uuid: uuid)
            }
            #endif
        }
    }

    static func presenceType(of condition: any CLCondition) -> PresenceType {
        #if targetEnvironment(macCatalyst)
        return .geofencing
        #else
        return condition is CLMonitor.BeaconIdentityCondition ? .beacon : .geofencing
        #endif
    }
}

extension TransitionType {
    /// The transition a `CLMonitor` state means: satisfied is an arrival, unsatisfied a departure, anything else none.
    init?(_ state: CLMonitor.Event.State) {
        switch state {
        case .satisfied: self = .entry
        case .unsatisfied: self = .exit
        default: return nil
        }
    }
}
#endif
