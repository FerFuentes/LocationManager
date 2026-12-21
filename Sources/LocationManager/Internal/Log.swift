import os

extension Logger {
    static let location = Logger(subsystem: "LocationManager", category: "location")
    static let geofencing = Logger(subsystem: "LocationManager", category: "geofencing")
}
