import SwiftUI

struct MemorialFlowView: View {
    @ObservedObject var manager: MemorialPhotoManager
    var onCaptureBackground: () -> Void
    var onCaptureSelfie: () -> Void
    var onDismiss: () -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Text("⛩️ 記念写真作成")
                .font(.title)
                .fontWeight(.bold)
            
            switch manager.currentStep {
            case .idle:
                Text("神社と自分の写真を組み合わせて、特別な一枚を作りましょう！")
                Button("スタート") {
                    manager.currentStep = .captureBackground
                }
                .buttonStyle(.borderedProminent)
                
            case .captureBackground:
                VStack(spacing: 15) {
                    Text("ステップ 1/2: 名所を撮影してください")
                        .font(.headline)
                    Image(systemName: "camera.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.gray)
                    Button("名所を撮影する") {
                        onCaptureBackground()
                    }
                    .buttonStyle(.borderedProminent)
                }
                
            case .captureSelfie:
                VStack(spacing: 15) {
                    Text("ステップ 2/2: あなたを撮影してください")
                        .font(.headline)
                    Image(systemName: "person.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.gray)
                    Button("自撮りモードへ") {
                        onCaptureSelfie()
                    }
                    .buttonStyle(.borderedProminent)
                }
                
            case .processing:
                VStack(spacing: 15) {
                    ProgressView()
                    Text("AIが人物を切り抜き、合成しています...")
                        .font(.subheadline)
                }
                
            case .result:
                VStack(spacing: 15) {
                    if let finalImg = manager.finalCompositePhoto {
                        Image(uiImage: finalImg)
                            .resizable()
                            .scaledToFit()
                            .cornerRadius(15)
                            .shadow(radius: 10)
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("メッセージを添えて送る")
                            .font(.caption)
                            .foregroundColor(.gray)
                        TextField("メッセージを入力...", text: $manager.shareMessage)
                            .textFieldStyle(.roundedBorder)
                            .padding(.horizontal)
                    }
                    
                    VStack(spacing: 15) {
                        HStack {
                            Button("キャンセル") {
                                manager.reset()
                                onDismiss()
                            }
                            .padding(.horizontal)
                            
                            Button("もう一度") {
                                manager.reset()
                                manager.currentStep = .idle
                            }
                            .padding(.horizontal)
                            
                            Button("保存して閉じる") {
                                manager.saveResult()
                                manager.reset()
                                onDismiss()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        
                        if let finalImg = manager.finalCompositePhoto {
                            Button(action: {
                                SharingService.shared.shareImage(finalImg, message: manager.shareMessage)
                            }) {
                                Label("今すぐ友達に送る", systemImage: "square.and.arrow.up")
                                    .fontWeight(.medium)
                                    .foregroundColor(.white)
                            }
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(Color.blue) // Generic share color
                            .cornerRadius(10)
                        }
                    }
                }
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }
}