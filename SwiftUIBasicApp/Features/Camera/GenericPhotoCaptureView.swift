import SwiftUI
import AVFoundation
import AudioToolbox

struct GenericPhotoCaptureView: View {
    enum CaptureMode { case photo, video }
    
    let position: AVCaptureDevice.Position
    var onCaptured: (UIImage?, URL?) -> Void // Review 経由で渡すため、型を変更
    var onDismiss: () -> Void
    
    @StateObject private var manager: CameraSessionManager
    @State private var isFlashing = false
    @State private var zoomFactor: Double = 1.0
    @State private var mode: CaptureMode = .photo
    @State private var showingReview = false
    @State private var tempImage: UIImage?
    @State private var tempVideoURL: URL?
    
    init(position: AVCaptureDevice.Position, onCaptured: @escaping (UIImage?, URL?) -> Void, onDismiss: @escaping () -> Void) {
        self.position = position
        self.onCaptured = onCaptured
        self.onDismiss = onDismiss
        _manager = StateObject(wrappedValue: CameraSessionManager(position: position))
    }
    
    var body: some View {
        ZStack {
            if let session = manager.session {
                CameraPreview(session: session, onZoomChanged: { newZoom in
                    zoomFactor = Double(newZoom)
                    manager.setZoom(factor: newZoom)
                })
                    .edgesIgnoringSafeArea(.all)
            } else {
                Color.black.edgesIgnoringSafeArea(.all)
            }
            
            if isFlashing {
                Color.white.edgesIgnoringSafeArea(.all).opacity(0.8).transition(.opacity)
            }
            
            VStack {
                HStack {
                    Spacer()
                    Button("キャンセル") { onDismiss() }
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
                
                // --- Zoom Slider ---
                if mode == .photo {
                    VStack {
                        HStack(spacing: 15) {
                            Text("ズーム: \(manager.getDisplayZoom(for: CGFloat(zoomFactor)))")
                                .font(.caption).foregroundColor(.white).shadow(radius: 2)
                            
                            // Quick Zoom Buttons
                            if manager.zoomSwitchFactors.count >= 1 {
                                Button("0.5x") {
                                    zoomFactor = Double(manager.minZoom)
                                    manager.setZoom(factor: manager.minZoom)
                                }
                                .font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                                .padding(6).background(Color.black.opacity(0.5)).clipShape(RoundedRectangle(cornerRadius: 5))
                                
                                Button("1x") {
                                    let val = manager.zoomSwitchFactors[0]
                                    zoomFactor = Double(val)
                                    manager.setZoom(factor: val)
                                }
                                .font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                                .padding(6).background(Color.black.opacity(0.5)).clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                            
                            if manager.zoomSwitchFactors.count >= 2 {
                                Button("3x") {
                                    let val = manager.zoomSwitchFactors[1]
                                    zoomFactor = Double(val)
                                    manager.setZoom(factor: val)
                                }
                                .font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                                .padding(6).background(Color.black.opacity(0.5)).clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                        }
                        .padding(.bottom, 5)
                        
                        Slider(value: $zoomFactor, in: Double(manager.minZoom)...Double(manager.maxZoom), step: 0.1)
                            .accentColor(.white)
                            .padding(.horizontal, 40)
                            .onChange(of: zoomFactor) { newValue in
                                manager.setZoom(factor: CGFloat(newValue))
                            }
                    }
                    .padding(.bottom, 20)
                }
                
                HStack {
                    Spacer()
                    VStack(spacing: 15) {
                        // Mode Switcher
                        Picker("Mode", selection: $mode) {
                            Text("写真").tag(CaptureMode.photo)
                            Text("動画").tag(CaptureMode.video)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 150)
                        .padding(.bottom, 10)

                        // Capture Button
                        Button(action: {
                            if mode == .photo { takePhoto() } else { toggleVideo() }
                        }) {
                            ZStack {
                                if mode == .video && manager.isRecording {
                                    Circle().fill(Color.red).frame(width: 30, height: 30)
                                } else {
                                    Image(systemName: mode == .photo ? "camera.shutter.button.fill" : "record.circle")
                                        .font(.system(size: 40)).foregroundColor(.white)
                                        .padding(12).background(Color.black.opacity(0.5)).clipShape(Circle())
                                }
                            }
                        }
                        
                        Text(mode == .photo ? "シャッターを押して撮影してください" : (manager.isRecording ? "停止して保存します" : "録画ボタンを押して開始してください"))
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
            setupCallbacks()
            manager.start()
            zoomFactor = Double(manager.minZoom)
        }

        .sheet(isPresented: $showingReview) {
            MediaReviewSheet(image: tempImage, videoURL: tempVideoURL, onAccept: { img, url in
                showingReview = false
                onCaptured(img, url)
            }, onDiscard: {
                showingReview = false
                // clear temps if needed
            })
        }
    }
    
    private func setupCallbacks() {
        manager.onImageCaptured = { img in
            DispatchQueue.main.async {
                self.tempImage = img
                self.tempVideoURL = nil
                self.showingReview = true
            }
        }
        manager.onVideoCaptured = { url in
            DispatchQueue.main.async {
                self.tempVideoURL = url
                self.tempImage = nil
                self.showingReview = true
            }
        }
    }
    
    private func takePhoto() {
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.prepare()
        generator.impactOccurred()
        AudioServicesPlaySystemSound(1108)
        withAnimation(.easeInOut(duration: 0.05)) { isFlashing = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            withAnimation(.easeInOut(duration: 0.1)) { isFlashing = false }
        }
        manager.capturePhoto()
    }
    
    private func toggleVideo() {
        if manager.isRecording {
            manager.stopRecording()
        } else {
            manager.startRecording()
        }
    }
}
