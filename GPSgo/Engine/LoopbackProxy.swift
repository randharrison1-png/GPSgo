import EMProxy
import Foundation
import UIKit

/// Replaces LocalDevVPN (pulled from the App Store in Dec 2026).
///
/// The free WireGuard app holds a tunnel whose only peer is 127.0.0.1:51820 — this
/// app. em_proxy listens there, swaps each packet's source and destination address and
/// hands it back, so a connection GPSgo opens to 10.7.0.1 arrives at the iPhone's own
/// developer services as if it came from another machine. Nothing leaves the phone.
///
/// The proxy only runs while GPSgo is running, which is why spoofing keeps GPSgo
/// alive in the background.
enum LoopbackProxy {
    static let bindAddress = "127.0.0.1:51820"
    static let wireGuardAppStoreURL = URL(string: "https://apps.apple.com/us/app/wireguard/id1441195209")!

    /// Lines from em_proxy for the Setup log. Set from the main actor.
    nonisolated(unsafe) static var logSink: (@MainActor (String) -> Void)?
    private nonisolated(unsafe) static var running = false
    private static let lock = NSLock()

    /// Starts the loopback if it isn't running. Returns an error message on failure.
    @discardableResult
    static func start() -> String? {
        lock.lock(); defer { lock.unlock() }
        if running { return nil }
        set_log_callback { level, message in
            guard level >= 1, let message else { return true }
            let line = "WireGuard loopback: " + String(cString: message)
            Task { @MainActor in LoopbackProxy.logSink?(line) }
            return true
        }
        let code = start_emotional_damage(bindAddress)
        switch code {
        case 0:
            running = true
            return nil
        case -4:
            // Port taken — usually SideStore's own copy of the same loopback, which works too.
            return "Port 51820 is in use by another app (SideStore?). Close it if WireGuard can't connect."
        default:
            return "WireGuard loopback failed to start (code \(code))."
        }
    }

    static func stop() {
        lock.lock(); defer { lock.unlock() }
        guard running else { return }
        _ = stop_emotional_damage()
        running = false
    }

    // MARK: - WireGuard config

    /// The tunnel to import into WireGuard. The keys are em_proxy's built-in pair (the
    /// same one SideStore uses), so this config also works for SideStore. Traffic is
    /// limited to 10.7.0.0/24 — the internet doesn't go through it.
    static let config = """
    [Interface]
    PrivateKey = AIIeeUDvk3NeAFJ9BWCQvPJize/9WZibMnGJ/0rt5k4=
    Address = 10.7.0.10/24

    [Peer]
    PublicKey = kHDoekeYhBvfW9a9UQ+UCmpbG423eejTjcjW+DT+JF0=
    AllowedIPs = 10.7.0.0/24
    Endpoint = 127.0.0.1:51820
    PersistentKeepalive = 25

    """

    /// GPSgo.conf in a temporary folder, ready to hand to WireGuard through the share sheet.
    static var configFileURL: URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("GPSgo.conf")
        try? config.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
