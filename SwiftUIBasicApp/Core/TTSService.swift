import Foundation
import AVFoundation

class TTSService: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = TTSService()
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
        configureAudioSession()
    }

    private func configureAudioSession() {
        do {
            // ARやカメラ動作中でも音声再生を可能にするため、カテゴリーを .playAndRecord に設定
            // .defaultToSpeaker を指定することで、受話口ではなくスピーカーから音が出るようにする
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("❌ [TTSService] Failed to configure AVAudioSession: \(error)")
        }
    }

    func speak(_ text: String) {
        // 音声認識後にモードが .voiceChat に変更されている場合があるため、
        // 再生前にオーディオセッションをデフォルトに戻して音量を最適化します
        configureAudioSession()

        // 1. 読み間違いやすい単語を「漢字(かな)」形式に変換
        let correctedText = correctCommonMispronunciations(text)

        // 2. Handle "Kanji (Kana)" patterns: replace only the Kanji immediately before the bracket
        // This ensures we don't accidentally delete the beginning of the sentence.
        let speechText = cleanUpPronunciation(correctedText)

        // 2. Remove emojis and special symbols to prevent them from being read aloud
        let filteredText = filterForSpeech(speechText)
        
        let utterance = AVSpeechUtterance(string: filteredText)
        utterance.voice = AVSpeechSynthesisVoice(language: "ja-JP")
        utterance.rate = 0.5 // Natural speed
        utterance.volume = 1.0 // Ensure maximum volume for consistency
        
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func correctCommonMispronunciations(_ text: String) -> String {
        var result = text
        // 漢字を直接読みがなに置換することで、後の正規表現(cleanUpPronunciation)による
        // 「文章の先頭から漢字までをまとめて消してしまう」という誤動作を防ぎます
        result = result.replacingOccurrences(of: "名所", with: "めいしょ")
        result = result.replacingOccurrences(of: "名社", with: "めいしゃ")
        result = result.replacingOccurrences(of: "武甕槌神", with: "タケミカヅチノカミ")
        result = result.replacingOccurrences(of: "武甕槌命", with: "タケミカヅチノカミ")
        result = result.replacingOccurrences(of: "大国主大神", with: "オオクニヌシノミコト")
        result = result.replacingOccurrences(of: "剣", with: "つるぎ")
        return result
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
