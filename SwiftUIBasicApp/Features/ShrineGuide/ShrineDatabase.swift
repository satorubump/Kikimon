import Foundation
import CoreLocation

struct Shrine: Codable, Identifiable {
    let id: String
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