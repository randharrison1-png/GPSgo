import Foundation
import UIKit

/// Holds the RPPairing file made once on the PC with idevice_pair.
final class PairingStore: ObservableObject {
    @Published private(set) var hasPairingFile = false
    @Published private(set) var importedAt: Date?

    private static let fileName = "rp_pairing_file.plist"

    private var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pairing", isDirectory: true)
    }

    var pairingURL: URL { directory.appendingPathComponent(Self.fileName) }
    var pairingPath: String { pairingURL.path }

    init() { refresh() }

    func refresh() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let attributes = try? FileManager.default.attributesOfItem(atPath: pairingPath)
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
        refresh()
    }

    private func install(_ data: Data) throws {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              plist is [String: Any] else {
            throw LinkError(message: "That isn't a pairing file. Make one with idevice_pair in Remote pairing (RPPairing) mode.")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: pairingURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        refresh()
    }
}
