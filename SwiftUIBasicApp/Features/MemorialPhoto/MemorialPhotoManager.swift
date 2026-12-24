import UIKit
import SwiftUI
import Combine

class MemorialPhotoManager: ObservableObject {
    @Published var backgroundPhoto: UIImage?
    @Published var selfiePhoto: UIImage?
    @Published var finalCompositePhoto: UIImage?
    @Published var currentStep: Step = .captureBackground
    @Published var isProcessing = false
    @Published var shareMessage: String = "⛩️ 記念撮影しました！"
    
    enum Step {
        case captureBackground
        case captureSelfie
        case processing
        case result
    }
    
    func setBackground(_ image: UIImage) {
        print("📦 [MemorialPhotoManager] Setting background photo...")
        self.backgroundPhoto = image
        self.currentStep = .captureSelfie
        print("✅ [MemorialPhotoManager] Background set and step updated to .captureSelfie")
    }
    
    func setSelfie(_ image: UIImage) {
        self.selfiePhoto = image
        self.currentStep = .processing
        processComposite()
    }
    
    private func processComposite() {
        guard let bg = backgroundPhoto, let selfie = selfiePhoto else {
            self.currentStep = .captureBackground
            return
        }
        
        isProcessing = true
        
        // 1. 自撮り写真を切り抜き
        ImageProcessingService.shared.removeBackground(from: selfie) { [weak self] cutout in
            guard let cutout = cutout else {
                print("❌ [MemorialPhotoManager] Cutout failed.")
                DispatchQueue.main.async {
                    self?.currentStep = .captureBackground
                    self?.isProcessing = false
                }
                return
            }
            
            // 【デバッグ用】切り抜き後の画像を保存して確認 (背景スレッドで実行可能)
            CaptureService.shared.saveImg(cutout)
            print("💾 [MemorialPhotoManager] Saved debug cutout image.")

            // 2. 背景と合成
            ImageProcessingService.shared.composite(person: cutout, background: bg) { final in
                DispatchQueue.main.async {
                    self?.finalCompositePhoto = final
                    
                    // 合成完了時に全画面広告を表示 (Mock)
                    AdsManager.shared.showInterstitialAd {
                        self?.currentStep = .result
                        self?.isProcessing = false
                    }
                }
            }
        }
    }
    
    func saveResult() {
        guard let finalImg = finalCompositePhoto else { return }
        CaptureService.shared.saveImg(finalImg)
    }

    func reset() {
        backgroundPhoto = nil
        selfiePhoto = nil
        finalCompositePhoto = nil
        currentStep = .captureBackground
        isProcessing = false
    }
}
