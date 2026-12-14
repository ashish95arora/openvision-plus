// Listening must come back after the AirPods Now Playing claim stops the mic engine.

import XCTest
@testable import OpenVision

final class ListeningRecoveryTests: XCTestCase {

    func testStoppedEngineIsRestartedWhileListening() {
        XCTAssertTrue(ListeningRecovery.shouldRestart(isListening: true, engineRunning: false))
    }

    func testRunningEngineIsLeftAlone() {
        XCTAssertFalse(ListeningRecovery.shouldRestart(isListening: true, engineRunning: true))
    }

    func testStoppedEngineIsNotRestartedWhenListeningIsOff() {
        XCTAssertFalse(ListeningRecovery.shouldRestart(isListening: false, engineRunning: false))
    }
}
