import SwiftUI
import AVFoundation

struct ContentView: View {
    private var locationManager = LocationManager.shared
    private var shrineManager = ShrineManager.shared
    @StateObject private var memorialManager = MemorialPhotoManager()
    @ObservedObject private var captureService = CaptureService.shared
    
    enum ActiveView: Identifiable {
        case selfie, memorial, backgroundCapture, scenicCapture, aiConcierge
        var id: Int {
            switch self {
            case .selfie: return 0
            case .memorial: return 1
            case .backgroundCapture: return 2
            case .scenicCapture: return 3
            case .aiConcierge: return 4
            }
        }
    }
    @State private var activeView: ActiveView?
    @State private var isTransitioning = false
    
    var body: some View {
        ZStack {
            // カメラ画面（自撮り・名所撮影）が開いている間は、リソース競合を防ぐためRealityARView自体を破棄する
            if activeView != .selfie && activeView != .backgroundCapture && activeView != .scenicCapture {
                RealityARView()
                    .edgesIgnoringSafeArea(.all)
            } else {
                Color.black.ignoresSafeArea() // 遷移中のちらつき防止
            }
            
            // Notification Overlay (New!)
            if let message = captureService.statusMessage {
                VStack {
                    Text(message)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.7))
                        .cornerRadius(20)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                }
                .padding(.top, 50)
                .zIndex(100)
            }

            // 1. Top Header (Status/Location)
            VStack {
                HStack {
                    Spacer()
                    VStack(spacing: 4) {
                        Text("app_title")
                            .font(.headline)
                        if let location = locationManager.lastLocation {
                            Text("Lat: \(location.coordinate.latitude, specifier: "%.4f"), Lon: \(location.coordinate.longitude, specifier: "%.4f")")
                                .font(.caption2)
                                .monospacedDigit()
                        } else {
                            Text(locationManager.authorizationStatus == .denied ? String(localized: "error_location_denied") : String(localized: "msg_location_fetching"))
                                .font(.caption2)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial)
                    .cornerRadius(10)
                    Spacer()
                }
                .padding()
                
                Spacer()
                
                // 2. Bottom Navigation HUD (Distance & Arrow)
                if let shrine = shrineManager.closestShrine {
                    HStack(spacing: 20) {
                        Text("\(Int(locationManager.lastLocation?.distance(from: shrine.location.clLocation) ?? 0))m")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.primary)
                            .accessibilityIdentifier("navDistance")
                        
                        Image(systemName: "arrow.up")
                            .font(.system(size: 40, weight: .bold))
                            .foregroundColor(.blue)
                            .rotationEffect(.degrees(shrineManager.bearingToNearestShrine - locationManager.currentHeading))
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial)
                    .cornerRadius(30)
                    .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
                    .padding(.bottom, 30)
                } else {
                    Spacer()
                }
            }
            .padding()
            
            // 3. Action Buttons (Right Bottom)
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    HStack(spacing: 16) {
                        Button(action: { activeView = .aiConcierge }) {
                            Image(systemName: "message.fill")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.primary)
                                .padding(16).background(.ultraThinMaterial).clipShape(Circle())
                        }
                        Button(action: { 
                            transitionToCamera(view: .memorial) 
                        }) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.primary)
                                .padding(16).background(.ultraThinMaterial).clipShape(Circle())
                        }
                        Button(action: { 
                            transitionToCamera(view: .scenicCapture) 
                        }) {
                            Image(systemName: "camera.fill")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.primary)
                                .padding(16).background(.ultraThinMaterial).clipShape(Circle())
                        }
                    }
                    .padding(.trailing, 24)
                    .padding(.bottom, 80) // Adjusted bottom padding for banner
                }
            }

            // 5. Bottom Ad Banner (Mock)
            VStack {
                Spacer()
                MockAdBannerView()
                    .padding(.horizontal)
                    .padding(.bottom, 20)
            }

            // 4. Central Information Card (Arrival Overlay)
            if let shrine = shrineManager.closestShrine {
                let diff = (shrineManager.bearingToNearestShrine - locationManager.currentHeading + 540).truncatingRemainder(dividingBy: 360) - 180
                let isPointingAtShrine = abs(diff) < 20

                if let detected = shrineManager.detectedShrine, (isPointingAtShrine || locationManager.isSimulationMode) {
                    Color.black.opacity(0.4).edgesIgnoringSafeArea(.all)
                    VStack(spacing: 0) {
                        if let uiImage = UIImage(named: "omusuby") ?? UIImage(contentsOfFile: Bundle.main.path(forResource: "omusuby", ofType: "png") ?? "") {
                            Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 100, height: 100).padding(.bottom, 10)
                        } else {
                            Text("🍙").font(.system(size: 60)).padding(.bottom, 10)
                        }

                        VStack(spacing: 16) {
                            Text(detected.name).font(.system(size: 34, weight: .bold)).foregroundColor(.primary).multilineTextAlignment(.center).accessibilityIdentifier("shrineName")
                            Divider().background(Color.gray.opacity(0.3))
                            VStack(spacing: 12) {
                                InfoRow(label: String(localized: "label_founding"), value: detected.foundingYear, identifier: "label_founding")
                                InfoRow(label: String(localized: "label_deities"), value: detected.deities.compactMap { $0.names.first }.joined(separator: ", "), identifier: "label_deities")
                                InfoRow(label: String(localized: "label_sacred_object"), value: detected.sacredObject, identifier: "label_sacred_object")
                            }
                            Divider().background(Color.gray.opacity(0.3)).padding(.vertical, 8)
                            VStack(alignment: .leading, spacing: 8) {
                                Text("section_episode")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                    .accessibilityIdentifier("label_episode")
                                Text(detected.episode).font(.system(size: 18)).foregroundColor(.primary).multilineTextAlignment(.leading).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                        }
                        .padding(30).background(Color.white).cornerRadius(32).shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10).padding(.horizontal, 30)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            }

            // --- Full-screen Overlays (Reliable replacement for Sheets) ---
            if let view = activeView {
                ZStack {
                    Color.black.opacity(0.3).edgesIgnoringSafeArea(.all)
                    
                    switch view {
                    case .memorial:
                        MemorialFlowView(
                            manager: memorialManager,
                            onCaptureBackground: {
                                activeView = .backgroundCapture
                            },
                            onCaptureSelfie: {
                                activeView = .selfie
                            },
                            onDismiss: {
                                activeView = nil
                            }
                        )
                        .frame(width: 400, height: 600)
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(radius: 20)
                        .overlay(alignment: .topTrailing) {
                            Button(action: { activeView = nil }) {
                                Image(systemName: "xmark").padding().foregroundColor(.gray)
                            }
                        }

                    case .selfie:
                        SelfieCameraView(onCaptured: { img in
                            DispatchQueue.main.async {
                                if memorialManager.currentStep != .captureBackground {
                                    memorialManager.setSelfie(img)
                                    activeView = .memorial
                                } else {
                                    activeView = nil
                                }
                            }
                        }, onDismiss: {
                            DispatchQueue.main.async {
                                activeView = nil
                            }
                        })
                        .edgesIgnoringSafeArea(.all)

                    case .backgroundCapture:
                        GenericPhotoCaptureView(position: .back, enableVideo: false, confirmLabel: String(localized: "btn_adopt_next"), onCaptured: { img, _ in
                            if let img = img {
                                print("📡 [ContentView] Received background image. Transitioning to memorial guide...")
                                DispatchQueue.main.async {
                                    memorialManager.setBackground(img)
                                    memorialManager.currentStep = .captureSelfie
                                    activeView = .memorial
                                    print("🚀 [ContentView] State updated: currentStep = .captureSelfie, activeView = .memorial")
                                }
                            }
                        }, onDismiss: {
                            print("🔌 [ContentView] Background capture dismissed.")
                            // ARに戻る前に少し時間を空けることでリソース競合を防ぐ
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                activeView = nil
                            }
                        })
                        .edgesIgnoringSafeArea(.all)

                    case .scenicCapture:
                        GenericPhotoCaptureView(position: .back, enableVideo: true, confirmLabel: String(localized: "btn_save_file"), onCaptured: { img, url in
                            if let img = img {
                                CaptureService.shared.saveImg(img)
                            } else if let url = url {
                                print("🎬 [ContentView] Scenic video captured: \(url)")
                                CaptureService.shared.saveVideo(url: url)
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                activeView = nil
                            }
                        }, onDismiss: {
                            // ARに戻る前に少し時間を空けることでリソース競合を防ぐ
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                activeView = nil
                            }
                        })
                        .edgesIgnoringSafeArea(.all)

                    case .aiConcierge:
                        AIConciergeView()
                            .frame(width: 400, height: 600)
                            .background(Color.white)
                            .cornerRadius(20)
                            .shadow(radius: 20)
                            .overlay(alignment: .topTrailing) {
                                Button(action: { activeView = nil }) {
                                    Image(systemName: "xmark").padding().foregroundColor(.gray)
                                }
                            }
                    }
                }
                .edgesIgnoringSafeArea(.all)
            }
        }
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var identifier: String = ""
    
    var body: some View {
        HStack {
            Text(label)
                .font(.headline)
                .foregroundColor(.primary)
                .frame(width: 80, alignment: .leading)
                .accessibilityIdentifier(identifier)
            Text(value)
                .font(.title3)
                .fontWeight(.medium)
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension ContentView {
    private func transitionToCamera(view: ActiveView) {
        guard !isTransitioning else { return }
        isTransitioning = true
        
        // 1. ARセッションを明示的に停止させる (リソース競合を防ぐ)
        CaptureService.shared.stopARSession()
        
        // 2. 少し待機してハードウェアの切り替え時間を設ける (Claudeのアドバイス)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            self.activeView = view
            self.isTransitioning = false
        }
    }
}
