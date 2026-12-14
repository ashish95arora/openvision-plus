// Relay replies should be spoken as Jarvis after the app rename.
// A different named bot keeps its own name.

import XCTest
@testable import OpenVision

final class RelayReplyNameTests: XCTestCase {

    func testElonRelayReplyIsSpokenAsJarvis() {
        let message = RelayClient.RelayMessage(
            channel: "ios-openvision",
            text: "The plan is ready.",
            kind: "final",
            bot: "Elon",
            timestamp: Date(),
            eventId: nil
        )
        XCTAssertEqual(message.displayText, "Jarvis says: The plan is ready.")
    }

    func testDefaultChannelWithoutABotIsSpokenAsJarvis() {
        let message = RelayClient.RelayMessage(
            channel: "ios-openvision",
            text: "The plan is ready.",
            kind: "final",
            bot: nil,
            timestamp: Date(),
            eventId: nil
        )
        XCTAssertEqual(message.displayText, "Jarvis says: The plan is ready.")
    }

    func testAnotherNamedBotKeepsItsName() {
        let message = RelayClient.RelayMessage(
            channel: "ios-openvision",
            text: "Rent is due.",
            kind: "final",
            bot: "Rent",
            timestamp: Date(),
            eventId: nil
        )
        XCTAssertEqual(message.displayText, "Rent says: Rent is due.")
    }
}
