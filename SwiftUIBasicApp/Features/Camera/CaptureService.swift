import UIKit
import RealityKit
import ARKit
import Photos
import AudioToolbox
import Combine

class CaptureService: ObservableObject {
    static let shared = CaptureService()
    @Published var statusMessage: String?
    weak var currentARView: ARView?
    private init() {}

    func stopARSession() {
        if let arView = currentARView {
            arView.session.pause()
            currentARView = nil
        }
    }
    
    func takePhoto() {
        guard let arView = currentARView else { return }
        
        // 1. シャッター音の再生
        AudioServicesPlaySystemSound(1108)
        
        // 2. 触覚フィードバック (タプティック)
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.prepare()
        generator.impactOccurred()
        
        print("📸 [CaptureService] Scenic photo captured! Triggering feedback...")
        
        DispatchQueue.main.async {
            self.statusMessage = String(localized: "msg_scenic_saved")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.statusMessage = nil
            }
        }
        
        arView.snapshot(saveToHDR: false) { img in
            if let image = img {
                self.saveImg(image)
                print("✅ [CaptureService] Snapshot saved successfully.")
            } else {
                print("❌ [CaptureService] Failed to capture snapshot.")
            }
        }
    }
    
    func saveImg(_ image: UIImage) {
        PHPhotoLibrary.requestAuthorization { status in
            guard status == .authorized || status == .limited else {
                print("❌ [CaptureService] Photo library access denied.")
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { success, error in
                if success {
                    print("✅ [CaptureService] Photo saved to library.")
                } else if let error = error {
                    print("❌ [CaptureService] Error saving photo: \(error.localizedDescription)")
                }
            }
        }
    }
    
    func saveVideo(url: URL) {
        PHPhotoLibrary.requestAuthorization { status in
            guard status == .authorized || status == .limited else {
                print("❌ [CaptureService] Photo library access denied.")
                return
            }
            PHPhotoLibrary.shared().performChanges({
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { success, error in
                if success {
                    print("✅ [CaptureService] Video saved to library.")
                } else if let error = error {
                    print("❌ [CaptureService] Error saving video: \(error.localizedDescription)")
                }
            }
        }
    }
}