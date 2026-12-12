// OpenVision - AgentBridgeSettingsView.swift
// Outbound "Tell Elon" agent bridge settings.

import SwiftUI

struct AgentBridgeSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @Environment(\.dismiss) private var dismiss

    @State private var webhookURL = SettingsManager.shared.settings.agentWebhookURL
    @State private var webhookSecret = SettingsManager.shared.settings.agentWebhookSecret
    @State private var showSecret = false
    @State private var lastSentAt = AgentBridgeService.shared.lastSentAt
    @State private var lastTarget = AgentBridgeService.shared.lastTarget
    @State private var lastError = AgentBridgeService.shared.lastError

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Webhook URL")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("https://your-orchestrator.example.com/webhook", text: $webhookURL)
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
                        } else {
                            SecureField("Secret", text: $webhookSecret)
                        }
                        Button { showSecret.toggle() } label: {
                            Image(systemName: showSecret ? "eye.slash" : "eye")
                                .foregroundColor(.secondary)
                        }
                    }
                }
            } header: {
                Text("Configuration")
            } footer: {
                Text("The webhook receives POST requests with JSON: {text, location, timestamp, deviceId, replyChannel}. The secret is sent as X-Webhook-Secret header. Stored securely in Keychain.")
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
                if let lastSentAt {
                    HStack {
                        Text("Last Sent")
                        Spacer()
                        Text(lastSentAt.formatted(.relative(presentation: .named)))
                            .foregroundColor(.secondary)
                    }
                }
                if let lastTarget {
                    HStack {
                        Text("Target Bot")
                        Spacer()
                        Text(lastTarget)
                            .foregroundColor(.secondary)
                    }
                }
                if let lastError {
                    HStack {
                        Text("Last Error")
                        Spacer()
                        Text(lastError)
                            .foregroundColor(.red)
                            .font(.caption)
                    }
                }
                if lastSentAt == nil && lastError == nil {
                    Text("No commands sent yet")
                        .foregroundColor(.secondary)
                }
            } header: {
                Text("Status")
            }

            Section {
                Button("Test Webhook") {
                    Task {
                        let testPayload = AgentBridgePayload(
                            text: "Test message from OpenVision",
                            bot: "Elon",
                            location: SettingsManager.shared.settings.cachedLocation.isEmpty ? nil : SettingsManager.shared.settings.cachedLocation,
                            timestamp: Date(),
                            deviceId: await getDeviceId(),
                            replyChannel: "ios-openvision"
                        )
                        do {
                            try await sendTestWebhook(testPayload)
                            await MainActor.run {
                                lastError = nil
                            }
                        } catch {
                            await MainActor.run {
                                lastError = error.localizedDescription
                            }
                        }
                    }
                }
                .disabled(webhookURL.isEmpty || webhookSecret.isEmpty)
            } header: {
                Text("Testing")
            }
        }
        .navigationTitle("Agent Bridge")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            settingsManager.settings.agentWebhookURL = webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)
            settingsManager.settings.agentWebhookSecret = webhookSecret
            settingsManager.saveNow()
        }
    }

    private func getDeviceId() async -> String {
        if let uuid = UIDevice.current.identifierForVendor?.uuidString {
            return uuid
        }
        return "unknown-device"
    }

    private func sendTestWebhook(_ payload: AgentBridgePayload) async throws {
        guard let url = URL(string: webhookURL) else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(webhookSecret, forHTTPHeaderField: "X-Webhook-Secret")
        request.timeoutInterval = 15

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(payload)

        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw AgentBridgeError.httpError((response as? HTTPURLResponse)?.statusCode ?? 0, "Test failed")
        }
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