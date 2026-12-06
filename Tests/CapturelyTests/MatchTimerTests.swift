import Foundation
import Testing
@testable import Capturely

@Test func matchClockFormatsStopwatchAndCountdown() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    #expect(MatchClock.elapsed(since: now.addingTimeInterval(-754), now: now) == "12:34")
    #expect(MatchClock.elapsed(since: now.addingTimeInterval(10), now: now) == "0:00")
    #expect(MatchClock.format(3725) == "1:02:05")
    let ahead = MatchClock.remaining(until: now.addingTimeInterval(1082), now: now)
    #expect(ahead.text == "18:02" && !ahead.overdue && !ahead.warning)
    #expect(MatchClock.remaining(until: now.addingTimeInterval(299), now: now).warning)
    let over = MatchClock.remaining(until: now.addingTimeInterval(-190), now: now)
    #expect(over.text == "+3:10" && over.overdue)
}

@Test func deadlineUsesNextOccurrenceAndExpiresAfterThreeHours() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Vancouver"))
    let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 23, minute: 0)))
    let oneAM = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 1, minute: 0)))
    let tenPM = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 22, minute: 30)))
    let tonight = AppSettings.nextOccurrence(of: oneAM, after: now, calendar: calendar)
    #expect(tonight == calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 1, minute: 0)))
    #expect(AppSettings.nextOccurrence(of: tenPM, after: now, calendar: calendar) == calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 22, minute: 30)))

    var settings = AppSettings.defaults
    settings.matchDeadline = now.addingTimeInterval(-600)
    #expect(settings.activeMatchDeadline(now: now) == now.addingTimeInterval(-600))
    #expect(settings.activeMatchDeadline(now: now.addingTimeInterval(3 * 3600)) == nil)

    let decoded = try JSONDecoder.capturely.decode(AppSettings.self, from: JSONEncoder.capturely.encode(settings))
    #expect(decoded.matchDeadline == settings.matchDeadline)
}

@Test func deadlineRemindersSkipPastTimes() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    #expect(NotificationService.deadlineReminders(deadline: now.addingTimeInterval(600), now: now).map(\.0)
        == [NotificationService.deadlineWarningID, NotificationService.deadlineID])
    #expect(NotificationService.deadlineReminders(deadline: now.addingTimeInterval(120), now: now).map(\.0) == [NotificationService.deadlineID])
    #expect(NotificationService.deadlineReminders(deadline: now.addingTimeInterval(-5), now: now).isEmpty)
}

@Test func timerBridgeWritesFrameBarSchemaAndRemovesEmptyState() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("capturely-timer.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    MatchTimerBridge.write(MatchTimerState(startedAt: 10, deadline: 20), to: url)
    let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Double])
    #expect(object == ["schemaVersion": 1, "startedAt": 10, "deadline": 20])
    MatchTimerBridge.write(MatchTimerState(), to: url)
    #expect(!FileManager.default.fileExists(atPath: url.path))
}

@MainActor @Test func overlaysAnchorToTheGameWindow() {
    let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    let visible = CGRect(x: 0, y: 0, width: 1920, height: 1050)
    let size = GameOverlayView.size
    // Windowed game: below its title bar, not under the menu bar.
    let windowed = OverlayAnchor.contentRect(game: CGRect(x: 200, y: 100, width: 1280, height: 748), screen: screen)
    #expect(windowed == CGRect(x: 200, y: 100, width: 1280, height: 720))
    let origin = GameOverlayController.dockedOrigin(screenFrame: screen, visibleFrame: visible, panelSize: size, gameFrame: windowed)
    #expect(origin == CGPoint(x: 200, y: 820 - size.height))
    // Fullscreen game: flush with the top of the screen even when visibleFrame still reserves the menu bar.
    let fullscreen = OverlayAnchor.contentRect(game: screen, screen: screen)
    #expect(GameOverlayController.dockedOrigin(screenFrame: screen, visibleFrame: visible, panelSize: size, gameFrame: fullscreen).y == 1080 - size.height)
    #expect(OverlayAnchor.contentRect(game: CGRect(x: 0, y: 0, width: 100, height: 100), screen: screen) == nil)
    #expect(GameOverlayController.toastOrigin(anchor: screen, size: GameOverlayController.toastSize) == CGPoint(x: 1920 - 288 - 16, y: 1080 - 60 - 16))
}
