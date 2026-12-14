// OpenVision - AgentBridgeTests.swift
// Verifies outbound webhook request headers (Grok Bot Bearer auth + X-Webhook-Secret) and Keychain handling.

import XCTest
@testable import OpenVision

final class AgentBridgeTests: XCTestCase {

    func testWebhookRequestIncludesBearerHeaderOnly() throws {
        let url = URL(string: "https://api2.cursor.sh/automations/webhook/test")!
        let payload = AgentBridgePayload(
            text: "check rent bot",
            bot: "Elon",
            location: "San Francisco, CA",
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            deviceId: "device-123",
            replyChannel: "ios-openvision",
            instructions: "Put links at the bottom."
        )

        let request = try AgentBridgeService.makeRequest(url: url, secret: "cursor-secret-123", payload: payload)

        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer cursor-secret-123")
        XCTAssertNil(request.value(forHTTPHeaderField: "X-Webhook-Secret"))

        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(json["text"] as? String, "check rent bot")
        XCTAssertEqual(json["bot"] as? String, "Elon")
        XCTAssertEqual(json["replyChannel"] as? String, "ios-openvision")
        XCTAssertEqual(json["instructions"] as? String, "Put links at the bottom.")
    }

    func testWebhookRequestDoesNotDuplicateBearerPrefix() throws {
        let url = URL(string: "https://api2.cursor.sh/automations/webhook/test")!
        let payload = AgentBridgePayload(
            text: "ping",
            bot: "Elon",
            location: nil,
            timestamp: Date(),
            deviceId: "device-123",
            replyChannel: "ios-openvision",
            instructions: nil
        )

        let request1 = try AgentBridgeService.makeRequest(url: url, secret: "Bearer cursor-secret-123", payload: payload)
        XCTAssertEqual(request1.value(forHTTPHeaderField: "Authorization"), "Bearer cursor-secret-123")

        let request2 = try AgentBridgeService.makeRequest(url: url, secret: "bearer  cursor-secret-123 ", payload: payload)
        XCTAssertEqual(request2.value(forHTTPHeaderField: "Authorization"), "Bearer cursor-secret-123")
    }

    func testWebhookRequestOmitsAuthHeadersWhenSecretIsEmpty() throws {
        let url = URL(string: "https://example.com/webhook")!
        let payload = AgentBridgePayload(
            text: "ping",
            bot: "Elon",
            location: nil,
            timestamp: Date(),
            deviceId: "device-123",
            replyChannel: "ios-openvision",
            instructions: nil
        )

        let request = try AgentBridgeService.makeRequest(url: url, secret: "", payload: payload)

        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(request.value(forHTTPHeaderField: "X-Webhook-Secret"))
    }

    func testAgentAndRelaySecretsAreStrippedFromSettingsFile() throws {
        var settings = AppSettings()
        settings.agentWebhookURL = "https://example.com/webhook"
        settings.agentWebhookSecret = "super-webhook-secret"
        settings.relayURL = "https://relay.example.com"
        settings.relaySecret = "super-relay-secret"

        let stripped = SettingsSecrets.forFile(settings, keepInFile: [])
        XCTAssertEqual(stripped.agentWebhookSecret, "")
        XCTAssertEqual(stripped.relaySecret, "")
        XCTAssertEqual(stripped.agentWebhookURL, "https://example.com/webhook")
        XCTAssertEqual(stripped.relayURL, "https://relay.example.com")
    }

    func testParseCommandMatchesBotAndIgnoresNormalQuestions() {
        let elon = AgentBridgeService.parseCommand("Tell Elon check my rent bot")
        XCTAssertEqual(elon?.bot, "Elon")
        XCTAssertEqual(elon?.message, "check my rent bot")

        let politeElon = AgentBridgeService.parseCommand("Can you tell Elon to find me things to do tonight")
        XCTAssertEqual(politeElon?.bot, "Elon")
        XCTAssertEqual(politeElon?.message, "find me things to do tonight")

        // Jarvis is this app. Asking Jarvis stays in the local conversation.
        XCTAssertNil(AgentBridgeService.parseCommand("Ask Jarvis what is on my calendar"))
        XCTAssertNil(AgentBridgeService.parseCommand("Can you tell Jarvis the weather"))

        let askBot = AgentBridgeService.parseCommand("Ask Rent what is due")
        XCTAssertEqual(askBot?.bot, "Rent")
        XCTAssertEqual(askBot?.message, "what is due")

        // Normal questions must NOT be intercepted as bot commands
        XCTAssertNil(AgentBridgeService.parseCommand("Tell me the weather"))
        XCTAssertNil(AgentBridgeService.parseCommand("Tell me a joke"))
        XCTAssertNil(AgentBridgeService.parseCommand("Tell us what time it is"))
        XCTAssertNil(AgentBridgeService.parseCommand("Ask about the news"))
        XCTAssertNil(AgentBridgeService.parseCommand("What is the capital of France"))
    }
}
