import CoreLocation
import Testing
@testable import LocationManager

struct ModelTests {
    @Test(arguments: [
        (CLAuthorizationStatus.notDetermined, LocationAuthorization.notDetermined),
        (.restricted, .restricted),
        (.denied, .denied),
        (whenInUseStatus, .whenInUse),
        (.authorizedAlways, .always)
    ])
    func authorizationMapsCoreLocationStatus(status: CLAuthorizationStatus, expected: LocationAuthorization) {
        #expect(LocationAuthorization(status) == expected)
        #expect(expected.isAuthorized == (expected == .whenInUse || expected == .always))
    }

    @Test func errorMapsCoreLocationCodes() {
        #expect(LocationError(CLError(.denied)) == .denied)
        #expect(LocationError(CLError(.locationUnknown)) == .locationUnknown)
        #expect(LocationError(CLError(.network)) == .network)
        #expect(LocationError(CLError(.regionMonitoringFailure)) == .monitoringUnavailable)
        #expect(LocationError(CLError(.headingFailure)) == .failed(code: CLError.Code.headingFailure.rawValue))
        #expect(LocationError(CancellationError()) == .cancelled)
        #expect(LocationError(.denied) == .denied)
        #expect(LocationError(.whenInUse) == nil)
        #expect(LocationError.timeout.errorDescription != nil)
    }

    @Test func accuracyHelpersDropInvalidAndVagueFixes() {
        let fixes = [fix(accuracy: -1), fix(accuracy: 80), fix(accuracy: 12), fix(accuracy: 30)]
        #expect(fixes.accurate(within: 50).map(\.horizontalAccuracy) == [12, 30])
        #expect(fixes.mostAccurate()?.horizontalAccuracy == 12)
        #expect(!fix(accuracy: -1).hasValidCoordinate)
        #expect(fix(accuracy: 5, age: 10).isFresh(maximumAge: 60))
        #expect(!fix(accuracy: 5, age: 120).isFresh(maximumAge: 60))
    }

    @Test func workoutPresetSuitsAnOutdoorRun() {
        let workout = LocationUpdateConfiguration.workout
        #expect(workout.activityType == .fitness)
        #expect(workout.desiredAccuracy == kCLLocationAccuracyBest)
        #expect(workout.distanceFilter == kCLDistanceFilterNone)
        #expect(workout.maximumHorizontalAccuracy == 50)
        #expect(workout.allowsBackgroundUpdates)
        #expect(!LocationUpdateConfiguration.standard.allowsBackgroundUpdates)
    }

    @MainActor
    @Test func coreLocationManagerTakesTheConfiguration() {
        let manager = CLLocationManager()
        manager.apply(LocationUpdateConfiguration(activityType: .fitness, desiredAccuracy: 10, distanceFilter: 5))
        #expect(manager.activityType == .fitness)
        #expect(manager.desiredAccuracy == 10)
        #expect(manager.distanceFilter == 5)
    }

    @MainActor
    @Test func backgroundFlagIsSkippedWithoutTheBackgroundMode() {
        let manager = CLLocationManager()
        manager.apply(.workout)
        #expect(!Bundle.main.declaresLocationBackgroundMode)
        #expect(manager.beginBackgroundActivity() == nil)
        #if os(iOS) || os(watchOS)
        #expect(!manager.allowsBackgroundLocationUpdates)
        #endif
    }
}
