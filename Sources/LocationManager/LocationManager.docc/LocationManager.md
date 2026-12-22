# ``LocationManager``

Location for SwiftUI apps on iOS and watchOS, with Swift concurrency: permission asked just in time, one-shot fixes,
continuous workout-grade updates, hiking (altitude and GPX routes) and geofencing.

## Overview

``LocationManager`` wraps `CLLocationManager` behind ``LocationProviding``, so app code awaits a fix or iterates an
`AsyncStream` and tests swap in a fake. Nothing prompts until the app calls
``LocationProviding/requestWhenInUse(timeout:)`` at the moment location is first needed.

## Topics

### Essentials

- <doc:GettingStarted>
- ``LocationManager``
- ``LocationProviding``

### Permission

- ``LocationAuthorization``

### Reading location

- ``LocationUpdateConfiguration``
- ``LocationEvent``
- ``LocationError``

### Hiking

- <doc:RecordingAHike>
- <doc:FollowingAGPXRoute>
- ``AltitudeTracker``
- ``AltitudeProviding``
- ``AltitudeReading``
- ``AltimeterSource``
- ``AltimeterSample``
- ``CoreMotionAltimeter``
- ``ElevationTally``
- ``GPXDocument``
- ``GPXPoint``
- ``GPXRoute``
- ``GPXTrack``
- ``GPXError``
- ``RoutePath``
- ``BackToStart``

### Geofencing

- ``GeofenceMonitor``
- ``GeofenceMonitoring``
- ``Geofence``
- ``TransitionEvent``
- ``TransitionType``
- ``PresenceType``
