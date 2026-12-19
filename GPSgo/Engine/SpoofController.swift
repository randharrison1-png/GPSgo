import CoreLocation
import Foundation
import Network
import SwiftUI
import UIKit

enum SpoofStatus: Equatable {
    case off
    case preparing(String)
    case connecting
    case active
    case failed(String)

    var label: String {
        switch self {
        case .off: return "Real location"
        case .preparing: return "Preparing…"
        case .connecting: return "Connecting…"
        case .active: return "Spoofing"
        case .failed: return "Connection problem"
        }
    }
}

enum MotionMode: Equatable {
    case none, holding, joystick, route
}

@MainActor
final class SpoofController: ObservableObject {
    // What the UI shows
    @Published private(set) var status: SpoofStatus = .off
    @Published private(set) var motion: MotionMode = .none
    @Published private(set) var current: CLLocationCoordinate2D?
    @Published private(set) var realLocation: CLLocationCoordinate2D?
    @Published private(set) var logLines: [String] = []
    /// When the phone last accepted the spoofed location.
    @Published private(set) var lastConfirmed: Date?
    /// Whether the phone is on Wi-Fi. Off Wi-Fi, iOS won't open new connections to the
    /// developer services (an existing one keeps working).
    @Published private(set) var onWiFi = true

    // Movement settings
    @Published var travelMode: TravelMode = .walk { didSet { speedKmh = travelMode.defaultKmh } }
    @Published var speedKmh: Double = TravelMode.walk.defaultKmh

    // Route state
    @Published private(set) var routePath: [CLLocationCoordinate2D] = []
    @Published private(set) var routeProgress: Double = 0
    @Published private(set) var routePaused = false
    @Published var routeLoops = false
    @Published private(set) var isBuildingRoute = false

    var isSpoofing: Bool { motion != .none }

    private let pairing: PairingStore
    private let worker = LinkWorker()
    private let keepAlive = KeepAlive()

    private var heartbeat: Timer?
    private var joystickTimer: Timer?
    private var routeTimer: Timer?
    private var joystickVector: CGVector = .zero
    private var route: RoutePath?
    private var routeDistance: CLLocationDistance = 0
    private var failures = 0
    private var retryAfter = Date.distantPast
    private var lastSaved = Date.distantPast
    private let pathMonitor = NWPathMonitor()
    private var lastPathLabel = ""

    /// Where the spoof was, so it can resume if iOS closes GPSgo and you reopen it.
    private static let resumeKey = "gpsgo.resumeCoordinate"

    /// iOS forgets a simulated fix if nothing is sent for a while.
    private let heartbeatInterval: TimeInterval = 4
    private let joystickTick: TimeInterval = 0.5
    private let routeTick: TimeInterval = 1

    init(pairing: PairingStore) {
        self.pairing = pairing
        worker.onEvent = { @Sendable [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        keepAlive.onFix = { [weak self] fix in
            Task { @MainActor in
                guard let self, !self.isSpoofing else { return }
                self.realLocation = fix
            }
        }
        keepAlive.requestLocation()
        LoopbackProxy.logSink = { [weak self] line in self?.appendLog(line) }
        LoopbackProxy.start()
        pathMonitor.pathUpdateHandler = { @Sendable [weak self] path in
            let wifi = path.usesInterfaceType(.wifi)
            let label = wifi ? "Wi-Fi" : path.usesInterfaceType(.cellular) ? "cellular" : "no network"
            Task { @MainActor in self?.networkChanged(wifi: wifi, label: label) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "app.gpsgo.path"))
        resumeIfNeeded()
    }

    private func networkChanged(wifi: Bool, label: String) {
        let regainedWiFi = wifi && !onWiFi
        onWiFi = wifi
        guard label != lastPathLabel else { return }
        lastPathLabel = label
        appendLog("Network: \(label)")
        // Back on Wi-Fi after a failure: reconnect now instead of waiting out the backoff.
        if regainedWiFi, isSpoofing, case .failed = status {
            retryAfter = .distantPast
            beat()
        }
    }

    /// What to tell the person when the connection can't be rebuilt.
    private func failureMessage(_ message: String) -> String {
        guard !onWiFi else { return message }
        return "Lost the connection while off Wi-Fi — iOS only allows new connections on Wi-Fi or in Airplane Mode. To reconnect without Wi-Fi: leave the WireGuard tunnel on, turn on Airplane Mode, come back to GPSgo until it says Spoofing, then turn Airplane Mode off."
    }

    /// If GPSgo was closed while spoofing (by iOS or by you), carry on where it was.
    private func resumeIfNeeded() {
        guard pairing.hasPairingFile,
              let saved = UserDefaults.standard.array(forKey: Self.resumeKey) as? [Double],
              saved.count == 2 else { return }
        let coordinate = CLLocationCoordinate2D(latitude: saved[0], longitude: saved[1])
        appendLog("GPSgo was closed while spoofing — resuming at \(Geo.label(coordinate))")
        teleport(to: coordinate)
    }

    // MARK: - Teleport

    func teleport(to coordinate: CLLocationCoordinate2D) {
        stopMotionTimers()
        Task {
            guard await prepare() else { return }
            motion = .holding
            move(to: coordinate)
        }
    }

    // MARK: - Joystick

    func startJoystick(from fallback: CLLocationCoordinate2D?) {
        guard let start = current ?? fallback ?? realLocation else {
            status = .failed("Drop a pin or teleport somewhere first.")
            return
        }
        stopMotionTimers()
        Task {
            guard await prepare() else { return }
            motion = .joystick
            move(to: start)
            joystickTimer = Timer.scheduledTimer(withTimeInterval: joystickTick, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.joystickStep() }
            }
        }
    }

    func updateJoystick(_ vector: CGVector) {
        joystickVector = vector
    }

    func endJoystick() {
        joystickTimer?.invalidate()
        joystickTimer = nil
        joystickVector = .zero
        if motion == .joystick { motion = .holding }
    }

    private func joystickStep() {
        guard motion == .joystick, let here = current else { return }
        let magnitude = min(1.0, Double(hypot(joystickVector.dx, joystickVector.dy)))
        guard magnitude > 0.1 else { return }
        let meters = speedKmh / 3.6 * joystickTick * magnitude * Double.random(in: 0.92...1.08)
        let angle = atan2(Double(joystickVector.dx), Double(-joystickVector.dy)) // 0 = north
        let next = Geo.offset(here, east: sin(angle) * meters, north: cos(angle) * meters)
        move(to: next)
    }

    // MARK: - Route

    func startRoute(stops: [CLLocationCoordinate2D], followRoads: Bool) {
        guard stops.count >= 2 else {
            status = .failed("Add at least two stops.")
            return
        }
        stopMotionTimers()
        Task {
            isBuildingRoute = true
            let path = await RoutePlanner.build(stops: stops, followRoads: followRoads, mode: travelMode) { [weak self] line in
                self?.appendLog(line)
            }
            isBuildingRoute = false
            guard path.count >= 2 else { return }
            guard await prepare() else { return }
            let built = RoutePath(points: path)
            route = built
            routePath = path
            routeDistance = 0
            routeProgress = 0
            routePaused = false
            motion = .route
            appendLog(String(format: "Route started: %.2f km", built.length / 1000))
            move(to: path[0])
            routeTimer = Timer.scheduledTimer(withTimeInterval: routeTick, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.routeStep() }
            }
        }
    }

    func toggleRoutePause() {
        routePaused.toggle()
    }

    private func routeStep() {
        guard motion == .route, !routePaused, let route else { return }
        routeDistance += speedKmh / 3.6 * routeTick * Double.random(in: 0.9...1.1)
        if routeDistance >= route.length {
            if routeLoops {
                routeDistance = 0
            } else {
                routeDistance = route.length
                move(to: route.coordinate(at: routeDistance))
                routeProgress = 1
                routeTimer?.invalidate()
                routeTimer = nil
                motion = .holding
                appendLog("Route finished — holding at the last stop")
                return
            }
        }
        routeProgress = route.length > 0 ? routeDistance / route.length : 1
        move(to: route.coordinate(at: routeDistance))
    }

    // MARK: - Stop

    func stop() {
        stopMotionTimers()
        heartbeat?.invalidate()
        heartbeat = nil
        motion = .none
        routePath = []
        route = nil
        current = nil
        failures = 0
        lastConfirmed = nil
        UserDefaults.standard.removeObject(forKey: Self.resumeKey)
        Watchdog.disarm()
        worker.clear()
        keepAlive.stop()
        realLocation = nil // the next real GPS fix fills this back in
        status = .off
    }

    // MARK: - Setup helpers

    func testConnection() {
        Task {
            guard await prepare(forSpoofing: false) else { return }
            status = .connecting
            worker.test { @Sendable [weak self] result in
                Task { @MainActor in
                    guard let self else { return }
                    switch result {
                    case .success:
                        self.appendLog("Test passed — ready to spoof")
                        if !self.isSpoofing { self.status = .off }
                    case .failure(let error):
                        self.status = .failed(self.failureMessage(error.localizedDescription))
                    }
                }
            }
        }
    }

    func downloadDiskImage() {
        Task {
            status = .preparing("Downloading disk image")
            do {
                try await DiskImageStore.download { [weak self] note in
                    Task { @MainActor in self?.appendLog(note) }
                }
                status = isSpoofing ? .active : .off
            } catch {
                status = .failed(error.localizedDescription)
            }
        }
    }

    func clearLog() { logLines = [] }

    /// iOS can take the loopback's socket away while GPSgo is suspended, so it is
    /// restarted whenever the app comes back and isn't spoofing.
    func appBecameActive() {
        guard !isSpoofing else { return }
        LoopbackProxy.stop()
        if let problem = LoopbackProxy.start() { appendLog(problem) }
    }

    // MARK: - Internals

    /// Checks the one-time setup and fetches the disk image if needed.
    private func prepare(forSpoofing: Bool = true) async -> Bool {
        guard pairing.hasPairingFile else {
            status = .failed("Import your pairing file first (Setup tab).")
            return false
        }
        if let problem = LoopbackProxy.start() {
            appendLog(problem)
        }
        if !Tunnel.looksConnected {
            appendLog("The GPSgo tunnel in WireGuard doesn't look on — trying anyway")
        }
        if !DiskImageStore.isReady {
            status = .preparing("Downloading disk image (once)")
            do {
                try await DiskImageStore.download { [weak self] note in
                    Task { @MainActor in self?.appendLog(note) }
                }
            } catch {
                status = .failed(error.localizedDescription)
                return false
            }
        }
        worker.configure(.init(pairingPath: pairing.pairingPath,
                               address: Tunnel.address,
                               diskImageFolder: DiskImageStore.folder,
                               useCryptex: DiskImageStore.useCryptex))
        if forSpoofing {
            if !Watchdog.permissionAsked { Watchdog.requestPermission() }
            keepAlive.start()
            startHeartbeat()
        }
        return true
    }

    private func move(to coordinate: CLLocationCoordinate2D) {
        current = coordinate
        worker.send(coordinate)
        // A teleport is saved right away; joystick and route steps at most every 10 s.
        if motion == .holding || Date().timeIntervalSince(lastSaved) > 10 {
            lastSaved = Date()
            UserDefaults.standard.set([coordinate.latitude, coordinate.longitude], forKey: Self.resumeKey)
        }
    }

    private func startHeartbeat() {
        guard heartbeat == nil else { return }
        heartbeat = Timer.scheduledTimer(withTimeInterval: heartbeatInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.beat() }
        }
    }

    private func beat() {
        guard isSpoofing, let current else { return }
        keepAlive.ensureRunning()
        if case .failed = status, Date() < retryAfter { return }
        worker.send(current)
    }

    private func stopMotionTimers() {
        joystickTimer?.invalidate()
        joystickTimer = nil
        routeTimer?.invalidate()
        routeTimer = nil
        joystickVector = .zero
        route = nil
        routePath = []
        routeProgress = 0
        routePaused = false
    }

    private func handle(_ event: LinkWorker.Event) {
        switch event {
        case .connecting:
            if status != .active { status = .connecting }
        case .connected:
            appendLog("Connected")
        case .sent:
            failures = 0
            if isSpoofing {
                status = .active
                lastConfirmed = Date()
                Watchdog.confirm()
            }
        case .failed(let message):
            failures += 1
            let wait = min(30, pow(2, Double(min(failures, 5))))
            retryAfter = Date().addingTimeInterval(wait)
            appendLog("Failed: \(message)")
            if isSpoofing || status != .off { status = .failed(failureMessage(message)) }
            // After a run of failures, also restart the WireGuard loopback in case iOS took
            // its socket away. (Not sooner: a restart briefly interrupts the tunnel.)
            if isSpoofing, failures % 6 == 0 {
                appendLog("Restarting the WireGuard loopback")
                LoopbackProxy.stop()
                if let problem = LoopbackProxy.start() { appendLog(problem) }
            }
        case .cleared:
            appendLog("Location restored to real GPS")
        case .log(let line):
            appendLog(line)
        }
    }

    private func appendLog(_ line: String) {
        let stamp = Date().formatted(date: .omitted, time: .standard)
        logLines.append("\(stamp)  \(line)")
        if logLines.count > 300 { logLines.removeFirst(logLines.count - 300) }
    }
}
