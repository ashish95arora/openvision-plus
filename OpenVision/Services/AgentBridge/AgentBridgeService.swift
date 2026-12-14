// OpenVision - AgentBridgeService.swift
// Outbound "Tell Elon" agent bridge: intercepts "tell Elon...", "ask Elon...", "ask <bot>..."
// and POSTs to configured webhook URL with secret.

import Foundation
import UIKit

@MainActor
final class AgentBridgeService: ObservableObject {

    static let shared = AgentBridgeService()

    @Published private(set) var lastSentAt: Date?
    @Published private(set) var lastTarget: String?
    @Published private(set) var lastError: String?

    private init() {}

    private static let nonBotWords: Set<String> = [
        "me", "us", "him", "her", "them", "it", "you", "myself", "ourselves",
        "a", "an", "the", "my", "our", "your", "this", "that", "these", "those",
        "about", "if", "whether", "why", "how", "what", "when", "where", "who",
        "some", "any", "all", "more", "something", "anything", "everything", "nothing"
    ]

    /// Parse an outbound bot command ("tell Elon ...", "ask Elon ...", "tell <bot> ...", "ask <bot> ...").
    /// Returns nil for normal conversational phrases like "tell me the weather" or "ask about ...".
    nonisolated static func parseCommand(_ command: String) -> (bot: String, message: String)? {
        var trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        let politePrefixes = ["can you ", "could you ", "would you ", "please ", "hey "]
        var stripped = true
        while stripped {
            stripped = false
            let lowerNow = trimmed.lowercased()
            for prefix in politePrefixes where lowerNow.hasPrefix(prefix) {
                trimmed = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                stripped = true
                break
            }
        }
        let lower = trimmed.lowercased()

        let rest: String
        if lower.hasPrefix("tell ") {
            rest = String(trimmed.dropFirst("tell ".count)).trimmingCharacters(in: .whitespaces)
        } else if lower.hasPrefix("ask ") {
            rest = String(trimmed.dropFirst("ask ".count)).trimmingCharacters(in: .whitespaces)
        } else {
            return nil
        }

        guard let spaceIdx = rest.firstIndex(of: " ") else { return nil }
        let rawBot = String(rest[..<spaceIdx]).trimmingCharacters(in: .punctuationCharacters)
        let lowerBot = rawBot.lowercased()
        guard !lowerBot.isEmpty, !nonBotWords.contains(lowerBot) else { return nil }
        // Jarvis is this app. "Ask Jarvis" and "Tell Jarvis" stay in the local conversation.
        guard lowerBot != "jarvis" else { return nil }

        var message = String(rest[rest.index(after: spaceIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        if message.lowercased().hasPrefix("to ") {
            message = String(message.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !message.isEmpty else { return nil }

        let targetBot = lowerBot == "elon" ? "Elon" : rawBot.prefix(1).uppercased() + rawBot.dropFirst()
        return (targetBot, message)
    }

    /// Check if a command matches the agent bridge pattern and send if so.
    /// Returns true if the command was handled by the bridge.
    @discardableResult
    func handleCommand(_ command: String) async -> Bool {
        let settings = SettingsManager.shared.settings

        // Check if webhook is configured
        guard !settings.agentWebhookURL.isEmpty,
              !settings.agentWebhookSecret.isEmpty else {
            return false
        }

        guard let (targetBot, message) = Self.parseCommand(command) else {
            return false
        }

        let instructions = Personalization.botInstructions(settings: settings)
        // Build payload. The question stays first; the personal instructions follow so a bot
        // that only reads `text` still receives the reply format.
        let payload = AgentBridgePayload(
            text: message + "\n\n" + instructions,
            bot: targetBot,
            location: settings.locationEnabled ? settings.cachedLocation : nil,
            timestamp: Date(),
            deviceId: await getDeviceId(),
            replyChannel: "ios-openvision",
            instructions: instructions
        )

        do {
            try await sendWebhook(payload: payload)
            lastSentAt = Date()
            lastTarget = targetBot
            lastError = nil
            NSLog("[AgentBridge] ✓ Sent to %@: \"%@\"", targetBot, message)
            // Speak confirmation
            await speakConfirmation("Sent to \(targetBot).")
            return true
        } catch {
            lastError = error.localizedDescription
            NSLog("[AgentBridge] Failed to send: %@", error.localizedDescription)
            await speakConfirmation("Failed to send to \(targetBot).")
            return true // Still handled, just failed
        }
    }

    nonisolated static func makeRequest(url: URL, secret: String, payload: AgentBridgePayload) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let trimmedSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSecret.isEmpty {
            let authValue: String
            if trimmedSecret.lowercased().hasPrefix("bearer ") {
                let token = trimmedSecret.dropFirst("bearer ".count).trimmingCharacters(in: .whitespaces)
                authValue = "Bearer \(token)"
            } else {
                authValue = "Bearer \(trimmedSecret)"
            }
            request.setValue(authValue, forHTTPHeaderField: "Authorization")
        }
        request.timeoutInterval = 15

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(payload)
        return request
    }

    private func sendWebhook(payload: AgentBridgePayload) async throws {
        let settings = SettingsManager.shared.settings
        guard let url = URL(string: settings.agentWebhookURL) else { throw AgentBridgeError.badURL }

        let request = try Self.makeRequest(url: url, secret: settings.agentWebhookSecret, payload: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AgentBridgeError.noResponse }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "unknown"
            throw AgentBridgeError.httpError(http.statusCode, body)
        }
    }

    private func getDeviceId() async -> String {
        // Use a stable device identifier
        if let uuid = UIDevice.current.identifierForVendor?.uuidString {
            return uuid
        }
        return "unknown-device"
    }

    private func speakConfirmation(_ text: String) async {
        // Use the configured neural TTS engine (Grok / OpenAI / Kokoro) when active, falling back to Apple system voice.
        let settings = SettingsManager.shared.settings
        if let neuralEngine = NeuralSpeech.active(settings) {
            await neuralEngine.speak(text)
        } else {
            TTSService.shared.speak(text)
        }
    }
}

struct AgentBridgePayload: Codable {
    let text: String
    let bot: String?
    let location: String?
    let timestamp: Date
    let deviceId: String
    let replyChannel: String
    let instructions: String?
}

enum AgentBridgeError: LocalizedError {
    case badURL
    case noResponse
    case httpError(Int, String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "Invalid webhook URL."
        case .noResponse: return "No response from webhook."
        case .httpError(let code, let body): return "Webhook error \(code): \(body)"
        }
    }
}