// Stop and barge-in have to work from the words the user says, without treating the reply as the user.

import XCTest
@testable import OpenVision

final class SpeechInterruptTests: XCTestCase {
    func testBareStopStopsTheReply() {
        XCTAssertTrue(SpeechInterrupt.isStop("stop", wakeWord: "Jarvis"))
        XCTAssertTrue(SpeechInterrupt.isStop("Jarvis stop", wakeWord: "Jarvis"))
        XCTAssertTrue(SpeechInterrupt.isStop("stop talking", wakeWord: "Jarvis"))
    }

    func testAReplyThatMentionsStopIsNotAStopCommand() {
        XCTAssertFalse(SpeechInterrupt.isStop(
            "the shop will stop serving dinner at nine and then close",
            wakeWord: "Jarvis"
        ))
    }

    func testReplyEchoIsNotAnInterruption() {
        let reply = "The cafe is open and the board says espresso."
        XCTAssertNil(SpeechInterrupt.interruption(heard: reply, reply: reply, wakeWord: "Jarvis"))
    }

    func testStopAfterTheReplyEchoStillStops() {
        let reply = "The cafe is open and the board says espresso."
        let heard = "The cafe is open and the board says espresso stop"
        let spoken = SpeechInterrupt.spokenOverReply(heard, reply: reply)
        XCTAssertEqual(spoken, "stop")
        XCTAssertTrue(SpeechInterrupt.isStop(spoken, wakeWord: "Jarvis"))
    }

    func testNewQuestionOverTheReplyIsAnInterruption() {
        let reply = "The cafe is open and the board says espresso."
        XCTAssertEqual(
            SpeechInterrupt.interruption(
                heard: "The cafe is open what time does it close",
                reply: reply,
                wakeWord: "Jarvis"
            ),
            "what time does it close"
        )
    }
}
