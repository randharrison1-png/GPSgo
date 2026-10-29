import CoreLocation
import Foundation

enum Geo {
    private static let earthRadius = 6_378_137.0

    static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    /// Moves a coordinate by a number of meters east and north.
    static func offset(_ c: CLLocationCoordinate2D, east: Double, north: Double) -> CLLocationCoordinate2D {
        let dLat = north / earthRadius * 180 / .pi
        let dLon = east / (earthRadius * cos(c.latitude * .pi / 180)) * 180 / .pi
        return CLLocationCoordinate2D(latitude: clampLat(c.latitude + dLat),
                                      longitude: wrapLon(c.longitude + dLon))
    }

    static func interpolate(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D, _ t: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: a.latitude + (b.latitude - a.latitude) * t,
                               longitude: a.longitude + (b.longitude - a.longitude) * t)
    }

    static func label(_ c: CLLocationCoordinate2D) -> String {
        String(format: "%.5f, %.5f", c.latitude, c.longitude)
    }

    /// Parses "lat, lon" typed into the search box.
    static func parse(_ text: String) -> CLLocationCoordinate2D? {
        let parts = text.split(whereSeparator: { $0 == "," || $0 == " " }).filter { !$0.isEmpty }
        guard parts.count == 2,
              let lat = Double(parts[0]), let lon = Double(parts[1]),
              (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    private static func clampLat(_ v: Double) -> Double { min(89.9999, max(-89.9999, v)) }
    private static func wrapLon(_ v: Double) -> Double {
        var x = v
        while x > 180 { x -= 360 }
        while x < -180 { x += 360 }
        return x
    }
}

/// A path you can sample by distance travelled along it.
struct RoutePath {
    let points: [CLLocationCoordinate2D]
    private let cumulative: [CLLocationDistance]

    init(points: [CLLocationCoordinate2D]) {
        self.points = points
        var sums: [CLLocationDistance] = [0]
        for i in 1..<max(points.count, 1) {
            sums.append(sums[i - 1] + Geo.distance(points[i - 1], points[i]))
        }
        cumulative = sums
    }

    var length: CLLocationDistance { cumulative.last ?? 0 }

    func coordinate(at distance: CLLocationDistance) -> CLLocationCoordinate2D {
        guard let first = points.first else { return kCLLocationCoordinate2DInvalid }
        guard points.count > 1, distance > 0 else { return first }
        guard distance < length else { return points[points.count - 1] }
        // Binary search for the segment containing `distance`.
        var lo = 0, hi = cumulative.count - 1
        while lo + 1 < hi {
            let mid = (lo + hi) / 2
            if cumulative[mid] <= distance { lo = mid } else { hi = mid }
        }
        let segment = cumulative[hi] - cumulative[lo]
        let t = segment > 0 ? (distance - cumulative[lo]) / segment : 0
        return Geo.interpolate(points[lo], points[hi], t)
    }
}
