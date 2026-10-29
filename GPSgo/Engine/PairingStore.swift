import Foundation
import UIKit

/// Holds the Remote-pairing (RPPairing) file made once on the PC — either iloader's
/// exported pairing file (it contains both kinds) or idevice_pair's RPPairing file.
final class PairingStore: ObservableObject {
    @Published private(set) var hasPairingFile = false
    @Published private(set) var importedAt: Date?
    /// Set when a file was found in GPSgo's Files folder but couldn't be used.
    @Published private(set) var folderProblem: String?

    private static let fileName = "rp_pairing_file.plist"
    private static let pairingExtensions: Set<String> = ["plist", "mobiledevicepairing", "mobiledevicepair", "rppairing"]

    private var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pairing", isDirectory: true)
    }

    /// Shows up in the Files app as On My iPhone → GPSgo.
    private var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var pairingURL: URL { directory.appendingPathComponent(Self.fileName) }
    var pairingPath: String { pairingURL.path }

    init() { refresh() }

    func refresh() {
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        // Leave a hint file so the GPSgo folder appears in the Files app.
        let hint = documents.appendingPathComponent("Put your pairing file here.txt")
        if !fm.fileExists(atPath: hint.path) {
            try? "Copy your pairing file (from iloader Export or idevice_pair) into this folder, then open GPSgo."
                .write(to: hint, atomically: true, encoding: .utf8)
        }
        if !fm.fileExists(atPath: pairingPath) { importFromDocumentsFolder() }
        let attributes = try? fm.attributesOfItem(atPath: pairingPath)
        hasPairingFile = attributes != nil
        importedAt = attributes?[.modificationDate] as? Date
    }

    /// Import from Files, AirDrop or "Open in GPSgo".
    func importFile(at url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        try install(data)
    }

    /// For when a file picker misbehaves: copy the pairing file's text, then paste.
    func importFromClipboard() throws {
        let board = UIPasteboard.general
        if let url = board.url, url.isFileURL {
            try importFile(at: url)
            return
        }
        let candidates: [Data?] = [
            board.data(forPasteboardType: "com.apple.property-list"),
            board.data(forPasteboardType: "public.xml"),
            board.string?.data(using: .utf8),
        ]
        guard let data = candidates.compactMap({ $0 }).first(where: { !$0.isEmpty }) else {
            throw LinkError(message: "The clipboard is empty. Copy the whole pairing file text first.")
        }
        try install(data)
    }

    func remove() {
        try? FileManager.default.removeItem(at: pairingURL)
        hasPairingFile = false
        importedAt = nil
    }

    /// Picks up a pairing file dropped into On My iPhone → GPSgo.
    private func importFromDocumentsFolder() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: documents, includingPropertiesForKeys: nil) else { return }
        var lastProblem: String?
        for url in files where Self.pairingExtensions.contains(url.pathExtension.lowercased()) {
            do {
                try install(try Data(contentsOf: url), refreshAfter: false)
                folderProblem = nil
                return
            } catch {
                lastProblem = "\(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
        folderProblem = lastProblem
    }

    private func install(_ data: Data, refreshAfter: Bool = true) throws {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any] else {
            throw LinkError(message: "That isn't a pairing file. Use iloader's Export, or idevice_pair in Remote pairing (RPPairing) mode.")
        }
        // The Remote-pairing keys are what GPSgo needs. iloader's file has them alongside
        // the older lockdown keys; a lockdown-only file doesn't work on iOS 26.4+.
        let hasRemoteKeys = dict["public_key"] is Data && dict["private_key"] is Data && dict["identifier"] is String
        guard hasRemoteKeys else {
            throw LinkError(message: "This is an old-style (lockdown) pairing file. GPSgo needs a Remote pairing one: use iloader → Manage Pairing File → Export, or idevice_pair in Remote pairing (RPPairing) mode.")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: pairingURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        if refreshAfter { refresh() }
    }
}
