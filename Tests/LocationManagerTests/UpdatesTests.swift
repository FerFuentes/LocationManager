import CoreLocation
import Testing
@testable import LocationManager

@MainActor
struct UpdatesTests {
    private final class Box: @unchecked Sendable { var hardware: [FakeHardware] = [] }

    private func manager(status: CLAuthorizationStatus) -> (LocationManager, Box) {
        let box = Box()
        let manager = LocationManager(makeHardware: {
            let hardware = FakeHardware(status: status)
            box.hardware.append(hardware)
            return hardware
        })
        return (manager, box)
    }

    @Test func streamsFilteredFixesAndStopsWhenCancelled() async throws {
        let (manager, box) = manager(status: whenInUseStatus)
        let collector = Task { () -> [[Double]] in
            var batches: [[Double]] = []
            for await event in manager.updates(configuration: .workout) {
                if case .locations(let fixes) = event { batches.append(fixes.map(\.horizontalAccuracy)) }
                if batches.count == 2 { break }
            }
            return batches
        }
        await settle()
        let hardware = try #require(box.hardware.first)
        #expect(hardware.applied == .workout)
        #expect(hardware.starts == 1)
        #expect(hardware.backgroundActivities == 1)
        hardware.send([fix(accuracy: 80), fix(accuracy: -1)])
        hardware.send([fix(accuracy: 8), fix(accuracy: 70)])
        hardware.send([fix(accuracy: 15)])
        #expect(await collector.value == [[8], [15]])
        await settle()
        #expect(hardware.stops >= 1)
        #expect(hardware.delegate == nil)
        #expect(hardware.endedBackgroundActivities == 1)
    }

    @Test func deniedPermissionIsReportedOnceAndRecovers() async throws {
        let (manager, box) = manager(status: .denied)
        let stream = manager.updates()
        let collector = Task { () -> [String] in
            var seen: [String] = []
            for await event in stream {
                switch event {
                case .authorizationDenied: seen.append("denied")
                case .locations: seen.append("fix")
                case .failed(let error): seen.append("failed \(error)")
                }
                if seen.count == 3 { break }
            }
            return seen
        }
        await settle()
        let hardware = try #require(box.hardware.first)
        #expect(hardware.starts == 0)
        #expect(hardware.backgroundActivities == 0)
        hardware.change(to: .denied)
        hardware.change(to: whenInUseStatus)
        #expect(hardware.starts == 1)
        hardware.send(error: CLError(.locationUnknown))
        hardware.send(error: CLError(.network))
        hardware.send([fix(accuracy: 5)])
        #expect(await collector.value == ["denied", "failed network", "fix"])
    }

    @Test func revocationDuringUpdatesStopsTheGPS() async throws {
        let (manager, box) = manager(status: .authorizedAlways)
        let stream = manager.updates()
        let collector = Task { () -> Bool in
            for await event in stream { if case .authorizationDenied = event { return true } }
            return false
        }
        await settle()
        let hardware = try #require(box.hardware.first)
        hardware.change(to: .denied)
        #expect(await collector.value)
        #expect(hardware.stops >= 1)
    }

    @Test func undeterminedPermissionWaitsWithoutPrompting() async throws {
        let (manager, box) = manager(status: .notDetermined)
        let stream = manager.updates()
        let collector = Task { () -> Int in
            for await event in stream { if case .locations(let fixes) = event { return fixes.count } }
            return 0
        }
        await settle()
        let hardware = try #require(box.hardware.first)
        #expect(hardware.starts == 0)
        #expect(hardware.whenInUseRequests == 0)
        hardware.change(to: whenInUseStatus)
        hardware.send([fix(accuracy: 5), fix(accuracy: 6)])
        #expect(await collector.value == 2)
    }
}
