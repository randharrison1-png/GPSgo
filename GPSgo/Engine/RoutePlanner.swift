import CoreLocation
import Foundation
import MapKit

enum TravelMode: String, CaseIterable, Identifiable {
    case walk, run, bike, drive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .walk: return "Walk"
        case .run: return "Run"
        case .bike: return "Bike"
        case .drive: return "Drive"
        }
    }

    var icon: String {
        switch self {
        case .walk: return "figure.walk"
        case .run: return "figure.run"
        case .bike: return "bicycle"
        case .drive: return "car.fill"
        }
    }

    /// Typical speed in km/h; the speed slider starts here.
    var defaultKmh: Double {
        switch self {
        case .walk: return 5
        case .run: return 10
        case .bike: return 18
        case .drive: return 50
        }
    }

    var transportType: MKDirectionsTransportType {
        switch self {
        case .walk, .run: return .walking
        case .bike, .drive: return .automobile
        }
    }
}

/// Main-actor so the log callback and MapKit requests stay on the main thread.
@MainActor
enum RoutePlanner {
    /// Turns tapped stops into a path. With `followRoads`, each leg is routed by Apple
    /// Maps; a leg that can't be routed falls back to a straight line.
    static func build(stops: [CLLocationCoordinate2D],
                      followRoads: Bool,
                      mode: TravelMode,
                      log: (String) -> Void) async -> [CLLocationCoordinate2D] {
        guard stops.count >= 2 else { return stops }
        guard followRoads else { return stops }

        var path: [CLLocationCoordinate2D] = [stops[0]]
        for i in 1..<stops.count {
            let from = stops[i - 1], to = stops[i]
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
            request.transportType = mode.transportType
            do {
                let response = try await MKDirections(request: request).calculate()
                if let route = response.routes.first {
                    path.append(contentsOf: coordinates(of: route.polyline))
                } else {
                    path.append(to)
                }
            } catch {
                log("Leg \(i): no road route (\(error.localizedDescription)) — using a straight line")
                path.append(to)
            }
        }
        return path
    }

    private static func coordinates(of polyline: MKPolyline) -> [CLLocationCoordinate2D] {
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: polyline.pointCount)
        polyline.getCoordinates(&coords, range: NSRange(location: 0, length: polyline.pointCount))
        return coords
    }
}
