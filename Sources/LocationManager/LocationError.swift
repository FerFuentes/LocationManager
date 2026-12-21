import CoreLocation
import Foundation

/// Why a location could not be read or monitored.
public enum LocationError: Error, Equatable, Sendable, LocalizedError {
    /// Permission was never asked. Call ``LocationProviding/requestWhenInUse(timeout:)`` first, at the moment of use.
    case notDetermined
    /// The person turned location down, or Location Services are off.
    case denied
    /// Location is blocked by parental controls or device management.
    case restricted
    /// No fix arrived before the timeout.
    case timeout
    /// The calling task was cancelled.
    case cancelled
    /// Core Location could not tell where the device is right now.
    case locationUnknown
    /// A network problem kept Core Location from answering.
    case network
    /// Region monitoring is not available on this device.
    case monitoringUnavailable
    /// Any other Core Location failure, with its `CLError.Code` raw value.
    case failed(code: Int)

    /// The error for a permission that does not allow reading location, or `nil` when it does.
    public init?(_ authorization: LocationAuthorization) {
        switch authorization {
        case .notDetermined: self = .notDetermined
        case .denied: self = .denied
        case .restricted: self = .restricted
        case .whenInUse, .always: return nil
        }
    }

    /// The package error for an error Core Location reported.
    public init(_ error: any Error) {
        if error is CancellationError {
            self = .cancelled
            return
        }
        guard let clError = error as? CLError else {
            self = .failed(code: (error as NSError).code)
            return
        }
        switch clError.code {
        case .denied: self = .denied
        case .locationUnknown: self = .locationUnknown
        case .network: self = .network
        case .regionMonitoringDenied: self = .denied
        case .regionMonitoringFailure: self = .monitoringUnavailable
        default: self = .failed(code: clError.code.rawValue)
        }
    }

    public var errorDescription: String? {
        switch self {
        case .notDetermined: "Location permission has not been requested yet."
        case .denied: "Location access was denied or Location Services are off."
        case .restricted: "Location access is restricted on this device."
        case .timeout: "No location arrived in time."
        case .cancelled: "The location request was cancelled."
        case .locationUnknown: "The location could not be determined right now."
        case .network: "A network problem prevented reading the location."
        case .monitoringUnavailable: "Region monitoring is not available."
        case .failed(let code): "Core Location failed with code \(code)."
        }
    }
}
