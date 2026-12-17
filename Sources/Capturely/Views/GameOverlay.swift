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
    @Published private(set) var isCompact = false
    private var closeTask: Task<Void, Never>?
    private var lastOverlayFrame: CGRect?
    private var panel: GameOverlayPanel?
    private var toastPanel: GameOverlayPanel?
    private let toastModel = ReplayToastModel()
    private var toastDismissTask: Task<Void, Never>?
    /// Set by the app so toasts land on the game even when the docked overlay is closed.
    var anchorProvider: @MainActor () -> (pid: pid_t?, displayID: UInt32?) = { (nil, nil) }

    /// Leave room around the notification for its shadow.
    static let toastSize = CGSize(width: 344, height: 92)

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
            let host = NSHostingView(rootView: ReplayToastView(model: toastModel))
            // Fixed size: auto-sizing resized the panel after it was placed and pushed it off its anchor.
            host.sizingOptions = []
            panel.contentView = host
            toastPanel = panel
        }
        toastModel.toast = toast
        let (pid, displayID) = anchorProvider()
        let game = OverlayAnchor.gameWindowFrame(pid: pid)
        if let screen = OverlayAnchor.screen(for: game, preferredDisplayID: displayID) {
            let anchor = OverlayAnchor.contentRect(game: game, screen: screen.frame) ?? screen.visibleFrame
            panel.setFrame(CGRect(origin: Self.toastOrigin(anchor: anchor, size: Self.toastSize), size: Self.toastSize), display: false)
        }
        let wasShown = toastModel.isShown && panel.isVisible
        panel.orderFrontRegardless()
        if !wasShown {
            // Let the hidden state draw once so the notification fades in.
            Task { @MainActor [weak self] in self?.toastModel.isShown = true }
        }
        toastDismissTask = Task { [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            self?.toastModel.isShown = false
            do { try await Task.sleep(for: .milliseconds(280)) } catch { return }
            if self?.toastModel.isShown == false { self?.toastPanel?.orderOut(nil) }
        }
    }

    func toggle(backend: CaptureBackend) {
        if isVisible && !isCompact {
            hide()
            return
        }
        present(backend: backend, compact: false)
    }

    func present(backend: CaptureBackend, compact: Bool) {
        closeTask?.cancel()
        closeTask = nil
        if panel == nil {
            let panel = GameOverlayPanel()
            panel.isMovable = true
            panel.isMovableByWindowBackground = false
            panel.hasShadow = false
            let host = NSHostingView(rootView: GameOverlayView(backend: backend, controller: self, dismiss: { [weak self] in self?.hide() }))
            host.sizingOptions = []
            panel.contentView = host
            self.panel = panel
        }
        guard let panel else { return }
        isCompact = compact
        let size = compact ? GameOverlayView.compactSize : GameOverlayView.size
        let game = OverlayAnchor.gameWindowFrame(pid: backend.gamePID)
        if let screen = OverlayAnchor.screen(for: game, preferredDisplayID: backend.settings.selectedDisplayID) {
            let dock = Self.dockedOrigin(screenFrame: screen.frame, visibleFrame: screen.visibleFrame,
                                           panelSize: size,
                                           gameFrame: OverlayAnchor.contentRect(game: game, screen: screen.frame))
            let previous = panel.isVisible ? panel.frame : lastOverlayFrame
            let origin = Self.restoredOrigin(previous: previous, dock: dock, size: size, bounds: screen.frame)
            panel.setFrame(CGRect(origin: origin, size: size), display: false)
        }
        // Never activate the app or make this panel key: the game keeps focus.
        panel.ignoresMouseEvents = compact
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

    static func restoredOrigin(previous: CGRect?, dock: CGPoint, size: CGSize, bounds: CGRect) -> CGPoint {
        guard let previous, bounds.contains(CGPoint(x: previous.midX, y: previous.midY)) else { return dock }
        return CGPoint(x: max(bounds.minX, min(previous.minX, bounds.maxX - size.width)),
                       y: max(bounds.minY, min(previous.maxY, bounds.maxY) - size.height))
    }

    static func toastOrigin(anchor: CGRect, size: CGSize, inset: CGFloat = 4) -> CGPoint {
        CGPoint(x: anchor.maxX - size.width - inset, y: anchor.maxY - size.height - inset)
    }

    func hide() {
        guard isVisible, let panel else { return }
        panel.ignoresMouseEvents = true
        lastOverlayFrame = panel.frame
        isVisible = false
        // Keep the host alive for the exit transition, without blocking game clicks.
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            finishClosing()
        } else {
            closeTask = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                self?.finishClosing()
            }
        }
    }

    private func finishClosing() {
        guard !isVisible else { return }
        panel?.orderOut(nil)
        panel = nil
        isCompact = false
        closeTask = nil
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

@MainActor
final class ReplayToastModel: ObservableObject {
    @Published var toast: ReplayToast = .saving(seconds: 0)
    @Published var isShown = false
}

struct ReplayToastView: View {
    @ObservedObject var model: ReplayToastModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(CapType.control)
                if case .failed(let message) = model.toast {
                    Text(message).font(CapType.label).foregroundStyle(CyberTheme.muted).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(CyberTheme.text)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(width: 264)
        .overlay(alignment: .leading) { Rectangle().fill(accent).frame(width: 3, height: 18) }
        .modifier(ProfileSurface())
        .shadow(color: .black.opacity(0.4), radius: 4, y: 3)
        .offset(x: model.isShown || reduceMotion ? 0 : 8)
        .opacity(model.isShown ? 1 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: model.isShown)
        .padding(.top, 8).padding(.trailing, 10)
        .frame(width: GameOverlayController.toastSize.width, height: GameOverlayController.toastSize.height, alignment: .topTrailing)
        .preferredColorScheme(ThemePreferences.shared.isLight ? .light : .dark)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch model.toast {
        case .saving: "square.and.arrow.down"
        case .saved: "checkmark"
        case .failed: "exclamationmark.triangle"
        }
    }

    private var accent: Color {
        switch model.toast {
        case .saving: CyberTheme.cyan
        case .saved: CyberTheme.red
        case .failed: ThemePreferences.shared.isLight ? CyberTheme.text : CyberTheme.warning
        }
    }

    private var title: String {
        switch model.toast {
        case .saving(let seconds): "Saving last \(seconds)s…"
        case .saved(let seconds): "Saved \(seconds)s replay"
        case .failed: "Replay not saved"
        }
    }
}

struct GameOverlayView: View {
    static let size = CGSize(width: 292, height: 184)
    static let compactSize = CGSize(width: 178, height: 36)

    @ObservedObject var backend: CaptureBackend
    @ObservedObject var controller: GameOverlayController
    var dismiss: () -> Void

    private var status: RecordingDisplayStatus { backend.status }
    private var capacity: Int { backend.settings.replayDurationSeconds }
    private var seconds: Int { min(capacity, Int(max(0, status.bufferDurationSeconds))) }
    private var isSaving: Bool {
        if case .savingClip = status.captureState { return true }
        return false
    }
    private var live: Bool { status.isRecording || isSaving }
    private var preset: CapturePreset {
        if case .recording(_, let preset) = status.captureState { return preset }
        return CapturePreset.preset(id: backend.settings.selectedPresetID, settings: backend.settings)
    }

    static func stateLabel(_ status: RecordingDisplayStatus) -> String {
        switch status.captureState {
        case .recording: status.canSaveClip ? "READY" : "BUFFERING"
        case .savingClip: "SAVING"
        case .waitingForWindow: "WAITING"
        case .permissionRequired: "PERMISSION"
        case .failed: "ERROR"
        case .idle: "STANDBY"
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false

    var body: some View {
        let compact = controller.isCompact
        let size = compact ? Self.compactSize : Self.size
        let shown = controller.isVisible && (settled || reduceMotion)
        VStack(spacing: compact ? 3 : 9) {
            header
            if !compact { controls }
            else if live { meter }
        }
        .padding(.horizontal, 12)
        .frame(width: size.width, height: size.height)
        .foregroundStyle(CyberTheme.text)
        .buttonStyle(.plain)
        .modifier(ProfileSurface(radius: compact ? 9 : 14))
        .preferredColorScheme(ThemePreferences.shared.isLight ? .light : .dark)
        .scaleEffect(shown || reduceMotion ? 1 : 0.96, anchor: .topLeading)
        .offset(x: shown || reduceMotion ? 0 : -12)
        .opacity(shown ? 1 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: shown ? 0.19 : 0.11), value: shown)
        .id(compact)
        .task(id: compact) {
            // Start each mode at its final panel bounds. Only the contents move.
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) { settled = false }
            do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
            settled = true
        }
    }

    private var header: some View {
        HStack(spacing: 7) {
            Rectangle().fill(live ? CyberTheme.red : CyberTheme.cyan)
                .frame(width: 4, height: 11).rotationEffect(.degrees(18))
            Text(Self.stateLabel(status).capitalized)
                .font(CapType.control).lineLimit(1)
            Spacer(minLength: 0)
            if controller.isCompact {
                Text(live ? "\(seconds)s / \(capacity)s" : "⌥⌘O")
                    .font(CapType.label.monospacedDigit()).foregroundStyle(CyberTheme.muted)
            } else {
                Text(verbatim: "\(preset.maximumHeight)p · \(preset.maximumFramesPerSecond) fps")
                    .font(CapType.technicalLabel).foregroundStyle(CyberTheme.muted)
                Button { controller.present(backend: backend, compact: true) } label: {
                    Image(systemName: "rectangle.compress.vertical").frame(width: 24, height: 24)
                }
                .accessibilityLabel("Compact click-through overlay")
                .help("Compact mode passes clicks to the game. Press ⌥⌘O to expand.")
                Button(action: dismiss) {
                    Image(systemName: "xmark").frame(width: 24, height: 24)
                }
                .accessibilityLabel("Hide overlay").help("Hide overlay · ⌥⌘O")
            }
        }
        .font(CapType.label)
        .frame(height: controller.isCompact ? 16 : 24)
        .overlay {
            if !controller.isCompact { WindowDragSurface().padding(.trailing, 62).help("Drag to move overlay") }
        }
    }

    @ViewBuilder private var meter: some View {
        if ThemePreferences.shared.isCyberpunk {
            ReplayRuler(seconds: live ? seconds : 0, capacity: capacity, scale: controller.isCompact ? .compact : .overlay)
        } else {
            ProgressView(value: ReplayRuler.fraction(seconds: live ? seconds : 0, capacity: capacity))
                .progressViewStyle(.linear).tint(CyberTheme.red)
                .accessibilityLabel("Replay buffer")
        }
    }

    @ViewBuilder private var controls: some View {
        HStack(spacing: 9) {
            meter
            Text("\(live ? seconds : 0)s / \(capacity)s")
                .font(CapType.label.monospacedDigit()).fixedSize()
                .accessibilityHidden(true)
            Image(systemName: backend.settings.recordsMicrophone ? "mic.fill" : "mic.slash")
                .font(CapType.label).foregroundStyle(CyberTheme.muted)
                .accessibilityLabel(backend.settings.recordsMicrophone ? "Mic on" : "Mic off")
        }
        .frame(height: 18)
        HStack(spacing: 8) {
            Button {
                if live { backend.saveClipRequested() } else { backend.startCaptureRequested() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: live ? "square.and.arrow.down" : "record.circle")
                    Text(live ? (isSaving ? "Saving…" : "Save replay") : "Start capture")
                    Spacer(minLength: 0)
                    if live { Text(backend.settings.saveClipHotkey.compactDisplayValue).font(CapType.label) }
                }
            }
            .buttonStyle(OverlayKey(primary: !live || status.canSaveClip, height: 33))
            .disabled(live && !status.canSaveClip)
            Button(action: backend.bookmarkMoment) {
                Image(systemName: backend.lastBookmarkAt == nil ? "bookmark" : "bookmark.fill")
            }
            .buttonStyle(OverlayKey(height: 33)).frame(width: 36)
            .disabled(!status.isRecording)
            .accessibilityLabel("Bookmark moment").help("Bookmark moment · ⌃⌥⌘B")
            .sensoryFeedback(.success, trigger: backend.lastBookmarkAt)
        }
        HStack(spacing: 6) {
            if live {
                ForEach(Self.replayDurations(limit: capacity), id: \.self) { duration in
                    Button("\(duration)s") { backend.saveReplay(seconds: duration) }
                        .buttonStyle(OverlayKey(height: 26))
                        .disabled(!status.canSaveClip)
                        .accessibilityLabel("Save up to \(duration) seconds")
                }
                Button { backend.stopCaptureRequested() } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
                .buttonStyle(OverlayKey(height: 26)).frame(width: 68)
                .disabled(isSaving)
                .accessibilityLabel("Stop capture")
            } else {
                Text("Save replay")
                Spacer()
                Text(backend.settings.saveClipHotkey.compactDisplayValue)
            }
        }
        .font(CapType.label).foregroundStyle(CyberTheme.muted).frame(height: 28)
        if live || backend.matchStartedAt != nil || backend.settings.activeMatchDeadline() != nil {
            MatchTimerRow(startedAt: backend.matchStartedAt, deadline: backend.settings.activeMatchDeadline(), reset: backend.resetMatchTimer)
        } else {
            HStack(spacing: 8) {
                ProfileLayers().frame(width: 18, height: 18).accessibilityHidden(true)
                Text(preset.displayName).lineLimit(1)
                Spacer()
                Text(preset.bitrateDescription).foregroundStyle(CyberTheme.muted)
            }
            .font(CapType.label).frame(height: 20)
        }
    }

    static func replayDurations(limit: Int) -> [Int] {
        Array(Set([15, 30, 60].filter { $0 < limit } + [limit].filter { $0 > 0 })).sorted()
    }
}

/// Only the pressed key moves. The overlay never needs keyboard focus.
private struct OverlayKey: ButtonStyle {
    var primary = false
    let height: CGFloat
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = ThemePreferences.shared.isCyberpunk ? AnyShape(CyberHousing()) : AnyShape(RoundedRectangle(cornerRadius: 8))
        let pressed = configuration.isPressed && enabled
        let fill = primary ? CyberTheme.red : CyberTheme.void
        return configuration.label
            .font(primary ? CapType.control : CapType.label)
            .foregroundStyle(primary ? CyberTheme.onAccent : CyberTheme.text)
            .padding(.horizontal, primary ? 12 : 4)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(fill, in: shape)
            .overlay(shape.stroke(CyberTheme.text.opacity(primary ? 0.05 : 0.15)))
            .offset(y: pressed ? 2 : 0)
            .background(shape.fill(fill).brightness(-0.24).offset(y: 2))
            .padding(.bottom, 2)
            .opacity(enabled ? 1 : 0.64)
            .contentShape(shape)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: pressed)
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
