import AVFoundation
import CoreLocation
import Foundation

/// iOS drops a simulated location when the app sending it goes quiet, so while
/// spoofing GPSgo keeps itself running in the background with near-silent audio
/// plus a low-accuracy location session (both are standard background modes).
final class KeepAlive: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var player: AVAudioPlayer?
    private(set) var isRunning = false

    /// Last fix the phone reported — the real GPS before spoofing starts.
    private(set) var lastFix: CLLocationCoordinate2D?
    var onFix: ((CLLocationCoordinate2D) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.pausesLocationUpdatesAutomatically = false

        // A phone call, Siri or another app's audio can stop the silent track. Without
        // it iOS may suspend GPSgo, so it is restarted as soon as it's allowed.
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(audioInterrupted(_:)),
                           name: AVAudioSession.interruptionNotification, object: nil)
        center.addObserver(self, selector: #selector(mediaServicesReset),
                           name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
    }

    /// Called on every heartbeat while spoofing: restarts anything iOS stopped.
    func ensureRunning() {
        guard isRunning else { return }
        if player?.isPlaying != true {
            NSLog("[GPSgo] keep-alive audio was stopped — restarting")
            player = nil
            startAudio()
        }
        manager.startUpdatingLocation()
    }

    @objc private func audioInterrupted(_ note: Notification) {
        guard isRunning,
              let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
        DispatchQueue.main.async { [weak self] in
            self?.player = nil
            self?.startAudio()
        }
    }

    @objc private func mediaServicesReset() {
        guard isRunning else { return }
        DispatchQueue.main.async { [weak self] in
            self?.player = nil
            self?.startAudio()
        }
    }

    /// Light, foreground-only updates so the map can show where you really are.
    func requestLocation() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        startAudio()
        manager.requestAlwaysAuthorization()
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        manager.allowsBackgroundLocationUpdates = false
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        lastFix = c
        onFix?(c)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    private func startAudio() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: [.mixWithOthers])
            try session.setActive(true)
            let p = try AVAudioPlayer(contentsOf: try Self.silentFile())
            p.numberOfLoops = -1
            p.volume = 0.01
            p.prepareToPlay()
            p.play()
            player = p
        } catch {
            NSLog("[GPSgo] keep-alive audio failed: \(error.localizedDescription)")
        }
    }

    /// Writes one second of silent 16-bit mono PCM to a temporary WAV file.
    private static func silentFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gpsgo-silence.wav")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let rate: UInt32 = 8000
        let samples = rate
        let dataSize = samples * 2
        var data = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); u32(36 + dataSize)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
        data.append(contentsOf: Array("data".utf8)); u32(dataSize)
        data.append(Data(count: Int(dataSize)))
        try data.write(to: url, options: .atomic)
        return url
    }
}
