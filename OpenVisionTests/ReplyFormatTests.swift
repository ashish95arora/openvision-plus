import XCTest
@testable import OpenVision

final class ReplyFormatTests: XCTestCase {
    func testLinksMoveOutOfTheAnswerAndSourceCountsAreRemoved() {
        let parsed = ReplyFormat.parse("Rent is due Friday 1/2.\nLinks\nhttps://example.com/rent")
        XCTAssertEqual(parsed.body, "Rent is due Friday.")
        XCTAssertEqual(parsed.links, ["https://example.com/rent"])
        XCTAssertFalse(ReplyFormat.spoken("See https://example.com [1]").contains("https://"))
    }

    func testADateIsNotTreatedAsASourceCount() {
        let parsed = ReplyFormat.parse("The lease starts 1/2/2026.")
        XCTAssertEqual(parsed.body, "The lease starts 1/2/2026.")
    }

    func testBotInstructionsIncludeTheDefaultFormatAndMemory() {
        var settings = AppSettings()
        settings.memoryEnabled = true
        settings.userName = "Ashish"
        settings.memories = ["coffee": "oat milk"]
        let text = Personalization.botInstructions(settings: settings)
        XCTAssertTrue(text.contains("1/2"))
        XCTAssertTrue(text.contains("Links"))
        XCTAssertTrue(text.contains("Ashish"))
        XCTAssertTrue(text.contains("oat milk"))
    }
}
