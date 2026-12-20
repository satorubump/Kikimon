import AVFoundation
import UIKit
import SwiftUI
import Combine

class CameraSessionManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate {
    @Published var session: AVCaptureSession?
    @Published var photoOutput: AVCapturePhotoOutput?
    @Published var movieOutput: AVCaptureMovieFileOutput?
    @Published var isRecording = false
    
    var onImageCaptured: ((UIImage?) -> Void)?
    var onVideoCaptured: ((URL) -> Void)?
    let position: AVCaptureDevice.Position
    
    init(position: AVCaptureDevice.Position) {
        self.position = position
        super.init()
        setup()
    }
    
    func setup() {
        let session = AVCaptureSession()
        session.sessionPreset = .photo
        self.session = session
        
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else {
            print("❌ [CameraSessionManager] Camera not found at position \(position == .front ? "FRONT" : "BACK")")
            return
        }
        
        session.beginConfiguration() // 明示的に設定開始
        do {
            // フォーカス・露出等の基本設定を適用
            try configureDevice(device)

            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
            }
            
            // 入力を追加した後にプリセットを設定することで、デバイスとの整合性を高める
            session.sessionPreset = .photo 
            
            let photoOutput = AVCapturePhotoOutput()
            if session.canAddOutput(photoOutput) {
                session.addOutput(photoOutput)
                self.photoOutput = photoOutput
            }
            
            let movieOutput = AVCaptureMovieFileOutput()
            if session.canAddOutput(movieOutput) {
                session.addOutput(movieOutput)
                self.movieOutput = movieOutput
            }
            
            session.commitConfiguration() // 全設定をまとめて確定
        } catch {
            session.commitConfiguration()
            print("❌ [CameraSessionManager] Setup error: \(error)")
        }
    }

    private func configureDevice(_ device: AVCaptureDevice) throws {
        try device.lockForConfiguration()
        
        // 遠方のボケを防ぐため、継続的オートフォーカスを有効にする
        if device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
        } else if device.isFocusModeSupported(.autoFocus) {
            device.focusMode = .autoFocus
        }
        
        // 露出とホワイトバランスも最適化
        if device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposureMode = .continuousAutoExposure
        }
        if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
            device.whiteBalanceMode = .continuousAutoWhiteBalance
        }
        
        device.unlockForConfiguration()
    }
    
    func start() {
        DispatchQueue.global(qos: .userInitiated).async {
            // 1. セッション開始
            self.session?.startRunning()
            
            // 2. 【重要】ハードウェアを強制的にリセットさせるための「プリセット・キック」
            // ARKitが掴んでいたフォーマットを上書きして解放させるため、わざと設定を変更する
            if let session = self.session {
                session.beginConfiguration()
                session.sessionPreset = .medium // 一時的に低解像度に下げてロックを外す
                session.commitConfiguration()
                
                session.beginConfiguration()
                session.sessionPreset = .photo  // 本来のプリセットに戻す
                session.commitConfiguration()
            }
            
            // 3. ハードウェアが安定するまで待機
            Thread.sleep(forTimeInterval: 0.5)
            
            // 4. 初期ズーム設定（リトライ付きで実行）
            self.setZoomWithRetry(factor: 1.0, attempts: 3)
        }
    }

    func stop() {
        if isRecording {
            stopRecording()
        }
        DispatchQueue.global(qos: .userInitiated).async {
            self.session?.stopRunning()
        }
    }

    deinit {
        stop()
    }
    
    func capture() {
        capturePhoto()
    }

    func capturePhoto() {
        guard let output = photoOutput else { return }
        let settings = AVCapturePhotoSettings()
        output.capturePhoto(with: settings, delegate: self)
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let data = photo.fileDataRepresentation(), let image = UIImage(data: data) {
            onImageCaptured?(image)
        } else {
            onImageCaptured?(nil)
        }
    }
    
    func startRecording() {
        guard let output = movieOutput, !isRecording else { return }
        let outputPath = NSTemporaryDirectory() + "capture_\(UUID().uuidString).mov"
        let outputURL = URL(fileURLWithPath: outputPath)
        output.startRecording(to: outputURL, recordingDelegate: self)
        self.isRecording = true
    }
    
    func stopRecording() {
        guard let output = movieOutput, isRecording else { return }
        output.stopRecording()
        self.isRecording = false
    }
    
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo fileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        if let error = error {
            print("❌ [CameraSessionManager] Video recording failed: \(error.localizedDescription)")
            return
        }
        onVideoCaptured?(fileURL)
    }
    
    func setZoom(factor: CGFloat) {
        setZoomWithRetry(factor: factor, attempts: 1)
    }

    private func setZoomWithRetry(factor: CGFloat, attempts: Int) {
        guard let input = session?.inputs.first as? AVCaptureDeviceInput else {
            print("❌ [CameraSessionManager] Could not retrieve active device from session inputs")
            return
        }
        let device = input.device
        
        for i in 1...attempts {
            do {
                try device.lockForConfiguration()
                
                var minZ = device.minAvailableVideoZoomFactor
                var maxZ = device.maxAvailableVideoZoomFactor
                if maxZ <= 1.0 {
                    minZ = 1.0; maxZ = 5.0
                }
                let clampedFactor = max(minZ, min(factor, maxZ))
                
                device.videoZoomFactor = clampedFactor
                let appliedZoom = device.videoZoomFactor
                device.unlockForConfiguration()
                
                if abs(appliedZoom - clampedFactor) <= 0.01 {
                    print("✅ [CameraSessionManager] Zoom applied on attempt \(i): \(appliedZoom)")
                    return
                } else {
                    print("⚠️ [CameraSessionManager] Attempt \(i): Value mismatch! Set: \(clampedFactor), Actual: \(appliedZoom). Retrying...")
                    Thread.sleep(forTimeInterval: 0.05)
                }
            } catch {
                device.unlockForConfiguration()
                print("❌ [CameraSessionManager] Zoom error on attempt \(i): \(error)")
            }
        }
        print("❌ [CameraSessionManager] Failed to set zoom after \(attempts) attempts.")
    }
}
