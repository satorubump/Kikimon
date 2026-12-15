import AVFoundation
import UIKit
import SwiftUI
import Combine

class CameraSessionManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published var session: AVCaptureSession?
    @Published var photoOutput: AVCapturePhotoOutput?
    var onImageCaptured: ((UIImage?) -> Void)?
    let position: AVCaptureDevice.Position
    
    init(position: AVCaptureDevice.Position) {
        self.position = position
        super.init()
        setup()
    }
    
    func setup() {
        let session = AVCaptureSession()
        self.session = session
        
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else {
            print("❌ [CameraSessionManager] Camera not found at position \(position == .front ? "FRONT" : "BACK")")
            return
        }
        print("✅ [CameraSessionManager] Initializing camera at position: \(position == .front ? "FRONT" : "BACK")")
        
        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
            }
            
            let output = AVCapturePhotoOutput()
            if session.canAddOutput(output) {
                session.addOutput(output)
                self.photoOutput = output
            }
            
            session.commitConfiguration()
        } catch {
            print("❌ [CameraSessionManager] Setup error: \(error)")
        }
    }
    
    func start() {
        DispatchQueue.global(qos: .userInitiated).async {
            self.session?.startRunning()
        }
    }

    func stop() {
        DispatchQueue.global(qos: .userInitiated).async {
            self.session?.stopRunning()
        }
    }

    deinit {
        stop()
    }
    
    func capture() {
        guard let output = photoOutput else { return }
        let settings = AVCapturePhotoSettings()
        output.capturePhoto(with: settings, delegate: self)
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let data = photo.fileDataRepresentation(), let image = UIImage(data: data) {
            onImageCaptured?(image)
        } else {
            print("❌ [CameraSessionManager] Photo processing failed.")
            onImageCaptured?(nil)
        }
    }
}