import UIKit

class SharingService {
    static let shared = SharingService()
    private init() {}
    
    /// 画像をシステムシェアシートで共有する
    func shareImage(_ image: UIImage, message: String? = nil) {
        // メモリ上のUIImageではなく、一時ファイルとして保存してURLを渡すことで、
        // InstagramやFacebookなどのアプリが認識しやすくなる場合があります。
        
        guard let data = image.jpegData(compressionQuality: 0.8) else {
            print("❌ [SharingService] Failed to convert image to JPEG data")
            return
        }
        
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("shared_memorial_photo.jpg")
        do {
            try data.write(to: tempURL)
        } catch {
            print("❌ [SharingService] Failed to write image to temp file: \(error)")
            return
        }
        
        var itemsToShare: [Any] = [tempURL]
        if let msg = message {
            itemsToShare.append(msg)
        }
        
        let activityViewController = UIActivityViewController(activityItems: itemsToShare, applicationActivities: nil)
        
        // iPadなどの場合、popoverの提示先を指定する必要があるため、ルートビューコントローラを検索して設定する
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootViewController = windowScene.windows.first?.rootViewController {
            
            if let popoverController = activityViewController.popoverPresentationController {
                popoverController.sourceView = rootViewController.view
                popoverController.sourceRect = CGRect(x: rootViewController.view.bounds.midX, y: rootViewController.view.bounds.midY, width: 0, height: 0)
                popoverController.permittedArrowDirections = []
            }
            
            rootViewController.present(activityViewController, animated: true, completion: nil)
        }
    }
}
