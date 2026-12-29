import SwiftUI

struct ARExpandableMenuView: View {
    @Binding var selectedMode: ARViewMode
    @State private var isExpanded = false
    
    var body: some View {
        HStack {
            ZStack(alignment: .bottomLeading) {
                // --- Sub Buttons (The Expanded Items) ---
                if isExpanded {
                    ForEach(Array(ARViewMode.allCases.enumerated()), id: \.offset) { index, mode in
                        Button(action: {
                            withAnimation(.spring()) {
                                selectedMode = mode
                                isExpanded = false
                            }
                        }) {
                            HStack(spacing: 12) {
                                if mode.isSystemIcon {
                                Image(systemName: mode.iconName)
                                    .font(.system(size: 20, weight: .bold))
                                } else {
                                    if let uiImage = UIImage(named: mode.iconName) ?? UIImage(contentsOfFile: Bundle.main.path(forResource: mode.iconName, ofType: "png") ?? "") {
                                                                    Image(uiImage: uiImage)
                                                                        .renderingMode(.template)
                                                                        .resizable()
                                                                        .scaledToFit()
                                                                        .frame(width: 20, height: 20)
                                                                        .foregroundColor(.white)
                                                                } else {
                                                                    Color.clear.frame(width: 20, height: 20)
                                                                }
                                }
                                Text(mode.rawValue)
                                    .font(.system(size: 16, weight: .medium))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(mode.accentColor)
                            .cornerRadius(20)
                            .shadow(color: .black.opacity(0.2), radius: 4, x: 0, y: 2)
                        }
                        .offset(calculateOffset(for: index))
                        .transition(.asymmetric(
                            insertion: .move(edge: .leading).combined(with: .opacity),
                            removal: .opacity
                        ))
                    }
                }
                
                // --- Main Trigger Button ---
                Button(action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                        isExpanded.toggle()
                    }
                }) {
                    Image(systemName: isExpanded ? "xmark" : "ellipsis.circle.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.primary)
                        .padding(12)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
                }
                .zIndex(10)
            }
            .padding(.leading, 8)
            .padding(.bottom, 0)
            
            Spacer()
        }
    }
    
    private func calculateOffset(for index: Int) -> CGSize {
        // Vertical list aligned to the left
        // index 0: bottom, 1: middle, 2: top (or vice versa)
        // Let's go bottom-up:
        switch index {
        case 0: return CGSize(width: 0, height: -70)
        case 1: return CGSize(width: 0, height: -130)
        case 2: return CGSize(width: 0, height: -190)
        default: return .zero
        }
    }
}
