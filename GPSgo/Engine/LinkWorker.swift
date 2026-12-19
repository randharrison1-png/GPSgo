import CoreLocation
import Foundation

/// Owns the DeviceLink and its serial queue. Coordinates are coalesced: if several
/// arrive while a connection is still opening, only the newest one is sent.
final class LinkWorker: @unchecked Sendable {
    struct Config {
        var pairingPath: String
        var address: String
        var diskImageFolder: URL
        var useCryptex: Bool
    }

    enum Event {
        case connecting
        case connected
        case sent(CLLocationCoordinate2D)
        case failed(String)
        case cleared
        case log(String)
    }

    var onEvent: (@Sendable (Event) -> Void)?

    private let queue = DispatchQueue(label: "app.gpsgo.link", qos: .userInitiated)
    private var link = DeviceLink()
    private let lock = NSLock()
    private var pending: CLLocationCoordinate2D?
    private var drainScheduled = false
    private var config: Config?

    func configure(_ config: Config) {
        lock.lock(); self.config = config; lock.unlock()
    }

    func send(_ coordinate: CLLocationCoordinate2D) {
        lock.lock()
        pending = coordinate
        let schedule = !drainScheduled
        drainScheduled = true
        lock.unlock()
        if schedule { queue.async { self.drain() } }
    }

    /// Restores the real GPS and closes the connection.
    func clear() {
        lock.lock(); pending = nil; lock.unlock()
        queue.async {
            if self.link.isOpen {
                do { try self.link.clear() } catch { self.emit(.log("Clear: \(error.localizedDescription)")) }
            }
            self.link.close()
            self.emit(.cleared)
        }
    }

    /// Opens the connection without moving the location (Setup → Test connection).
    func test(completion: @escaping @Sendable (Result<Void, Error>) -> Void) {
        queue.async {
            if self.link.isOpen {
                completion(.success(()))
                return
            }
            let fresh = DeviceLink()
            do {
                try self.openLink(into: fresh)
                self.link = fresh
                completion(.success(()))
            } catch {
                fresh.close()
                completion(.failure(error))
            }
        }
    }

    private func drain() {
        lock.lock()
        let coordinate = pending
        pending = nil
        drainScheduled = false
        lock.unlock()
        guard let coordinate else { return }

        // 1. Use the connection we already have. Off Wi-Fi this matters most: iOS keeps an
        //    existing connection alive over cellular but won't let a new one be opened.
        //    A failed update during a Wi-Fi → cellular hand-off is usually a blip, so retry
        //    on the same connection before giving up on it.
        if link.isOpen {
            for attempt in 0..<4 {
                if attempt > 0 { Thread.sleep(forTimeInterval: Double(attempt) * 1.5) }
                do {
                    try link.set(latitude: coordinate.latitude, longitude: coordinate.longitude)
                    emit(.sent(coordinate))
                    return
                } catch {
                    emit(.log("Update failed on the open connection (try \(attempt + 1)/4): \(error.localizedDescription)"))
                }
            }
            emit(.log("Open connection isn't answering — trying a new one alongside it"))
        }

        // 2. Open a fresh connection WITHOUT closing the old one first, so a failed attempt
        //    (e.g. off Wi-Fi) doesn't throw away a connection that might still recover.
        let fresh = DeviceLink()
        do {
            try openLink(into: fresh)
            try fresh.set(latitude: coordinate.latitude, longitude: coordinate.longitude)
            link.close()
            link = fresh
            emit(.sent(coordinate))
        } catch {
            fresh.close()
            emit(.failed(error.localizedDescription))
        }
    }

    private func openLink(into target: DeviceLink) throws {
        lock.lock(); let config = self.config; lock.unlock()
        guard let config else { throw LinkError(message: "Not configured") }
        emit(.connecting)
        try target.open(pairingPath: config.pairingPath,
                      address: config.address,
                      diskImageFolder: config.diskImageFolder,
                      useCryptex: config.useCryptex,
                      log: { self.emit(.log($0)) })
        emit(.connected)
    }

    private func emit(_ event: Event) {
        onEvent?(event)
    }
}
