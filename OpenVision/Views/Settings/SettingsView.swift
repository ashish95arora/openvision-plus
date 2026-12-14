// OpenVision - SettingsView.swift
// Main settings menu with navigation to configuration panels

import SwiftUI

struct SettingsView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsManager: SettingsManager
    @EnvironmentObject var glassesManager: GlassesManager

    // MARK: - Body

    var body: some View {
        Form {
                // AI Backend Section
                Section {
                    NavigationLink {
                        AIBackendSettingsView()
                    } label: {
                        HStack {
                            Label("AI Backend", systemImage: "cpu")
                            Spacer()
                            Text(settingsManager.settings.aiBackend.displayName)
                                .foregroundColor(.secondary)
                            if !settingsManager.settings.isCurrentBackendConfigured {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .foregroundColor(.orange)
                            }
                        }
                    }

                    NavigationLink {
                        WebSearchSettingsView()
                    } label: {
                        HStack {
                            Label("Web Search", systemImage: "magnifyingglass")
                            Spacer()
                            Text(webSearchSummary)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    // Only show for Gemini Live (OpenClaw has its own system prompt & memories)
                    if settingsManager.settings.aiBackend == .geminiLive {
                        NavigationLink {
                            AdditionalInstructionsView()
                        } label: {
                            Label("Custom Instructions", systemImage: "text.quote")
                        }

                        NavigationLink {
                            MemoriesView()
                        } label: {
                            HStack {
                                Label("Memories", systemImage: "brain")
                                Spacer()
                                Text("\(settingsManager.settings.memories.count)")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }

                    // Grok Realtime Voice Mode settings
                    if settingsManager.settings.aiBackend == .grok {
                        NavigationLink {
                            GrokSettingsView()
                        } label: {
                            Label("Grok Settings", systemImage: "bolt")
                        }
                    }
                } header: {
                    Text("AI")
                }

                // Location & Weather Section
                Section {
                    NavigationLink {
                        LocationSettingsView()
                    } label: {
                        HStack {
                            Label("Location & Weather", systemImage: "location.fill")
                            Spacer()
                            Text(locationWeatherSummary)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    NavigationLink {
                        VoiceBrevitySettingsView()
                    } label: {
                        HStack {
                            Label("Voice Brevity", systemImage: "text.badge.checkmark")
                            Spacer()
                            Text(settingsManager.settings.voiceBrevityEnabled ? "On" : "Off")
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("Context & Speech")
                }

                // Agent Bridge & Relay Section
                Section {
                    NavigationLink {
                        AgentBridgeSettingsView()
                    } label: {
                        HStack {
                            Label("Agent Bridge (Outbound)", systemImage: "arrow.up.right")
                            Spacer()
                            Text(agentBridgeSummary)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    NavigationLink {
                        RelaySettingsView()
                    } label: {
                        HStack {
                            Label("Relay Service (Inbound)", systemImage: "arrow.down.left")
                            Spacer()
                            Text(relaySummary)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("Bot Integration")
                }

                // Hardware Section
                Section {
                    NavigationLink {
                        GlassesSettingsView()
                    } label: {
                        HStack {
                            Label("Glasses", systemImage: "eyeglasses")
                            Spacer()
                            if glassesManager.isRegistered {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                            } else {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .foregroundColor(.orange)
                            }
                        }
                    }
                } header: {
                    Text("Hardware")
                }

                // Voice Section
                Section {
                    NavigationLink {
                        VoiceSettingsView()
                    } label: {
                        HStack {
                            Label("Voice Control", systemImage: "mic.fill")
                            Spacer()
                            if settingsManager.settings.wakeWordEnabled {
                                Text(settingsManager.settings.wakeWord)
                                    .foregroundColor(.secondary)
                            } else {
                                Text("Off")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Voice")
                }

                // Advanced Section
                Section {
                    NavigationLink {
                        DocumentsSettingsView()
                    } label: {
                        Label("My Documents", systemImage: "books.vertical")
                    }

                    NavigationLink {
                        TelemetrySettingsView()
                    } label: {
                        Label("Telemetry", systemImage: "chart.line.uptrend.xyaxis")
                    }

                    Toggle(isOn: $settingsManager.settings.autoReconnect) {
                        Label("Auto-Reconnect", systemImage: "arrow.triangle.2.circlepath")
                    }

                    Toggle(isOn: $settingsManager.settings.showTranscripts) {
                        Label("Show Transcripts", systemImage: "text.bubble")
                    }
                } header: {
                    Text("Advanced")
                }

                // About Section
                Section {
                    HStack {
                        Label("Version", systemImage: "info.circle")
                        Spacer()
                        Text("\(Config.appVersion) (\(Config.buildNumber))")
                            .foregroundColor(.secondary)
                    }

                    Link(destination: URL(string: "https://github.com/rayl15/OpenVision")!) {
                        Label("GitHub Repository", systemImage: "link")
                    }

                    Link(destination: URL(string: "https://github.com/openclaw/openclaw")!) {
                        Label("Get OpenClaw", systemImage: "arrow.up.right.square")
                    }
                } header: {
                    Text("About")
                } footer: {
                    Text("Jarvis is open source under the MIT license.")
                }
            }
            .navigationTitle("More")
            .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Helpers

    /// The first source the search cascade tries.
    private var webSearchSummary: String {
        if !settingsManager.settings.tavilyAPIKey.isEmpty { return "Tavily" }
        if settingsManager.settings.keenableSearchEnabled { return "Keenable" }
        return "DuckDuckGo"
    }

    private var locationWeatherSummary: String {
        let loc = settingsManager.settings.locationEnabled ? "On" : "Off"
        let weather = settingsManager.settings.weatherEnabled ? "On" : "Off"
        return "Location: \(loc), Weather: \(weather)"
    }

    private var agentBridgeSummary: String {
        settingsManager.settings.agentWebhookURL.isEmpty ? "Not Configured" : "Configured"
    }

    private var relaySummary: String {
        settingsManager.settings.relayURL.isEmpty ? "Not Configured" : "Configured"
    }
}

#Preview {
    NavigationStack {
        SettingsView()
            .environmentObject(SettingsManager.shared)
            .environmentObject(GlassesManager.shared)
    }
}
