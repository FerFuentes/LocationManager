# Changelog

All notable changes follow [Semantic Versioning](https://semver.org).

## 2.0.0

Rewritten for Swift 6 strict concurrency and async/await. **Breaking.**

### Added
- `LocationProviding` protocol and `LocationManager` implementation.
- `requestWhenInUse(timeout:)` and `requestAlways(timeout:)` return the final permission; nothing prompts on init.
- `currentLocation(desiredAccuracy:timeout:)`: one fix with an accuracy goal and a timeout, cancellable.
- `updates(configuration:)`: an `AsyncStream<LocationEvent>` with activity type, desired accuracy, distance filter,
  accuracy limit and background updates (`CLBackgroundActivitySession` on iOS and watchOS); `.workout` preset.
- Accuracy helpers on `CLLocation` and `[CLLocation]`.
- `GeofenceMonitor` on `CLMonitor`, with `Geofence`, `TransitionEvent` and an `AsyncStream` of transitions.
- Typed `LocationError`, `os.Logger` categories `location` and `geofencing`.
- Tests, DocC catalog, CI, MIT license.

### Changed
- Minimum platforms: iOS 17 and watchOS 10 (were iOS 16 and watchOS 9); macOS 14 added.

### Removed
- `LocationActivity`, `LocationPermission`, `GeofencingActivity` and their Combine publishers.
- `GeoCoord`, `PermissionStatus`, `PresenceAction`, `LogLevel`, `SharedLocationManager.Location.Error`.
- Logging to stdout with `print`.

### Migrating from 1.x

| 1.x | 2.0 |
|---|---|
| `requestAlwaysAuthorization()` | `await manager.requestWhenInUse()` at first use, or `await manager.requestAlways()` for geofencing |
| `isLocationPermissionGranted` | `manager.authorizationStatus.isAuthorized` |
| `permissionStatus` publisher | `await manager.authorization()`; `.authorizationDenied` events in `updates` |
| `requestLocation()` + `location` publisher | `try await manager.currentLocation()` or `for await event in manager.updates()` |
| `GeoCoord` | `CLLocation` |
| `PermissionStatus` | `LocationAuthorization` (`.unavailable` split into `.denied` and `.restricted`) |
| `monitoring(for: regions, action: .start)` | `await GeofenceMonitor().replaceMonitoring(with: geofences)` |
| `monitoring(for: [], action: .stop)` | `await monitor.replaceMonitoring(with: [])` |
| `transitionEvent` publisher | `for await event in await monitor.transitions()` |
| `TransitionEvent.timeStamp` / `.geoCoord` | `TransitionEvent.date`; read a fix with `currentLocation()` if needed |
| `enableLogging(_:)` | Filter the `LocationManager` subsystem in Console |

`CLRegion` values map to `Geofence.circle(_:center:radius:)` and `Geofence.beacon(_:uuid:major:minor:)`.
