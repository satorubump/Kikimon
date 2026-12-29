import SwiftUI

enum ARViewMode: String, CaseIterable {
    case spots = "名所"
    case festivals = "祭り"
    case stories = "神語り"
    
    var iconName: String {
        switch self {
        case .spots: return "mappin.and.ellipse"
        case .festivals: return "omikoshi"
        case .stories: return "scroll"
        }
    }
    
    var isSystemIcon: Bool {
        switch self {
        case .festivals: return false
        default: return true
        }
    }
    
    var accentColor: Color {
        switch self {
        case .spots: return .blue
        case .festivals: return .red
        case .stories: return .orange
        }
    }
}
