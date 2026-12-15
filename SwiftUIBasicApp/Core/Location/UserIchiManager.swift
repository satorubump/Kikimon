import CoreLocation
import Combine
import Foundation

/// 【本番実装】実機のGNSSを利用して位置情報を提供するマネージャー
class UserIchiManager: NSObject, UserIchiProtocol, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let locationSubject = CurrentValueSubject<UserIchi, Never>(
        UserIchi(coordinate: .init(latitude: 0, longitude: 0), heading: 0, altitude: 0, accuracy: 0, timestamp: Date())
    )

    var currentLocation: UserIchi { locationSubject.value }
    var locationPublisher: AnyPublisher<UserIchi, Never> { locationSubject.eraseToAnyPublisher() }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        manager.startUpdatingHeading()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        updateState(coordinate: location.coordinate)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        updateState(heading: newHeading.trueHeading)
    }

    private func updateState(coordinate: CLLocationCoordinate2D? = nil, heading: Double? = nil) {
        let current = locationSubject.value
        locationSubject.send(UserIchi(
            coordinate: coordinate ?? current.coordinate,
            heading: heading ?? current.heading,
            altitude: current.altitude, 
            accuracy: current.accuracy, 
            timestamp: Date()
        ))
    }
}
