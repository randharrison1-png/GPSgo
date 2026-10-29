import Foundation

/// Apple's developer disk image, which makes the location-simulation service exist on
/// the phone. Downloaded once (about 20 MB) from the public doronz88/DeveloperDiskImage
/// mirror, the same source StikDebug and similar tools use.
@MainActor
enum DiskImageStore {
    /// iOS 26.4 and newer need the cryptex form of the image.
    static var useCryptex: Bool {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return v.majorVersion > 26 || (v.majorVersion == 26 && v.minorVersion >= 4)
    }

    private static var variant: String {
        useCryptex ? "Xcode_iOS_DDI_Cryptex" : "Xcode_iOS_DDI_Personalized"
    }

    private static var fileNames: [String] {
        var names = ["BuildManifest.plist", "Image.dmg", "Image.dmg.trustcache"]
        if useCryptex { names += ["Image.dmg.cryptex_info", "Image.dmg.root_hash"] }
        return names
    }

    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DiskImage", isDirectory: true)
            .appendingPathComponent(variant, isDirectory: true)
    }

    static var isReady: Bool {
        fileNames.allSatisfy { name in
            let path = folder.appendingPathComponent(name).path
            let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.intValue ?? 0
            return size > 0
        }
    }

    static func download(progress: @escaping (String) -> Void) async throws {
        let fm = FileManager.default
        try? fm.removeItem(at: folder)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = "https://raw.githubusercontent.com/doronz88/DeveloperDiskImage/main/PersonalizedImages/\(variant)/"
        for (index, name) in fileNames.enumerated() {
            progress("Downloading disk image \(index + 1)/\(fileNames.count): \(name)")
            guard let url = URL(string: base + name) else {
                throw LinkError(message: "Bad download address for \(name)")
            }
            let (tmp, response) = try await URLSession.shared.download(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw LinkError(message: "Download of \(name) failed — check your internet connection")
            }
            let destination = folder.appendingPathComponent(name)
            try? fm.removeItem(at: destination)
            try fm.moveItem(at: tmp, to: destination)
        }
        progress("Disk image ready")
    }

    static func delete() {
        try? FileManager.default.removeItem(at: folder)
    }
}
