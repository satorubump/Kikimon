import CoreLocation
import Combine
import Foundation
import os

private let logger = Logger(subsystem: "satoru.SwiftUIBasicApp", category: "simulation")

/// 【シミュレーター実装】シナリオに基づいた擬似的な位置情報を提供するマネージャー
class MockUserIchiManager: UserIchiProtocol {
    private let locationSubject = CurrentValueSubject<UserIchi, Never>(
        UserIchi(coordinate: .init(latitude: 35.0, longitude: 139.0), heading: 0, altitude: 0, accuracy: 0, timestamp: Date())
    )

    var currentLocation: UserIchi { locationSubject.value }
    var locationPublisher: AnyPublisher<UserIchi, Never> { locationSubject.eraseToAnyPublisher() }

    // --- シミュレーション状態管理 ---
    private var currentScenario: SimulationScenario?
    private var startTime: Date?
    private var timer: Timer?
    
    init() {
        loadScenario(fileName: "walk_scenario")
    }

    /// 指定されたJSONファイルからシナリオをロードする
    func loadScenario(fileName: String) {
        if let scenario = WalkmanScenarioLoader.load(fileName: fileName) {
            self.currentScenario = scenario
            logger.notice("✅ [MockUserIchiManager] Loaded scenario via Loader: \(scenario.scenarioId)")
        } else {
            logger.error("❌ [MockUserIchiManager] Could not load scenario using WalkmanScenarioLoader")
        }
    }

    /// シミュレーション走行を開始する
    func startSimulation() {
        stopSimulation()
        
        guard let scenario = currentScenario else {
            logger.error("❌ [MockUserIchiManager] Cannot start: No scenario loaded")
            return
        }

        self.startTime = Date()
        
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func stopSimulation() {
        timer?.invalidate()
        timer = nil
    }

    /// ティック処理：経過時間に基づき現在の位置を算出し、発行する
    private func tick() {
        guard let scenario = currentScenario, let start = startTime else { return }
        
        let elapsed = Date().timeIntervalSince(start)
        // Heartbeat log every 5 seconds to verify logger is working
        if Int(elapsed * 10) % 50 == 0 {
            logger.notice("💓 [MockUserIchiManager] Simulation heartbeat: \(String(format: "%.1f", elapsed))s")
        }
        let activeTime = elapsed - scenario.config.startDelay
        
        if activeTime < 0 {
            updateState(coordinate: scenario.waypoints[0].coordinate, heading: 0)
            return
        }

        let totalDistanceTraveled = activeTime * scenario.config.speed
        
        var cumulativeDistance: Double = 0
        for i in 0..<(scenario.waypoints.count - 1) {
            let p1 = scenario.waypoints[i].coordinate
            let p2 = scenario.waypoints[i+1].coordinate
            let segmentDist = calculateDistance(from: p1, to: p2)
            
            if totalDistanceTraveled <= cumulativeDistance + segmentDist {
                let distanceInSegment = totalDistanceTraveled - cumulativeDistance
                let ratio = distanceInSegment / segmentDist
                
                let currentCoord = interpolate(from: p1, to: p2, ratio: ratio)
                let heading = calculateBearing(from: currentCoord, to: p2)
                
                updateState(coordinate: currentCoord, heading: heading)

                // 目的地（最終地点）まで200m未満に近づいたらシミュレーションを停止する
                if let finalPos = scenario.waypoints.last?.coordinate {
                    let distToFinal = calculateDistance(from: currentCoord, to: finalPos)
                    if distToFinal < 200 {
                        stopSimulation()
                        logger.notice("🏁 [MockUserIchiManager] Simulation stopped early: reached proximity threshold (<\(Int(distToFinal))m).")
                    }
                }
                return
            }
            cumulativeDistance += segmentDist
        }

        // 既にループ内で200m判定による停止処理を行っているため、ここは完全到達時のフォールバックのみとする
        let finalPos = scenario.waypoints.last!.coordinate
        updateState(coordinate: finalPos, heading: 0)
        stopSimulation()
        logger.notice("🏁 [MockUserIchiManager] Simulation reached the destination exactly.")
    }

    private func updateState(coordinate: CLLocationCoordinate2D, heading: Double) {
        locationSubject.send(UserIchi(
            coordinate: coordinate,
            heading: heading,
            altitude: 0, 
            accuracy: 5, 
            timestamp: Date()
        ))
    }

    private func calculateDistance(from p1: CLLocationCoordinate2D, to p2: CLLocationCoordinate2D) -> Double {
        let loc1 = CLLocation(latitude: p1.latitude, longitude: p1.longitude)
        let loc2 = CLLocation(latitude: p2.latitude, longitude: p2.longitude)
        return loc1.distance(from: loc2)
    }

    private func interpolate(from p1: CLLocationCoordinate2D, to p2: CLLocationCoordinate2D, ratio: Double) -> CLLocationCoordinate2D {
        let lat = p1.latitude + (p2.latitude - p1.latitude) * ratio
        let lon = p1.longitude + (p2.longitude - p1.longitude) * ratio
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    private func calculateBearing(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) -> Double {
        let phi1 = start.latitude * .pi / 180
        let phi2 = end.latitude * .pi / 180
        let deltaLambda = (end.longitude - start.longitude) * .pi / 180
        let y = sin(deltaLambda) * cos(phi2)
        let x = cos(phi1) * sin(phi2) - sin(phi1) * cos(phi2) * cos(deltaLambda)
        return atan2(y, x) * 180 / .pi
    }
}