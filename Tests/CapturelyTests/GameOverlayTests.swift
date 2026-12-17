import AppKit
import Foundation
import Testing
@testable import Capturely

@MainActor
@Test func overlayReplayDurationsRespectConfiguredBuffer() {
    #expect(GameOverlayView.replayDurations(limit: 10) == [10])
    #expect(GameOverlayView.replayDurations(limit: 30) == [15, 30])
    #expect(GameOverlayView.replayDurations(limit: 90) == [15, 30, 60, 90])
    #expect(GameOverlayView.replayDurations(limit: 0).isEmpty)
}

@MainActor @Test func overlayStaysFlushToTheSelectedScreenEdge() {
    let screen = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    let visible = CGRect(x: -1850, y: 30, width: 1850, height: 1025)
    let origin = GameOverlayController.dockedOrigin(screenFrame: screen, visibleFrame: visible, panelSize: CGSize(width: 244, height: 252))
    #expect(origin.x == -1920)
    #expect(origin.y == 803)
}


@MainActor @Test func overlaySeparatesWarmupSavingAndReadyStates() {
    let game = Game(displayName: "Roblox")
    var status = RecordingDisplayStatus(captureState: .recording(game: game, preset: .competitiveRivals), bufferDurationSeconds: 1)
    #expect(GameOverlayView.stateLabel(status) == "BUFFERING")
    status.bufferDurationSeconds = 10
    #expect(GameOverlayView.stateLabel(status) == "READY")
    status.captureState = .savingClip(game: game)
    #expect(GameOverlayView.stateLabel(status) == "SAVING")
}

@MainActor @Test func overlayAccentContrastFollowsTheSelectedColor() {
    for rgb in [0xFFFFFF, 0xFFC83D, 0x2EE6C9, 0xFF6B9A, 0xE23A3F] {
        #expect(CyberTheme.usesBlackLabel(rgb: rgb))
    }
    for rgb in [0x000000, 0x0000FF, 0xD6334A] {
        #expect(!CyberTheme.usesBlackLabel(rgb: rgb))
    }
}

@MainActor @Test func compactOverlayPassesClicksThroughAndExpandsWithToggle() async throws {
    let backend = CaptureBackend()
    let controller = GameOverlayController()
    let existing = NSApplication.shared.windows
    defer { controller.hide() }
    controller.present(backend: backend, compact: true)
    let panel = try #require(NSApplication.shared.windows.first { $0 is GameOverlayPanel && !existing.contains($0) && $0.isVisible })
    #expect(panel.ignoresMouseEvents)
    #expect(panel.frame.size == GameOverlayView.compactSize)
    controller.toggle(backend: backend)
    #expect(!panel.ignoresMouseEvents)
    #expect(panel.frame.size == GameOverlayView.size)
    #expect(controller.isVisible && !controller.isCompact)
    controller.toggle(backend: backend)
    #expect(!controller.isVisible)
    #expect(panel.ignoresMouseEvents)
    // A rapid reopen must cancel the previous exit, including across a mode change.
    controller.present(backend: backend, compact: true)
    try await Task.sleep(for: .milliseconds(250))
    #expect(controller.isVisible && controller.isCompact)
    controller.hide()
    try await Task.sleep(for: .milliseconds(250))
    #expect(!panel.isVisible)
}

@MainActor @Test func draggedOverlayKeepsTopLeftAndFitsAfterExpansion() {
    let bounds = CGRect(x: 0, y: 0, width: 1280, height: 720)
    let previous = CGRect(x: 300, y: 400, width: 178, height: 36)
    let size = GameOverlayView.size
    #expect(GameOverlayController.restoredOrigin(previous: previous, dock: .zero, size: size, bounds: bounds)
            == CGPoint(x: 300, y: 436 - size.height))
    let corner = CGRect(x: 1100, y: 0, width: 178, height: 36)
    #expect(GameOverlayController.restoredOrigin(previous: corner, dock: .zero, size: size, bounds: bounds)
            == CGPoint(x: 1280 - size.width, y: 0))
}

@MainActor @Test func replayRulerTracksOnlyActualBufferedSeconds() {
    #expect(ReplayRuler.fraction(seconds: 0, capacity: 30) == 0)
    #expect(ReplayRuler.fraction(seconds: 15, capacity: 30) == 0.5)
    #expect(ReplayRuler.fraction(seconds: 30, capacity: 30) == 1)
    #expect(ReplayRuler.fraction(seconds: 85, capacity: 30) == 1)
    #expect(ReplayRuler.fraction(seconds: 1, capacity: 0) == 0)
}

@MainActor @Test func profileDepthRespondsOnlyToFocusedInteraction() {
    typealias Pose = ProfileButtonStyle.Pose
    #expect(Pose.resolve(focused: true, reduceMotion: false, hovered: false, pressed: false) == .idle)
    #expect(Pose.resolve(focused: true, reduceMotion: false, hovered: true, pressed: false) == .raised)
    #expect(Pose.resolve(focused: true, reduceMotion: false, hovered: true, pressed: true) == .pressed)
    #expect(Pose.resolve(focused: false, reduceMotion: false, hovered: true, pressed: true) == .idle)
    #expect(Pose.resolve(focused: true, reduceMotion: true, hovered: true, pressed: false) == .idle)
}
