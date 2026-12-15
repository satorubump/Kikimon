import Foundation
import CoreLocation
import os

private let logger = Logger(subsystem: "satoru.SwiftUIBasicApp", category: "simulation")

/// 【モデル】シミュレーションシナリオのルート構造
struct SimulationScenario: Codable {
    let scenarioId: String
    let config: ScenarioConfig
    let waypoints: [Waypoint]
}

/// 【モデル】シミュレーションの動作設定 (速度、遅延など)
struct ScenarioConfig: Codable {
    let speed: Double      // 移動速度 (m/s). 例: 1.2 = 分速約72m
    let startDelay: Double // 開始までの待機時間 (秒)
}

/// 【モデル】シナリオに含まれる経由地点
struct Waypoint: Codable {
    let name: String
    let lat: Double
    let lon: Double
    
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
}

/// 【ロジック】JSONファイルからシナリオをロードする責任を持つクラス
class WalkmanScenarioLoader {
    static func load(fileName: String) -> SimulationScenario? {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let scenario = try? JSONDecoder().decode(SimulationScenario.self, from: data) else {
            logger.error("⚠️ [WalkmanScenarioLoader] Failed to load or parse scenario file: \(fileName)")
            return nil
        }
        return scenario
    }
}