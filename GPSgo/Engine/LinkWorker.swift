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
    private let link = DeviceLink()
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
            do {
                if !self.link.isOpen { try self.openLink() }
                completion(.success(()))
            } catch {
                self.link.close()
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

        do {
            if !link.isOpen { try openLink() }
            do {
                try link.set(latitude: coordinate.latitude, longitude: coordinate.longitude)
            } catch {
                // A stale connection (phone slept, VPN blipped): rebuild once and retry.
                emit(.log("Reconnecting after: \(error.localizedDescription)"))
                link.close()
                try openLink()
                try link.set(latitude: coordinate.latitude, longitude: coordinate.longitude)
            }
            emit(.sent(coordinate))
        } catch {
            link.close()
            emit(.failed(error.localizedDescription))
        }
    }

    private func openLink() throws {
        lock.lock(); let config = self.config; lock.unlock()
        guard let config else { throw LinkError(message: "Not configured") }
        emit(.connecting)
        try link.open(pairingPath: config.pairingPath,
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
