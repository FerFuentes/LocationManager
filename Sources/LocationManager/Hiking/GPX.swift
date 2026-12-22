import CoreLocation
import Foundation

/// A point of a GPX file: a waypoint, a route point or a track point.
public struct GPXPoint: Sendable, Equatable {
    /// Degrees north, WGS 84.
    public var latitude: Double
    /// Degrees east, WGS 84.
    public var longitude: Double
    /// Metres above sea level (`ele`), when the file has it.
    public var elevation: Double?
    /// When the point was recorded (`time`), when the file has it.
    public var time: Date?
    /// The point's `name`, usually set on waypoints.
    public var name: String?

    /// A point.
    public init(latitude: Double, longitude: Double, elevation: Double? = nil, time: Date? = nil, name: String? = nil) {
        self.latitude = latitude
        self.longitude = longitude
        self.elevation = elevation
        self.time = time
        self.name = name
    }

    /// The point as a coordinate.
    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// A planned route (`rte`): an ordered list of points to follow.
public struct GPXRoute: Sendable, Equatable {
    /// The route's `name`.
    public var name: String?
    /// The route points (`rtept`), in order.
    public var points: [GPXPoint]

    /// A route.
    public init(name: String? = nil, points: [GPXPoint]) {
        self.name = name
        self.points = points
    }
}

/// A recorded or planned track (`trk`), split into segments where recording stopped.
public struct GPXTrack: Sendable, Equatable {
    /// A continuous run of track points (`trkseg`).
    public struct Segment: Sendable, Equatable {
        /// The track points (`trkpt`), in order.
        public var points: [GPXPoint]

        /// A segment.
        public init(points: [GPXPoint]) {
            self.points = points
        }
    }

    /// The track's `name`.
    public var name: String?
    /// The track's segments, in order.
    public var segments: [Segment]

    /// A track.
    public init(name: String? = nil, segments: [Segment]) {
        self.name = name
        self.segments = segments
    }

    /// Every point of every segment, in order.
    public var points: [GPXPoint] { segments.flatMap(\.points) }
}

/// Why a GPX file could not be read.
public enum GPXError: Error, Sendable, Equatable {
    /// The data is not well-formed XML; the parser's message and the line it stopped at.
    case malformed(line: Int, reason: String)
    /// The XML has no `gpx` root element.
    case notGPX
    /// A point lacks a valid `lat` or `lon` attribute; the line it is on.
    case invalidCoordinate(line: Int)
}

/// A GPX 1.1 document: its waypoints, routes and tracks, with elevation and time where the file has them. Extensions
/// and metadata other than names are skipped.
///
/// ```swift
/// let gpx = try GPXDocument(data: data)
/// let path = RoutePath(gpx)
/// ```
public struct GPXDocument: Sendable, Equatable {
    /// The document's name: the first `name` outside any point, route or track (`metadata/name` in GPX 1.1).
    public var name: String?
    /// Standalone points of interest (`wpt`).
    public var waypoints: [GPXPoint]
    /// Planned routes (`rte`).
    public var routes: [GPXRoute]
    /// Tracks (`trk`).
    public var tracks: [GPXTrack]

    /// A document.
    public init(name: String? = nil, waypoints: [GPXPoint] = [], routes: [GPXRoute] = [], tracks: [GPXTrack] = []) {
        self.name = name
        self.waypoints = waypoints
        self.routes = routes
        self.tracks = tracks
    }

    /// Parses GPX data with Foundation's `XMLParser`.
    /// - Throws: ``GPXError``.
    public init(data: Data) throws(GPXError) {
        let reader = GPXReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        let succeeded = parser.parse()
        if let error = reader.error { throw error }
        guard succeeded else {
            throw .malformed(line: parser.lineNumber, reason: parser.parserError?.localizedDescription ?? "Unreadable XML")
        }
        guard reader.sawRoot else { throw .notGPX }
        self = reader.document
    }

    /// The points to follow: every track's points when the file has tracks, otherwise every route's points.
    public var path: [GPXPoint] {
        let trackPoints = tracks.flatMap(\.points)
        return trackPoints.isEmpty ? routes.flatMap(\.points) : trackPoints
    }
}

/// The `XMLParser` delegate that builds a ``GPXDocument``. Used synchronously by one parse, never shared.
private final class GPXReader: NSObject, XMLParserDelegate {
    var document = GPXDocument()
    var error: GPXError?
    var sawRoot = false

    private var text = ""
    private var point: GPXPoint?
    private var route: GPXRoute?
    private var track: GPXTrack?
    private var segment: GPXTrack.Segment?
    private var extensionDepth = 0

    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let whole = Date.ISO8601FormatStyle()

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes: [String: String] = [:]
    ) {
        let name = Self.localName(elementName)
        text = ""
        if extensionDepth > 0 || name == "extensions" {
            extensionDepth += 1
            return
        }
        switch name {
        case "gpx": sawRoot = true
        case "rte": route = GPXRoute(points: [])
        case "trk": track = GPXTrack(segments: [])
        case "trkseg": segment = GPXTrack.Segment(points: [])
        case "wpt", "rtept", "trkpt":
            guard let latitude = attributes["lat"].flatMap(Double.init), let longitude = attributes["lon"].flatMap(Double.init),
                  (-90...90).contains(latitude), (-180...180).contains(longitude) else {
                error = .invalidCoordinate(line: parser.lineNumber)
                parser.abortParsing()
                return
            }
            point = GPXPoint(latitude: latitude, longitude: longitude)
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = Self.localName(elementName)
        if extensionDepth > 0 {
            extensionDepth -= 1
            return
        }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ""
        switch name {
        case "ele": point?.elevation = Double(value)
        case "time": point?.time = Self.date(value)
        case "name": setName(value.isEmpty ? nil : value)
        case "wpt", "rtept", "trkpt":
            guard let point else { return }
            self.point = nil
            if name == "wpt" {
                document.waypoints.append(point)
            } else if name == "rtept" {
                route?.points.append(point)
            } else {
                segment?.points.append(point)
            }
        case "trkseg":
            if let segment { track?.segments.append(segment) }
            segment = nil
        case "rte":
            if let route { document.routes.append(route) }
            route = nil
        case "trk":
            if let track { document.tracks.append(track) }
            track = nil
        default: break
        }
    }

    /// A `name` belongs to the innermost open element that has one; a segment has none.
    private func setName(_ name: String?) {
        if point != nil {
            point?.name = name
        } else if segment != nil {
            return
        } else if route != nil {
            route?.name = name
        } else if track != nil {
            track?.name = name
        } else if document.name == nil {
            document.name = name
        }
    }

    private static func localName(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }

    private static func date(_ value: String) -> Date? {
        (try? fractional.parse(value)) ?? (try? whole.parse(value))
    }
}
