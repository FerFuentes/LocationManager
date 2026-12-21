import CoreLocation
import Testing
@testable import LocationManager

@MainActor
struct OneShotTests {
    @Test func failsWithoutStartingWhenNotAllowed() async {
        let hardware = FakeHardware(status: .notDetermined)
        let result = await OneShotRequest(hardware: hardware, desiredAccuracy: 100).run(timeout: .seconds(5))
        #expect(result == .failure(.notDetermined))
        #expect(hardware.starts == 0)
        #expect(hardware.whenInUseRequests == 0)
    }

    @Test func returnsTheFirstFixMeetingTheGoalAndStops() async throws {
        let hardware = FakeHardware()
        let request = OneShotRequest(hardware: hardware, desiredAccuracy: 50)
        async let result = request.run(timeout: .seconds(5))
        await settle()
        hardware.send([fix(accuracy: 200)])
        hardware.send([fix(accuracy: 20)])
        let location = try await result.get()
        #expect(location.horizontalAccuracy == 20)
        #expect(hardware.starts == 1)
        #expect(hardware.stops == 1)
        #expect(hardware.desiredAccuracy == 50)
    }

    @Test func staleAccurateFixDoesNotEndEarly() async throws {
        let hardware = FakeHardware()
        let request = OneShotRequest(hardware: hardware, desiredAccuracy: 50)
        async let result = request.run(timeout: .milliseconds(200))
        await settle()
        hardware.send([fix(accuracy: 10, age: 600)])
        let location = try await result.get()
        #expect(location.horizontalAccuracy == 10)
    }

    @Test func timeoutReturnsTheBestFixSeen() async throws {
        let hardware = FakeHardware()
        let request = OneShotRequest(hardware: hardware, desiredAccuracy: 10)
        async let result = request.run(timeout: .milliseconds(200))
        await settle()
        hardware.send([fix(accuracy: 300)])
        hardware.send([fix(accuracy: 90)])
        hardware.send([fix(accuracy: 150)])
        #expect(try await result.get().horizontalAccuracy == 90)
    }

    @Test func timeoutWithoutAnyFixThrowsTimeout() async {
        let hardware = FakeHardware()
        let result = await OneShotRequest(hardware: hardware, desiredAccuracy: 10).run(timeout: .milliseconds(100))
        #expect(result == .failure(.timeout))
        #expect(hardware.stops == 1)
    }

    @Test func transientErrorsAreIgnoredAndDenialFails() async {
        let hardware = FakeHardware()
        let request = OneShotRequest(hardware: hardware, desiredAccuracy: 10)
        async let result = request.run(timeout: .seconds(5))
        await settle()
        hardware.send(error: CLError(.locationUnknown))
        hardware.send(error: CLError(.denied))
        #expect(await result == .failure(.denied))
    }

    @Test func revokedPermissionFails() async {
        let hardware = FakeHardware()
        let request = OneShotRequest(hardware: hardware, desiredAccuracy: 10)
        async let result = request.run(timeout: .seconds(5))
        await settle()
        hardware.change(to: .restricted)
        #expect(await result == .failure(.restricted))
    }

    @Test func cancellationEndsTheRequest() async {
        let hardware = FakeHardware()
        let task = Task { await OneShotRequest(hardware: hardware, desiredAccuracy: 10).run(timeout: .seconds(30)) }
        await settle()
        task.cancel()
        #expect(await task.value == .failure(.cancelled))
        #expect(hardware.stops == 1)
    }

    @Test func managerThrowsTypedErrors() async {
        let manager = LocationManager(makeHardware: { FakeHardware(status: .denied) })
        do {
            _ = try await manager.currentLocation()
            Issue.record("Expected a denial")
        } catch {
            #expect(error == .denied)
        }
    }
}
