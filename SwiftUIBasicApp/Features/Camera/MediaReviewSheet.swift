import SwiftUI
import AVKit

struct MediaReviewSheet: View {
    let image: UIImage?
    let videoURL: URL?
    var confirmButtonLabel: String
    var onAccept: (UIImage?, URL?) -> Void
    var onDiscard: () -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Text("title_review")
                .font(.headline)
                .padding(.top)
            
            ZStack {
                if let img = image {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 400)
                        .cornerRadius(12)
                } else if let url = videoURL {
                    VideoReviewPlayer(url: url)
                        .frame(height: 400)
                        .cornerRadius(12)
                } else {
                    Text("error_load_media")
                        .foregroundColor(.gray)
                }
            }
            .padding()
            
            HStack(spacing: 30) {
                Button(action: onDiscard) {
                    Text("btn_retake")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.red)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.red.opacity(0.1))
                        .cornerRadius(15)
                }
                
                Button(action: { onAccept(image, videoURL) }) {
                    Text(confirmButtonLabel)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.blue)
                        .cornerRadius(15)
                }
            }
            .padding(.horizontal)
            
            Spacer()
        }
        .padding(.bottom, 40)
        .background(Color(.systemBackground))
    }
}

struct VideoReviewPlayer: View {
    let url: URL
    @State private var player: AVPlayer

    init(url: URL) {
        self.url = url
        self._player = State(initialValue: AVPlayer(url: url))
    }

    var body: some View {
        VideoPlayer(player: player)
            .onAppear {
                player.play()
            }
            .onDisappear {
                player.pause()
            }
    }
}
