import SwiftUI
import AVFoundation

struct SelfieCameraView: View {
    @StateObject private var manager = CameraSessionManager(position: .front)
    var onCaptured: ((UIImage) -> Void)? = nil
    var onDismiss: () -> Void
    
    var body: some View {
        ZStack {
            if let session = manager.session {
                CameraPreview(session: session)
                    .edgesIgnoringSafeArea(.all)
            } else {
                Color.black.edgesIgnoringSafeArea(.all)
            }
            
            VStack {
                HStack {
                    Spacer()
                    Button("キャンセル") {
                        onDismiss()
                    }
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.white)
                    .shadow(radius: 2)
                    .frame(minWidth: 180, minHeight: 70)
                    .background(Color.clear) // ヒットエリアを確保しつつ透明に
                    .contentShape(Rectangle())
                }
                .padding(.top, 40) // 少し上に移動
                .padding(.leading)
                .padding(.trailing, 5) // さらに右へ寄せて配置

                Spacer()
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        Button(action: {
                            manager.capture()
                        }) {
                            Image(systemName: "camera.shutter.button.fill")
                                .font(.system(size: 40))
                                .foregroundColor(.white)
                                .padding(12)
                                .background(Color.black.opacity(0.5))
                                .clipShape(Circle())
                        }
                        Text("シャッターを押して撮影し、結果を確認してください")
                            .font(.caption)
                            .foregroundColor(.white)
                            .shadow(radius: 2)
                    }
                    .padding()
                    Spacer()
                }
                .padding(30)
            }
        }
        .onAppear {
            print("🤳 [SelfieCameraView] Appeared. Starting front camera session...")
            manager.start()
            manager.onImageCaptured = { image in
                if let img = image {
                    CaptureService.shared.saveImg(img)
                    onCaptured?(img)
                    print("✅ [SelfieCameraView] Selfie captured and sent back.")
                }
            }
        }

    }
}

// カメラプレビュー用のUIViewRepresentable
class CameraPreviewUIView: UIView {
    var session: AVCaptureSession? {
        didSet {
            setupLayer()
        }
    }
    
    private var previewLayer: AVCaptureVideoPreviewLayer?

    override func layoutSubviews() {
        super.layoutSubviews()
        previewLayer?.frame = self.bounds
    }
    
    private func setupLayer() {
        // 既存のレイヤーを削除して、重複表示（ランダムな写真のように見える現象）を防ぐ
        previewLayer?.removeFromSuperlayer()
        
        guard let session = session else { return }
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        
        if let connection = layer.connection {
            connection.videoOrientation = .portrait
        }
        self.layer.addSublayer(layer)
        layer.frame = self.bounds
        self.previewLayer = layer
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    
    func makeUIView(context: Context) -> UIView {
        let view = CameraPreviewUIView()
        view.session = session
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {}
}

// 撮影完了を処理するデリゲート
class CameraCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    var completion: (UIImage?) -> Void
    
    init(completion: @escaping (UIImage?) -> Void) {
        self.completion = completion
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let data = photo.fileDataRepresentation(), let image = UIImage(data: data) {
            completion(image)
        } else {
            print("❌ [CameraCaptureDelegate] Photo processing failed.")
            completion(nil)
        }
    }
}
