import CoreLocation
import Foundation
import MapKit

/// Place search: Apple Maps autocomplete, plus "lat, lon" typed directly.
final class SearchModel: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var query = "" { didSet { update() } }
    @Published private(set) var results: [MKLocalSearchCompletion] = []
    @Published private(set) var coordinateMatch: CLLocationCoordinate2D?

    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    private func update() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        coordinateMatch = Geo.parse(text)
        if text.isEmpty || coordinateMatch != nil {
            results = []
            completer.cancel()
        } else {
            completer.queryFragment = text
        }
    }

    func clear() {
        query = ""
        results = []
    }

    /// Resolves an autocomplete row to a coordinate and display name.
    func resolve(_ completion: MKLocalSearchCompletion,
                 done: @escaping (CLLocationCoordinate2D?, String) -> Void) {
        let search = MKLocalSearch(request: MKLocalSearch.Request(completion: completion))
        search.start { response, _ in
            let item = response?.mapItems.first
            let name = item?.name ?? completion.title
            DispatchQueue.main.async { done(item?.placemark.coordinate, name) }
        }
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let rows = Array(completer.results.prefix(8))
        DispatchQueue.main.async { self.results = rows }
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        DispatchQueue.main.async { self.results = [] }
    }
}
