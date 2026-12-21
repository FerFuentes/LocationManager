import CoreLocation
import Testing
@testable import LocationManager

@MainActor
struct AuthorizationTests {
    @Test func creatingTheManagerNeverPrompts() async {
        let hardware = FakeHardware(status: .notDetermined)
        let manager = LocationManager(makeHardware: { hardware })
        #expect(manager.authorization() == .notDetermined)
        #expect(hardware.whenInUseRequests == 0)
    }

    @Test func answeredPermissionIsReturnedWithoutAsking() async {
        let hardware = FakeHardware(status: .denied)
        let manager = LocationManager(makeHardware: { hardware })
        #expect(await manager.requestWhenInUse() == .denied)
        #expect(hardware.whenInUseRequests == 0)
    }

    @Test func asksOnceAndReturnsTheAnswerToEveryCaller() async {
        let hardware = FakeHardware(status: .notDetermined)
        let manager = LocationManager(makeHardware: { hardware })
        async let first = manager.requestWhenInUse()
        async let second = manager.requestWhenInUse()
        await settle()
        #expect(hardware.whenInUseRequests == 1)
        hardware.change(to: .notDetermined)
        hardware.change(to: whenInUseStatus)
        #expect(await first == .whenInUse)
        #expect(await second == .whenInUse)
    }

    @Test func givesUpWhenNoAnswerComes() async {
        let hardware = FakeHardware(status: .notDetermined)
        let manager = LocationManager(makeHardware: { hardware })
        #expect(await manager.requestWhenInUse(timeout: .milliseconds(100)) == .notDetermined)
    }

    @Test func alwaysUpgradesFromWhenInUse() async {
        let hardware = FakeHardware(status: whenInUseStatus)
        let manager = LocationManager(makeHardware: { hardware })
        async let answer = manager.requestAlways()
        await settle()
        #expect(hardware.alwaysRequests == 1)
        hardware.change(to: .authorizedAlways)
        #expect(await answer == .always)
    }
}

/// A caller-side fake, proving the protocol is enough to test code that reads location.
private final class StubLocation: LocationProviding {
    func authorization() async -> LocationAuthorization { .whenInUse }
    func requestWhenInUse(timeout: Duration) async -> LocationAuthorization { .whenInUse }
    func currentLocation(desiredAccuracy: CLLocationAccuracy, timeout: Duration) async throws(LocationError) -> CLLocation {
        fix(accuracy: desiredAccuracy)
    }
    func updates(configuration: LocationUpdateConfiguration) -> AsyncStream<LocationEvent> {
        AsyncStream { $0.yield(.locations([fix(accuracy: 5)])); $0.finish() }
    }
}

struct FakeConformanceTests {
    @Test func protocolDefaultsReachTheFake() async throws {
        let location: any LocationProviding = StubLocation()
        #expect(await location.requestWhenInUse() == .whenInUse)
        #expect(try await location.currentLocation().horizontalAccuracy == kCLLocationAccuracyHundredMeters)
        var count = 0
        for await _ in location.updates() { count += 1 }
        #expect(count == 1)
    }
}
