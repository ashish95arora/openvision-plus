// Main tab navigation: Voice, Look, Notes, History, Settings.

import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @EnvironmentObject var glassesManager: GlassesManager
    @EnvironmentObject var conversationManager: ConversationManager

    @StateObject private var viewModel = VoiceAgentViewModel()
    @State private var selectedTab: Tab = .voice
    @State private var openedConversation: Conversation?

    enum Tab: String, CaseIterable {
        case voice = "Voice"
        case look = "Look"
        case notes = "Notes"
        case history = "History"
        case settings = "Settings"

        var icon: String {
            switch self {
            case .voice: return "mic"
            case .look: return "eye"
            case .notes: return "doc.text"
            case .history: return "rectangle"
            case .settings: return "slider.horizontal.3"
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .voice:
                    VoiceAgentView(viewModel: viewModel, openConversation: { openedConversation = $0 })
                case .look:
                    LookView(viewModel: viewModel)
                case .notes:
                    MeetingsView()
                case .history:
                    ConversationListView(viewModel: viewModel)
                case .settings:
                    SettingsHomeView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 78)

            tabBar

            if let openedConversation {
                ConversationDetailView(
                    conversation: openedConversation,
                    viewModel: viewModel,
                    onClose: { self.openedConversation = nil }
                )
                .transition(.move(edge: .trailing))
            }
        }
        .background(Theme.cream.ignoresSafeArea())
    }

    private var tabBar: some View {
        HStack {
            ForEach(Tab.allCases, id: \.self) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 5) {
                        JarvisTabIcon(tab: tab, selected: selectedTab == tab)
                        Text(tab.rawValue)
                            .font(.jarvis(11))
                            .foregroundColor(selectedTab == tab ? Theme.ink : Color(red: 0.54, green: 0.51, blue: 0.47))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 18)
        .background(Theme.paper.opacity(0.94))
    }
}

#Preview {
    MainTabView()
        .environmentObject(SettingsManager.shared)
        .environmentObject(GlassesManager.shared)
        .environmentObject(ConversationManager.shared)
}
