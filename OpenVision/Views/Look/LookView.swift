// Look tab: point the glasses and ask Jarvis what is in front of you.

import SwiftUI

struct LookView: View {
    @ObservedObject var viewModel: VoiceAgentViewModel
    @EnvironmentObject var glassesManager: GlassesManager

    var body: some View {
        ZStack {
            JarvisBackground()
            VStack(alignment: .leading, spacing: 0) {
                Text("What should I look at?")
                    .font(.jarvis(32, weight: .semibold))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 28)
                Text(viewModel.isLiveVideoMode ? "Jarvis is looking. Tap Stop when you are done." : "Point the glasses, then tap the button.")
                    .font(.jarvis(16))
                    .foregroundColor(Theme.inkSoft)
                    .padding(.top, 10)

                if viewModel.isLiveVideoMode, !viewModel.aiTranscript.isEmpty {
                    Text(viewModel.aiTranscript)
                        .font(.jarvis(16))
                        .foregroundColor(Theme.ink)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 22).fill(Theme.paper.opacity(0.82)))
                        .padding(.top, 22)
                } else if !glassesManager.isRegistered {
                    Text("Connect the glasses in Settings before Jarvis can look.")
                        .font(.jarvis(15))
                        .foregroundColor(Theme.inkSoft)
                        .padding(.top, 22)
                }

                Spacer()
                HStack {
                    Spacer()
                    TalkOrb(
                        title: viewModel.isLiveVideoMode ? "Stop" : "Look",
                        symbol: "eye",
                        active: viewModel.isLiveVideoMode
                    ) {
                        if viewModel.isLiveVideoMode {
                            viewModel.stopLook()
                        } else {
                            viewModel.startLook()
                        }
                    }
                    Spacer()
                }
                .padding(.bottom, 28)
            }
            .padding(.horizontal, 24)
        }
    }
}
