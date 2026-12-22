# Following a GPX route

Load a planned route from a GPX file, show its length and climb, and warn when the hiker strays from it.

## Overview

``GPXDocument`` reads GPX 1.1 with Foundation's `XMLParser`: waypoints, routes, tracks with their segments, and each
point's elevation and time. ``RoutePath`` turns its points into answers a trail screen needs.

## Load the file

```swift
let gpx = try GPXDocument(data: Data(contentsOf: fileURL))
let route = RoutePath(gpx)
```

``GPXDocument/path`` is what ``RoutePath/init(_:)`` follows: every track's points when the file has tracks, the
route points otherwise. Waypoints stay in ``GPXDocument/waypoints`` for the app to pin on its map. A file that is not
well-formed, has no `gpx` root, or has a point without a valid latitude and longitude throws a ``GPXError``.

## Show what lies ahead

```swift
let length = route.distance                 // metres along the route
let climb = route.elevation()               // ElevationTally with a 3 m hysteresis
summary.text = "\(Int(length / 1000)) km, +\(Int(climb.ascent)) m"
```

## Check the hiker is on route

``RoutePath/distance(from:)`` measures to the nearest place on the line, between points as well as at them.
``RoutePath/isOffRoute(_:threshold:)`` compares it against a threshold, 50 m by default to allow for GPS error under
trees:

```swift
for await event in location.updates(configuration: .hiking) {
    guard case .locations(let fixes) = event, let here = fixes.last else { continue }
    if route.isOffRoute(here.coordinate, threshold: 60) { warnOffRoute() }
}
```

A single fix can be off by tens of metres; requiring a few consecutive off-route fixes before warning avoids false
alarms.
