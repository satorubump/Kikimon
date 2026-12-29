import Foundation
import CoreLocation

/// Supabaseから取得する生のデータ構造
struct SupabaseShrine: Codable, Identifiable {
    let id: Int
    let name_ja: String
    let name_kana: String? // 読み仮名フィールドを追加
    let name_en: String
    let foundingYear_ja: String
    let foundingYear_en: String
    // deities_ja/en は中間テーブル化したため削除
    let sacredObject_ja: String
    let sacredObject_en: String
    let episode_ja: String
    let episode_en: String
    let latitude: Double
    let longitude: Double
    
    // リレーション先のデータ
    let kamisama: [SupabaseKamisama]?

    enum CodingKeys: String, CodingKey {
        case id
        case name_ja, name_kana, name_en
        case foundingYear_ja = "foundingyear_ja"
        case foundingYear_en = "foundingyear_en"
        case sacredObject_ja = "sacredobject_ja"
        case sacredObject_en = "sacredobject_en"
        case episode_ja, episode_en
        case latitude, longitude
        case kamisama
    }
}

struct SupabaseKamisama: Codable, Identifiable {
    let id: UUID
    let name_ja: [String]
    let name_kana: [String]?
    let kamigatari: [SupabaseKamigatari]?
}

struct SupabaseKamigatari: Codable, Identifiable {
    let id: UUID
    let content_ja: String?
    let content_en: String?
}

/// アプリ内で使用する、言語が解決済みの構造体
struct Shrine: Codable, Identifiable {
    let id: Int
    let name: String
    let reading: String? // ソート用の読み仮名（NULLを許容）
    let location: ShrineLocation
    let foundingYear: String
    let deities: [Kamisama]
    let sacredObject: String
    let episode: String
}

struct Kamisama: Codable, Identifiable {
    let id: UUID
    let names: [String]
    let readings: [String]? // 読みかな
    let role: String? // kamigatari からの代表的な役割
}

struct ShrineLocation: Codable {
    let latitude: Double
    let longitude: Double
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    var clLocation: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }
}

// MARK: - Meisho Model (名所DB用)
// 現状プロジェクトに存在しないため、神社DBに合わせた形式で定義します

struct SupabaseMeisho: Codable, Identifiable {
    let id: UUID
    let jinjya_id: Int?
    let name_ja: String
    let latitude: Double
    let longitude: Double
    let episode_ja: String
    let photo_url: String?
}

struct Meisho: Codable, Identifiable {
    let id: UUID
    let jinjyaId: Int?
    let name: String
    let location: ShrineLocation
    let description: String
    let photoUrl: String?
}
