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
    var teleportedShrineId: Int? // テレポートで意図的に選択した神社のIDを保持
    var bearingToNearestShrine: Double = 0
    var dismissedShrines: Set<Int> = []
    private var pronunciationCorrections: [String: String] = [:]
    
    // Using TTSService.shared instead of local synthesizer
    private let locationManager = LocationManager.shared
    private var cancellables = Set<AnyCancellable>()

    init() {
        // logger.info("🛠 [ShrineManager] Initializing...")
        configure(databaseURL: nil)
    }

    /// データベースの設定と位置情報の監視を開始する
    func configure(databaseURL: URL?, userIchi: UserIchiProtocol? = nil) {
        // 1. データベースのロード (async)
        Task {
            await loadShrines(from: databaseURL)
            
            // データ読み込み完了後、現在の位置で再判定を行う
            if let userIchi = userIchi {
                let loc = CLLocation(
                    coordinate: userIchi.currentLocation.coordinate,
                    altitude: userIchi.currentLocation.altitude,
                    horizontalAccuracy: userIchi.currentLocation.accuracy,
                    verticalAccuracy: userIchi.currentLocation.accuracy,
                    timestamp: userIchi.currentLocation.timestamp
                )
                checkProximity(currentLocation: loc)
            } else if let lastLoc = locationManager.lastLocation {
                checkProximity(currentLocation: lastLoc)
            }
        }
        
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

    private func loadShrines(from url: URL?) async {
        if let localURL = url {
            // ローカルのJSONファイルからデータを取得
            do {
                let data = try Data(contentsOf: localURL)
                let decodedShrines = try JSONDecoder().decode([Shrine].self, from: data)
                self.shrines = decodedShrines
                logger.notice("✅ [ShrineManager] Successfully loaded \(self.shrines.count) shrines from local file: \(localURL.lastPathComponent)")
            } catch {
                logger.error("❌ [ShrineManager] Failed to load shrines from local file: \(error.localizedDescription)")
                self.shrines = []
            }
        } else {
            // シミュレーションモードの場合は、本番サーバーへの接続を禁止する
            if ProcessInfo.processInfo.arguments.contains("-simulation") {
                logger.error("❌ [ShrineManager] Simulation mode is active, but no local database URL was provided. Production server access is blocked.")
                self.shrines = []
                return
            }

            do {
                // 1. 読み方の補正データを先にロード
                try await loadPronunciationCorrections()
                
                // 2. 神社データを取得
                let fetchedShrines = try await fetchShrinesFromSupabase()
                let lang = Locale.current.language.languageCode?.identifier ?? "ja"
                
                self.shrines = fetchedShrines.map { raw in
                    mapToShrine(raw, lang: lang)
                }
                logger.notice("✅ [ShrineManager] Successfully loaded \(self.shrines.count) shrines from Supabase (Lang: \(lang))")
            } catch {
                logger.error("❌ [ShrineManager] Failed to load data from Supabase: \(error.localizedDescription)")
                self.shrines = []
            }
        }
    }

    private func loadPronunciationCorrections() async throws {
        let urlString = "\(SupabaseConfig.url)/rest/v1/pronunciation_corrections?select=word,correction"
        guard let url = URL(string: urlString) else {
            throw NSError(domain: "ShrineManager", code: 4, userInfo: [NSLocalizedDescriptionKey: "Invalid Pronunciation Corrections URL"])
        }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(SupabaseConfig.anonKey)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            logger.error("❌ [ShrineManager] Failed to fetch pronunciation corrections: Status \(statusCode)")
            throw NSError(domain: "ShrineManager", code: 5, userInfo: [NSLocalizedDescriptionKey: "Server error fetching corrections"])
        }

        struct PronunciationCorrection: Codable {
            let word: String
            let correction: String
        }

        let corrections = try JSONDecoder().decode([PronunciationCorrection].self, from: data)
        self.pronunciationCorrections = Dictionary(uniqueKeysWithValues: corrections.map { ($0.word, $0.correction) })
        logger.notice("✅ [ShrineManager] Loaded \(self.pronunciationCorrections.count) pronunciation corrections")
    }

    private func fetchShrinesFromSupabase() async throws -> [SupabaseShrine] {
        // リレーション先の kamisama と kamigatari を結合して取得
        let urlString = "\(SupabaseConfig.url)/rest/v1/jinjya?select=*,kamisama(id,name_ja,name_kana,kamigatari(id,content_ja,content_en))"
        guard let url = URL(string: urlString) else {
            throw NSError(domain: "ShrineManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "Invalid Supabase URL"])
        }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(SupabaseConfig.anonKey)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw NSError(domain: "ShrineManager", code: 3, userInfo: [NSLocalizedDescriptionKey: "Invalid response from server"])
        }
        
        if httpResponse.statusCode != 200 {
            let responseBody = String(data: data, encoding: .utf8) ?? "No response body"
            logger.error("❌ [ShrineManager] Supabase Error: Status \(httpResponse.statusCode), Body: \(responseBody)")
            throw NSError(domain: "ShrineManager", code: 3, userInfo: [NSLocalizedDescriptionKey: "Supabase server error (\(httpResponse.statusCode)): \(responseBody)"])
        }

        do {
            return try JSONDecoder().decode([SupabaseShrine].self, from: data)
        } catch let decodingError as DecodingError {
            let responseBody = String(data: data, encoding: .utf8) ?? "No response body"
            
            // 詳細なデコードエラーの内容を解析してログに出す
            var errorDetail = ""
            switch decodingError {
            case .keyNotFound(let key, let context):
                errorDetail = "Key '\(key.stringValue)' not found. Path: \(context.codingPath.map { $0.stringValue }.joined(separator: " -> "))"
            case .valueNotFound(let type, let context):
                errorDetail = "Value of type '\(type)' not found. Path: \(context.codingPath.map { $0.stringValue }.joined(separator: " -> "))"
            case .typeMismatch(let type, let context):
                errorDetail = "Type mismatch for type '\(type)'. Path: \(context.codingPath.map { $0.stringValue }.joined(separator: " -> "))"
            case .dataCorrupted(let context):
                errorDetail = "Data corrupted. Path: \(context.codingPath.map { $0.stringValue }.joined(separator: " -> "))"
            @unknown default:
                errorDetail = "Unknown decoding error"
            }
            
            logger.error("❌ [ShrineManager] Decoding Error: \(errorDetail)")
            logger.error("📦 [ShrineManager] Response JSON: \(responseBody)")
            throw decodingError
        } catch {
            throw error
        }
    }

    private func mapToShrine(_ raw: SupabaseShrine, lang: String) -> Shrine {
        let isEn = (lang == "en")
        
        // kamisama リレーションをアプリ用モデルに変換
        let deities = (raw.kamisama ?? []).map { k in
            Kamisama(
                id: k.id,
                names: k.name_ja,
                readings: k.name_kana,
                role: isEn ? k.kamigatari?.first?.content_en : k.kamigatari?.first?.content_ja
            )
        }
        
        // 読み方の補正を適用 (name_ja が word に一致する場合、correction を reading とする)
        let correctedReading = pronunciationCorrections[raw.name_ja] ?? raw.name_kana
        
        return Shrine(
            id: raw.id,
            name: isEn ? raw.name_en : raw.name_ja,
            reading: correctedReading, // 補正があればそれを優先、なければ元の読み仮名
            location: ShrineLocation(latitude: raw.latitude, longitude: raw.longitude),
            foundingYear: isEn ? raw.foundingYear_en : raw.foundingYear_ja,
            deities: deities,
            sacredObject: isEn ? raw.sacredObject_en : raw.sacredObject_ja,
            episode: isEn ? raw.episode_en : raw.episode_ja
        )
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

    private func applyPronunciationCorrections(text: String) -> String {
        var correctedText = text
        
        // 単語の長い順にソートして適用することで、「方々」を「方」より先に置換するようにし、
        // 部分的な置換による誤作動を防ぎます（最長一致優先）
        let sortedCorrections = pronunciationCorrections.sorted { $0.key.count > $1.key.count }
        
        for (word, correction) in sortedCorrections {
            correctedText = correctedText.replacingOccurrences(of: word, with: correction)
        }
        return correctedText
    }

    private func announceShrine(_ shrine: Shrine) {
        // 表示用の神様リスト（漢字）
        let deitiesDisplayList = shrine.deities
            .compactMap { $0.names.first }
            .joined(separator: "、")
        
        // 音声合成用の神様リスト（読みかなを優先、なければ漢字）
        let deitiesSpokenList = shrine.deities
            .map { $0.readings?.first ?? $0.names.first }
            .compactMap { $0 }
            .joined(separator: "、")
        
        let displayMessage = "\(shrine.name)に到着しました。創建は\(shrine.foundingYear)で、御祭神は\(deitiesDisplayList)、御神体は\(shrine.sacredObject)です。\(shrine.episode)"
        let spokenBaseMessage = "\(shrine.name)に到着しました。創建は\(shrine.foundingYear)で、御祭神は\(deitiesSpokenList)、御神体は\(shrine.sacredObject)です。\(shrine.episode)"
        
        // 音声合成にはさらに「読み方の補正」を適用して最終的なテキストを作成
        let spokenMessage = applyPronunciationCorrections(text: spokenBaseMessage)
        TTSService.shared.speak(spokenMessage)
        
        // パネル表示用には漢字メッセージを使用
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            AIConciergeViewModel.shared.addAnnouncementMessage(displayMessage)
        }
    }

    func dismissCurrentShrine() {
        if let s = detectedShrine { dismissedShrines.insert(s.id) }
        detectedShrine = nil
    }
}
