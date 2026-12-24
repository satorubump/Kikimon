import AVFoundation
import UIKit
import SwiftUI
import Combine

class CameraSessionManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate {
    @Published var session: AVCaptureSession?
    @Published var photoOutput: AVCapturePhotoOutput?
    @Published var movieOutput: AVCaptureMovieFileOutput?
    @Published var isRecording = false
    var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    @Published var minZoom: CGFloat = 1.0
    @Published var maxZoom: CGFloat = 8.0
    @Published var zoomSwitchFactors: [CGFloat] = []
    
    var suggestedDisplayFactors: [CGFloat] {
        let base = zoomSwitchFactors.first ?? 1.0
        let allPossible: [CGFloat] = [0.5, 1.0, 2.0, 4.0, 8.0]
        return allPossible.filter { $0 * base <= maxZoom }
    }
    
    var onImageCaptured: ((UIImage?) -> Void)?
    var onVideoCaptured: ((URL) -> Void)?
    let position: AVCaptureDevice.Position
    
    init(position: AVCaptureDevice.Position) {
        self.position = position
        super.init()
        setup()
    }
    
    func setup() {
        print("🛠 [CameraSessionManager] Setting up session for position: \(position == .back ? "Back" : "Front")")
        let session = AVCaptureSession()
        session.sessionPreset = .photo
        self.session = session
        
        let preferredTypes: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera,
            .builtInDualWideCamera,
            .builtInDualCamera,
            .builtInWideAngleCamera
        ]
        
        var selectedDevice: AVCaptureDevice?
        for type in preferredTypes {
            let discoverySession = AVCaptureDevice.DiscoverySession(
                deviceTypes: [type],
                mediaType: .video,
                position: position
            )
            if let device = discoverySession.devices.first {
                selectedDevice = device
                print("✅ [CameraSessionManager] Found device of type: \(type)")
                break
            }
        }
        
        guard let device = selectedDevice else {
            print("❌ [CameraSessionManager] No suitable device found for position \(position == .back ? "Back" : "Front")")
            return 
        }
        
        self.minZoom = device.minAvailableVideoZoomFactor
        self.maxZoom = min(device.maxAvailableVideoZoomFactor, 10.0)
        self.zoomSwitchFactors = device.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
        
        session.beginConfiguration()
        do {
            // フォーカス・露出等の基本設定を適用
            try configureDevice(device)

            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
                print("✅ [CameraSessionManager] Input added successfully")
            } else {
                print("❌ [CameraSessionManager] Cannot add input to session")
            }
            
            session.sessionPreset = .photo 
            
            let photoOutput = AVCapturePhotoOutput()
            if session.canAddOutput(photoOutput) {
                session.addOutput(photoOutput)
                self.photoOutput = photoOutput
                print("✅ [CameraSessionManager] Photo output added successfully")
            } else {
                print("❌ [CameraSessionManager] Cannot add photo output")
            }
            
            let movieOutput = AVCaptureMovieFileOutput()
            if session.canAddOutput(movieOutput) {
                session.addOutput(movieOutput)
                self.movieOutput = movieOutput
                print("✅ [CameraSessionManager] Movie output added successfully")
            } else {
                print("❌ [CameraSessionManager] Cannot add movie output")
            }
            session.commitConfiguration()
        } catch {
            print("❌ [CameraSessionManager] Failed to create device input: \(error)")
            session.commitConfiguration()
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
            print("🚀 [CameraSessionManager] Starting session...")
            // 権限チェック
            let authStatus = AVCaptureDevice.authorizationStatus(for: .video)
            print("🔐 [CameraSessionManager] Camera Authorization Status: \(authStatus.rawValue)")
            
            // 1. セッション開始
            if let session = self.session {
                print("⏳ [CameraSessionManager] Attempting to start session...")
                // ARKitなどの他リソース解放時間を確保するためのわずかな待機
                Thread.sleep(forTimeInterval: 0.2)
                
                session.startRunning()
                print("✅ [CameraSessionManager] session.startRunning() completed")
            } else {
                print("❌ [CameraSessionManager] Session is nil, cannot startRunning")
            }
            
            // ズーム係数の同期 (セッション開始後の最新の状態を反映)
            if let input = self.session?.inputs.first as? AVCaptureDeviceInput {
                let device = input.device
                let factors = device.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
                DispatchQueue.main.async {
                    self.zoomSwitchFactors = factors
                }
            }
            
            // 2. 光学ズーム範囲のセットアップ
            self.setupZoomRange()
            
            // 3. ハードウェア設定
            if let input = self.session?.inputs.first as? AVCaptureDeviceInput {
                let device = input.device
                do {
                    try device.lockForConfiguration()
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                    device.unlockForConfiguration()
                } catch {
                    print("❌ [CameraSessionManager] Configuration error: \(error)")
                }
            }
            
            // 4. 初期ズーム設定
            self.setZoom(factor: 1.0)
        }
    }

    /// 光学ズーム上限を計算し、ズーム範囲を確定させる
    private func setupZoomRange() {
        guard let input = self.session?.inputs.first as? AVCaptureDeviceInput else { return }
        let device = input.device
        
        let minZoom = device.minAvailableVideoZoomFactor
        let hardwareMax = device.maxAvailableVideoZoomFactor
        let baseZoom = device.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) } ?? 1.0
        let targetInternalMax = 8.0 * baseZoom
        let opticalMax = device.opticalMaxZoomFactor
        let finalMax = min(max(opticalMax, targetInternalMax), hardwareMax)
        
        DispatchQueue.main.async {
            self.minZoom = minZoom
            self.maxZoom = finalMax
        }
    }

    func setupRotationCoordinator(previewLayer: AVCaptureVideoPreviewLayer) {
        guard let input = self.session?.inputs.first as? AVCaptureDeviceInput else { return }
        self.rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: input.device, previewLayer: previewLayer)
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
        
        if let connection = output.connection(with: .video), let coordinator = rotationCoordinator {
            connection.videoRotationAngle = coordinator.videoRotationAngleForHorizonLevelCapture
        }
        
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
        let base = zoomSwitchFactors.first ?? 1.0
        

        let userZoom = factor / base
        let roundedZoom = (userZoom * 10).rounded() / 10.0
        return String(format: "%.1fx", roundedZoom)
    }

    func setZoom(factor: CGFloat) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let input = self.session?.inputs.first as? AVCaptureDeviceInput else { return }
            let device = input.device
            let clamped = max(self.minZoom, min(factor, self.maxZoom))
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = clamped
                device.unlockForConfiguration()
            } catch {
                // Silent error
            }
        }
    }
}

extension AVCaptureDevice {
    /// 光学ズームの上限(デバイスのzoomFactor基準)
    var opticalMaxZoomFactor: CGFloat {
        let formatMax = activeFormat.videoMaxZoomFactor
        let upscale = activeFormat.videoZoomFactorUpscaleThreshold

        // 仮想デバイス(複数レンズ)の場合
        if let lastSwitch = virtualDeviceSwitchOverVideoZoomFactors.last {
            let teleStart = CGFloat(truncating: lastSwitch)
            // 望遠レンズ等倍から、アップスケール開始までが光学範囲
            return min(max(upscale, teleStart), formatMax)
        }
        // 単眼の場合
        return min(max(upscale, 1.0), formatMax)
    }
}
