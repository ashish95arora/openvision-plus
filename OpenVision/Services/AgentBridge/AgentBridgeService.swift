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

    /// Check if a command matches the agent bridge pattern and send if so.
    /// Returns true if the command was handled by the bridge.
    @discardableResult
    func handleCommand(_ command: String) async -> Bool {
        let lower = command.lowercased()
        let settings = SettingsManager.shared.settings

        // Check if webhook is configured
        guard !settings.agentWebhookURL.isEmpty,
              !settings.agentWebhookSecret.isEmpty else {
            return false
        }

        // Patterns: "tell elon ...", "ask elon ...", "ask <bot> ..."
        // The bot name can be "elon" or a custom name from settings
        var targetBot = "Elon"
        var message: String?

        if lower.hasPrefix("tell elon ") {
            message = String(command.dropFirst("tell elon ".count))
        } else if lower.hasPrefix("ask elon ") {
            message = String(command.dropFirst("ask elon ".count))
        } else if lower.hasPrefix("tell ") {
            // "tell <bot> ..."
            let afterTell = String(command.dropFirst("tell ".count))
            if let spaceIdx = afterTell.firstIndex(of: " ") {
                targetBot = String(afterTell[..<spaceIdx]).capitalized
                message = String(afterTell[afterTell.index(after: spaceIdx)...])
            }
        } else if lower.hasPrefix("ask ") {
            // "ask <bot> ..."
            let afterAsk = String(command.dropFirst("ask ".count))
            if let spaceIdx = afterAsk.firstIndex(of: " ") {
                targetBot = String(afterAsk[..<spaceIdx]).capitalized
                message = String(afterAsk[afterAsk.index(after: spaceIdx)...])
            }
        }

        guard let message = message?.trimmingCharacters(in: .whitespacesAndNewlines),
              !message.isEmpty else {
            return false
        }

        // Build payload
        let payload = AgentBridgePayload(
            text: message,
            bot: targetBot,
            location: settings.locationEnabled ? settings.cachedLocation : nil,
            timestamp: Date(),
            deviceId: await getDeviceId(),
            replyChannel: "ios-openvision"
        )

        do {
            try await sendWebhook(payload: payload)
            lastSentAt = Date()
            lastTarget = targetBot
            lastError = nil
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