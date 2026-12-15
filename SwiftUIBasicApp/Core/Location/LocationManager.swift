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
        self.lastLocation = CLLocation(
            coordinate: data.coordinate,
            altitude: data.altitude,
            horizontalAccuracy: data.accuracy,
            verticalAccuracy: data.accuracy,
            timestamp: data.timestamp
        )
        // 広告の地域ターゲティングを更新
        AdsManager.shared.updateLocation(latitude: data.coordinate.latitude, longitude: data.coordinate.longitude)
    }

    func updateTarget(coordinate: CLLocationCoordinate2D) {
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        // 実機センサーの更新を常に許可し、デバイス回転に反応するようにする
        let headingValue = newHeading.trueHeading > 0 ? newHeading.trueHeading : newHeading.magneticHeading
        self.currentHeading = headingValue
    }
}
