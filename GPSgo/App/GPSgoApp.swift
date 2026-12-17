import SwiftUI

@main
struct GPSgoApp: App {
    @StateObject private var pairing: PairingStore
    @StateObject private var places = PlacesStore()
    @StateObject private var spoof: SpoofController
    @State private var importMessage: String?
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let pairing = PairingStore()
        _pairing = StateObject(wrappedValue: pairing)
        _spoof = StateObject(wrappedValue: SpoofController(pairing: pairing))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(pairing)
                .environmentObject(places)
                .environmentObject(spoof)
                // "Open in GPSgo" from Files, AirDrop or Mail imports a pairing file.
                .onOpenURL { url in
                    guard url.isFileURL else { return }
                    do {
                        try pairing.importFile(at: url)
                        importMessage = "Pairing file imported."
                    } catch {
                        importMessage = error.localizedDescription
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { spoof.appBecameActive() }
                }
                .alert(importMessage ?? "", isPresented: Binding(
                    get: { importMessage != nil },
                    set: { if !$0 { importMessage = nil } })) {
                    Button("OK", role: .cancel) {}
                }
        }
    }
}
