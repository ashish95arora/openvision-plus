// OpenVision - AgentBridgeSettingsView.swift
// Outbound "Tell Elon" agent bridge settings.

import SwiftUI
import UIKit

struct AgentBridgeSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @ObservedObject private var agentBridge = AgentBridgeService.shared
    @Environment(\.dismiss) private var dismiss

    @State private var webhookURL = SettingsManager.shared.settings.agentWebhookURL
    @State private var webhookSecret = SettingsManager.shared.settings.agentWebhookSecret
    @State private var showSecret = false
    @State private var isTesting = false
    @State private var testStatusMessage: String?
    @State private var testSucceeded = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Webhook URL")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("https://api2.cursor.sh/automations/webhook/...", text: $webhookURL)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                        .textContentType(.URL)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Webhook Secret")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    HStack {
                        if showSecret {
                            TextField("Secret", text: $webhookSecret)
                                .autocapitalization(.none)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("Secret", text: $webhookSecret)
                                .autocapitalization(.none)
                                .autocorrectionDisabled()
                        }
                        Button { showSecret.toggle() } label: {
                            Image(systemName: showSecret ? "eye.slash" : "eye")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            } header: {
                Text("Configuration")
            } footer: {
                Text("The webhook receives POST requests with JSON: {text, bot, location, timestamp, deviceId, replyChannel}. Sends Authorization: Bearer <secret> header. Stored securely in Keychain.")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Supported Commands:")
                        .font(.headline)
                    CommandRow(trigger: "\"Tell Elon ...\"", description: "Sends to Elon bot")
                    CommandRow(trigger: "\"Ask Elon ...\"", description: "Sends to Elon bot")
                    CommandRow(trigger: "\"Tell <bot> ...\"", description: "Sends to named bot")
                    CommandRow(trigger: "\"Ask <bot> ...\"", description: "Sends to named bot")
                }
                .padding(.vertical, 4)
            } header: {
                Text("Usage")
            }

            Section {
                if let lastSentAt = agentBridge.lastSentAt {
                    HStack {
                        Text("Last Sent")
                        Spacer()
                        Text(lastSentAt.formatted(.relative(presentation: .named)))
                            .foregroundColor(.secondary)
                    }
                }
                if let lastTarget = agentBridge.lastTarget {
                    HStack {
                        Text("Target Bot")
                        Spacer()
                        Text(lastTarget)
                            .foregroundColor(.secondary)
                    }
                }
                if let lastError = agentBridge.lastError {
                    HStack(alignment: .top) {
                        Text("Last Error")
                        Spacer()
                        Text(lastError)
                            .foregroundColor(.red)
                            .font(.caption)
                            .multilineTextAlignment(.trailing)
                    }
                }
                if agentBridge.lastSentAt == nil && agentBridge.lastError == nil {
                    Text("No commands sent yet")
                        .foregroundColor(.secondary)
                }
            } header: {
                Text("Status")
            }

            Section {
                Button {
                    saveSettings()
                    isTesting = true
                    testStatusMessage = nil
                    Task {
                        let testPayload = AgentBridgePayload(
                            text: "Test message from Jarvis",
                            bot: "Elon",
                            location: SettingsManager.shared.settings.cachedLocation.isEmpty ? nil : SettingsManager.shared.settings.cachedLocation,
                            timestamp: Date(),
                            deviceId: UIDevice.current.identifierForVendor?.uuidString ?? "unknown-device",
                            replyChannel: "ios-openvision",
                            instructions: Personalization.botInstructions(settings: SettingsManager.shared.settings)
                        )
                        do {
                            let statusCode = try await sendTestWebhook(testPayload)
                            await MainActor.run {
                                isTesting = false
                                testSucceeded = true
                                testStatusMessage = "Webhook delivered (HTTP \(statusCode))"
                            }
                        } catch {
                            await MainActor.run {
                                isTesting = false
                                testSucceeded = false
                                testStatusMessage = error.localizedDescription
                            }
                        }
                    }
                } label: {
                    HStack {
                        Text("Test Webhook")
                        Spacer()
                        if isTesting {
                            ProgressView()
                        }
                    }
                }
                .disabled(isTesting || webhookURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let testStatusMessage {
                    Label(testStatusMessage, systemImage: testSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(testSucceeded ? .green : .red)
                        .font(.caption)
                }
            } header: {
                Text("Testing")
            }
        }
        .navigationTitle("Agent Bridge")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    saveSettings()
                    dismiss()
                }
            }
        }
        .onDisappear {
            saveSettings()
        }
    }

    private func saveSettings() {
        settingsManager.settings.agentWebhookURL = webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.settings.agentWebhookSecret = webhookSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.saveNow()
    }

    private func sendTestWebhook(_ payload: AgentBridgePayload) async throws -> Int {
        let trimmedURL = webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmedURL) else { throw AgentBridgeError.badURL }
        let request = try AgentBridgeService.makeRequest(url: url, secret: webhookSecret, payload: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AgentBridgeError.noResponse }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "Test failed"
            throw AgentBridgeError.httpError(http.statusCode, body)
        }
        return http.statusCode
    }
}

private struct CommandRow: View {
    let trigger: String
    let description: String
    var body: some View {
        HStack {
            Text(trigger)
                .font(.system(.subheadline, design: .monospaced))
                .foregroundColor(.primary)
            Spacer()
            Text(description)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

#Preview {
    NavigationStack {
        AgentBridgeSettingsView().environmentObject(SettingsManager.shared)
    }
}
