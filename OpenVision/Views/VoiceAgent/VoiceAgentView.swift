// Voice tab. The layout follows the Jarvis shell; session behavior stays in the view model.

import SwiftUI

struct VoiceAgentView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @EnvironmentObject var glassesManager: GlassesManager
    @ObservedObject private var conversationManager = ConversationManager.shared

    @ObservedObject var viewModel: VoiceAgentViewModel
    var openConversation: (Conversation) -> Void = { _ in }

    @StateObject private var voiceCommandService = VoiceCommandService.shared
    @StateObject private var ttsService = TTSService.shared
    @StateObject private var kokoroTTS = KokoroTTSService.shared
    @StateObject private var grokTTS = CloudTTSService.grok
    @StateObject private var openAITTS = CloudTTSService.openAI
    @StateObject private var documentFocus = DocumentFocus.shared
    @StateObject private var meetingNotes = MeetingNotesController.shared

    @State private var providerMenuOpen = false
    @State private var typing = false
    @State private var typed = ""

    private var talking: Bool {
        viewModel.isSessionActive || viewModel.agentState == .connecting
    }

    private var lastConversation: Conversation? {
        conversationManager.conversations.max(by: { $0.lastActivityAt < $1.lastActivityAt })
    }

    var body: some View {
        ZStack {
            JarvisBackground()

            VStack(alignment: .leading, spacing: 0) {
                headerRow
                    .padding(.top, 8)
                    .zIndex(2)

                if showsStatus {
                    statusRow
                        .padding(.top, 10)
                }

                if talking {
                    conversation
                } else {
                    idle
                }
            }
            .padding(.horizontal, 24)

            if providerMenuOpen {
                providerMenu
                    .padding(.leading, 24)
                    .padding(.top, 52)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }

            if let error = viewModel.errorMessage {
                errorOverlay(error)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: viewModel.agentState)
        .onAppear {
            viewModel.onAppear()
            viewModel.refreshAirPodsLink()
        }
        .onDisappear { viewModel.onDisappear() }
        .task { await viewModel.requestSpeechAuthorization() }
        .onChange(of: ttsService.isSpeaking) { isSpeaking in
            viewModel.ttsSpeakingChanged(isSpeaking)
        }
        .onChange(of: kokoroTTS.isSpeaking) { speaking in
            viewModel.neuralSpeakingChanged(speaking)
        }
        .onChange(of: grokTTS.isSpeaking) { _, speaking in
            viewModel.neuralSpeakingChanged(speaking)
        }
        .onChange(of: openAITTS.isSpeaking) { _, speaking in
            viewModel.neuralSpeakingChanged(speaking)
        }
        .onChange(of: viewModel.agentState) { newState in
            viewModel.agentStateChanged(newState)
        }
        .onChange(of: voiceCommandService.state) { newState in
            viewModel.voiceStateChanged(newState)
        }
    }

    private var showsStatus: Bool {
        documentFocus.activeDocument != nil || meetingNotes.isActive || viewModel.recordingStatus != nil
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 10) {
            providerButton
            Spacer(minLength: 8)
            deviceToggle(
                symbol: "airpods",
                on: viewModel.airPodsLinked,
                label: viewModel.airPodsLinked ? "Disconnect AirPods" : "Connect AirPods"
            ) {
                if !viewModel.toggleAirPods(), let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            deviceToggle(
                symbol: "eyeglasses",
                on: glassesManager.isRegistered,
                busy: viewModel.glassesBusy,
                label: glassesManager.isRegistered ? "Disconnect glasses" : "Connect glasses"
            ) {
                viewModel.toggleGlasses()
            }
        }
    }

    private var providerButton: some View {
        Button {
            providerMenuOpen.toggle()
        } label: {
            HStack(spacing: 8) {
                Text("Jarvis")
                    .font(.jarvis(15))
                Text("is")
                    .font(.jarvis(11))
                    .foregroundColor(talking ? Theme.lime : Theme.inkSoft)
                Text(settingsManager.settings.backendDisplayName)
                    .font(.jarvis(13))
                    .foregroundColor(talking ? Theme.lime : Theme.provider)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundColor(talking ? .white : Theme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(talking ? Theme.ink.opacity(0.55) : Theme.paper.opacity(0.82)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Jarvis is \(settingsManager.settings.backendDisplayName)")
    }

    private var providerMenu: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(AIBackendType.allCases, id: \.self) { backend in
                Button {
                    settingsManager.settings.aiBackend = backend
                    providerMenuOpen = false
                    if viewModel.isSessionActive { viewModel.toggleSession() }
                } label: {
                    Text(backend.displayName)
                        .font(.jarvis(15))
                        .foregroundColor(Theme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(settingsManager.settings.aiBackend == backend ? Theme.lime : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .frame(width: 220)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.paper))
        .shadow(color: Theme.ink.opacity(0.16), radius: 20, y: 8)
    }

    private var statusRow: some View {
        HStack(spacing: 10) {
            if let doc = documentFocus.activeDocument {
                Button { documentFocus.deactivate() } label: {
                    Text(doc.title)
                        .font(.jarvis(12, weight: .semibold))
                        .lineLimit(1)
                }
            }
            if meetingNotes.isActive {
                Button("Stop notes") { viewModel.toggleMeetingNotes() }
                    .font(.jarvis(12, weight: .semibold))
            }
            if let status = viewModel.recordingStatus {
                Text(status).font(.jarvis(12, weight: .semibold))
            }
            Spacer()
        }
        .foregroundColor(Theme.ink)
        .font(.system(size: 16, weight: .medium))
    }

    private var idle: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Talk to me")
                .font(.jarvis(46, weight: .semibold))
                .foregroundColor(Theme.ink)
                .padding(.top, 28)
            Text(viewModel.isVoiceReady ? "Jarvis is listening when you are." : "Initializing voice…")
                .font(.jarvis(16))
                .foregroundColor(Theme.inkSoft)
                .padding(.top, 8)

            if typing {
                Spacer()
                HStack(spacing: 8) {
                    TextField("Ask Jarvis", text: $typed)
                        .font(.jarvis(16))
                        .textInputAutocapitalization(.sentences)
                    Button("Ask") {
                        let text = typed
                        typed = ""
                        typing = false
                        viewModel.submitTyped(text)
                    }
                    .font(.jarvis(14, weight: .semibold))
                    .foregroundColor(Theme.lime)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Theme.ink))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Capsule().fill(Theme.paper.opacity(0.9)))
                .padding(.bottom, 12)
            } else {
                Spacer()
                ZStack {
                    TalkOrb(title: "Talk", symbol: "mic", active: false) {
                        viewModel.toggleSession()
                    }
                    HStack {
                        TypeButton { typing = true }
                            .padding(.leading, 8)
                        Spacer()
                    }
                }
                Spacer()
                if let conversation = lastConversation {
                    Button(action: { openConversation(conversation) }) {
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 22)
                                .fill(LinearGradient(colors: [Theme.lavender, Theme.peach], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 64, height: 64)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(conversation.title)
                                    .font(.jarvis(16, weight: .semibold))
                                    .foregroundColor(Theme.ink)
                                    .lineLimit(1)
                                Text("Last conversation · \(conversation.messages.count) turns")
                                    .font(.jarvis(13))
                                    .foregroundColor(Theme.inkSoft)
                            }
                            Spacer()
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 22).fill(Theme.paper.opacity(0.78)))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 8)
                }
            }
        }
    }

    private var conversation: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 10) {
                    if !viewModel.userTranscript.isEmpty {
                        TranscriptBubble(text: viewModel.userTranscript, isUser: true, isStreaming: false)
                    }
                    if !viewModel.aiTranscript.isEmpty {
                        TranscriptBubble(text: viewModel.aiTranscript, isUser: false, isStreaming: viewModel.agentState == .speaking)
                    } else if viewModel.agentState == .thinking || viewModel.agentState == .connecting {
                        HStack {
                            TypingIndicator()
                            Spacer()
                        }
                    }
                    Text(viewModel.agentState.displayText)
                        .font(.jarvis(13))
                        .foregroundColor(Theme.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 18)
            }
            TalkOrb(title: "Stop", symbol: "mic", active: viewModel.agentState == .speaking || viewModel.agentState == .listening) {
                viewModel.toggleSession()
            }
            .padding(.bottom, 8)
        }
    }

    private func deviceToggle(symbol: String, on: Bool, busy: Bool = false, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(on ? Theme.ink : Theme.paper.opacity(0.82))
                    .frame(width: 36, height: 36)
                if busy {
                    ProgressView()
                        .tint(on ? Theme.cream : Theme.ink)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(on ? Theme.cream : Theme.inkSoft)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func errorOverlay(_ message: String) -> some View {
        VStack {
            Spacer()
            HStack {
                Text(message)
                    .font(.jarvis(14))
                    .foregroundColor(Theme.ink)
                Spacer()
                Button { viewModel.errorMessage = nil } label: {
                    Image(systemName: "xmark")
                        .foregroundColor(Theme.inkSoft)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.paper))
            .padding(.bottom, 24)
        }
        .padding(.horizontal, 24)
    }
}

#Preview {
    VoiceAgentView(viewModel: VoiceAgentViewModel())
        .environmentObject(SettingsManager.shared)
        .environmentObject(GlassesManager.shared)
}
