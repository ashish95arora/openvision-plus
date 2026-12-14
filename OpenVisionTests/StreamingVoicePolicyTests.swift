// OpenVisionTests - StreamingVoicePolicyTests.swift
// Streaming replies speak in the Settings voice, sentence by sentence.

import XCTest
@testable import OpenVision

final class StreamingVoicePolicyTests: XCTestCase {

    func testModelAudioIsNotPlayed() {
        XCTAssertFalse(StreamingVoicePolicy.shouldPlayModelAudio)
    }

    func testFinishedSentenceIsReadyBeforeTheAnswerEnds() {
        var buffer = StreamingReplyBuffer()
        buffer.ingest("The mug is blue. It is on")
        XCTAssertEqual(buffer.takeCompletedSentences(), ["The mug is blue."])
        XCTAssertEqual(buffer.text, "The mug is blue. It is on")
    }

    func testLeftoverWordsAreSpokenWhenTheAnswerEnds() {
        var buffer = StreamingReplyBuffer()
        buffer.ingest("The mug is blue. It is on the desk")
        _ = buffer.takeCompletedSentences()
        XCTAssertEqual(buffer.finish(), "It is on the desk")
    }

    func testFragmentsAccumulateIntoOneAnswer() {
        var buffer = StreamingReplyBuffer()
        buffer.ingest("The mug ")
        buffer.ingest("is blue.")
        XCTAssertEqual(buffer.text, "The mug is blue.")
        XCTAssertEqual(buffer.takeCompletedSentences(), ["The mug is blue."])
    }

    func testACumulativeSnapshotReplacesTheBuffer() {
        var buffer = StreamingReplyBuffer()
        buffer.ingest("The mug")
        buffer.ingest("The mug is blue.")
        XCTAssertEqual(buffer.text, "The mug is blue.")
    }

    func testInterruptionClearsTheAnswer() {
        var buffer = StreamingReplyBuffer()
        buffer.ingest("The mug is blue. Keep talking")
        _ = buffer.takeCompletedSentences()
        buffer.interrupt()
        XCTAssertEqual(buffer.text, "")
        XCTAssertNil(buffer.finish())
    }

    func testMissingChosenVoiceFallsBackToApple() {
        XCTAssertTrue(StreamingVoicePolicy.usesAppleVoice(chosenVoiceReady: false))
        XCTAssertFalse(StreamingVoicePolicy.usesAppleVoice(chosenVoiceReady: true))
    }
}
