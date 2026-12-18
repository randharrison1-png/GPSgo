import CoreLocation
import MapKit
import SwiftUI

enum PanelTab: String, CaseIterable, Identifiable {
    case teleport = "Teleport"
    case joystick = "Joystick"
    case route = "Route"
    var id: String { rawValue }
}

enum SheetKind: String, Identifiable {
    case places, setup
    var id: String { rawValue }
}

struct RootView: View {
    @EnvironmentObject private var spoof: SpoofController
    @EnvironmentObject private var pairing: PairingStore
    @EnvironmentObject private var places: PlacesStore

    @StateObject private var search = SearchModel()
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var pin: CLLocationCoordinate2D?
    @State private var pinName: String?
    @State private var tab: PanelTab = .teleport
    @State private var stops: [CLLocationCoordinate2D] = []
    @State private var followRoads = true
    @State private var sheet: SheetKind?
    @State private var namingFavorite = false
    @State private var favoriteName = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            map
            VStack(spacing: 10) {
                topBar
                if searchFocused || !search.query.isEmpty { searchResults }
                Spacer()
                if tab == .joystick && spoof.motion == .joystick {
                    HStack {
                        JoystickView { spoof.updateJoystick($0) }
                        Spacer()
                    }
                    .padding(.leading, 8)
                }
                bottomPanel
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .sheet(item: $sheet) { kind in
            switch kind {
            case .places:
                PlacesSheet { place in
                    sheet = nil
                    pin = place.coordinate
                    pinName = place.name
                    tab = .teleport
                    focus(place.coordinate)
                }
            case .setup:
                SetupView()
            }
        }
        .alert("Save favorite", isPresented: $namingFavorite) {
            TextField("Name", text: $favoriteName)
            Button("Save") {
                if let target = pin ?? spoof.current {
                    places.addFavorite(name: favoriteName, coordinate: target)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .onAppear {
            if !pairing.hasPairingFile { sheet = .setup }
        }
    }

    // MARK: - Map

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera) {
                if let real = spoof.realLocation, !spoof.isSpoofing {
                    Annotation("You", coordinate: real) {
                        Circle().fill(.blue).frame(width: 14, height: 14)
                            .overlay(Circle().stroke(.white, lineWidth: 3))
                    }
                }
                if !spoof.routePath.isEmpty {
                    MapPolyline(coordinates: spoof.routePath)
                        .stroke(Color.brand, lineWidth: 5)
                } else if stops.count >= 2 {
                    MapPolyline(coordinates: stops)
                        .stroke(Color.brand.opacity(0.5), lineWidth: 3)
                }
                ForEach(Array(stops.enumerated()), id: \.offset) { item in
                    Annotation("", coordinate: item.element) { StopBadge(number: item.offset + 1) }
                }
                if let pin {
                    Marker(pinName ?? "Pin", systemImage: "mappin", coordinate: pin)
                        .tint(.red)
                }
                if let current = spoof.current {
                    Annotation("Spoofed", coordinate: current) { SpoofDot() }
                }
            }
            .mapStyle(.standard)
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            .onTapGesture { point in
                searchFocused = false
                guard let coordinate = proxy.convert(point, from: .local) else { return }
                if tab == .route && spoof.motion != .route {
                    stops.append(coordinate)
                } else {
                    pin = coordinate
                    pinName = nil
                }
            }
        }
        .ignoresSafeArea()
    }

    // MARK: - Top bar & search

    private var topBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search a place or \"lat, lon\"", text: $search.query)
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onSubmit { useCoordinateMatch() }
                    if !search.query.isEmpty {
                        Button { search.clear() } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                iconButton("star", label: "Favorites and history") { sheet = .places }
                iconButton("gearshape", label: "Setup") { sheet = .setup }
            }
            HStack {
                StatusPill(status: spoof.status)
                if spoof.isSpoofing, let confirmed = spoof.lastConfirmed {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let seconds = max(0, Int(context.date.timeIntervalSince(confirmed)))
                        Text(seconds < 60 ? "Confirmed \(seconds)s ago" : "Not confirmed for \(seconds / 60) min")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(seconds < 30 ? Color.secondary : Color.red)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(.regularMaterial, in: Capsule())
                    }
                }
                Spacer()
                iconButton("location.fill", label: "Center map") {
                    if let target = spoof.current ?? spoof.realLocation { focus(target) }
                }
            }
            if case .failed(let message) = spoof.status {
                Text(message)
                    .font(.footnote)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(.top, 4)
    }

    private var searchResults: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let match = search.coordinateMatch {
                resultRow(title: "Go to \(Geo.label(match))", subtitle: "Coordinates") {
                    useCoordinateMatch()
                }
            }
            ForEach(search.results, id: \.self) { result in
                resultRow(title: result.title, subtitle: result.subtitle) {
                    search.resolve(result) { coordinate, name in
                        guard let coordinate else { return }
                        pin = coordinate
                        pinName = name
                        tab = .teleport
                        focus(coordinate)
                        search.clear()
                        searchFocused = false
                    }
                }
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func resultRow(title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func useCoordinateMatch() {
        guard let match = search.coordinateMatch else { return }
        pin = match
        pinName = nil
        tab = .teleport
        focus(match)
        search.clear()
        searchFocused = false
    }

    private func iconButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - Bottom panel

    private var bottomPanel: some View {
        Card {
            Picker("Mode", selection: $tab) {
                ForEach(PanelTab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            switch tab {
            case .teleport: teleportPanel
            case .joystick: joystickPanel
            case .route: routePanel
            }

            if spoof.isSpoofing {
                ActionButton(title: "Stop spoofing", icon: "location.slash", tint: .spoof) {
                    spoof.stop()
                }
            }
        }
    }

    private var teleportPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let target = pin {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pinName ?? "Dropped pin").font(.headline)
                        Text(Geo.label(target)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        if places.isFavorite(target) {
                            places.removeFavorite(near: target)
                        } else {
                            favoriteName = pinName ?? ""
                            namingFavorite = true
                        }
                    } label: {
                        Image(systemName: places.isFavorite(target) ? "star.fill" : "star")
                            .font(.title3)
                            .foregroundStyle(.yellow)
                    }
                    .accessibilityLabel("Favorite")
                }
                ActionButton(title: "Teleport here", icon: "location.circle.fill") {
                    spoof.teleport(to: target)
                    places.recordVisit(name: pinName, coordinate: target)
                }
            } else {
                Text("Tap the map or search to drop a pin.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var joystickPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            SpeedControl(spoof: spoof)
            if spoof.motion == .joystick {
                ActionButton(title: "Done moving", icon: "hand.raised", tint: .gray) {
                    spoof.endJoystick()
                }
            } else {
                ActionButton(title: "Start joystick", icon: "gamecontroller") {
                    spoof.startJoystick(from: pin)
                }
                Text("Starts from your spoofed spot, the dropped pin, or your real location.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var routePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if spoof.motion == .route {
                ProgressView(value: spoof.routeProgress)
                    .tint(.brand)
                SpeedControl(spoof: spoof)
                ActionButton(title: spoof.routePaused ? "Resume" : "Pause",
                             icon: spoof.routePaused ? "play.fill" : "pause.fill",
                             tint: .gray) {
                    spoof.toggleRoutePause()
                }
            } else {
                HStack {
                    Text(stops.isEmpty ? "Tap the map to add stops." : "\(stops.count) stop\(stops.count == 1 ? "" : "s")")
                        .font(.subheadline)
                    Spacer()
                    if !stops.isEmpty {
                        Button("Undo") { stops.removeLast() }
                        Button("Clear", role: .destructive) { stops.removeAll() }
                    }
                }
                Toggle("Follow roads", isOn: $followRoads).tint(.brand)
                Toggle("Loop route", isOn: $spoof.routeLoops).tint(.brand)
                SpeedControl(spoof: spoof)
                ActionButton(title: spoof.isBuildingRoute ? "Planning route…" : "Start route",
                             icon: "point.topleft.down.to.point.bottomright.curvepath",
                             disabled: stops.count < 2 || spoof.isBuildingRoute) {
                    spoof.startRoute(stops: stops, followRoads: followRoads)
                }
            }
        }
    }

    private func focus(_ coordinate: CLLocationCoordinate2D) {
        withAnimation {
            camera = .region(MKCoordinateRegion(center: coordinate,
                                                latitudinalMeters: 1500,
                                                longitudinalMeters: 1500))
        }
    }
}
