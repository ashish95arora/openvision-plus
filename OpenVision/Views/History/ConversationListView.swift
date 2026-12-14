// OpenVision - ConversationListView.swift
// List of past conversations with search and delete

import SwiftUI

struct ConversationListView: View {
    // MARK: - Environment

    @EnvironmentObject var settingsManager: SettingsManager

    // The single source of truth. The old version kept a local @State copy that was never
    // even populated — History was permanently empty.
    @ObservedObject private var conversationManager = ConversationManager.shared
    @ObservedObject var viewModel: VoiceAgentViewModel

    // MARK: - State

    @State private var searchText: String = ""
    @State private var searchOpen = false
    @FocusState private var searchFocused: Bool

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Text("History")
                        .font(.jarvis(46, weight: .semibold))
                        .foregroundColor(Theme.ink)
                    Spacer()
                    Button {
                        // Fresh conversation: next exchange starts a new History entry with
                        // no carried-over model context.
                        conversationManager.startNewConversation()
                        ConversationContext.shared.clear()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Theme.ink)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Theme.paper))
                    }
                    .accessibilityLabel("New conversation")
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)

                HStack {
                    Spacer()
                    if searchOpen {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(Theme.inkSoft)
                            TextField("Search", text: $searchText)
                                .font(.jarvis(15))
                                .foregroundColor(Theme.ink)
                                .focused($searchFocused)
                            Button {
                                searchText = ""
                                searchOpen = false
                                searchFocused = false
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Theme.inkSoft)
                            }
                            .accessibilityLabel("Close search")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(width: 200)
                        .background(Capsule().fill(Theme.paper))
                        .onAppear { searchFocused = true }
                    } else {
                        Button {
                            searchOpen = true
                            searchFocused = true
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(Theme.ink)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(Theme.paper))
                        }
                        .accessibilityLabel("Search")
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 8)

                if conversationManager.conversations.isEmpty {
                    emptyState
                    Spacer()
                } else {
                    conversationList
                }
            }
            .background(JarvisBackground())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 60))
                .foregroundColor(Theme.inkSoft)

            Text("No conversations yet")
                .font(.jarvis(18, weight: .semibold))
                .foregroundColor(Theme.ink)

            Text("Start a conversation with the AI assistant to see your history here.")
                .font(.jarvis(15))
                .foregroundColor(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    // MARK: - Conversation List

    private var conversationList: some View {
        List {
            ForEach(filteredConversations) { conversation in
                NavigationLink {
                    ConversationDetailView(conversation: conversation, viewModel: viewModel)
                } label: {
                    ConversationRow(conversation: conversation)
                }
                .listRowBackground(Theme.paper)
                .listRowSeparatorTint(Theme.ink.opacity(0.08))
            }
            .onDelete(perform: deleteConversations)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    // MARK: - Filtered Conversations

    private var filteredConversations: [Conversation] {
        conversationManager.search(searchText)
    }

    // MARK: - Methods

    private func deleteConversations(at offsets: IndexSet) {
        // Resolve against the FILTERED list (offsets come from it), then delete via the
        // manager so the removal persists.
        let targets = offsets.map { filteredConversations[$0] }
        for conversation in targets {
            conversationManager.deleteConversation(conversation)
        }
    }
}

// MARK: - Conversation Row

struct ConversationRow: View {
    let conversation: Conversation

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(conversation.title)
                    .font(.jarvis(17, weight: .semibold))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)

                Spacer()

                Text(conversation.lastActivityAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.jarvis(12))
                    .foregroundColor(Theme.inkSoft)
            }

            if let lastMessage = conversation.messages.last {
                Text(lastMessage.content)
                    .font(.jarvis(14))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(2)
            }

            HStack {
                Label("\(conversation.messages.count)", systemImage: "bubble.left")
                    .font(.jarvis(12))
                    .foregroundColor(Theme.inkSoft)

                if conversation.hasPhotos {
                    Label("", systemImage: "photo")
                        .font(.jarvis(12))
                        .foregroundColor(Theme.inkSoft)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Conversation Detail View

struct ConversationDetailView: View {
    let conversation: Conversation
    @ObservedObject var viewModel: VoiceAgentViewModel
    var onClose: (() -> Void)? = nil

    @ObservedObject private var conversationManager = ConversationManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var typing = false
    @State private var typed = ""

    private var live: Conversation {
        conversationManager.conversations.first { $0.id == conversation.id } ?? conversation
    }

    private var talking: Bool {
        viewModel.isSessionActive || viewModel.agentState == .connecting
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    if let onClose { onClose() } else { dismiss() }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Theme.ink)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Theme.paper))
                }
                .accessibilityLabel("Back")
                Text(live.title)
                    .font(.jarvis(18, weight: .semibold))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(live.messages) { message in
                        MessageBubble(message: message)
                    }
                    if talking, !viewModel.userTranscript.isEmpty,
                       live.messages.last?.content != viewModel.userTranscript {
                        MessageBubble(message: Message(role: .user, content: viewModel.userTranscript))
                    }
                    if talking, !viewModel.aiTranscript.isEmpty,
                       live.messages.last?.content != viewModel.aiTranscript {
                        MessageBubble(message: Message(role: .assistant, content: viewModel.aiTranscript))
                    }
                }
                .padding()
            }

            if typing {
                HStack(spacing: 8) {
                    TextField("Ask Jarvis", text: $typed)
                        .font(.jarvis(15))
                        .textInputAutocapitalization(.sentences)
                    Button("Ask") {
                        let text = typed
                        typed = ""
                        typing = false
                        viewModel.submitTyped(text)
                    }
                    .font(.jarvis(13, weight: .semibold))
                    .foregroundColor(Theme.lime)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.ink))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(Theme.paper.opacity(0.92)))
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            } else {
                ZStack {
                    TalkOrb(
                        title: talking ? "Stop" : "Talk",
                        symbol: "mic",
                        active: viewModel.agentState == .speaking || viewModel.agentState == .listening,
                        size: 92
                    ) {
                        viewModel.toggleSession()
                    }
                    HStack {
                        TypeButton(size: 40) { typing = true }
                            .padding(.leading, 8)
                        Spacer()
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .background(JarvisBackground())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            // Opening the chat continues it. New voice and typed turns append here.
            ConversationManager.shared.resumeConversation(live)
            ConversationContext.shared.seed(from: live)
        }
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let message: Message

    var body: some View {
        HStack {
            // User on the right, assistant on the left — same as the live transcript.
            if message.role == .user {
                Spacer(minLength: 40)
            }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(message.role == .assistant ? ReplyFormat.parse(message.content).body : message.content)
                        .font(.jarvis(16))
                        .foregroundColor(Theme.ink)
                    if message.role == .assistant {
                        ForEach(ReplyFormat.parse(message.content).links, id: \.self) { link in
                            if let url = URL(string: link) {
                                Link(link, destination: url)
                                    .font(.jarvis(13))
                                    .foregroundColor(Theme.provider)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(message.role == .user ? Theme.lime : Theme.paper)
                .cornerRadius(20)

                Text(message.timestamp.formatted(date: .omitted, time: .shortened))
                    .font(.jarvis(11))
                    .foregroundColor(Theme.inkSoft)
            }

            if message.role == .assistant {
                Spacer(minLength: 40)
            }
        }
    }
}

#Preview {
    ConversationListView(viewModel: VoiceAgentViewModel())
        .environmentObject(SettingsManager.shared)
}
