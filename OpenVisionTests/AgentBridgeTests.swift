// OpenVision - AgentBridgeTests.swift
// Verifies outbound webhook request headers (Grok Bot Bearer auth + X-Webhook-Secret) and Keychain handling.

import XCTest
@testable import OpenVision

final class AgentBridgeTests: XCTestCase {

    func testWebhookRequestIncludesBearerAndWebhookSecretHeaders() throws {
        let url = URL(string: "https://example.com/webhook")!
        let payload = AgentBridgePayload(
            text: "check rent bot",
            bot: "Elon",
            location: "San Francisco, CA",
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            deviceId: "device-123",
            replyChannel: "ios-openvision"
        )

        let request = try AgentBridgeService.makeRequest(url: url, secret: "grok-secret-123", payload: payload)

        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer grok-secret-123")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Webhook-Secret"), "grok-secret-123")

        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(json["text"] as? String, "check rent bot")
        XCTAssertEqual(json["bot"] as? String, "Elon")
        XCTAssertEqual(json["replyChannel"] as? String, "ios-openvision")
    }

    func testWebhookRequestOmitsAuthHeadersWhenSecretIsEmpty() throws {
        let url = URL(string: "https://example.com/webhook")!
        let payload = AgentBridgePayload(
            text: "ping",
            bot: "Elon",
            location: nil,
            timestamp: Date(),
            deviceId: "device-123",
            replyChannel: "ios-openvision"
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
}
