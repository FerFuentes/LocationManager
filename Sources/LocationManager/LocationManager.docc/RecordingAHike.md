# Recording a hike

Stream a hike's route for hours on end, track its climb on the barometer, and point the way back to the start.

## Overview

A hike differs from a run in three ways this package covers: it lasts long enough that battery matters, the climb
matters as much as the distance, and a hiker may need the way back. The workout itself, its heart rate and saving
it to Health belong to the app's workout layer (on Apple Watch, `HealthKitManager`'s `LiveWorkout`); this package
supplies the location and the altitude.

## Pick the location preset

``LocationUpdateConfiguration/hiking`` asks for the best fix, delivers one every 5 m, drops fixes worse than 50 m and
keeps updates alive in the background. For a hike planned to run past ``LocationUpdateConfiguration/longHikeThreshold``
(four hours), ``LocationUpdateConfiguration/hikingBatterySaver`` settles for ten-metre accuracy and a fix every 15 m.
``LocationUpdateConfiguration/hiking(expectedDuration:)`` picks between them:

```swift
let configuration = LocationUpdateConfiguration.hiking(expectedDuration: plannedDuration)
var recorded: [CLLocation] = []
for await event in location.updates(configuration: configuration) {
    guard case .locations(let fixes) = event else { continue }
    recorded += fixes
    try? await liveWorkout.addRouteLocations(fixes)
}
```

## Track the climb

``AltitudeTracker`` reads `CMAltimeter`: absolute altitude above sea level with its accuracy on devices that report
it, altitude relative to the start otherwise. Every ``AltitudeReading`` carries the ascent and descent so far,
counted by ``ElevationTally`` with a 3 m hysteresis so barometric noise never adds up to a climb.

```swift
let altitude: any AltitudeProviding = AltitudeTracker()
for await reading in altitude.readings() {
    model.altitude = reading.altitude
    model.ascent = reading.ascent
    model.descent = reading.descent
}
```

The app needs `NSMotionUsageDescription`; the system asks for Motion & Fitness access when the first stream starts,
so start it when the hike starts, not before. In tests, pass a fake ``AltimeterSource`` to
``AltitudeTracker/init(source:hysteresis:)``, or a fake ``AltitudeProviding`` to the code under test.

When the hike ends, hand the final ascent and descent to the workout so Health saves them.

## Find the way back

The track recorded so far is a ``RoutePath``. ``RoutePath/backToStart(from:)`` gives the distance back along it, the
straight-line distance and the bearing to the start:

```swift
let walked = RoutePath(locations: recorded)
if let way = walked.backToStart(from: here.coordinate) {
    model.backDistance = way.distanceAlongTrack
    model.arrowDegrees = way.bearing - heading
}
```
