import SwiftUI

struct ARModeSelectorView: View {
    @Binding var selectedMode: ARViewMode
    
    var body: some View {
        HStack(spacing: 0) {
            ForEach(ARViewMode.allCases, id: \.self) { mode in
                Button(action: {
                    withAnimation(.spring()) {
                        selectedMode = mode
                    }
                }) {
                    VStack(spacing: 4) {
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
                                                                        .foregroundColor(selectedMode == mode ? .white : .primary.opacity(0.7))
                                                                } else {
                                                                    Color.clear.frame(width: 20, height: 20)
                                                                }
                            }
                        Text(mode.rawValue)
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(selectedMode == mode ? .white : .primary.opacity(0.7))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        ZStack {
                            if selectedMode == mode {
                                mode.accentColor
                                    .cornerRadius(16)
                                    .shadow(color: mode.accentColor.opacity(0.4), radius: 4, x: 0, y: 2)
                            } else {
                                Color.clear
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
                
                if mode != .stories {
                    Divider()
                        .frame(width: 1, height: 24)
                        .background(Color.primary.opacity(0.1))
                }
            }
        }
        .padding(6)
        .background(.ultraThinMaterial)
        .cornerRadius(22)
        .shadow(color: .black.opacity(0.15), radius: 10, x: 0, y: 5)
        .frame(width: 280)
    }
}
