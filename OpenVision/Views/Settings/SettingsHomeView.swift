// Everyday settings. The rest of configuration stays one level deeper, under More.

import SwiftUI

struct SettingsHomeView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @EnvironmentObject var glassesManager: GlassesManager

    private var voiceChoices: [String] {
        switch settingsManager.settings.ttsEngine {
        case .grok: return ["ara", "rex", "sal"]
        case .openAI: return CloudTTSService.openAIVoices.map(\.id)
        case .kokoro: return Array(KokoroTTSService.voices.prefix(6))
        case .appleSystem: return []
        }
    }

    private var voiceLabel: String {
        switch settingsManager.settings.ttsEngine {
        case .grok: return settingsManager.settings.grokVoice.capitalized
        case .openAI: return settingsManager.settings.openAITTSVoice.capitalized
        case .kokoro: return settingsManager.settings.kokoroVoice
        case .appleSystem: return "Apple"
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                JarvisBackground()
                VStack(alignment: .leading, spacing: 0) {
                    Text("Settings")
                        .font(.jarvis(46, weight: .semibold))
                        .foregroundColor(Theme.ink)
                    Text("The choices you change often.")
                        .font(.jarvis(16))
                        .foregroundColor(Theme.inkSoft)
                        .padding(.top, 10)

                    settingRow("Wake phrase") {
                        TextField("Jarvis", text: $settingsManager.settings.wakeWord)
                            .font(.jarvis(15))
                            .foregroundColor(Theme.inkSoft)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    settingRow("Voice") {
                        if voiceChoices.isEmpty {
                            NavigationLink("Apple") { VoiceSettingsView() }
                                .font(.jarvis(15))
                                .foregroundColor(Theme.inkSoft)
                        } else {
                            Menu {
                                ForEach(voiceChoices, id: \.self) { voice in
                                    Button(voice.capitalized) { selectVoice(voice) }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(voiceLabel)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                .font(.jarvis(15))
                                .foregroundColor(Theme.inkSoft)
                            }
                        }
                    }

                    NavigationLink {
                        PersonalizeView()
                    } label: {
                        settingLabel("Personalize", value: settingsManager.settings.memoryEnabled ? "Memory on" : "Memory off")
                    }

                    NavigationLink {
                        GlassesSettingsView()
                    } label: {
                        settingLabel("Glasses", value: glassesManager.isRegistered ? "Connected" : "Not connected")
                    }

                    NavigationLink {
                        SettingsView()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("More")
                                .font(.jarvis(22, weight: .semibold))
                                .foregroundColor(Theme.ink)
                            Text("Backends, voices, glasses, and tools")
                                .font(.jarvis(14))
                                .foregroundColor(Theme.inkSoft)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 22).fill(Theme.paper))
                    }
                    .padding(.top, 18)

                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.top, 28)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func settingRow<Value: View>(_ title: String, @ViewBuilder value: () -> Value) -> some View {
        HStack {
            Text(title)
                .font(.jarvis(16, weight: .medium))
                .foregroundColor(Theme.ink)
            Spacer()
            value()
        }
        .padding(.vertical, 16)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.ink.opacity(0.08)).frame(height: 1)
        }
    }

    private func settingLabel(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.jarvis(16, weight: .medium))
                .foregroundColor(Theme.ink)
            Spacer()
            Text(value)
                .font(.jarvis(15))
                .foregroundColor(Theme.inkSoft)
        }
        .padding(.vertical, 16)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.ink.opacity(0.08)).frame(height: 1)
        }
    }

    private func selectVoice(_ voice: String) {
        switch settingsManager.settings.ttsEngine {
        case .grok: settingsManager.settings.grokVoice = voice
        case .openAI: settingsManager.settings.openAITTSVoice = voice
        case .kokoro: settingsManager.settings.kokoroVoice = voice
        case .appleSystem: break
        }
    }
}
