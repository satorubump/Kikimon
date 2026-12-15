import Foundation
import CoreLocation
import Combine
import Observation
import AVFoundation
import os

@Observable
final class ShrineManager {
    static let shared = ShrineManager()
    private let logger = Logger(subsystem: "satoru.SwiftUIBasicApp", category: "database")
    
    var shrines: [Shrine] = []
    var closestShrine: Shrine?
    var detectedShrine: Shrine?
    var bearingToNearestShrine: Double = 0
    var dismissedShrines: Set<String> = []
    
    private let synthesizer = AVSpeechSynthesizer()
    private let locationManager = LocationManager.shared
    private var cancellables = Set<AnyCancellable>()

    init() {
        // logger.info("🛠 [ShrineManager] Initializing...")
        configure(databaseURL: nil)
    }

    /// データベースの設定と位置情報の監視を開始する
    func configure(databaseURL: URL?, userIchi: UserIchiProtocol? = nil) {
        // 1. データベースのロード
        loadShrines(from: databaseURL)
        
        // 2. 位置情報の自動更新設定 (UserIchiが提供された場合のみ)
        if let userIchi = userIchi {
            cancellables.removeAll()
            userIchi.locationPublisher
                .sink { [weak self] updatedUserIchi in
                    let location = CLLocation(
                        coordinate: updatedUserIchi.coordinate,
                        altitude: updatedUserIchi.altitude,
                        horizontalAccuracy: updatedUserIchi.accuracy,
                        verticalAccuracy: updatedUserIchi.accuracy,
                        timestamp: updatedUserIchi.timestamp
                    )
                    // Using notice level to ensure it passes through Console app filters
                    // Log removed to reduce console noise
                    self?.checkProximity(currentLocation: location)
                }
                .store(in: &cancellables)
            
            // 初回計算を実行
            let initialLoc = CLLocation(
                coordinate: userIchi.currentLocation.coordinate,
                altitude: userIchi.currentLocation.altitude,
                horizontalAccuracy: userIchi.currentLocation.accuracy,
                verticalAccuracy: userIchi.currentLocation.accuracy,
                timestamp: userIchi.currentLocation.timestamp
            )
            checkProximity(currentLocation: initialLoc)
        }
    }

    private func loadShrines(from url: URL?) {
        // 1. まずは指定されたURL（またはデフォルトのDB）を試行
        let primaryURL = url ?? Bundle.main.url(forResource: "shrine_database", withExtension: "json")
        
        do {
            guard let targetURL = primaryURL else {
                throw NSError(domain: "ShrineManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "No database URL found"])
            }

            let data = try Data(contentsOf: targetURL)
            self.shrines = try JSONDecoder().decode([Shrine].self, from: data)
            logger.notice("✅ [ShrineManager] Successfully loaded \(self.shrines.count) shrines from \(targetURL.lastPathComponent)")
        } catch {
            logger.error("❌ [ShrineManager] Failed to load primary database (\(url?.lastPathComponent ?? "default")): \(error.localizedDescription)")
            
            // 2. 失敗した場合、最終手段としてモックデータベースを試行 (テスト環境での破綻を防ぐ)
            if let fallbackURL = Bundle.main.url(forResource: "shrine_database_mock", withExtension: "json") {
                do {
                    let data = try Data(contentsOf: fallbackURL)
                    self.shrines = try JSONDecoder().decode([Shrine].self, from: data)
                    logger.notice("⚠️ [ShrineManager] Primary DB failed. Fallback to mock database successful. Loaded \(self.shrines.count) shrines.")
                } catch {
                    logger.error("❌ [ShrineManager] Critical Error: Fallback database also failed to load: \(error.localizedDescription)")
                    self.shrines = []
                }
            } else {
                logger.error("❌ [ShrineManager] No fallback mock database available.")
                self.shrines = []
            }
        }
    }

    func checkProximity(currentLocation: CLLocation) {
        if shrines.isEmpty {
            return
        }

        let closest = shrines
            .map { ($0, currentLocation.distance(from: $0.location.clLocation)) }
            .min(by: { $0.1 < $1.1 })
        
        guard let (shrine, distance) = closest else {
            self.closestShrine = nil
            return
        }
        
        self.closestShrine = shrine
        self.bearingToNearestShrine = calculateBearing(from: currentLocation.coordinate, to: shrine.location.coordinate)
        locationManager.updateTarget(coordinate: shrine.location.coordinate)

        // DEBUG LOGS for Arrival logic
        // Log removed to reduce console noise

        if distance < 200 && !self.dismissedShrines.contains(shrine.id) {
            if self.detectedShrine?.id != shrine.id {
                self.logger.notice("🎯 [Proximity] Threshold crossed! Setting detectedShrine: \(shrine.name)")
                self.detectedShrine = shrine
                self.announceShrine(shrine)
            }
        } else if distance > 400 {
            if self.detectedShrine != nil {
                self.logger.notice("⚪️ [Proximity] Distance exceeded 400m. Clearing detectedShrine.")
            }
            self.detectedShrine = nil
        }
    }

    private func calculateBearing(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) -> Double {
        let phi1 = start.latitude * .pi / 180
        let phi2 = end.latitude * .pi / 180
        let deltaLambda = (end.longitude - start.longitude) * .pi / 180
        let y = sin(deltaLambda) * cos(phi2)
        let x = cos(phi1) * sin(phi2) - sin(phi1) * cos(phi2) * cos(deltaLambda)
        return atan2(y, x) * 180 / .pi
    }

    private func announceShrine(_ shrine: Shrine) {
        let deitiesList = shrine.deities.joined(separator: "、")
        let message = "\(shrine.name)に到着しました。創建は\(shrine.foundingYear)で、御祭神は\(deitiesList)、御神体は\(shrine.sacredObject)です。\(shrine.episode)"
        
        let utterance = AVSpeechUtterance(string: message)
        utterance.voice = AVSpeechSynthesisVoice(language: "ja-JP")
        synthesizer.speak(utterance)
    }

    func dismissCurrentShrine() {
        if let s = detectedShrine { dismissedShrines.insert(s.id) }
        detectedShrine = nil
    }
}