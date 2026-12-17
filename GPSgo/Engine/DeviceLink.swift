// DeviceLink — talks to this iPhone's own developer services from inside the app.
//
// Chain:
//   WireGuard + in-app loopback, or LocalDevVPN (10.7.0.1) → RemotePairing tunnel (port 49152, RPPairing file)
//     → RSD handshake → developer disk image (mounted if needed)
//     → Instruments "LocationSimulation" channel → locationd
//
// Every method blocks. Only LinkWorker calls into this class, always from its one
// serial queue, so the raw pointers below are never touched from two threads.

import Darwin
import Foundation
import idevice

struct LinkError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

final class DeviceLink {
    private var adapter: OpaquePointer?
    private var handshake: OpaquePointer?
    private var remoteServer: OpaquePointer?
    private var locationSim: OpaquePointer?

    var isOpen: Bool { locationSim != nil }

    deinit { close() }

    // MARK: - Public

    /// Opens the full chain. Mounts the developer disk image only if the location
    /// service isn't reachable yet (it stays mounted until the phone reboots).
    func open(pairingPath: String,
              address: String,
              diskImageFolder: URL,
              useCryptex: Bool,
              log: (String) -> Void) throws {
        close()
        do {
            try openTunnel(pairingPath: pairingPath, address: address)
            log("Developer tunnel connected")
            do {
                try openLocationChannel()
            } catch let channelError {
                // If the image is already there, mounting again won't help — report the real error.
                if useCryptex && cryptexImageInstalled() { throw channelError }
                log("Location service not available yet — mounting developer disk image")
                try mountDiskImage(folder: diskImageFolder, useCryptex: useCryptex)
                log("Developer disk image mounted")
                // The RSD service list is captured at handshake time, so start a fresh one.
                close()
                try openTunnel(pairingPath: pairingPath, address: address)
                try openLocationChannel()
            }
            log("Location simulation ready")
        } catch {
            close()
            throw error
        }
    }

    func set(latitude: Double, longitude: Double) throws {
        guard let locationSim else { throw LinkError(message: "Not connected") }
        try check(location_simulation_set(locationSim, latitude, longitude), "Set location")
    }

    func clear() throws {
        guard let locationSim else { throw LinkError(message: "Not connected") }
        try check(location_simulation_clear(locationSim), "Clear location")
    }

    func close() {
        // The location client borrows the remote server, so it is freed first.
        if let locationSim { location_simulation_free(locationSim) }
        if let remoteServer { remote_server_free(remoteServer) }
        if let handshake { rsd_handshake_free(handshake) }
        if let adapter { adapter_free(adapter) }
        locationSim = nil
        remoteServer = nil
        handshake = nil
        adapter = nil
    }

    // MARK: - Steps

    private func openTunnel(pairingPath: String, address: String) throws {
        var pairing: OpaquePointer?
        try check(rp_pairing_file_read(pairingPath, &pairing), "Read pairing file")
        guard let pairing else { throw LinkError(message: "The pairing file could not be read") }
        defer { rp_pairing_file_free(pairing) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(49152).bigEndian
        guard inet_pton(AF_INET, address, &addr.sin_addr) == 1 else {
            throw LinkError(message: "\(address) isn't a valid IPv4 address (check Setup → Tunnel address)")
        }

        var newAdapter: OpaquePointer?
        var newHandshake: OpaquePointer?
        let err = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                tunnel_create_rppairing(sa,
                                        socklen_t(MemoryLayout<sockaddr_in>.size),
                                        "GPSgo",
                                        pairing,
                                        nil,
                                        nil,
                                        &newAdapter,
                                        &newHandshake)
            }
        }
        try check(err, "Connect through the tunnel (WireGuard)")
        guard newAdapter != nil, newHandshake != nil else {
            if let newHandshake { rsd_handshake_free(newHandshake) }
            if let newAdapter { adapter_free(newAdapter) }
            throw LinkError(message: "The tunnel opened without a session")
        }
        adapter = newAdapter
        handshake = newHandshake
    }

    private func openLocationChannel() throws {
        var server: OpaquePointer?
        try check(remote_server_connect_rsd(adapter, handshake, &server), "Open developer services")
        var sim: OpaquePointer?
        if let err = location_simulation_new(server, &sim) {
            remote_server_free(server)
            try check(err, "Open location simulation")
        }
        remoteServer = server
        locationSim = sim
    }

    private func cryptexImageInstalled() -> Bool {
        var installed: UnsafeMutablePointer<InstalledCryptexC>?
        if let err = cryptexd_installed_ddi(adapter, handshake, &installed) {
            idevice_error_free(err)
            return false
        }
        defer { cryptexd_free_installed_cryptex(installed) }
        return installed != nil
    }

    private func mountDiskImage(folder: URL, useCryptex: Bool) throws {
        if useCryptex {
            // iOS 26.4 and newer install the developer image as a cryptex.
            var assets: OpaquePointer?
            try check(cryptex1_assets_load(folder.path, &assets), "Load disk image")
            defer { cryptex1_assets_free(assets) }
            var installed: UnsafeMutablePointer<InstalledCryptexC>?
            try check(cryptexd_install_ddi(adapter, handshake, assets, &installed), "Install disk image")
            cryptexd_free_installed_cryptex(installed)
            return
        }

        // iOS 17 – 26.3: personalized image, signed by Apple for this phone's chip.
        let image = try Data(contentsOf: folder.appendingPathComponent("Image.dmg"), options: .mappedIfSafe)
        let trustcache = try Data(contentsOf: folder.appendingPathComponent("Image.dmg.trustcache"))
        let manifest = try Data(contentsOf: folder.appendingPathComponent("BuildManifest.plist"))

        var lockdown: OpaquePointer?
        try check(lockdownd_connect_rsd(adapter, handshake, &lockdown), "Open lockdown")
        defer { lockdownd_client_free(lockdown) }
        var chipPlist: plist_t?
        try check(lockdownd_get_value(lockdown, "UniqueChipID", nil, &chipPlist), "Read chip ID")
        defer { plist_free(chipPlist) }
        var chipID: UInt64 = 0
        plist_get_uint_val(chipPlist, &chipID)
        guard chipID != 0 else { throw LinkError(message: "Couldn't read the phone's chip ID") }

        var mounter: OpaquePointer?
        try check(image_mounter_connect_rsd(adapter, handshake, &mounter), "Open image mounter")
        defer { image_mounter_free(mounter) }

        let err = image.withUnsafeBytes { img in
            trustcache.withUnsafeBytes { tc in
                manifest.withUnsafeBytes { bm in
                    image_mounter_mount_personalized_rsd(
                        mounter, adapter, handshake,
                        img.bindMemory(to: UInt8.self).baseAddress, image.count,
                        tc.bindMemory(to: UInt8.self).baseAddress, trustcache.count,
                        bm.bindMemory(to: UInt8.self).baseAddress, manifest.count,
                        nil, chipID)
                }
            }
        }
        try check(err, "Mount disk image")
    }

    private func check(_ err: UnsafeMutablePointer<IdeviceFfiError>?, _ step: String) throws {
        guard let err else { return }
        let detail = err.pointee.message.map { String(cString: $0) } ?? "error \(err.pointee.code)"
        idevice_error_free(err)
        throw LinkError(message: "\(step): \(detail)")
    }
}
