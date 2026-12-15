import SwiftUI
import AVFoundation
import AudioToolbox

struct GenericPhotoCaptureView: View {
    let position: AVCaptureDevice.Position
    var onCaptured: (UIImage) -> Void
    var onDismiss: () -> Void
    
    @StateObject private var manager: CameraSessionManager
    @State private var isFlashing = false
    
    init(position: AVCaptureDevice.Position, onCaptured: @escaping (UIImage) -> Void, onDismiss: @escaping () -> Void) {
        self.position = position
        self.onCaptured = onCaptured
        self.onDismiss = onDismiss
        _manager = StateObject(wrappedValue: CameraSessionManager(position: position))
    }
    
    var body: some View {
        ZStack {
            if let session = manager.session {
                CameraPreview(session: session)
                    .edgesIgnoringSafeArea(.all)
            } else {
                Color.black.edgesIgnoringSafeArea(.all)
            }
            
            // 撮影時のフラッシュ演出 (視覚的フィードバック)
            if isFlashing {
                Color.white
                    .edgesIgnoringSafeArea(.all)
                    .opacity(0.8) // 不透明度を上げてより明確にする
                    .transition(.opacity)
            }
            
            VStack {
                HStack {
                    Spacer()
                    Button("キャンセル") { onDismiss() }
                        .padding().background(.ultraThinMaterial).cornerRadius(10)
                }
                .padding()
                
                Spacer()
                
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        Button(action: takePhoto) {
                            Image(systemName: "camera.shutter.button.fill")
                                .font(.system(size: 40)).foregroundColor(.white)
                                .padding(12).background(Color.black.opacity(0.5)).clipShape(Circle())
                        }
                        Text("シャッターを押して撮影し、次へ進んでください")
                            .font(.caption)
                            .foregroundColor(.white)
                            .shadow(radius: 2)
                    }
                    .padding()
                    Spacer()
                }
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            manager.start()
            manager.onImageCaptured = { img in
                if let img = img {
                    print("✅ [GenericPhotoCaptureView] Photo captured successfully. Calling onCaptured.")
                    DispatchQueue.main.async {
                        onCaptured(img)
                    }
                } else {
                    print("❌ [GenericPhotoCaptureView] Photo capture failed (nil image).")
                }
            }
        }
    }
    
    private func takePhoto() {
        print("📸 [GenericPhotoCaptureView] Shutter pressed! Triggering feedback...")
        
        // 1. 触覚フィードバック (タプティック) - より確実に動作するよう設定
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.prepare()
        generator.impactOccurred()
        
        // 2. シャッター音の再生
        AudioServicesPlaySystemSound(1108)
        
        // 3. 視覚的なフラッシュ演出 - アニメーションをより明確に
        withAnimation(.easeInOut(duration: 0.05)) {
            isFlashing = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            withAnimation(.easeInOut(duration: 0.1)) {
                isFlashing = false
            }
        }
        
        manager.capture()
    }
}