import SwiftUI
import AVFoundation

struct SelfieCameraView: View {
    @StateObject private var manager = CameraSessionManager(position: .front)
    var onCaptured: ((UIImage) -> Void)? = nil
    var onDismiss: () -> Void
    
    @State private var showingReview = false
    @State private var tempImage: UIImage?
    
    var body: some View {
        ZStack {
            if let session = manager.session {
                CameraPreview(session: session, onZoomChanged: nil)
                    .edgesIgnoringSafeArea(.all)
            } else {
                Color.black.edgesIgnoringSafeArea(.all)
            }
            
            VStack {
                HStack {
                    Spacer()
                    Button("btn_cancel") {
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
                        Text("guide_shutter_selfie")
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
        .sheet(isPresented: $showingReview) {
            MediaReviewSheet(image: tempImage, videoURL: nil, confirmButtonLabel: String(localized: "btn_adopt_next"), onAccept: { img, _ in
                showingReview = false
                if let img = img {
                    CaptureService.shared.saveImg(img)
                    onCaptured?(img)
                }
            }, onDiscard: {
                showingReview = false
                tempImage = nil
            })
        }
        .onAppear {
            print("🤳 [SelfieCameraView] Appeared. Starting front camera session...")
            manager.start()
            manager.onImageCaptured = { image in
                if let img = image {
                    self.tempImage = img
                    self.showingReview = true
                    print("🤳 [SelfieCameraView] Selfie captured. Showing review...")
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
    
    var onZoomChanged: ((CGFloat) -> Void)?
    private var baseZoom: CGFloat = 1.0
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
        
        // ピンチジェスチャーの追加
        let pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        self.addGestureRecognizer(pinchGesture)
    }
    
    @objc func handlePinch(_ g: UIPinchGestureRecognizer) {
        guard let session = session,
              let input = session.inputs.first as? AVCaptureDeviceInput else { return }
        let device = input.device
        
        switch g.state {
        case .began:
            baseZoom = device.videoZoomFactor
        case .changed:
            let target = baseZoom * g.scale
            // ズーム範囲の制限
            let clamped = min(max(target, device.minAvailableVideoZoomFactor),
                              device.maxAvailableVideoZoomFactor)
            
            // 直接デバイスを操作するのではなく、コールバックを通じてマネージャーに通知する
            // これにより、UI（スライダー）との同期が可能になる
            onZoomChanged?(clamped)
        default: break
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var onZoomChanged: ((CGFloat) -> Void)?
    
    func makeUIView(context: Context) -> UIView {
        let view = CameraPreviewUIView()
        view.session = session
        view.onZoomChanged = onZoomChanged
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        if let view = uiView as? CameraPreviewUIView {
            view.onZoomChanged = onZoomChanged
        }
    }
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
