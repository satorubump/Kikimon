import Foundation
import CoreLocation

/// Supabaseから取得する生のデータ構造
struct SupabaseShrine: Codable, Identifiable {
    let id: Int
    let name_ja: String
    let name_en: String
    let foundingYear_ja: String
    let foundingYear_en: String
    let deities_ja: String // DBではカンマ区切り文字列を想定
    let deities_en: String
    let sacredObject_ja: String
    let sacredObject_en: String
    let episode_ja: String
    let episode_en: String
    let latitude: Double
    let longitude: Double

    enum CodingKeys: String, CodingKey {
        case id
        case name_ja, name_en
        case foundingYear_ja = "foundingyear_ja"
        case foundingYear_en = "foundingyear_en"
        case deities_ja, deities_en
        case sacredObject_ja = "sacredobject_ja"
        case sacredObject_en = "sacredobject_en"
        case episode_ja, episode_en
        case latitude, longitude
    }
}

/// アプリ内で使用する、言語が解決済みの構造体
struct Shrine: Codable, Identifiable {
    let id: Int
    let name: String
    let location: ShrineLocation
    let foundingYear: String
    let deities: [String]
    let sacredObject: String
    let episode: String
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
