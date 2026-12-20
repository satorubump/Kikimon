import Foundation
import Speech
import AVFoundation

class VoiceRecognitionService: NSObject, SFSpeechRecognizerDelegate {
    static let shared = VoiceRecognitionService()
    
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    
    private var lastTranscription: String?
    private var isTapInstalled = false

    var onPartialResult: ((String) -> Void)?
    var onError: ((String) -> Void)?

    func startRecording() {
        print("[VoiceRec] Requesting authorization...")
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            guard let self = self else { return }
            if status == .authorized {
                print("[VoiceRec] Authorization granted.")
                DispatchQueue.main.async {
                    self.beginRecognition()
                }
            } else {
                print("[VoiceRec] Authorization denied.")
                DispatchQueue.main.async {
                    self.onError?("音声認識の権限がありません")
                }
            }
        }
    }

    private func beginRecognition() {
        stopRecordingInternal()

        let audioSession = AVAudioSession.sharedInstance()
        do {
            // Changed mode to .voiceChat for better compatibility with voice-to-text services
            try audioSession.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            DispatchQueue.main.async { self.onError?("オーディオセッション設定エラー") }
            return
        }

        guard let recognizer = speechRecognizer else {
            DispatchQueue.main.async { self.onError?("音声認識エンジンが利用できません") }
            return
        }

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        recognitionRequest?.shouldReportPartialResults = true

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        
        do {
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] (buffer, _) in
                self?.recognitionRequest?.append(buffer)
            }
            self.isTapInstalled = true
        } catch {
            DispatchQueue.main.async { self.onError?("マイク設定エラー") }
            return
        }

        do {
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            DispatchQueue.main.async { self.onError?("エンジン起動失敗") }
            stopRecordingInternal()
            return
        }

        recognitionTask = recognizer.recognitionTask(with: recognitionRequest!) { [weak self] result, error in
            if let result = result {
                let transcription = result.bestTranscription.formattedString
                print("[VoiceRec] Partial result: \(transcription)")
                self?.lastTranscription = transcription
                DispatchQueue.main.async {
                    self?.onPartialResult?(transcription)
                }
            }
            if let error = error {
                let nsError = error as NSError
                print("[VoiceRec] Error during recognition: \(nsError)")
                if nsError.domain == "com.apple.speechrecognition.error" && nsError.code == 1 { // Cancelled
                     return
                }
                DispatchQueue.main.async { self?.onError?("認識エラー") }
            }
        }
    }

    func stopRecording() async -> String? {
        let finalText = self.lastTranscription
        stopRecordingInternal()
        
        // 0.2秒待機して最終結果を確定させる（以前の実装を継承）
        try? await Task.sleep(nanoseconds: 200_000_000)
        
        self.lastTranscription = nil
        return finalText
    }

    private func stopRecordingInternal() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if isTapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            isTapInstalled = false
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
    }
}
