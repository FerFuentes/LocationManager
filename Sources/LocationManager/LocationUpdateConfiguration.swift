import CoreLocation

/// How ``LocationProviding/updates(configuration:)`` drives the GPS.
public struct LocationUpdateConfiguration: Sendable, Equatable {
    /// What the device is doing, which tunes Core Location's filtering.
    public var activityType: CLActivityType
    /// The accuracy Core Location should aim for, such as `kCLLocationAccuracyBest`.
    public var desiredAccuracy: CLLocationAccuracy
    /// How far the device must move, in metres, before another fix is delivered. `kCLDistanceFilterNone` delivers all.
    public var distanceFilter: CLLocationDistance
    /// Fixes less accurate than this many metres are dropped before they reach the stream; `nil` keeps every fix
    /// with a valid accuracy.
    public var maximumHorizontalAccuracy: CLLocationAccuracy?
    /// Keeps updates flowing while the app is in the background: turns off automatic pausing on iOS and, when the app
    /// declares the `location` background mode (`UIBackgroundModes`), sets `allowsBackgroundLocationUpdates`, shows
    /// the background indicator on iOS and holds a `CLBackgroundActivitySession` for the stream's lifetime.
    ///
    /// Without that mode the background part is skipped and logged instead of crashing. On watchOS an active
    /// `HKWorkoutSession` (the `workout-processing` mode) keeps updates flowing without it.
    public var allowsBackgroundUpdates: Bool

    /// A configuration; the defaults read the best fix with no filtering and no background updates.
    public init(
        activityType: CLActivityType = .other,
        desiredAccuracy: CLLocationAccuracy = kCLLocationAccuracyBest,
        distanceFilter: CLLocationDistance = kCLDistanceFilterNone,
        maximumHorizontalAccuracy: CLLocationAccuracy? = nil,
        allowsBackgroundUpdates: Bool = false
    ) {
        self.activityType = activityType
        self.desiredAccuracy = desiredAccuracy
        self.distanceFilter = distanceFilter
        self.maximumHorizontalAccuracy = maximumHorizontalAccuracy
        self.allowsBackgroundUpdates = allowsBackgroundUpdates
    }

    /// Foreground updates at the best accuracy.
    public static let standard = LocationUpdateConfiguration()

    /// An outdoor workout: fitness activity, best accuracy, every fix, fixes worse than 50 m dropped, and updates kept
    /// alive in the background during the workout session.
    public static let workout = LocationUpdateConfiguration(
        activityType: .fitness,
        maximumHorizontalAccuracy: 50,
        allowsBackgroundUpdates: true
    )
}
