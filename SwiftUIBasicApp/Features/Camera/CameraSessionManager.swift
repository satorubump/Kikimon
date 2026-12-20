import AVFoundation
import UIKit
import SwiftUI
import Combine

class CameraSessionManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate {
    @Published var session: AVCaptureSession?
    @Published var photoOutput: AVCapturePhotoOutput?
    @Published var movieOutput: AVCaptureMovieFileOutput?
    @Published var isRecording = false
    
    private var device: AVCaptureDevice? // デバイスを保持して効率的に設定を変更できるようにする
    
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
        self.device = device // 保持
        
        do {
            // フォーカス・露出等の基本設定を適用
            try configureDevice(device)

            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
            }
            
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
            
            session.commitConfiguration()
        } catch {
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
            self.session?.startRunning()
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
        guard let device = self.device else { return }
        do {
            try device.lockForConfiguration()
            let clampedFactor = max(1.0, min(factor, device.activeFormat.videoMaxZoomFactor))
            device.videoZoomFactor = clampedFactor
            device.unlockForConfiguration()
        } catch {
            print("❌ [CameraSessionManager] Zoom error: \(error)")
        }
    }
}
