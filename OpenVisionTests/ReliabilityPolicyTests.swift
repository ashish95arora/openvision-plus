// OpenVision - ReliabilityPolicyTests.swift
// Idle audio route, Hey Meta coexistence, and one-time location permission.

import XCTest
@testable import OpenVision

final class ReliabilityPolicyTests: XCTestCase {

    func testIdleRouteStaysOnPhoneWhenGlassesAreFreeForMeta() {
        let route = AudioRoutePolicy.route(
            leaveGlassesFreeForMeta: true,
            phase: .idle,
            glassesConnected: true,
            preferGlassesMic: true,
            cameraStreaming: false
        )
        XCTAssertEqual(route, .phoneOrAirPods)
    }

    func testIdleRouteUsesGlassesWhenMetaCoexistenceIsOff() {
        let route = AudioRoutePolicy.route(
            leaveGlassesFreeForMeta: false,
            phase: .idle,
            glassesConnected: true,
            preferGlassesMic: true,
            cameraStreaming: false
        )
        XCTAssertEqual(route, .glasses)
    }

    func testConversationUsesGlassesWhenMicIsPreferredAndCameraIsIdle() {
        let route = AudioRoutePolicy.route(
            leaveGlassesFreeForMeta: true,
            phase: .conversation,
            glassesConnected: true,
            preferGlassesMic: true,
            cameraStreaming: false
        )
        XCTAssertEqual(route, .glasses)
    }

    func testConversationStaysOnPhoneWhileCameraStreams() {
        let route = AudioRoutePolicy.route(
            leaveGlassesFreeForMeta: true,
            phase: .conversation,
            glassesConnected: true,
            preferGlassesMic: true,
            cameraStreaming: true
        )
        XCTAssertEqual(route, .phoneOrAirPods)
    }

    func testLocationPromptAllowedOnlyBeforeFirstAsk() {
        let first = LocationPermissionPolicy.decide(status: .notDetermined, prompted: false)
        XCTAssertTrue(first.shouldPrompt)
        XCTAssertFalse(first.canUseLocation)

        let again = LocationPermissionPolicy.decide(status: .notDetermined, prompted: true)
        XCTAssertFalse(again.shouldPrompt)
    }

    func testDeniedLocationTurnsAwarenessOffAndDoesNotPrompt() {
        let decision = LocationPermissionPolicy.decide(status: .denied, prompted: true)
        XCTAssertFalse(decision.shouldPrompt)
        XCTAssertFalse(decision.canUseLocation)
        XCTAssertTrue(decision.disableLocationAwareness)
    }

    func testGrantedLocationCanBeUsedWithoutAnotherPrompt() {
        let decision = LocationPermissionPolicy.decide(status: .authorized, prompted: true)
        XCTAssertFalse(decision.shouldPrompt)
        XCTAssertTrue(decision.canUseLocation)
        XCTAssertFalse(decision.disableLocationAwareness)
    }
}
