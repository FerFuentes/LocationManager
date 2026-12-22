import CoreLocation
import Foundation
import Testing
@testable import LocationManager

func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "gpx", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

struct GPXParserTests {
    @Test func readsTracksSegmentsAndWaypoints() throws {
        let gpx = try GPXDocument(data: fixture("ridge-loop"))
        #expect(gpx.name == "Ridge loop")
        #expect(gpx.waypoints.map(\.name) == ["Trailhead", "Viewpoint"])
        #expect(gpx.waypoints[1].elevation == 3071.5)
        #expect(gpx.routes.isEmpty)
        #expect(gpx.tracks.count == 1)
        let track = gpx.tracks[0]
        #expect(track.name == "Morning hike")
        #expect(track.segments.map(\.points.count) == [6, 7])
        #expect(track.points.count == 13)
        #expect(track.points.allSatisfy { $0.elevation != nil && $0.time != nil })
        #expect(gpx.path == track.points)
    }

    @Test func readsElevationAndTimeWithAndWithoutFractions() throws {
        let points = try GPXDocument(data: fixture("ridge-loop")).tracks[0].points
        #expect(points[0].latitude == 19.30610)
        #expect(points[0].longitude == -99.31020)
        #expect(points[0].elevation == 3012.0)
        #expect(points[0].time == Date(timeIntervalSince1970: 1_794_643_200))
        #expect(points[6].time == Date(timeIntervalSince1970: 1_794_644_140.25))
        #expect(points[0].name == nil)
    }

    @Test func readsRoutesAsThePathWhenThereAreNoTracks() throws {
        let gpx = try GPXDocument(data: fixture("summit-route"))
        #expect(gpx.name == nil)
        #expect(gpx.routes.map(\.name) == ["Summit route"])
        #expect(gpx.routes[0].points.first?.name == "Hut")
        #expect(gpx.path.map(\.elevation) == [3950, 4180, 4420])
    }

    @Test func readsPrefixedElementsAndGPX10Names() throws {
        let xml = """
        <gpx:gpx xmlns:gpx="http://www.topografix.com/GPX/1/1"><gpx:name>Old</gpx:name>
        <gpx:wpt lat="1" lon="2"><gpx:ele>3</gpx:ele></gpx:wpt></gpx:gpx>
        """
        let gpx = try GPXDocument(data: Data(xml.utf8))
        #expect(gpx.name == "Old")
        #expect(gpx.waypoints == [GPXPoint(latitude: 1, longitude: 2, elevation: 3)])
    }

    @Test func rejectsWhatIsNotGPX() {
        #expect(throws: GPXError.notGPX) { try GPXDocument(data: Data("<kml></kml>".utf8)) }
        #expect {
            try GPXDocument(data: Data("<gpx><trk>".utf8))
        } throws: { error in
            guard case .malformed = error as? GPXError else { return false }
            return true
        }
        #expect(throws: GPXError.invalidCoordinate(line: 1)) {
            try GPXDocument(data: Data(#"<gpx><wpt lat="91" lon="0"/></gpx>"#.utf8))
        }
        #expect(throws: GPXError.invalidCoordinate(line: 1)) {
            try GPXDocument(data: Data(#"<gpx><wpt lon="0"/></gpx>"#.utf8))
        }
    }
}

struct RoutePathTests {
    /// Three points along the equator, 0.001° of longitude (about 111.2 m) apart.
    let equator = RoutePath(points: [
        GPXPoint(latitude: 0, longitude: 0, elevation: 10),
        GPXPoint(latitude: 0, longitude: 0.001, elevation: 20),
        GPXPoint(latitude: 0, longitude: 0.002, elevation: 12)
    ])

    @Test func totalDistanceAddsEverySegment() {
        #expect(abs(equator.distance - 222.4) < 1)
        #expect(RoutePath(points: []).distance == 0)
    }

    @Test func elevationGainFromTheFixture() throws {
        let path = try RoutePath(GPXDocument(data: fixture("ridge-loop")))
        let elevation = path.elevation()
        #expect(abs(elevation.ascent - 59.5) < 0.001)
        #expect(abs(elevation.descent - 58.5) < 0.001)
        #expect(path.distance > 1000 && path.distance < 2000)
    }

    @Test func distanceToTheRouteIsMeasuredBetweenPoints() throws {
        let beside = CLLocationCoordinate2D(latitude: 0.0005, longitude: 0.0015)
        let distance = try #require(equator.distance(from: beside))
        #expect(abs(distance - 55.6) < 0.5)
        let onIt = CLLocationCoordinate2D(latitude: 0, longitude: 0.0007)
        #expect(try #require(equator.distance(from: onIt)) < 0.01)
        let pastTheEnd = CLLocationCoordinate2D(latitude: 0, longitude: 0.003)
        #expect(abs(try #require(equator.distance(from: pastTheEnd)) - 111.2) < 0.5)
        #expect(RoutePath(points: []).distance(from: beside) == nil)
    }

    @Test func offRouteUsesTheThreshold() {
        let beside = CLLocationCoordinate2D(latitude: 0.0005, longitude: 0.0015)
        #expect(equator.isOffRoute(beside, threshold: 50))
        #expect(!equator.isOffRoute(beside, threshold: 60))
        #expect(!equator.isOffRoute(CLLocationCoordinate2D(latitude: 0.0001, longitude: 0.001)))
        #expect(!RoutePath(points: []).isOffRoute(beside))
    }

    @Test func backToStartRetracesTheTrack() throws {
        let walked = RoutePath(points: [
            GPXPoint(latitude: 0, longitude: 0),
            GPXPoint(latitude: 0, longitude: 0.001),
            GPXPoint(latitude: 0.001, longitude: 0.001)
        ])
        let way = try #require(walked.backToStart(from: CLLocationCoordinate2D(latitude: 0.001, longitude: 0.001)))
        #expect(abs(way.distanceAlongTrack - 222.0) < 1)
        #expect(abs(way.straightLineDistance - 157.2) < 1)
        #expect(abs(way.bearing - 225) < 0.1)

        let midway = try #require(walked.backToStart(from: CLLocationCoordinate2D(latitude: 0.0005, longitude: 0.001)))
        #expect(abs(midway.distanceAlongTrack - 166.7) < 1)
        #expect(RoutePath(points: []).backToStart(from: .init(latitude: 0, longitude: 0)) == nil)
    }

    @Test(arguments: [
        (0.001, 0.0, 0.0),
        (0.0, 0.001, 90.0),
        (-0.001, 0.0, 180.0),
        (0.0, -0.001, 270.0)
    ])
    func bearingIsClockwiseFromNorth(latitude: Double, longitude: Double, expected: Double) {
        let bearing = RoutePath.bearing(
            from: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            to: CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        )
        #expect(abs(bearing - expected) < 0.01)
    }

    @Test func recordedLocationsKeepValidAltitudeOnly() {
        let good = CLLocation(
            coordinate: .init(latitude: 1, longitude: 1), altitude: 500, horizontalAccuracy: 5, verticalAccuracy: 3,
            timestamp: .now
        )
        let bad = CLLocation(
            coordinate: .init(latitude: 1, longitude: 1.001), altitude: 900, horizontalAccuracy: 5, verticalAccuracy: -1,
            timestamp: .now
        )
        let path = RoutePath(locations: [good, bad])
        #expect(path.points.map(\.elevation) == [500, nil])
        #expect(path.points[0].time == good.timestamp)
    }
}
