import Foundation
import UserNotifications

/// Shows banners even while Capturely is frontmost; without this macOS drops them silently.
final class ForegroundNotificationPresenter: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = ForegroundNotificationPresenter()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}

struct NotificationService: Sendable {
    static let deadlineWarningID = "capturely.deadline.warning"
    static let deadlineID = "capturely.deadline"
    /// UNUserNotificationCenter traps outside an app bundle (swift test, swift run).
    var isEnabled = Bundle.main.bundlePath.hasSuffix(".app")

    private static let authorization = Task<Void, Never> {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func requestAuthorization() async throws {
        guard isEnabled else { return }
        // One shared request: repeated XPC round trips delayed every recording banner.
        await Self.authorization.value
    }

    func notifyRecordingStarted(gameName: String) async throws {
        await post(id: "capturely.recording", title: "Recording \(gameName)", body: "Replay buffer is live.")
    }

    func notifyClipSaved(gameName: String, seconds: Int) async throws {
        await post(id: "capturely.saved.\(UUID().uuidString)", title: "Clip saved · \(seconds)s", body: "\(gameName) clip is in your library.")
    }

    /// Replaces any earlier deadline reminders: one five minutes before and one at the deadline.
    func scheduleDeadline(_ deadline: Date?, now: Date = Date()) async {
        guard isEnabled else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.deadlineWarningID, Self.deadlineID])
        guard let deadline else { return }
        await Self.authorization.value
        for (id, fireAt, title, body) in Self.deadlineReminders(deadline: deadline, now: now) {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fireAt.timeIntervalSince(now), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }

    static func deadlineReminders(deadline: Date, now: Date) -> [(String, Date, String, String)] {
        let time = deadline.formatted(date: .omitted, time: .shortened)
        return [
            (deadlineWarningID, deadline.addingTimeInterval(-300), "5 minutes left", "Finish this match — you planned to get off at \(time)."),
            (deadlineID, deadline, "Time to get off", "It's \(time). Save your clips and wrap up.")
        ].filter { $0.1.timeIntervalSince(now) >= 1 }
    }

    private func post(id: String, title: String, body: String) async {
        guard isEnabled else { return }
        await Self.authorization.value
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.threadIdentifier = "capturely"
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}
