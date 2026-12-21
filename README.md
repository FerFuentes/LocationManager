# LocationManager

Location for iOS and watchOS with Swift concurrency: just-in-time permission, one-shot fixes with a timeout and an
accuracy goal, continuous workout-grade updates as an `AsyncStream`, accuracy filtering and `CLMonitor` geofencing.
Swift 6 strict concurrency, protocol-based for test fakes, typed errors, `os.Logger` instead of `print`.

**Platforms:** iOS 17, watchOS 10, macOS 14. Geofencing is iOS and macOS only (Core Location has no region monitoring
on watchOS).

## Install

```swift
.package(url: "https://github.com/FerFuentes/LocationManager", from: "2.0.0")
```

## Use

```swift
import LocationManager

let location = LocationManager()                 // never prompts

let status = await location.requestWhenInUse()   // ask at first use; returns the final answer
let here = try await location.currentLocation(desiredAccuracy: 100, timeout: .seconds(15))

for await event in location.updates(configuration: .workout) {
    if case .locations(let fixes) = event { try? await liveWorkout.addRouteLocations(fixes) }
}
```

| Type | Role |
|---|---|
| `LocationProviding` | The protocol app code depends on; fake it in tests |
| `LocationManager` | Core Location implementation; each call or stream runs its own `CLLocationManager` |
| `LocationUpdateConfiguration` | Activity type, accuracy, distance filter, accuracy limit, background flag; `.workout` preset |
| `LocationEvent` | `.locations`, `.authorizationDenied`, `.failed` |
| `LocationError` | Typed failures mapped from `CLError` |
| `GeofenceMonitor` | `CLMonitor` geofences and beacons, transitions as an `AsyncStream` |

Background updates (`allowsBackgroundUpdates`, on in `.workout`) use the `location` background mode when the app
declares it; without it that part is skipped and logged rather than crashing. On watchOS an active workout session
keeps updates flowing either way.

Full documentation: build the DocC catalog with `swift package generate-documentation`, or open the package in Xcode
and choose Product > Build Documentation. Start with *Getting started*.

## Migrating from 1.x

2.0 replaces the Combine and shared-singleton API. See [CHANGELOG.md](CHANGELOG.md#migrating-from-1x).

## License

MIT. See [LICENSE](LICENSE).
