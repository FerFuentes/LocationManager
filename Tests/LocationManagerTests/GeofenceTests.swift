#if os(iOS) || os(macOS)
import CoreLocation
import Testing
@testable import LocationManager

struct GeofenceTests {
    @Test func replacePlanStopsTheMissingAndStartsTheNew() {
        let plan = GeofenceMonitor.plan(
            current: ["gym", "office"],
            wanted: [.circle("gym", center: .init(latitude: 1, longitude: 2), radius: 100),
                     .circle("park", center: .init(latitude: 3, longitude: 4), radius: 150)]
        )
        #expect(plan.stop == ["office"])
        #expect(plan.start.map(\.identifier) == ["park"])
    }

    @Test func circleBecomesACircularCondition() throws {
        let geofence = Geofence.circle("gym", center: .init(latitude: 19.4, longitude: -99.1), radius: 120)
        let condition = try #require(GeofenceMonitor.condition(for: geofence) as? CLMonitor.CircularGeographicCondition)
        #expect(condition.center.latitude == 19.4)
        #expect(condition.radius == 120)
        #expect(geofence.presenceType == .geofencing)
        #expect(GeofenceMonitor.presenceType(of: condition) == .geofencing)
    }

    @Test func beaconBecomesABeaconCondition() throws {
        let uuid = UUID()
        let geofence = Geofence.beacon("door", uuid: uuid, major: 7)
        let condition = try #require(GeofenceMonitor.condition(for: geofence) as? CLMonitor.BeaconIdentityCondition)
        #expect(condition.uuid == uuid)
        #expect(condition.major == 7)
        #expect(condition.minor == nil)
        #expect(geofence.presenceType == .beacon)
        #expect(GeofenceMonitor.presenceType(of: condition) == .beacon)
    }

    @Test func monitorStatesBecomeTransitions() {
        #expect(TransitionType(.satisfied) == .entry)
        #expect(TransitionType(.unsatisfied) == .exit)
        #expect(TransitionType(.unknown) == nil)
    }
}
#endif
