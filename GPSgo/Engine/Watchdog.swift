import Foundation
import UserNotifications

/// Dead-man's switch for the spoof.
///
/// iOS doesn't let an app switch Location Services off, and an app that iOS has closed
/// can't run any code at all. So instead of acting at the moment of failure, GPSgo keeps
/// alarms scheduled a couple of minutes ahead and pushes them back every time the phone
/// confirms the spoofed location. If confirmations stop — GPSgo was closed by iOS or by
/// you, the tunnel dropped, the phone's developer services went away — nothing pushes
/// them back and they go off, even though GPSgo is no longer running.
@MainActor
enum Watchdog {
    /// First alarm after this long without a confirmed location, then reminders.
    static let delays: [TimeInterval] = [120, 600, 1800]
    private static let ids = ["gpsgo.watchdog.0", "gpsgo.watchdog.1", "gpsgo.watchdog.2"]
    private static var lastArmed = Date.distantPast
    private(set) static var permissionAsked = false

    static func requestPermission() {
        permissionAsked = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Called every time the phone confirms the spoofed location.
    static func confirm() {
        // Re-scheduling every few seconds is pointless; every 15 s keeps the alarm
        // at most ~2¼ minutes away.
        guard Date().timeIntervalSince(lastArmed) >= 15 else { return }
        lastArmed = Date()
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: ids)
        for (index, delay) in delays.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = index == 0 ? "GPSgo stopped spoofing" : "GPSgo is still not spoofing"
            content.body = "Your iPhone may be showing your real location. Open GPSgo to resume, or turn off Location Services in Settings → Privacy & Security."
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            center.add(UNNotificationRequest(identifier: ids[index], content: content, trigger: trigger))
        }
    }

    /// Called when you stop spoofing on purpose.
    static func disarm() {
        lastArmed = .distantPast
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}
