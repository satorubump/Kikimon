import CoreLocation
import Combine
import Foundation

/// 【データモデル】ユーザーの現在の位置・方向状態 (Value Object)
struct UserIchi {
    let coordinate: CLLocationCoordinate2D
    let heading: Double        // 方位角 (0.0 ~ 359.9)
    let altitude: Double       // 高度
    let accuracy: CLLocationAccuracy // 精確度
    let timestamp: Date        // 取得時刻
}

/// 【プロトコル】位置情報提供者のインターフェース
protocol UserIchiProtocol {
    var currentLocation: UserIchi { get }
    var locationPublisher: AnyPublisher<UserIchi, Never> { get }
}
