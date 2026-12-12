// OpenVision - RelaySettingsView.swift
// Inbound relay service settings (Vercel /relay SSE client).

import SwiftUI

struct RelaySettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @ObservedObject private var relayClient = RelayClient.shared
    @Environment(\.dismiss) private var dismiss

    @State private var relayURL = SettingsManager.shared.settings.relayURL
    @State private var relaySecret = SettingsManager.shared.settings.relaySecret
    @State private var listeningMode = SettingsManager.shared.settings.relayListeningMode
    @State private var showSecret = false
    @State private var isTesting = false
    @State private var testStatusMessage: String?
    @State private var testSucceeded = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Relay URL")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("https://relay-eta-red.vercel.app", text: $relayURL)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                        .textContentType(.URL)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Relay Secret")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    HStack {
                        if showSecret {
                            TextField("Secret", text: $relaySecret)
                                .autocapitalization(.none)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("Secret", text: $relaySecret)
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
                Text("The relay service receives async bot replies and streams them to this device via SSE. Secret is stored securely in Keychain.")
            }

            Section {
                Picker("Listening Mode", selection: $listeningMode) {
                    ForEach(RelayListeningMode.allCases) { mode in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mode.displayName)
                            Text(mode.description)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .tag(mode)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Listening Mode")
            } footer: {
                Text("\"After Bot Command\" listens for 10 minutes after you send a command to a bot (stays within free tiers). \"Always On\" maintains a persistent SSE connection.")
            }

            Section {
                HStack {
                    Text("Connection")
                    Spacer()
                    ConnectionBadge(state: relayClient.connectionState)
                }

                if let lastError = relayClient.lastError, !lastError.isEmpty {
                    HStack(alignment: .top) {
                        Text("Last Error")
                        Spacer()
                        Text(lastError)
                            .foregroundColor(.red)
                            .font(.caption)
                            .multilineTextAlignment(.trailing)
                    }
                }

                if let lastMessage = relayClient.lastMessage {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Last Message")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(lastMessage.displayText)
                            .font(.subheadline)
                        Text(lastMessage.timestamp.formatted(.relative(presentation: .named)))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } else {
                    Text("No messages received yet")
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
                        do {
                            let count = try await relayClient.testConnection(relayURL: relayURL, relaySecret: relaySecret)
                            await MainActor.run {
                                isTesting = false
                                testSucceeded = true
                                testStatusMessage = "Connected (HTTP 200, \(count) message\(count == 1 ? "" : "s"))"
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
                        Text("Test Connection")
                        Spacer()
                        if isTesting {
                            ProgressView()
                        }
                    }
                }
                .disabled(isTesting || relayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || relaySecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let testStatusMessage {
                    Label(testStatusMessage, systemImage: testSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(testSucceeded ? .green : .red)
                        .font(.caption)
                }

                Button("Start Listening Now") {
                    saveSettings()
                    relayClient.startListening()
                }
                .disabled(relayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || relaySecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("Stop Listening", role: .destructive) {
                    relayClient.stopListening()
                }
            } header: {
                Text("Controls")
            }
        }
        .navigationTitle("Relay Service")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    saveSettings()
                    dismiss()
                }
            }
        }
        .onChange(of: listeningMode) { _, newValue in
            settingsManager.settings.relayListeningMode = newValue
            settingsManager.saveNow()
        }
        .onDisappear {
            saveSettings()
        }
    }

    private func saveSettings() {
        settingsManager.settings.relayURL = relayURL.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.settings.relaySecret = relaySecret.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsManager.settings.relayListeningMode = listeningMode
        settingsManager.saveNow()
    }
}

private struct ConnectionBadge: View {
    let state: RelayClient.ConnectionState

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(stateColor)
                .frame(width: 8, height: 8)
            Text(stateText)
                .font(.caption)
                .foregroundColor(stateColor)
        }
    }

    private var stateColor: Color {
        switch state {
        case .connected: return .green
        case .connecting, .reconnecting: return .orange
        case .failed: return .red
        default: return .gray
        }
    }

    private var stateText: String {
        switch state {
        case .connected: return "Connected"
        case .connecting: return "Connecting..."
        case .reconnecting(let n): return "Reconnecting (\(n))"
        case .failed(let msg): return "Failed: \(msg)"
        case .disconnected: return "Disconnected"
        }
    }
}

#Preview {
    NavigationStack {
        RelaySettingsView().environmentObject(SettingsManager.shared)
    }
}
