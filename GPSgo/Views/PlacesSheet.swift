import SwiftUI

struct PlacesSheet: View {
    var onSelect: (SavedPlace) -> Void

    @EnvironmentObject private var places: PlacesStore
    @Environment(\.dismiss) private var dismiss
    @State private var showHistory = false
    @State private var renaming: SavedPlace?
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Picker("List", selection: $showHistory) {
                    Text("Favorites").tag(false)
                    Text("History").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                if showHistory {
                    if places.history.isEmpty {
                        empty("Places you teleport to show up here.")
                    }
                    ForEach(places.history) { place in
                        row(place)
                            .swipeActions(edge: .leading) {
                                Button {
                                    places.addFavorite(name: place.name, coordinate: place.coordinate)
                                } label: { Label("Favorite", systemImage: "star") }
                                .tint(.yellow)
                            }
                    }
                    .onDelete { places.removeHistory(at: $0) }
                } else {
                    if places.favorites.isEmpty {
                        empty("Tap the star on a pin to save it here.")
                    }
                    ForEach(places.favorites) { place in
                        row(place)
                            .swipeActions(edge: .leading) {
                                Button {
                                    newName = place.name
                                    renaming = place
                                } label: { Label("Rename", systemImage: "pencil") }
                                .tint(.brand)
                            }
                    }
                    .onDelete { places.removeFavorites(at: $0) }
                }
            }
            .navigationTitle(showHistory ? "History" : "Favorites")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    if showHistory && !places.history.isEmpty {
                        Button("Clear", role: .destructive) { places.clearHistory() }
                    }
                }
            }
            .alert("Rename", isPresented: Binding(get: { renaming != nil },
                                                   set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Save") {
                    if let renaming { places.rename(renaming, to: newName) }
                    renaming = nil
                }
                Button("Cancel", role: .cancel) { renaming = nil }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ place: SavedPlace) -> some View {
        Button { onSelect(place) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name).foregroundStyle(.primary)
                Text(Geo.label(place.coordinate))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func empty(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(.secondary)
    }
}
