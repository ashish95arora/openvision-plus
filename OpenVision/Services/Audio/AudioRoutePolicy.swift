// OpenVision - AudioRoutePolicy.swift
// Chooses the idle and conversation microphone route.

import Foundation

enum AudioRouteChoice: Equatable {
    case phoneOrAirPods
    case glasses
}

enum ListeningPhase: Equatable {
    case idle
    case conversation
}

enum AudioRoutePolicy {
    static func route(
        leaveGlassesFreeForMeta: Bool,
        phase: ListeningPhase,
        glassesConnected: Bool,
        preferGlassesMic: Bool,
        cameraStreaming: Bool
    ) -> AudioRouteChoice {
        if cameraStreaming { return .phoneOrAirPods }

        let glassesAvailable = glassesConnected && preferGlassesMic
        switch phase {
        case .idle:
            if leaveGlassesFreeForMeta { return .phoneOrAirPods }
            return glassesAvailable ? .glasses : .phoneOrAirPods
        case .conversation:
            return glassesAvailable ? .glasses : .phoneOrAirPods
        }
    }
}
