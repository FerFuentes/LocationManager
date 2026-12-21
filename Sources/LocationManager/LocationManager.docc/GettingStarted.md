# Getting started

Ask for permission at first use, read one fix, then stream a workout's route.

## Add the package

```swift
.package(url: "https://github.com/FerFuentes/LocationManager", from: "2.0.0")
```

Add `NSLocationWhenInUseUsageDescription` to the app's Info.plist. For updates in the background on iOS, also declare
the `location` background mode; on watchOS an active workout session is enough.

## Ask just in time

Creating a ``LocationManager`` never prompts. Ask when the person does the thing that needs location:

```swift
let location = LocationManager()

func findNearbyStore() async {
    guard await location.requestWhenInUse().isAuthorized else { return showLocationOff() }
    let here = try? await location.currentLocation(desiredAccuracy: 100, timeout: .seconds(15))
}
```

``LocationProviding/requestWhenInUse(timeout:)`` returns at once when the person already answered, and gives up after
the timeout when Location Services are off and no answer can come.

## One fix

``LocationProviding/currentLocation(desiredAccuracy:timeout:)`` returns the first recent fix within the accuracy goal,
or the best fix seen when the timeout passes. It throws a ``LocationError``: `.denied`, `.notDetermined`, `.timeout`,
`.cancelled` and so on.

## A workout's route

```swift
let task = Task {
    for await event in location.updates(configuration: .workout) {
        switch event {
        case .locations(let fixes):
            try? await liveWorkout.addRouteLocations(fixes)
        case .authorizationDenied:
            showRunWithoutRoute()
        case .failed:
            break
        }
    }
}
task.cancel()
```

``LocationUpdateConfiguration/workout`` uses the fitness activity type, best accuracy, no distance filter, drops fixes
worse than 50 m and keeps updates alive in the background with a `CLBackgroundActivitySession`. Cancelling the task
stops the GPS.

## Test with a fake

Depend on ``LocationProviding`` and pass a fake in tests:

```swift
final class FakeLocation: LocationProviding {
    func authorization() async -> LocationAuthorization { .whenInUse }
    func requestWhenInUse(timeout: Duration) async -> LocationAuthorization { .whenInUse }
    func currentLocation(desiredAccuracy: CLLocationAccuracy, timeout: Duration) async throws(LocationError) -> CLLocation {
        CLLocation(latitude: 19.43, longitude: -99.13)
    }
    func updates(configuration: LocationUpdateConfiguration) -> AsyncStream<LocationEvent> {
        AsyncStream { $0.finish() }
    }
}
```

## Geofencing

On iOS, ``GeofenceMonitor`` watches places and beacons with `CLMonitor`:

```swift
let geofences = GeofenceMonitor()
_ = await location.requestAlways()
await geofences.replaceMonitoring(with: [.circle("gym", center: gym, radius: 150)])
for await event in await geofences.transitions() {
    print(event.identifier, event.transitionType)
}
```
