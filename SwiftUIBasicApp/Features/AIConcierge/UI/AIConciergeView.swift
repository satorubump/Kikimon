import SwiftUI

struct AIConciergeView: View {
    @StateObject private var viewModel = AIConciergeViewModel()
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

            // Chat History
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
                HStack(alignment: .bottom, spacing: 12) {
                    VoiceInputTextField(
                        text: $viewModel.inputText,
                        placeholder: String(localized: "placeholder_ask_omsuby"),
                        isRecording: viewModel.isRecording, // 録音状態を渡す
                        onToggleRecording: {
                            viewModel.toggleRecording()
                        },
                        onSubmit: {
                            Task { await viewModel.sendQuestion() }
                        }
                    )
                    .frame(height: 44) // 高さを固定し、垂直方向の中央配置による違和感を解消
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(20)

                    // --- Voice Input & Control Buttons ---
                    HStack(spacing: 8) {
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
                                // 録音開始前にキーボードを閉じて、カスタム音声認識との競合を防ぐ
                                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                            }
                            viewModel.toggleRecording()
                        }) {
                            Image(systemName: viewModel.isRecording ? "stop.circle.fill" : "mic.fill")
                                .font(.system(size: 24))
                                .foregroundColor(viewModel.isRecording ? .white : .blue) // 録音中は白、待機中は青
                                .padding(10)
                                .background(viewModel.isRecording ? Color.red : Color.white.opacity(0.8)) // 録音中は赤背景、待機中は白背景
                                .clipShape(Circle())
                                .shadow(radius: 2)
                        }
                    }

                    if viewModel.isThinking {
                        ProgressView()
                            .padding(.bottom, 12)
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
