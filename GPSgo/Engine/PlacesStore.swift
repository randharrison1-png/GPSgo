import CoreLocation
import Foundation
import SwiftUI // remove(atOffsets:)

struct SavedPlace: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    var date = Date()

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    init(name: String, coordinate: CLLocationCoordinate2D) {
        self.name = name
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
    }

    func isNear(_ c: CLLocationCoordinate2D) -> Bool {
        abs(latitude - c.latitude) < 0.0001 && abs(longitude - c.longitude) < 0.0001
    }
}

/// Favorites and teleport history, saved on the phone.
final class PlacesStore: ObservableObject {
    @Published private(set) var favorites: [SavedPlace] = []
    @Published private(set) var history: [SavedPlace] = []

    private let favoritesKey = "gpsgo.favorites"
    private let historyKey = "gpsgo.history"
    private let historyLimit = 40

    init() {
        favorites = load(favoritesKey)
        history = load(historyKey)
    }

    func isFavorite(_ c: CLLocationCoordinate2D) -> Bool {
        favorites.contains { $0.isNear(c) }
    }

    func addFavorite(name: String, coordinate: CLLocationCoordinate2D) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        favorites.removeAll { $0.isNear(coordinate) }
        favorites.insert(SavedPlace(name: trimmed.isEmpty ? Geo.label(coordinate) : trimmed,
                                    coordinate: coordinate), at: 0)
        save(favorites, favoritesKey)
    }

    func rename(_ place: SavedPlace, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = favorites.firstIndex(where: { $0.id == place.id }) else { return }
        favorites[i].name = trimmed
        save(favorites, favoritesKey)
    }

    func removeFavorites(at offsets: IndexSet) {
        favorites.remove(atOffsets: offsets)
        save(favorites, favoritesKey)
    }

    func removeFavorite(near coordinate: CLLocationCoordinate2D) {
        favorites.removeAll { $0.isNear(coordinate) }
        save(favorites, favoritesKey)
    }

    func recordVisit(name: String?, coordinate: CLLocationCoordinate2D) {
        let label = (name?.isEmpty == false ? name! : nil)
            ?? favorites.first(where: { $0.isNear(coordinate) })?.name
            ?? Geo.label(coordinate)
        history.removeAll { $0.isNear(coordinate) }
        history.insert(SavedPlace(name: label, coordinate: coordinate), at: 0)
        if history.count > historyLimit { history = Array(history.prefix(historyLimit)) }
        save(history, historyKey)
    }

    func removeHistory(at offsets: IndexSet) {
        history.remove(atOffsets: offsets)
        save(history, historyKey)
    }

    func clearHistory() {
        history = []
        save(history, historyKey)
    }

    private func load(_ key: String) -> [SavedPlace] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let places = try? JSONDecoder().decode([SavedPlace].self, from: data) else { return [] }
        return places
    }

    private func save(_ places: [SavedPlace], _ key: String) {
        if let data = try? JSONEncoder().encode(places) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
