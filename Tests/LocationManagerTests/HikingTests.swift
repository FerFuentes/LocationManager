import CoreLocation
import Foundation
import Testing
@testable import LocationManager

struct HikingConfigurationTests {
    @Test func hikingPresetTracksEveryFiveMetresInTheBackground() {
        let hiking = LocationUpdateConfiguration.hiking
        #expect(hiking.activityType == .fitness)
        #expect(hiking.desiredAccuracy == kCLLocationAccuracyBest)
        #expect(hiking.distanceFilter == 5)
        #expect(hiking.maximumHorizontalAccuracy == 50)
        #expect(hiking.allowsBackgroundUpdates)
    }

    @Test func batterySaverTradesDetailForBattery() {
        let saver = LocationUpdateConfiguration.hikingBatterySaver
        #expect(saver.activityType == .fitness)
        #expect(saver.desiredAccuracy == kCLLocationAccuracyNearestTenMeters)
        #expect(saver.distanceFilter > LocationUpdateConfiguration.hiking.distanceFilter)
        #expect(saver.allowsBackgroundUpdates)
    }

    @Test(arguments: [(1.0, false), (4.0, false), (4.5, true), (10.0, true)])
    func expectedDurationPicksThePreset(hours: Double, saver: Bool) {
        let configuration = LocationUpdateConfiguration.hiking(expectedDuration: .seconds(hours * 3600))
        #expect(configuration == (saver ? .hikingBatterySaver : .hiking))
    }
}

struct ElevationTallyTests {
    @Test func countsAFullClimbAndDescent() {
        let tally = ElevationTally(altitudes: [100, 104, 112, 120, 109, 100])
        #expect(tally.ascent == 20)
        #expect(tally.descent == 20)
    }

    @Test func ignoresNoiseUnderTheHysteresis() {
        let noisy = (0..<300).map { 1200 + ($0.isMultiple(of: 2) ? 1.45 : -1.45) }
        let tally = ElevationTally(altitudes: noisy)
        #expect(tally.ascent == 0)
        #expect(tally.descent == 0)
    }

    @Test func measuresFromTheLastCountedLevel() {
        var tally = ElevationTally(hysteresis: 3)
        for altitude in [50.0, 51, 52.9] { tally.record(altitude) }
        #expect(tally.ascent == 0)
        tally.record(53.5)
        #expect(tally.ascent == 3.5)
        #expect(tally.referenceAltitude == 53.5)
        tally.record(51)
        #expect(tally.descent == 0)
        tally.record(50.5)
        #expect(tally.descent == 3)
    }

    @Test func skipsValuesThatAreNotNumbersAndClampsHysteresis() {
        let tally = ElevationTally(altitudes: [0, .nan, 2, .infinity, 1], hysteresis: -1)
        #expect(tally.hysteresis == 0)
        #expect(tally.ascent == 2)
        #expect(tally.descent == 1)
    }
}

/// An altimeter that replays the samples it is given and counts how often it was started and stopped.
final class FakeAltimeter: AltimeterSource, @unchecked Sendable {
    private let lock = NSLock()
    private let replay: [AltimeterSample]
    private let finishes: Bool
    private var startCount = 0
    private var stopCount = 0

    init(_ replay: [AltimeterSample], finishes: Bool = true) {
        self.replay = replay
        self.finishes = finishes
    }

    var starts: Int { lock.withLock { startCount } }
    var stops: Int { lock.withLock { stopCount } }

    func samples() -> AsyncStream<AltimeterSample> {
        lock.withLock { startCount += 1 }
        return AsyncStream { continuation in
            for sample in replay { continuation.yield(sample) }
            if finishes { continuation.finish() }
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                lock.withLock { stopCount += 1 }
            }
        }
    }
}

/// An ``AltitudeProviding`` fake an app's view model test would use.
struct FakeAltitudeProvider: AltitudeProviding {
    let replay: [AltitudeReading]

    func readings() -> AsyncStream<AltitudeReading> {
        AsyncStream { continuation in
            for reading in replay { continuation.yield(reading) }
            continuation.finish()
        }
    }
}

struct AltitudeTrackerTests {
    @Test func absoluteReadingsCarryAccuracyAndTheClimbSoFar() async {
        let source = FakeAltimeter([
            .absolute(altitude: 2240, accuracy: 4),
            .absolute(altitude: 2241.5, accuracy: 4),
            .absolute(altitude: 2246, accuracy: 3.5),
            .absolute(altitude: 2239, accuracy: 3.5)
        ])
        var readings: [AltitudeReading] = []
        for await reading in AltitudeTracker(source: source).readings() { readings.append(reading) }
        #expect(readings.map(\.altitude) == [2240, 2241.5, 2246, 2239])
        #expect(readings.map(\.accuracy) == [4, 4, 3.5, 3.5])
        #expect(readings.allSatisfy { $0.isAbsolute })
        #expect(readings.map(\.ascent) == [0, 0, 6, 6])
        #expect(readings.map(\.descent) == [0, 0, 0, 7])
    }

    @Test func relativeReadingsHaveNoAccuracy() async {
        let source = FakeAltimeter([.relative(meters: 0), .relative(meters: -2), .relative(meters: -4)])
        var last: AltitudeReading?
        for await reading in AltitudeTracker(source: source, hysteresis: 3).readings() { last = reading }
        #expect(last?.isAbsolute == false)
        #expect(last?.accuracy == nil)
        #expect(last?.altitude == -4)
        #expect(last?.descent == 4)
    }

    @Test func eachStreamCountsFromZero() async {
        let tracker = AltitudeTracker(source: FakeAltimeter([.relative(meters: 0), .relative(meters: 10)]))
        for _ in 0..<2 {
            var last: AltitudeReading?
            for await reading in tracker.readings() { last = reading }
            #expect(last?.ascent == 10)
        }
    }

    @Test func cancellingTheConsumerStopsTheAltimeter() async {
        let source = FakeAltimeter([.relative(meters: 0)], finishes: false)
        let task = Task {
            for await _ in AltitudeTracker(source: source).readings() {}
        }
        for _ in 0..<50 where source.starts == 0 { await Task.yield() }
        task.cancel()
        await task.value
        for _ in 0..<50 where source.stops == 0 { await Task.yield() }
        #expect(source.starts == 1)
        #expect(source.stops == 1)
    }

    @Test func aFakeProviderStandsInForTheTracker() async {
        let reading = AltitudeReading(altitude: 812, accuracy: 6, isAbsolute: true, ascent: 120, descent: 30, timestamp: .now)
        let provider: any AltitudeProviding = FakeAltitudeProvider(replay: [reading])
        var received: [AltitudeReading] = []
        for await value in provider.readings() { received.append(value) }
        #expect(received == [reading])
    }

    #if os(macOS)
    @Test func theDeviceAltimeterFinishesAtOnceWithoutHardware() async {
        var count = 0
        for await _ in CoreMotionAltimeter().samples() { count += 1 }
        #expect(count == 0)
    }
    #endif
}
