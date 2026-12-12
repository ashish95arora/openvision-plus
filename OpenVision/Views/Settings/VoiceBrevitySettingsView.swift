// OpenVision - VoiceBrevitySettingsView.swift
// Voice brevity settings for concise spoken replies.

import SwiftUI

struct VoiceBrevitySettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @Environment(\.dismiss) private var dismiss

    @State private var voiceBrevityEnabled = SettingsManager.shared.settings.voiceBrevityEnabled

    var body: some View {
        Form {
            Section {
                Toggle("Voice Brevity", isOn: $voiceBrevityEnabled)
            } header: {
                Text("Brevity")
            } footer: {
                Text("When enabled, spoken replies are limited to 1–3 sentences with no markdown formatting and no raw URLs read aloud. Applies to all backends.")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("What this does:")
                        .font(.headline)
                    BulletPoint("Strips markdown (bold, italic, code, links)")
                    BulletPoint("Replaces URLs with domain names only")
                    BulletPoint("Limits replies to 1–3 sentences")
                    BulletPoint("Truncates overly long responses")
                }
                .padding(.vertical, 4)
            } header: {
                Text("Behavior")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Example:")
                        .font(.headline)
                    Text("Before: **The weather is 72°F** and [sunny](https://weather.com). Here's a [link](https://example.com).")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                    Text("After: The weather is 72°F and sunny. Here's a link from example.com.")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.green)
                }
                .padding(.vertical, 4)
            } header: {
                Text("Example")
            }
        }
        .navigationTitle("Voice Brevity")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            settingsManager.settings.voiceBrevityEnabled = voiceBrevityEnabled
            settingsManager.saveNow()
        }
    }
}

private struct BulletPoint: View {
    let text: String
    init(_ text: String) {
        self.text = text
    }
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•").foregroundColor(.secondary)
            Text(text).font(.subheadline)
        }
    }
}

#Preview {
    NavigationStack {
        VoiceBrevitySettingsView().environmentObject(SettingsManager.shared)
    }
}