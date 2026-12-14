import SwiftUI

struct PersonalizeView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @State private var instructions = ""

    var body: some View {
        ZStack {
            JarvisBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Personalize")
                        .font(.jarvis(36, weight: .semibold))
                        .foregroundColor(Theme.ink)
                    Text("These details are sent to Jarvis and to Elon.")
                        .font(.jarvis(15))
                        .foregroundColor(Theme.inkSoft)

                    Toggle(isOn: $settingsManager.settings.memoryEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Memory")
                                .font(.jarvis(16, weight: .medium))
                            Text("Remember facts and use them in later chats")
                                .font(.jarvis(13))
                                .foregroundColor(Theme.inkSoft)
                        }
                    }
                    .tint(Theme.ink)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22).fill(Theme.paper))

                    field("Name", text: $settingsManager.settings.userName)
                    field("About you", text: $settingsManager.settings.aboutMe)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Additional instructions")
                            .font(.jarvis(16, weight: .medium))
                            .foregroundColor(Theme.ink)
                        TextEditor(text: $instructions)
                            .font(.jarvis(15))
                            .frame(minHeight: 140)
                            .scrollContentBackground(.hidden)
                        Text("Sent with every message to Elon, along with the default reply format.")
                            .font(.jarvis(13))
                            .foregroundColor(Theme.inkSoft)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22).fill(Theme.paper))

                    NavigationLink {
                        MemoriesView()
                    } label: {
                        HStack {
                            Text("Saved memories")
                                .font(.jarvis(16, weight: .medium))
                                .foregroundColor(Theme.ink)
                            Spacer()
                            Text("\(settingsManager.settings.memories.count)")
                                .font(.jarvis(15))
                                .foregroundColor(Theme.inkSoft)
                        }
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 22).fill(Theme.paper))
                    }

                    Text(Personalization.defaultBotInstructions)
                        .font(.jarvis(13))
                        .foregroundColor(Theme.inkSoft)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 22).fill(Theme.paper.opacity(0.8)))
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 32)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { instructions = settingsManager.settings.userPrompt }
        .onDisappear {
            settingsManager.settings.userPrompt = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
            settingsManager.saveNow()
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.jarvis(14, weight: .medium))
                .foregroundColor(Theme.inkSoft)
            TextField(title, text: text)
                .font(.jarvis(16))
                .foregroundColor(Theme.ink)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22).fill(Theme.paper))
    }
}
