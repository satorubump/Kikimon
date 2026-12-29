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
    private var stopContinuation: CheckedContinuation<String?, Never>?
    private var stopTimeoutWorkItem: DispatchWorkItem?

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
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.lastTranscription = transcription
                    self.onPartialResult?(transcription)
                    if result.isFinal {
                        self.completeStop(with: transcription)
                    }
                }
            }
            if let error = error {
                let nsError = error as NSError
                print("[VoiceRec] Error during recognition: \(nsError)")
                DispatchQueue.main.async {
                    guard let self else { return }
                    if nsError.domain != "com.apple.speechrecognition.error" || nsError.code != 1 {
                        self.onError?("認識エラー")
                    }
                    self.completeStop(with: self.lastTranscription)
                }
            }
        }
    }

    func stopRecording() async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: nil)
                    return
                }

                self.stopContinuation = continuation
                self.stopTimeoutWorkItem?.cancel()
                let timeoutWorkItem = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.completeStop(with: self.lastTranscription)
                }
                self.stopTimeoutWorkItem = timeoutWorkItem

                self.stopAudioCapture()
                self.recognitionTask?.finish()

                // Return the latest partial result if Speech doesn't send a final result.
                DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: timeoutWorkItem)
            }
        }
    }

    private func completeStop(with transcription: String?) {
        guard let continuation = stopContinuation else { return }
        stopContinuation = nil
        stopTimeoutWorkItem?.cancel()
        stopTimeoutWorkItem = nil
        lastTranscription = nil
        recognitionRequest = nil
        recognitionTask = nil
        continuation.resume(returning: transcription)
    }

    private func stopAudioCapture() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if isTapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            isTapInstalled = false
        }
        recognitionRequest?.endAudio()
    }

    private func stopRecordingInternal() {
        stopAudioCapture()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
    }
}
