import AVFoundation
import UIKit
import SwiftUI
import Combine

class CameraSessionManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate {
    @Published var session: AVCaptureSession?
    @Published var photoOutput: AVCapturePhotoOutput?
    @Published var movieOutput: AVCaptureMovieFileOutput?
    @Published var isRecording = false
    @Published var minZoom: CGFloat = 1.0
    @Published var maxZoom: CGFloat = 5.0
    @Published var zoomSwitchFactors: [CGFloat] = []
    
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
        
        // デバイスの優先順位を定義（超広角を含む仮想デバイスを最優先）
        let preferredTypes: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera,      // 超広角 + 広角 + 望遠
            .builtInDualWideCamera,    // 超広角 + 広角
            .builtInDualCamera,        // 広角 + 望遠
            .builtInWideAngleCamera    // 単眼（広角）
        ]
        
        var selectedDevice: AVCaptureDevice?
        
        // 優先度の高い順にデバイスが存在するか確認し、最初に見つかったものを採用する
        for type in preferredTypes {
            let discoverySession = AVCaptureDevice.DiscoverySession(
                deviceTypes: [type],
                mediaType: .video,
                position: position
            )
            if let device = discoverySession.devices.first {
                selectedDevice = device
                break
            }
        }
        
        guard let device = selectedDevice else {
            print("❌ [CameraSessionManager] No suitable camera found at position \(position == .front ? "FRONT" : "BACK")")
            return
        }
        
        self.minZoom = device.minAvailableVideoZoomFactor
        self.maxZoom = min(device.maxAvailableVideoZoomFactor, 10.0) // Cap at 10x for usability
        self.zoomSwitchFactors = device.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
        
        session.beginConfiguration() // 明示的に設定開始
        do {
            // フォーカス・露出等の基本設定を適用
            try configureDevice(device)

            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
            }
            
            // setup内でのフォーカス設定を削除し、start()後の安定したタイミングに移動します
            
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
            
            // 2. ハードウェア設定をシンプルに適用 (プリセット・キックを排除し安定性を優先)
            if let input = self.session?.inputs.first as? AVCaptureDeviceInput {
                let device = input.device
                print("🔍 [CameraSessionManager] Starting with: \(device.localizedName) (Range: \(device.minAvailableVideoZoomFactor)-\(device.maxAvailableVideoZoomFactor))")
                
                do {
                    try device.lockForConfiguration()
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                        print("✅ [CameraSessionManager] Focus mode: continuousAutoFocus")
                    }
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                        print("✅ [CameraSessionManager] Exposure mode: continuousAutoExposure")
                    }
                    device.unlockForConfiguration()
                } catch {
                    print("❌ [CameraSessionManager] Configuration error: \(error)")
                }
            }
            
            // 3. 初期ズーム設定 (動作確認のため、1.0に固定)
            self.setZoom(factor: 1.0)
            print("✅ [CameraSessionManager] Initial zoom set to 1.0")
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
        
        // 撮影直前のフォーカス・ズーム状態をログ出力して原因を特定する
        if let input = session?.inputs.first as? AVCaptureDeviceInput {
            let device = input.device
            print("📸 [CaptureSessionManager] Pre-capture diagnostics:")
            print(" - Focus Mode: \(device.focusMode.rawValue)")
            print(" - Is Adjusting Focus: \(device.isAdjustingFocus)")
            print(" - Lens Position: \(device.lensPosition)")
            print(" - Zoom Factor: \(device.videoZoomFactor)")
            print(" - Active Format: \(device.activeFormat)")
        }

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
    
    func getDisplayZoom(for factor: CGFloat) -> String {
        guard let firstSwitch = zoomSwitchFactors.first else {
            return String(format: "%.1fx", factor)
        }
        // On modern iPhones with virtual devices, the first switch (Main lens) is typically 2.0.
        // API 1.0 -> 0.5x, API 2.0 -> 1.0x.
        let userZoom = factor / firstSwitch
        return String(format: "%.1fx", userZoom)
    }

    func setZoom(factor: CGFloat) {
        guard let session = self.session else {
            print("❌ [CameraSessionManager] No session")
            return
        }
        
        print("🔍 [CameraSessionManager] Zoom Request: \(factor) | Session Running: \(session.isRunning)")
        
        guard let input = session.inputs.first as? AVCaptureDeviceInput else {
            print("❌ [CameraSessionManager] No active device for zoom")
            return
        }
        let device = input.device
        
        do {
            try device.lockForConfiguration()
            
            let minZ = device.minAvailableVideoZoomFactor
            let maxZ = device.maxAvailableVideoZoomFactor
            
            // Rangeが 1.0-1.0 の場合、ハードウェアがまだ準備できていない可能性があるため
            // 範囲チェックをバイパスして値を設定し、強制的に適用させる
            let targetZoom = (maxZ <= 1.0) ? factor : max(minZ, min(factor, maxZ))
            
            device.videoZoomFactor = targetZoom
            
            print("🔍 [CameraSessionManager] Zoom: \(factor) -> Applied: \(device.videoZoomFactor) (Range: \(minZ)-\(maxZ))")
            
            device.unlockForConfiguration()
        } catch {
            print("❌ [CameraSessionManager] Zoom lock error: \(error)")
        }
    }
}
