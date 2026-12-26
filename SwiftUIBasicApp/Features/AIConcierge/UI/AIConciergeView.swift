import SwiftUI

struct AIConciergeView: View {
    @ObservedObject private var viewModel = AIConciergeViewModel.shared
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .foregroundColor(.primary)
                }
                Spacer()
                Text("btn_ask_omsuby")
                    .font(.headline)
                Spacer()
                Image(systemName: "sparkles")
                    .foregroundColor(.yellow)
            }
            .padding()
            .background(Color(.systemGroupedBackground))

            // Chat History (Claude Panel)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(viewModel.messages) { message in
                            ChatBubble(message: message)
                        }
                        if viewModel.isThinking {
                            HStack {
                                Circle()
                                    .fill(Color.gray)
                                    .frame(width: 6, height: 6)
                                Circle()
                                    .fill(Color.gray)
                                    .frame(width: 6, height: 6)
                                    .padding(.leading, 4)
                                Circle()
                                    .fill(Color.gray)
                                    .frame(width: 6, height: 6)
                                    .padding(.leading, 4)
                            }
                            .padding(.leading, 16)
                            .transition(.opacity)
                        }
                    }
                    .padding()
                }
                .onChange(of: viewModel.messages) { _ in
                    if let lastUserMessage = viewModel.messages.last(where: { $0.isUser }) {
                        withAnimation {
                            proxy.scrollTo(lastUserMessage.id, anchor: .top)
                        }
                    }
                }
            }

            // Input Area
            VStack(spacing: 0) {
                Divider()
                VStack(spacing: 12) {
                    // Row 1: Text Field - Takes full width to prevent text cutoff
                    VoiceInputTextField(
                        text: $viewModel.inputText,
                        placeholder: String(localized: "placeholder_ask_omsuby"),
                        isRecording: viewModel.isRecording,
                        onToggleRecording: {
                            viewModel.toggleRecording()
                        },
                        onSubmit: {
                            Task { await viewModel.sendQuestion() }
                        }
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(20)

                    // Row 2: Action Buttons
                    HStack(spacing: 16) {
                        // Control Buttons (Stop & Mic)
                        HStack(spacing: 12) {
                            Button(action: {
                                TTSService.shared.stop()
                            }) {
                                Image(systemName: "stop.fill")
                                    .font(.system(size: 16))
                                    .foregroundColor(.gray)
                                    .padding(10)
                                    .background(Color.white.opacity(0.8))
                                    .clipShape(Circle())
                            }

                            Button(action: {
                                if !viewModel.isRecording {
                                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                                }
                                viewModel.toggleRecording()
                            }) {
                                Image(systemName: viewModel.isRecording ? "stop.circle.fill" : "mic.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(viewModel.isRecording ? .white : .blue)
                                    .padding(10)
                                    .background(viewModel.isRecording ? Color.red : Color.white.opacity(0.8))
                                    .clipShape(Circle())
                                    .shadow(radius: 2)
                            }
                        }

                        Spacer()

                        if viewModel.isThinking {
                            ProgressView()
                                .padding(.bottom, 4)
                        } else {
                            Button {
                                Task { await viewModel.sendQuestion() }
                            } label: {
                                Image(systemName: "paperplane.fill")
                                    .foregroundColor(.white)
                                    .padding(10)
                                    .background(Color.blue)
                                    .clipShape(Circle())
                            }
                        }
                    }
                }
                .padding()
                .background(Color(.systemBackground))
            }
        }
        .navigationBarHidden(true)
    }
}

struct ChatBubble: View {
    let message: AIConciergeViewModel.ChatMessage

    var body: some View {
        HStack {
            if message.isUser { Spacer() }
            
            Text(message.text)
                .padding(12)
                .background(message.isUser ? Color.blue : Color(.secondarySystemBackground))
                .foregroundColor(message.isUser ? .white : .primary)
                .cornerRadius(16)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 280, alignment: message.isUser ? .trailing : .leading)
            
            if !message.isUser { Spacer() }
        }
    }
}

#Preview {
    NavigationStack {
        AIConciergeView()
    }
}
