// OpenVision - RelaySettingsView.swift
// Inbound relay service settings (Vercel /relay SSE client).

import SwiftUI

struct RelaySettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @Environment(\.dismiss) private var dismiss

    @State private var relayURL = SettingsManager.shared.settings.relayURL
    @State private var relaySecret = SettingsManager.shared.settings.relaySecret
    @State private var listeningMode = SettingsManager.shared.settings.relayListeningMode
    @State private var showSecret = false
    @State private var connectionState = RelayClient.shared.connectionState
    @State private var lastMessage = RelayClient.shared.lastMessage

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Relay URL")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("https://your-relay.vercel.app", text: $relayURL)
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
                        } else {
                            SecureField("Secret", text: $relaySecret)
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
                Text("The relay service receives async bot replies and streams them to this device via SSE. Deploy /relay to Vercel with Upstash Redis. Secret stored in Keychain.")
            }

            Section {
                Picker("Listening Mode", selection: $listeningMode) {
                    ForEach(RelayListeningMode.allCases) { mode in
                        VStack(alignment: .leading) {
                            Text(mode.displayName).tag(mode)
                            Text(mode.description).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
                .pickerStyle(.inline)
            } header: {
                Text("Listening Mode")
            } footer: {
                Text("\"After Bot Command\" listens for 10 minutes after you send a command to a bot (stays within free tiers). \"Always On\" maintains a persistent SSE connection.")
            }

            Section {
                HStack {
                    Text("Connection")
                    Spacer()
                    ConnectionBadge(state: connectionState)
                }

                if let lastMessage {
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
                Button("Test Connection") {
                    Task {
                        let messages = await RelayClient.shared.pollMessages()
                        await MainActor.run {
                            if messages.isEmpty {
                                // No messages is OK for test
                            }
                        }
                    }
                }
                .disabled(relayURL.isEmpty || relaySecret.isEmpty)

                Button("Start Listening Now") {
                    RelayClient.shared.startListening()
                }
                .disabled(relayURL.isEmpty || relaySecret.isEmpty)

                Button("Stop Listening", role: .destructive) {
                    RelayClient.shared.stopListening()
                }
            } header: {
                Text("Controls")
            }
        }
        .navigationTitle("Relay Service")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            connectionState = RelayClient.shared.connectionState
            lastMessage = RelayClient.shared.lastMessage
        }
        .onDisappear {
            settingsManager.settings.relayURL = relayURL.trimmingCharacters(in: .whitespacesAndNewlines)
            settingsManager.settings.relaySecret = relaySecret
            settingsManager.settings.relayListeningMode = listeningMode
            settingsManager.saveNow()
        }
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