import Foundation
import Combine
import Observation
import UIKit

class AIConciergeViewModel: ObservableObject {
    static let shared = AIConciergeViewModel()
    
    private let aiService = AIService()
    
    @Published var messages: [ChatMessage] = []
    @Published var inputText: String = ""
    @Published var isThinking: Bool = false
    @Published var isRecording: Bool = false
    @Published var voiceError: String?
    @Published var shouldOpenPanel = false

    struct ChatMessage: Identifiable, Equatable {
        let id = UUID()
        let text: String
        let isUser: Bool
    }

    func toggleRecording() {
        isRecording.toggle()
        voiceError = nil
        
        if isRecording {
            VoiceRecognitionService.shared.onPartialResult = { [weak self] text in
                DispatchQueue.main.async {
                    self?.inputText = text
                }
            }
            VoiceRecognitionService.shared.onError = { [weak self] errorMsg in
                DispatchQueue.main.async {
                    self?.voiceError = errorMsg
                    self?.isRecording = false
                }
            }
            VoiceRecognitionService.shared.startRecording()
        } else {
            Task { [weak self] in
                guard let self = self else { return }
                let text = await VoiceRecognitionService.shared.stopRecording()
                await MainActor.run {
                    self.isRecording = false
                    if let recognizedText = text {
                        self.inputText = recognizedText
                    }
                    VoiceRecognitionService.shared.onPartialResult = nil
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }

    func sendQuestion() async {
        guard !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        
        let userText = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        
        await MainActor.run {
            messages.append(ChatMessage(text: userText, isUser: true))
            inputText = ""
            isThinking = true
        }
        
        // 1. テレポートで選択された神社を最優先
        var targetShrineId = ShrineManager.shared.teleportedShrineId
        
        // 2. テレポート中ではない場合、現在地で検知されている神社を確認
        if targetShrineId == nil {
            targetShrineId = ShrineManager.shared.detectedShrine?.id
        }
        
        // 3. それでもない場合、質問文の中に神社名が含まれているか確認
        if targetShrineId == nil {
            let mentionedShrine = ShrineManager.shared.shrines.first { shrine in
                userText.contains(shrine.name)
            }
            targetShrineId = mentionedShrine?.id
        }
        
        // 決定したID（またはnil）を送信
        let response = await aiService.askOmusubee(question: userText, shrineId: targetShrineId)
        
        await MainActor.run {
            messages.append(ChatMessage(text: response, isUser: false))
            isThinking = false
        }
        
        TTSService.shared.speak(response)
    }

    func clearHistory() {
        messages.removeAll()
    }

    func addAnnouncementMessage(_ text: String) {
        DispatchQueue.main.async {
            self.messages.append(ChatMessage(text: text, isUser: false))
            self.shouldOpenPanel = true
        }
    }
}
