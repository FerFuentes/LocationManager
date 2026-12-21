import CoreLocation

extension CLLocation {
    /// Whether Core Location gave this fix a horizontal accuracy; a negative value means the coordinate is invalid.
    public var hasValidCoordinate: Bool { horizontalAccuracy >= 0 }

    /// Whether the fix is valid and no more than `meters` off.
    public func isAccurate(within meters: CLLocationAccuracy) -> Bool {
        hasValidCoordinate && horizontalAccuracy <= meters
    }

    /// Whether the fix was taken no more than `maximumAge` seconds before `now`.
    public func isFresh(maximumAge: TimeInterval, now: Date = .now) -> Bool {
        now.timeIntervalSince(timestamp) <= maximumAge
    }
}

extension Sequence where Element == CLLocation {
    /// The valid fixes no more than `meters` off, in their original order.
    public func accurate(within meters: CLLocationAccuracy) -> [CLLocation] {
        filter { $0.isAccurate(within: meters) }
    }

    /// The fix with the smallest valid horizontal accuracy, or `nil` when none is valid.
    public func mostAccurate() -> CLLocation? {
        filter(\.hasValidCoordinate).min { $0.horizontalAccuracy < $1.horizontalAccuracy }
    }
}
