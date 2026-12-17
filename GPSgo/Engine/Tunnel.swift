import Darwin
import Foundation
import UIKit

/// The loopback tunnel that gives GPSgo a path to the iPhone's own developer services:
/// WireGuard + GPSgo's built-in loopback (LoopbackProxy), or LocalDevVPN for people who
/// still have it installed. Both put the phone on 10.7.0.x and reach it at 10.7.0.1.
enum Tunnel {
    static let defaultAddress = "10.7.0.1"
    private static let addressKey = "gpsgo.tunnelAddress"

    private static let schemeURL = URL(string: "localdevvpn://")!
    private static let enableURL = URL(string: "localdevvpn://enable?scheme=gpsgo")!

    static var address: String {
        get {
            let stored = UserDefaults.standard.string(forKey: addressKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return stored.isEmpty ? defaultAddress : stored
        }
        set { UserDefaults.standard.set(newValue, forKey: addressKey) }
    }

    /// True when a network interface sits on the tunnel's /24 (WireGuard or LocalDevVPN is on).
    static var looksConnected: Bool {
        let parts = address.split(separator: ".")
        guard parts.count == 4 else { return false }
        let prefix = parts.dropLast().joined(separator: ".") + "."
        return interfaceAddresses().contains { $0.hasPrefix(prefix) }
    }

    /// LocalDevVPN is no longer on the App Store, but an installed copy still works.
    static var localDevVPNInstalled: Bool { UIApplication.shared.canOpenURL(schemeURL) }

    static func openLocalDevVPN() {
        UIApplication.shared.open(enableURL) { ok in
            if !ok { UIApplication.shared.open(schemeURL) }
        }
    }

    private static func interfaceAddresses() -> [String] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }
        var results: [String] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            if let sa = entry.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(sa, socklen_t(MemoryLayout<sockaddr_in>.size),
                               &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    results.append(String(cString: host))
                }
            }
            cursor = entry.pointee.ifa_next
        }
        return results
    }
}
