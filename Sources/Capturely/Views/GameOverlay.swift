import AppKit
import SwiftUI

/// Where overlays sit: on the game's own window when we can see it, otherwise on its screen.
enum OverlayAnchor {
    /// Largest normal-layer window of `pid`, in Cocoa (bottom-left) coordinates. Needs no Screen Recording access.
    static func gameWindowFrame(pid: pid_t?) -> CGRect? {
        guard let pid,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? 0
        return list.compactMap { info -> CGRect? in
            guard (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width >= 320, rect.height >= 240 else { return nil }
            return CGRect(x: rect.minX, y: primaryMaxY - rect.maxY, width: rect.width, height: rect.height)
        }.max { $0.width * $0.height < $1.width * $1.height }
    }

    /// Game content area on its screen. Windowed games lose their title bar so controls stay clickable.
    static func contentRect(game: CGRect?, screen: CGRect) -> CGRect? {
        guard let game else { return nil }
        let visible = game.intersection(screen)
        guard !visible.isNull, visible.width >= 320, visible.height >= 240 else { return nil }
        // shortcut: assumes the standard 28 pt title bar; read the window's real chrome if a game uses a taller one.
        let titlebar: CGFloat = visible.maxY >= screen.maxY - 1 ? 0 : 28
        return CGRect(x: visible.minX, y: visible.minY, width: visible.width, height: visible.height - titlebar)
    }

    static func screen(for game: CGRect?, preferredDisplayID: UInt32?) -> NSScreen? {
        if let game, let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: game.midX, y: game.midY)) }) {
            return screen
        }
        return NSScreen.screens.first { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == preferredDisplayID
        } ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    }
}

enum ReplayToast: Equatable {
    case saving(seconds: Int)
    case saved(seconds: Int)
    case failed(String)
}

@MainActor
final class GameOverlayController: ObservableObject {
    @Published private(set) var isVisible = false
    private var dismissTask: Task<Void, Never>?
    private var panel: GameOverlayPanel?
    private var toastPanel: GameOverlayPanel?
    private var toastHost: NSHostingView<ReplayToastView>?
    private var toastDismissTask: Task<Void, Never>?
    /// Set by the app so toasts land on the game even when the docked overlay is closed.
    var anchorProvider: @MainActor () -> (pid: pid_t?, displayID: UInt32?) = { (nil, nil) }

    static let toastSize = CGSize(width: 288, height: 60)

    func showSaving(seconds: Int) { showToast(.saving(seconds: seconds), for: .seconds(8)) }
    func showSaved(clip: Clip) { showToast(.saved(seconds: clip.durationSeconds), for: .seconds(3)) }
    func showFailed(_ message: String) { showToast(.failed(message), for: .seconds(4)) }

    private func showToast(_ toast: ReplayToast, for duration: Duration) {
        toastDismissTask?.cancel()
        let panel = toastPanel ?? GameOverlayPanel()
        if toastPanel == nil {
            panel.title = "Capturely Replay Toast"
            panel.ignoresMouseEvents = true
            panel.hasShadow = false
            let host = NSHostingView(rootView: ReplayToastView(toast: toast))
            // Fixed size: auto-sizing resized the panel after it was placed and pushed it off its anchor.
            host.sizingOptions = []
            panel.contentView = host
            toastPanel = panel
            toastHost = host
        } else {
            toastHost?.rootView = ReplayToastView(toast: toast)
        }
        let (pid, displayID) = anchorProvider()
        let game = OverlayAnchor.gameWindowFrame(pid: pid)
        if let screen = OverlayAnchor.screen(for: game, preferredDisplayID: displayID) {
            let anchor = OverlayAnchor.contentRect(game: game, screen: screen.frame) ?? screen.visibleFrame
            panel.setFrame(CGRect(origin: Self.toastOrigin(anchor: anchor, size: Self.toastSize), size: Self.toastSize), display: false)
        }
        panel.orderFrontRegardless()
        toastDismissTask = Task { [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            self?.toastPanel?.orderOut(nil)
        }
    }

    func toggle(backend: CaptureBackend) {
        if isVisible {
            hide()
            return
        }
        if panel == nil {
            let panel = GameOverlayPanel()
            panel.isMovableByWindowBackground = false
            panel.hasShadow = false
            let host = NSHostingView(rootView: GameOverlayView(backend: backend, controller: self, dismiss: { [weak self] in self?.hide() }))
            host.sizingOptions = []
            panel.contentView = host
            self.panel = panel
        }
        guard let panel else { return }
        let game = OverlayAnchor.gameWindowFrame(pid: backend.gamePID)
        if let screen = OverlayAnchor.screen(for: game, preferredDisplayID: backend.settings.selectedDisplayID) {
            let origin = Self.dockedOrigin(screenFrame: screen.frame, visibleFrame: screen.visibleFrame,
                                           panelSize: GameOverlayView.size,
                                           gameFrame: OverlayAnchor.contentRect(game: game, screen: screen.frame))
            panel.setFrame(CGRect(origin: origin, size: GameOverlayView.size), display: false)
        }
        // Never activate the app or make this panel key: the game keeps focus.
        dismissTask?.cancel()
        panel.ignoresMouseEvents = false
        panel.orderFrontRegardless()
        isVisible = true
    }

    /// Flush with the top-left of the game's content, or of the screen below the menu bar.
    static func dockedOrigin(screenFrame: CGRect, visibleFrame: CGRect, panelSize: CGSize, gameFrame: CGRect? = nil) -> CGPoint {
        if let gameFrame, gameFrame.width >= panelSize.width, gameFrame.height >= panelSize.height {
            return CGPoint(x: gameFrame.minX, y: gameFrame.maxY - panelSize.height)
        }
        return CGPoint(x: screenFrame.minX, y: visibleFrame.maxY - panelSize.height)
    }

    static func toastOrigin(anchor: CGRect, size: CGSize, inset: CGFloat = 16) -> CGPoint {
        CGPoint(x: anchor.maxX - size.width - inset, y: anchor.maxY - size.height - inset)
    }

    func hide() {
        isVisible = false
        panel?.ignoresMouseEvents = true
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(260)) } catch { return }
            guard let self, !isVisible else { return }
            panel?.orderOut(nil)
        }
    }
}

@MainActor
final class GameOverlayPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: -1000, y: -1000, width: 300, height: 132),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "Capturely In-Game Overlay"
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .ignoresCycle]
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

struct ReplayToastView: View {
    let toast: ReplayToast

    var body: some View {
        HStack(spacing: 12) {
            Group {
                switch toast {
                case .saving: ProgressView().controlSize(.small).tint(CyberTheme.red)
                case .saved: Image(systemName: "checkmark").font(CapType.headline).foregroundStyle(CyberTheme.red)
                case .failed: Image(systemName: "exclamationmark.triangle.fill").font(CapType.headline).foregroundStyle(CyberTheme.warning)
                }
            }.frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(CapType.headline).lineLimit(1)
                Text(detail).font(CapType.caption).foregroundStyle(CyberTheme.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(width: GameOverlayController.toastSize.width, height: GameOverlayController.toastSize.height)
        .foregroundStyle(CyberTheme.text)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(CyberTheme.void.opacity(0.92)))
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch toast {
        case .saving(let seconds): "Saving last \(seconds)s…"
        case .saved(let seconds): "Saved \(seconds)s replay"
        case .failed: "Replay not saved"
        }
    }

    private var detail: String {
        switch toast {
        case .saving: "Keep playing — this takes a moment"
        case .saved: "In your Capturely library"
        case .failed(let message): message
        }
    }

}

struct GameOverlayView: View {
    static let size = CGSize(width: 252, height: 284)

    @ObservedObject var backend: CaptureBackend
    @ObservedObject var controller: GameOverlayController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(backend.status.isRecording || isSaving ? CyberTheme.red : CyberTheme.dim).frame(width: 7, height: 7)
                Text(isSaving ? "Saving" : backend.status.isRecording ? "Live" : "Standby")
                    .font(CapType.label)
                    .foregroundStyle(backend.status.isRecording || isSaving ? CyberTheme.text : CyberTheme.muted)
                Text(backend.health.detectedAppName ?? "Replay buffer")
                    .font(CapType.label).foregroundStyle(CyberTheme.muted).lineLimit(1)
                Spacer(minLength: 0)
                Button(action: dismiss) { Image(systemName: "xmark").font(CapType.caption).frame(width: 22, height: 22) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hide overlay")
                    .help("Hide overlay · ⌥⌘O")
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(min(backend.settings.replayDurationSeconds, Int(max(0, backend.status.bufferDurationSeconds))))")
                    .font(CapType.display).monospacedDigit()
                    .contentTransition(.numericText())
                Text("/ \(backend.settings.replayDurationSeconds)s buffered")
                    .font(CapType.caption).foregroundStyle(CyberTheme.muted)
            }
            MeterBar(fraction: min(max(backend.status.bufferDurationSeconds / Double(max(backend.settings.replayDurationSeconds, 1)), 0), 1), tint: CyberTheme.red)
                .frame(height: 6)
                .accessibilityLabel("Replay buffer")
            Button(action: backend.saveClipRequested) {
                HStack {
                    Text(isSaving ? "Saving replay…" : "Save replay")
                    Spacer()
                    Text(backend.settings.saveClipHotkey.compactDisplayValue).font(CapType.caption)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(CyberButtonStyle(tone: .primary, isEnabled: backend.status.canSaveClip))
            .disabled(!backend.status.canSaveClip)
            HStack(spacing: 6) {
                ForEach(Self.replayDurations(limit: backend.settings.replayDurationSeconds), id: \.self) { seconds in
                    Button("\(seconds)s") { backend.saveReplay(seconds: seconds) }
                        .buttonStyle(.plain).foregroundStyle(CyberTheme.text)
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .background(CyberTheme.panelRaised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .disabled(!backend.status.canSaveClip)
                        .help("Save up to the last \(seconds) seconds")
                        .accessibilityLabel("Save last \(seconds) seconds")
                }
            }
            .font(CapType.label)
            MatchTimerRow(startedAt: backend.matchStartedAt, deadline: backend.settings.activeMatchDeadline(), reset: backend.resetMatchTimer)
            HStack {
                Button {
                    if backend.status.isRecording || isSaving { backend.stopCaptureRequested() }
                    else { backend.startCaptureRequested() }
                } label: {
                    Label(backend.status.isRecording || isSaving ? "Stop" : "Start", systemImage: backend.status.isRecording || isSaving ? "stop.fill" : "play.fill")
                        .font(CapType.label).frame(minHeight: 24)
                }
                .buttonStyle(.plain).disabled(isSaving)
                .accessibilityLabel(backend.status.isRecording || isSaving ? "Stop capture" : "Start capture")
                Spacer()
                Text("⌥⌘O to hide").font(CapType.caption).foregroundStyle(CyberTheme.muted)
            }
        }
        .padding(14)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .foregroundStyle(CyberTheme.text)
        .background(panelShape.fill(CyberTheme.void.opacity(0.92)))
        .clipShape(panelShape)
        .overlay {
            panelShape
                .strokeBorder(CyberTheme.text.opacity(0.07), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .opacity(controller.isVisible ? 1 : 0)
        .offset(x: controller.isVisible || reduceMotion ? 0 : -12)
        .animation(reduceMotion ? nil : .smooth(duration: 0.18, extraBounce: 0), value: controller.isVisible)
        .preferredColorScheme(ThemePreferences.shared.isLight ? .light : .dark)
    }

    private var panelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
    }

    private var isSaving: Bool {
        if case .savingClip = backend.status.captureState { return true }
        return false
    }

    static func replayDurations(limit: Int) -> [Int] {
        Array(Set([15, 30, 60].filter { $0 < limit } + [limit].filter { $0 > 0 })).sorted()
    }
}

/// Stopwatch and stop-time countdown; only this row redraws each second.
struct MatchTimerRow: View {
    let startedAt: Date?
    let deadline: Date?
    var reset: () -> Void = {}

    var body: some View {
        // Tick only while there is something to count.
        TimelineView(.periodic(from: .now, by: startedAt == nil && deadline == nil ? 3600 : 1)) { context in
            HStack(spacing: 10) {
                Label(startedAt.map { MatchClock.elapsed(since: $0, now: context.date) } ?? "--:--", systemImage: "stopwatch")
                    .foregroundStyle(CyberTheme.text)
                if let deadline {
                    let left = MatchClock.remaining(until: deadline, now: context.date)
                    Text(left.overdue ? "Over by \(left.text)" : "Stops in \(left.text)")
                        .font(CapType.label)
                        .foregroundStyle(left.warning ? CyberTheme.warning : CyberTheme.muted)
                }
                Spacer(minLength: 0)
                Button(action: reset) { Image(systemName: "arrow.counterclockwise") }
                    .buttonStyle(.plain).foregroundStyle(CyberTheme.muted)
                    .help("Restart match timer")
                    .accessibilityLabel("Restart match timer")
            }
            .font(CapType.number(13))
        }
        .frame(height: 20)
        .accessibilityElement(children: .combine)
    }
}
