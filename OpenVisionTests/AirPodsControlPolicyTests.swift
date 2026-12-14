// OpenVision - AirPodsControlPolicyTests.swift
// Stem-press decisions and conversation route pinning.

import XCTest
@testable import OpenVision

final class AirPodsControlPolicyTests: XCTestCase {

    func testPressIsIgnoredWhileAnotherAppIsPlaying() {
        let action = AirPodsControlPolicy.pressAction(
            otherAppPlaying: true,
            meetingNotesActive: false,
            sessionActive: false
        )
        XCTAssertEqual(action, .ignore)
    }

    func testPressStartsASessionWhenIdleAndNothingElseIsPlaying() {
        let action = AirPodsControlPolicy.pressAction(
            otherAppPlaying: false,
            meetingNotesActive: false,
            sessionActive: false
        )
        XCTAssertEqual(action, .start)
    }

    func testPressStopsOrInterruptsWhenASessionIsActive() {
        let action = AirPodsControlPolicy.pressAction(
            otherAppPlaying: false,
            meetingNotesActive: false,
            sessionActive: true
        )
        XCTAssertEqual(action, .stopOrInterrupt)
    }

    func testPressIsIgnoredDuringMeetingNotes() {
        let action = AirPodsControlPolicy.pressAction(
            otherAppPlaying: false,
            meetingNotesActive: true,
            sessionActive: false
        )
        XCTAssertEqual(action, .ignore)
    }

    func testConversationKeepsThePhoneRouteWhenWakeWordWasHeardOnThePhone() {
        XCTAssertEqual(
            AirPodsControlPolicy.conversationRoute(startedByPress: false, heardOn: .phone),
            .phone
        )
    }

    func testConversationKeepsAirPodsWhenWakeWordWasHeardOnAirPods() {
        XCTAssertEqual(
            AirPodsControlPolicy.conversationRoute(startedByPress: false, heardOn: .airPods),
            .airPods
        )
    }

    func testConversationUsesAirPodsWhenStartedByAPress() {
        XCTAssertEqual(
            AirPodsControlPolicy.conversationRoute(startedByPress: true, heardOn: .phone),
            .airPods
        )
    }

    func testDuplicateStemCommandsFromOnePressAreIgnored() {
        var gate = StemPressGate(interval: 0.8)
        let start = Date(timeIntervalSince1970: 1_000)
        XCTAssertTrue(gate.accept(at: start))
        XCTAssertFalse(gate.accept(at: start.addingTimeInterval(0.1)))
        XCTAssertTrue(gate.accept(at: start.addingTimeInterval(0.9)))
    }

    func testJarvisClaimsTheStemOnlyWhenListeningAndNothingElseIsPlaying() {
        XCTAssertTrue(AirPodsControlPolicy.shouldPublishNowPlaying(listening: true, otherAppPlaying: false))
        XCTAssertFalse(AirPodsControlPolicy.shouldPublishNowPlaying(listening: true, otherAppPlaying: true))
        XCTAssertFalse(AirPodsControlPolicy.shouldPublishNowPlaying(listening: false, otherAppPlaying: false))
    }

    func testStemClaimDoesNotMixWhenNothingElseIsPlaying() {
        // iOS will not deliver AirPods stem presses to a mixable audio session.
        XCTAssertFalse(AirPodsControlPolicy.shouldMixWithOtherAudio(claimingStem: true, otherAppPlaying: false))
    }

    func testStemClaimKeepsMixingWhileAnotherAppIsPlaying() {
        XCTAssertTrue(AirPodsControlPolicy.shouldMixWithOtherAudio(claimingStem: true, otherAppPlaying: true))
        XCTAssertTrue(AirPodsControlPolicy.shouldMixWithOtherAudio(claimingStem: false, otherAppPlaying: false))
    }

    func testGlassesCameraStreamingKeepsMixingEvenWhenClaimingTheStem() {
        XCTAssertTrue(
            AirPodsControlPolicy.shouldMixWithOtherAudio(
                claimingStem: true,
                otherAppPlaying: false,
                cameraStreaming: true
            )
        )
    }

    func testConversationKeepsTheGlassesRouteWhenWakeWordWasHeardOnTheGlasses() {
        XCTAssertEqual(
            AirPodsControlPolicy.conversationRoute(startedByPress: false, heardOn: .glasses),
            .glasses
        )
    }
}
