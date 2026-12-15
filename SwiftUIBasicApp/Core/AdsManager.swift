import UIKit
import SwiftUI
import Combine
import CoreLocation

/// 広告管理サービス (現在はMock実装)
class AdsManager: ObservableObject {
    static let shared = AdsManager()
    
    // モック用フラグ
    private var isMockMode = true
    private var currentLocation: CLLocationCoordinate2D?
    
    private init() {}
    
    /// 広告サービスの初期化
    func initialize() {
        print("🛠 [AdsManager] Initializing Ad system...")
        if isMockMode {
            print("✅ [AdsManager] Running in MOCK mode. No real ads will be requested.")
        } else {
            // ここで本来は GADMobileAds.sharedInstance().start() を呼ぶ
            print("🚀 [AdsManager] Real AdMob system started.")
        }
    }
    
    /// 広告リクエストに使用する位置情報を更新する (AdRequest.setLocation相当)
    func updateLocation(latitude: Double, longitude: Double) {
        self.currentLocation = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        print("📍 [AdsManager] Ad location updated to: \(latitude), \(longitude)")
    }
    
    /// バナー広告をロードして表示する (Mock版)
    /// 実際には GADBannerView を返すが、ここではSwiftUIで表示可能なMockビューのフラグ等を管理する想定
    func loadBannerAd() {
        print("📦 [AdsManager] Loading banner ad...")
        if let loc = currentLocation {
            print("🔍 [AdsManager] Requesting localized ad for region: \(loc.latitude), \(loc.longitude)")
        } else {
            print("🔍 [AdsManager] Requesting general ad (no location set).")
        }
        print("✅ [AdsManager] Mock banner ad loaded successfully.")
    }
    
    /// 全画面広告を表示する (Mock版)
    func showInterstitialAd(completion: @escaping () -> Void) {
        print("📺 [AdsManager] Showing interstitial ad...")
        if let loc = currentLocation {
            print("🔍 [AdsManager] Localized interstitial request for: \(loc.latitude), \(loc.longitude)")
        }
        
        // モックなので、少し時間を置いてから完了コールバックを呼ぶ (広告視聴時間を模倣)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            print("✅ [AdsManager] Mock interstitial ad closed.")
            completion()
        }
    }
}

/// AdMobバナーの代わりとなるMockビュー
struct MockAdBannerView: View {
    var body: some View {
        ZStack {
            Color.gray.opacity(0.3)
            Text("AD BANNER (Mock)")
                .font(.caption)
                .foregroundColor(.gray)
        }
        .frame(height: 50)
        .frame(maxWidth: .infinity)
        .cornerRadius(5)
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(Color.gray, lineWidth: 1)
        )
    }
}

// Use real CLLocationCoordinate2D from CoreLocation
