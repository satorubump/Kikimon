import SwiftUI
import AVFoundation
import AudioToolbox

struct GenericPhotoCaptureView: View {
    enum CaptureMode { case photo, video }
    
    let position: AVCaptureDevice.Position
    let enableVideo: Bool
    var confirmLabel: String
    var onCaptured: (UIImage?, URL?) -> Void // Review 経由で渡すため、型を変更
    var onDismiss: () -> Void
    
    @StateObject private var manager: CameraSessionManager
    @State private var isFlashing = false
    @State private var zoomFactor: CGFloat = 1.0
    @State private var mode: CaptureMode = .photo
    @State private var showingReview = false
    @State private var tempImage: UIImage?
    @State private var tempVideoURL: URL?
    
    init(position: AVCaptureDevice.Position, enableVideo: Bool = true, confirmLabel: String = "採用して次へ", onCaptured: @escaping (UIImage?, URL?) -> Void, onDismiss: @escaping () -> Void) {
        print("📸 [GenericPhotoCaptureView] Init called. Position: \(position == .back ? "Back" : "Front")")
        self.position = position
        self.enableVideo = enableVideo
        self.confirmLabel = confirmLabel
        self.onCaptured = onCaptured
        self.onDismiss = onDismiss
        _manager = StateObject(wrappedValue: CameraSessionManager(position: position))
    }
    
    var body: some View {
        let _ = print("📸 [GenericPhotoCaptureView] Body rendering. session is \(manager.session == nil ? "nil" : "non-nil")")
        ZStack {
            if manager.session != nil {
                CameraPreview(manager: manager, onZoomChanged: { newZoom in
                    let clampedZoom = max(manager.minZoom, min(newZoom, manager.maxZoom))
                    zoomFactor = clampedZoom
                    manager.setZoom(factor: clampedZoom)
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
                    Button("btn_cancel") { onDismiss() }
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
                VStack {
                    VStack(spacing: 10) {
                        Text(String(format: String(localized: "label_zoom"), manager.getDisplayZoom(for: zoomFactor)))
                            .font(.system(size: 14, weight: .medium)).foregroundColor(.white).shadow(radius: 2)
                        
                        // Quick Zoom Buttons
                        HStack(spacing: 15) {
                            ForEach(manager.suggestedDisplayFactors, id: \.self) { factor in
                                quickZoomButton(for: factor)
                            }
                        }
                    }
                    .padding(.bottom, 5)
                    
                    Slider(value: $zoomFactor, in: manager.minZoom...manager.maxZoom, step: 0.1)
                        .accentColor(.white)
                        .padding(.horizontal, 40)
                        .onChange(of: zoomFactor) { newValue in
                            manager.setZoom(factor: newValue)
                        }
                }
                .padding(.bottom, 20)
                
                HStack {
                    Spacer()
                    VStack(spacing: 15) {
                        // Mode Switcher
                        if enableVideo {
                            Picker("Mode", selection: $mode) {
                                Text("mode_photo").tag(CaptureMode.photo)
                                Text("mode_video").tag(CaptureMode.video)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 150)
                            .padding(.bottom, 10)
                        }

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
                        
                        Text(mode == .photo ? String(localized: "guide_capture_photo") : (manager.isRecording ? String(localized: "guide_capture_video_stop") : String(localized: "guide_capture_video_start")))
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
            MediaReviewSheet(image: tempImage, videoURL: tempVideoURL, confirmButtonLabel: confirmLabel, onAccept: { img, url in
                showingReview = false
                onCaptured(img, url)
            }, onDiscard: {
                showingReview = false
                self.tempImage = nil
                self.tempVideoURL = nil
            })
        }
    }
    
    private func quickZoomButton(for factor: CGFloat) -> some View {
        let base = Double(manager.zoomSwitchFactors.first ?? 1.0)
        let currentDisplayZoom = zoomFactor / base
        let isSelected = abs(currentDisplayZoom - Double(factor)) < 0.1
        
        let label: String
        if factor == 1.0 {
            label = isSelected ? "1x" : "1"
        } else if factor == 0.5 {
            label = isSelected ? ".5x" : ".5"
        } else {
            label = isSelected ? "\(Int(factor))x" : "\(Int(factor))"
        }
        
        return Button {
            let internalVal = Double(factor) * base
            zoomFactor = internalVal
            manager.setZoom(factor: CGFloat(internalVal))
        } label: {
            Text(label)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(isSelected ? .yellow : .white)
                .shadow(radius: 2)
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                .contentShape(Rectangle())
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
