// OpenVision - AirPodsControlPolicy.swift
// Stem-press and conversation-route decisions for AirPods control.

import Foundation

enum ConversationRoute: Equatable {
    case phone
    case airPods
    case glasses
}

enum StemPressAction: Equatable {
    case ignore
    case start
    case stopOrInterrupt
}

/// One AirPods press can deliver more than one remote command. Accept only the first.
struct StemPressGate {
    var interval: TimeInterval
    private var lastAccepted: Date?

    init(interval: TimeInterval = 0.8) {
        self.interval = interval
    }

    mutating func accept(at date: Date = Date()) -> Bool {
        if let lastAccepted, date.timeIntervalSince(lastAccepted) < interval {
            return false
        }
        lastAccepted = date
        return true
    }
}

enum AirPodsControlPolicy {
    static func pressAction(
        otherAppPlaying: Bool,
        meetingNotesActive: Bool,
        sessionActive: Bool
    ) -> StemPressAction {
        if otherAppPlaying || meetingNotesActive { return .ignore }
        return sessionActive ? .stopOrInterrupt : .start
    }

    static func conversationRoute(startedByPress: Bool, heardOn: ConversationRoute) -> ConversationRoute {
        startedByPress ? .airPods : heardOn
    }

    static func shouldPublishNowPlaying(listening: Bool, otherAppPlaying: Bool) -> Bool {
        listening && !otherAppPlaying
    }

    /// Mixable sessions are not eligible to be the Now Playing app, so AirPods stem
    /// presses never arrive. Mix only while another app is playing, or while the glasses
    /// camera is streaming and needs the shared Bluetooth link.
    static func shouldMixWithOtherAudio(
        claimingStem: Bool,
        otherAppPlaying: Bool,
        cameraStreaming: Bool = false
    ) -> Bool {
        if cameraStreaming { return true }
        return !claimingStem || otherAppPlaying
    }
}
