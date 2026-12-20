import Foundation
import AVFoundation

class TTSService: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = TTSService()
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String) {
        // 1. Handle "Kanji (Kana)" patterns: replace only the Kanji immediately before the bracket
        // This ensures we don't accidentally delete the beginning of the sentence.
        let speechText = cleanUpPronunciation(text)

        // 2. Remove emojis and special symbols to prevent them from being read aloud
        let filteredText = filterForSpeech(speechText)
        
        let utterance = AVSpeechUtterance(string: filteredText)
        utterance.voice = AVSpeechSynthesisVoice(language: "ja-JP")
        utterance.rate = 0.5 // Natural speed
        
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func cleanUpPronunciation(_ text: String) -> String {
        // Updated Regex: Matches only a sequence of non-whitespace characters immediately followed by brackets.
        // This prevents the "greedy" matching that was deleting the start of the sentence.
        let pattern = "([^\\s\\(（]+)[\\(（]([^\\)）]+)[\\)）]"
        return text.replacingOccurrences(of: pattern, with: "$2", options: .regularExpression)
    }

    private func filterForSpeech(_ text: String) -> String {
        return text.filter { char in
            guard let scalar = char.unicodeScalars.first else { return false }
            let val = scalar.value
            if val >= 0x20 && val <= 0x7E { return true }
            if val >= 0x3040 && val <= 0x309F { return true }
            if val >= 0x30A0 && val <= 0x30FF { return true }
            if val >= 0x4E00 && val <= 0x9FFF { return true }
            if val >= 0xFF01 && val <= 0xFF5E { return true }
            if val >= 0xFF66 && val <= 0xFF9F { return true }
            if [0x3001, 0x3002, 0x30fb].contains(val) { return true }
            return false
        }
    }
}
