import Foundation

/// Metres climbed and descended over a series of altitudes, counted with hysteresis: a change counts only once the
/// altitude has moved ``hysteresis`` metres away from the last counted level, so the few metres a barometer or GPS
/// wanders while standing still never add up to a climb.
public struct ElevationTally: Sendable, Equatable {
    /// Metres climbed so far.
    public private(set) var ascent: Double = 0
    /// Metres descended so far.
    public private(set) var descent: Double = 0
    /// How far, in metres, the altitude must move from the last counted level before the change counts.
    public let hysteresis: Double
    /// The level the next change is measured from; `nil` until the first reading.
    public private(set) var referenceAltitude: Double?

    /// Nothing climbed yet.
    /// - Parameter hysteresis: Metres the altitude must move before a change counts; 3 m ignores barometric noise.
    public init(hysteresis: Double = 3) {
        self.hysteresis = max(0, hysteresis)
    }

    /// Counts a whole series of altitudes, oldest first.
    public init(altitudes: some Sequence<Double>, hysteresis: Double = 3) {
        self.init(hysteresis: hysteresis)
        for altitude in altitudes { record(altitude) }
    }

    /// Adds the next altitude, in metres. Values that are not finite are ignored.
    public mutating func record(_ altitude: Double) {
        guard altitude.isFinite else { return }
        guard let reference = referenceAltitude else {
            referenceAltitude = altitude
            return
        }
        let change = altitude - reference
        guard change != 0, abs(change) >= hysteresis else { return }
        if change > 0 {
            ascent += change
        } else {
            descent -= change
        }
        referenceAltitude = altitude
    }
}
