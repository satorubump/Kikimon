import SwiftUI

struct MemorialFlowView: View {
    @ObservedObject var manager: MemorialPhotoManager
    var onCaptureBackground: () -> Void
    var onCaptureSelfie: () -> Void
    var onDismiss: () -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Text("title_memorial")
                .font(.title)
                .fontWeight(.bold)
            
            switch manager.currentStep {
            case .idle:
                Text("desc_memorial")
                Button("btn_start") {
                    manager.currentStep = .captureBackground
                }
                .buttonStyle(.borderedProminent)
                
            case .captureBackground:
                VStack(spacing: 15) {
                    Text("step_1_capture_bg")
                        .font(.headline)
                    Image(systemName: "camera.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.gray)
                    Button("btn_capture_scenic") {
                        onCaptureBackground()
                    }
                    .buttonStyle(.borderedProminent)
                }
                
            case .captureSelfie:
                VStack(spacing: 15) {
                    Text("step_2_capture_selfie")
                        .font(.headline)
                    Image(systemName: "person.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.gray)
                    Button("btn_capture_selfie") {
                        onCaptureSelfie()
                    }
                    .buttonStyle(.borderedProminent)
                }
                
            case .processing:
                VStack(spacing: 15) {
                    ProgressView()
                    Text("msg_processing_ai")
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
                        Text("label_add_message")
                            .font(.caption)
                            .foregroundColor(.gray)
                        TextField(String(localized: "placeholder_memorial_msg"), text: $manager.shareMessage)
                            .textFieldStyle(.roundedBorder)
                            .padding(.horizontal)
                    }
                    
                    VStack(spacing: 15) {
                        HStack {
                            Button("btn_cancel") {
                                manager.reset()
                                onDismiss()
                            }
                            .padding(.horizontal)
                            
                            Button("btn_try_again") {
                                manager.reset()
                                manager.currentStep = .idle
                            }
                            .padding(.horizontal)
                            
                            Button("btn_save_close") {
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
                                Label("btn_share_now", systemImage: "square.and.arrow.up")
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