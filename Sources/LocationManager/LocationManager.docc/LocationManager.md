# ``LocationManager``

Location for SwiftUI apps on iOS and watchOS, with Swift concurrency: permission asked just in time, one-shot fixes,
continuous workout-grade updates and geofencing.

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

### Geofencing

- ``GeofenceMonitor``
- ``GeofenceMonitoring``
- ``Geofence``
- ``TransitionEvent``
- ``TransitionType``
- ``PresenceType``
