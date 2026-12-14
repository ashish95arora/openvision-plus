// OpenVision - LocationPermissionPolicy.swift
// One-time location permission decision.

import Foundation

enum LocationAuthState: Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

struct LocationPermissionDecision: Equatable {
    var shouldPrompt: Bool
    var canUseLocation: Bool
    var disableLocationAwareness: Bool
    var markPrompted: Bool
}

enum LocationPermissionPolicy {
    static func decide(status: LocationAuthState, prompted: Bool) -> LocationPermissionDecision {
        switch status {
        case .notDetermined:
            return LocationPermissionDecision(
                shouldPrompt: !prompted,
                canUseLocation: false,
                disableLocationAwareness: false,
                markPrompted: !prompted
            )
        case .authorized:
            return LocationPermissionDecision(
                shouldPrompt: false,
                canUseLocation: true,
                disableLocationAwareness: false,
                markPrompted: true
            )
        case .denied, .restricted:
            return LocationPermissionDecision(
                shouldPrompt: false,
                canUseLocation: false,
                disableLocationAwareness: true,
                markPrompted: true
            )
        }
    }
}
