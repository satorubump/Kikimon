import Foundation
import CoreLocation
import Combine
import Observation

@Observable
final class LocationManager: NSObject, CLLocationManagerDelegate {
    static let shared = LocationManager()
    
    private let clManager = CLLocationManager()
    private var userIchi: UserIchiProtocol?
    private var cancellables = Set<AnyCancellable>()
    
    private(set) var lastLocation: CLLocation?
    var currentHeading: Double = 0
    var isSimulationMode: Bool = false
    private var overrideLocation: CLLocationCoordinate2D?
    
    var authorizationStatus: CLAuthorizationStatus {
        CLLocationManager.authorizationStatus()
    }

    override init() {
        super.init()
        clManager.delegate = self
    }

    func configure(userIchi: UserIchiProtocol) {
        self.userIchi = userIchi
        
        cancellables.removeAll()
        
        // 1. 位置情報の更新のみを行う（方位は物理センサーに任せる）
        userIchi.locationPublisher
            .sink { [weak self] updatedUserIchi in
                self?.updateInternalState(with: updatedUserIchi)
            }
            .store(in: &cancellables)
            
        updateInternalState(with: userIchi.currentLocation)

        // 2. 実機センサーによる方位情報の更新 (リアルタイムに上書きされる)
        clManager.startUpdatingHeading()
    }

    private func updateInternalState(with data: UserIchi) {
        // テレポート中（座標上書き中）であれば、GPSの値ではなく上書き座標を使用する
        let finalCoordinate = overrideLocation ?? data.coordinate
        
        self.lastLocation = CLLocation(
            coordinate: finalCoordinate,
            altitude: data.altitude,
            horizontalAccuracy: data.accuracy,
            verticalAccuracy: data.accuracy,
            timestamp: data.timestamp
        )
        // 広告の地域ターゲティングを更新
        AdsManager.shared.updateLocation(latitude: finalCoordinate.latitude, longitude: finalCoordinate.longitude)
    }

    func updateTarget(coordinate: CLLocationCoordinate2D) {
    }

    /// 指定した座標に強制的にテレポートさせる（デバッグ用）
    func teleport(to coordinate: CLLocationCoordinate2D) {
        self.overrideLocation = coordinate
        self.isSimulationMode = true // テレポート時はシミュレーションモードをONにし、到着カードを強制表示させる
        
        // 現在のUserIchi状態に基づいて即座に内部状態を更新
        if let currentUchi = userIchi?.currentLocation {
            updateInternalState(with: currentUchi)
        }
        
        // ShrineManager にテレポートした神社のIDを記録し、再判定させる
        if let loc = self.lastLocation {
            // 直近の神社を特定してIDを保存
            if let closest = ShrineManager.shared.shrines.map({ ($0, loc.distance(from: $0.location.clLocation)) }).min(by: { $0.1 < $1.1 }) {
                ShrineManager.shared.teleportedShrineId = closest.0.id
            }
            ShrineManager.shared.checkProximity(currentLocation: loc)
        }
    }

    /// テレポート状態を解除し、通常のGPSに戻る
    func stopTeleport() {
        self.overrideLocation = nil
        self.isSimulationMode = false // シミュレーションモードを解除
        if let currentUchi = userIchi?.currentLocation {
            updateInternalState(with: currentUchi)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        // 実機センサーの更新を常に許可し、デバイス回転に反応するようにする
        let headingValue = newHeading.trueHeading > 0 ? newHeading.trueHeading : newHeading.magneticHeading
        self.currentHeading = headingValue
    }
}
