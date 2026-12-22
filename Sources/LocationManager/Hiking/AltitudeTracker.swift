import Foundation
#if os(iOS) || os(watchOS)
import CoreMotion
#endif

/// One altitude update during a hike, with the climb and descent so far.
public struct AltitudeReading: Sendable, Equatable {
    /// Metres above sea level when ``isAbsolute``; otherwise metres above or below where tracking started.
    public let altitude: Double
    /// The altimeter's estimated uncertainty in metres (one standard deviation); `nil` for relative readings, which
    /// carry none.
    public let accuracy: Double?
    /// Whether ``altitude`` is above sea level (`CMAltimeter` absolute altitude) rather than relative to the start.
    public let isAbsolute: Bool
    /// Metres climbed since tracking started, counted with the tracker's hysteresis.
    public let ascent: Double
    /// Metres descended since tracking started, counted with the tracker's hysteresis.
    public let descent: Double
    /// When the reading arrived.
    public let timestamp: Date

    /// A reading; trackers make these, tests and previews may too.
    public init(altitude: Double, accuracy: Double?, isAbsolute: Bool, ascent: Double, descent: Double, timestamp: Date) {
        self.altitude = altitude
        self.accuracy = accuracy
        self.isAbsolute = isAbsolute
        self.ascent = ascent
        self.descent = descent
        self.timestamp = timestamp
    }
}

/// Altitude while hiking. ``AltitudeTracker`` is the real one; tests and previews pass a fake that conforms.
public protocol AltitudeProviding: Sendable {
    /// Altitude readings until the consumer stops iterating or its task is cancelled. The stream finishes at once on
    /// a device without an altimeter.
    func readings() -> AsyncStream<AltitudeReading>
}

/// A raw altimeter sample, before ascent and descent are counted.
public enum AltimeterSample: Sendable, Equatable {
    /// Metres above sea level, with the estimated uncertainty in metres.
    case absolute(altitude: Double, accuracy: Double)
    /// Metres above or below where the updates started.
    case relative(meters: Double)
}

/// Where ``AltitudeTracker`` gets its samples: ``CoreMotionAltimeter`` on a device, a fake in tests.
public protocol AltimeterSource: Sendable {
    /// Samples from the moment the stream is iterated until it is cancelled; finishes when no altimeter is available.
    func samples() -> AsyncStream<AltimeterSample>
}

/// Altitude for a hike from the barometric altimeter: ``AltitudeReading``s with the current altitude, its accuracy,
/// and the climb and descent so far, counted with hysteresis so barometric noise does not add up to a climb.
///
/// Reading the altimeter needs `NSMotionUsageDescription` in the app's Info.plist; the system asks for Motion & Fitness
/// access the first time a stream starts, so start one only when the hike starts.
public struct AltitudeTracker: AltitudeProviding {
    /// Metres the altitude must move before a change counts toward ascent or descent.
    public let hysteresis: Double
    private let source: any AltimeterSource

    /// A tracker on the device's altimeter.
    /// - Parameter hysteresis: Metres the altitude must move before a change counts; 3 m by default.
    public init(hysteresis: Double = 3) {
        self.init(source: CoreMotionAltimeter(), hysteresis: hysteresis)
    }

    /// A tracker on any source of samples, such as a fake in tests.
    public init(source: any AltimeterSource, hysteresis: Double = 3) {
        self.source = source
        self.hysteresis = hysteresis
    }

    /// Readings until the consumer stops iterating; each new stream counts ascent and descent from zero.
    public func readings() -> AsyncStream<AltitudeReading> {
        let samples = source.samples()
        let hysteresis = hysteresis
        return AsyncStream { continuation in
            let task = Task {
                var tally = ElevationTally(hysteresis: hysteresis)
                for await sample in samples {
                    let (altitude, accuracy, isAbsolute): (Double, Double?, Bool) = switch sample {
                    case let .absolute(altitude, accuracy): (altitude, accuracy, true)
                    case let .relative(meters): (meters, nil, false)
                    }
                    tally.record(altitude)
                    continuation.yield(AltitudeReading(
                        altitude: altitude, accuracy: accuracy, isAbsolute: isAbsolute,
                        ascent: tally.ascent, descent: tally.descent, timestamp: Date()
                    ))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// `CMAltimeter` as an ``AltimeterSource``: absolute altitude where the device reports it (iPhone 12 and Apple
/// Watch Series 6 or SE and later), relative altitude otherwise. On a platform without an altimeter, such as macOS,
/// the stream finishes at once.
public struct CoreMotionAltimeter: AltimeterSource {
    /// The device's altimeter.
    public init() {}

    /// Samples until the stream is cancelled; an altimeter error finishes it.
    public func samples() -> AsyncStream<AltimeterSample> {
        AsyncStream { continuation in
            #if os(iOS) || os(watchOS)
            let altimeter = AltimeterBox()
            let queue = OperationQueue()
            queue.name = "LocationManager.altimeter"
            queue.maxConcurrentOperationCount = 1
            if CMAltimeter.isAbsoluteAltitudeAvailable() {
                altimeter.value.startAbsoluteAltitudeUpdates(to: queue) { data, error in
                    guard let data, error == nil else { return continuation.finish() }
                    continuation.yield(.absolute(altitude: data.altitude, accuracy: data.accuracy))
                }
            } else if CMAltimeter.isRelativeAltitudeAvailable() {
                altimeter.value.startRelativeAltitudeUpdates(to: queue) { data, error in
                    guard let data, error == nil else { return continuation.finish() }
                    continuation.yield(.relative(meters: data.relativeAltitude.doubleValue))
                }
            } else {
                continuation.finish()
                return
            }
            continuation.onTermination = { _ in altimeter.stop() }
            #else
            continuation.finish()
            #endif
        }
    }
}

#if os(iOS) || os(watchOS)
/// Holds the `CMAltimeter` so the stream's termination handler can stop it. `CMAltimeter`'s start and stop methods
/// are safe to call from any thread.
private final class AltimeterBox: @unchecked Sendable {
    let value = CMAltimeter()

    func stop() {
        value.stopAbsoluteAltitudeUpdates()
        value.stopRelativeAltitudeUpdates()
    }
}
#endif
