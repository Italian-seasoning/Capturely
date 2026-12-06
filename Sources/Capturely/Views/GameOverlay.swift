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
    private let toastModel = ReplayToastModel()
    private var toastDismissTask: Task<Void, Never>?
    /// Set by the app so toasts land on the game even when the docked overlay is closed.
    var anchorProvider: @MainActor () -> (pid: pid_t?, displayID: UInt32?) = { (nil, nil) }

    /// The toast panel is larger than its card so the slide-in and the glass shadow stay inside it.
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
        toastModel.duration = Double(duration.components.seconds)
        toastModel.showID += 1
        if case .failed = toast { toastModel.failures += 1 }
        let (pid, displayID) = anchorProvider()
        let game = OverlayAnchor.gameWindowFrame(pid: pid)
        if let screen = OverlayAnchor.screen(for: game, preferredDisplayID: displayID) {
            let anchor = OverlayAnchor.contentRect(game: game, screen: screen.frame) ?? screen.visibleFrame
            panel.setFrame(CGRect(origin: Self.toastOrigin(anchor: anchor, size: Self.toastSize), size: Self.toastSize), display: false)
        }
        let wasShown = toastModel.isShown && panel.isVisible
        panel.orderFrontRegardless()
        if !wasShown {
            // Let the hidden state draw once so the card slides in instead of popping.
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

    static func toastOrigin(anchor: CGRect, size: CGSize, inset: CGFloat = 4) -> CGPoint {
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

@MainActor
final class ReplayToastModel: ObservableObject {
    @Published var toast: ReplayToast = .saving(seconds: 0)
    @Published var isShown = false
    /// Bumps on every toast so its badge pops and its countdown restarts, even when the card is already up.
    @Published var showID = 0
    @Published var failures = 0
    var duration: Double = 3
}

/// The save toast: a glass card that slides in from the game's edge, draws its checkmark, and counts down before leaving.
struct ReplayToastView: View {
    static let cardSize = CGSize(width: 316, height: 64)

    @ObservedObject var model: ReplayToastModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @State private var remaining: CGFloat = 1

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        HStack(spacing: 12) {
            badge
                .frame(width: 38, height: 38)
                .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : model.showID) { content, scale in
                    content.scaleEffect(scale)
                } keyframes: { _ in
                    CubicKeyframe(0.72, duration: 0.08)
                    SpringKeyframe(1.0, duration: 0.45, spring: .bouncy)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(CapType.headline).lineLimit(1)
                Text(detail).font(CapType.caption).foregroundStyle(CyberTheme.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 13)
        .frame(width: Self.cardSize.width, height: Self.cardSize.height)
        .background(CyberTheme.void.opacity(0.55), in: shape)
        .overlay(alignment: .bottomLeading) {
            if !isSaving {
                Capsule()
                    .fill(accent.opacity(0.85))
                    .frame(width: max(0, (Self.cardSize.width - 40) * remaining), height: 3)
                    .padding(.leading, 20)
                    .padding(.bottom, 5)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(CyberTheme.text.opacity(0.12), lineWidth: 1))
        .glassEffect(.regular, in: shape)
        .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : model.failures) { content, x in
            content.offset(x: x)
        } keyframes: { _ in
            KeyframeTrack {
                for x in [-9.0, 8, -6, 5, -3, 0] { CubicKeyframe(x, duration: 0.06) }
            }
        }
        .offset(x: model.isShown || reduceMotion ? 0 : 64)
        .scaleEffect(model.isShown || reduceMotion ? 1 : 0.94, anchor: .trailing)
        .opacity(model.isShown ? 1 : 0)
        .animation(model.isShown ? .spring(response: 0.44, dampingFraction: 0.74) : .easeIn(duration: 0.2), value: model.isShown)
        .padding(12)
        .frame(width: GameOverlayController.toastSize.width, height: GameOverlayController.toastSize.height, alignment: .topTrailing)
        .foregroundStyle(CyberTheme.text)
        .preferredColorScheme(ThemePreferences.shared.isLight ? .light : .dark)
        .task(id: model.showID) { await play() }
        .accessibilityElement(children: .combine)
    }

    private func play() async {
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { drawn = 0; remaining = 1 }
        try? await Task.sleep(for: .milliseconds(30))
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.34).delay(0.12)) { drawn = 1 }
        if !isSaving { withAnimation(.linear(duration: model.duration)) { remaining = 0 } }
    }

    @ViewBuilder private var badge: some View {
        switch model.toast {
        case .saving:
            SavingSpinner(tint: accent)
        case .saved:
            ZStack {
                Circle().fill(CyberTheme.success)
                CheckmarkShape()
                    .trim(from: 0, to: drawn)
                    .stroke(.white, style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
                    .padding(11)
            }
        case .failed:
            ZStack {
                Circle().fill(CyberTheme.warning)
                Image(systemName: "exclamationmark").font(.system(size: 17, weight: .black)).foregroundStyle(.black.opacity(0.72))
            }
        }
    }

    private var accent: Color { CyberTheme.red }

    private var isSaving: Bool {
        if case .saving = model.toast { return true }
        return false
    }

    private var title: String {
        switch model.toast {
        case .saving(let seconds): "Saving last \(seconds)s…"
        case .saved(let seconds): "Saved \(seconds)s replay"
        case .failed: "Replay not saved"
        }
    }

    private var detail: String {
        switch model.toast {
        case .saving: "Keep playing — this takes a moment"
        case .saved: "In your Capturely library"
        case .failed(let message): message
        }
    }
}

/// An arc chasing around a track. Own view so each toast starts its spin fresh.
private struct SavingSpinner: View {
    var tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turning = false

    var body: some View {
        ZStack {
            Circle().stroke(CyberTheme.text.opacity(0.14), lineWidth: 4)
            Circle()
                .trim(from: 0, to: 0.3)
                .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(turning ? 360 : 0))
        }
        .padding(3)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 0.85).repeatForever(autoreverses: false)) { turning = true }
        }
    }
}

struct CheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.02))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY - rect.height * 0.12))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.1))
        return path
    }
}

/// The in-game HUD: a glass card docked on the game with a buffer dial, a chunky save key and quick-save keys.
struct GameOverlayView: View {
    static let size = CGSize(width: 304, height: 284)

    @ObservedObject var backend: CaptureBackend
    @ObservedObject var controller: GameOverlayController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var dismiss: () -> Void
    @State private var saves = 0
    @State private var failures = 0

    var body: some View {
        let shown = controller.isVisible
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            header
                .modifier(StaggerIn(index: 0, shown: shown, reduceMotion: reduceMotion))
            HStack(spacing: 14) {
                BufferDial(seconds: bufferedSeconds, capacity: capacity, isLive: isLive, saves: reduceMotion ? 0 : saves)
                    .frame(width: 88, height: 88)
                saveKey
            }
            .padding(.top, 14)
            .modifier(StaggerIn(index: 1, shown: shown, reduceMotion: reduceMotion))
            quickSaves
                .padding(.top, 12)
                .modifier(StaggerIn(index: 2, shown: shown, reduceMotion: reduceMotion))
            Rectangle().fill(CyberTheme.text.opacity(0.08)).frame(height: 1)
                .padding(.vertical, 12)
            MatchTimerRow(startedAt: backend.matchStartedAt, deadline: backend.settings.activeMatchDeadline(), reset: backend.resetMatchTimer)
                .modifier(StaggerIn(index: 3, shown: shown, reduceMotion: reduceMotion))
            footer
                .padding(.top, 10)
                .modifier(StaggerIn(index: 4, shown: shown, reduceMotion: reduceMotion))
        }
        .padding(16)
        .padding(.top, ThemePreferences.shared.isWorkshop ? 6 : 0)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .foregroundStyle(CyberTheme.text)
        .background(CyberTheme.void.opacity(0.6), in: shape)
        .overlay(alignment: .top) { WorkshopSnowCap() }
        .clipShape(shape)
        .overlay(shape.strokeBorder(CyberTheme.text.opacity(0.12), lineWidth: 1).allowsHitTesting(false))
        .glassEffect(.regular, in: shape)
        .keyframeAnimator(initialValue: 0.0, trigger: failures) { content, x in
            content.offset(x: x)
        } keyframes: { _ in
            KeyframeTrack {
                for x in [-8.0, 7, -5, 4, -2, 0] { CubicKeyframe(x, duration: 0.06) }
            }
        }
        .scaleEffect(shown || reduceMotion ? 1 : 0.9, anchor: .topLeading)
        .blur(radius: shown || reduceMotion ? 0 : 8)
        .opacity(shown ? 1 : 0)
        .animation(shown ? (reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 0.76)) : .easeIn(duration: 0.14), value: shown)
        .preferredColorScheme(ThemePreferences.shared.isLight ? .light : .dark)
        .onChange(of: backend.health.lastSaveResult) { _, result in
            switch result {
            case .saved: saves += 1
            case .failed: if !reduceMotion { failures += 1 }
            case nil: break
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            StatusPill(kind: isSaving ? .saving : isLive ? .live : .standby, pulses: controller.isVisible && isLive && !reduceMotion)
            Text(backend.health.detectedAppName ?? "Replay buffer")
                .font(CapType.label)
                .foregroundStyle(CyberTheme.muted)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text("⌥⌘O").font(CapType.caption).foregroundStyle(CyberTheme.dim)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(CyberTheme.text.opacity(0.1)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide overlay")
            .help("Hide overlay · ⌥⌘O")
        }
    }

    private var saveKey: some View {
        Button(action: backend.saveClipRequested) {
            VStack(alignment: .leading, spacing: 3) {
                Text(isSaving ? "Saving…" : "Save replay")
                    .font(CapType.title)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(backend.settings.saveClipHotkey.compactDisplayValue)
                    .font(CapType.label)
                    .opacity(0.75)
            }
            .padding(.leading, 14)
            .padding(.trailing, ThemePreferences.shared.isWorkshop ? 64 : 14) // clear of the gift ribbon
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .overlay { PresentRibbon().opacity(backend.status.canSaveClip ? 1 : 0.3) }
        }
        .buttonStyle(KeycapButtonStyle(face: CyberTheme.red, legend: CyberTheme.onAccent, radius: 18, depth: 5,
                                       isEnabled: backend.status.canSaveClip, isBusy: isSaving))
        .disabled(!backend.status.canSaveClip)
        .frame(height: 88)
        .accessibilityLabel(isSaving ? "Saving replay" : "Save replay")
    }

    private var quickSaves: some View {
        HStack(spacing: 8) {
            ForEach(Self.replayDurations(limit: backend.settings.replayDurationSeconds), id: \.self) { seconds in
                Button { backend.saveReplay(seconds: seconds) } label: {
                    Text("\(seconds)s")
                        .font(CapType.rounded(13, .bold))
                        .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(KeycapButtonStyle(face: CyberTheme.panelRaised, legend: CyberTheme.text, radius: 11, depth: 3,
                                               isEnabled: backend.status.canSaveClip))
                .disabled(!backend.status.canSaveClip)
                .help("Save up to the last \(seconds) seconds")
                .accessibilityLabel("Save last \(seconds) seconds")
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                if isLive { backend.stopCaptureRequested() } else { backend.startCaptureRequested() }
            } label: {
                Label(isLive ? "Stop capture" : "Start capture", systemImage: isLive ? "stop.fill" : "play.fill")
                    .font(CapType.label)
            }
            .buttonStyle(CyberButtonStyle(tone: isLive ? .danger : .secondary, isEnabled: !isSaving))
            .disabled(isSaving)
            Spacer(minLength: 0)
            Text(isLive ? "Buffer running" : "Buffer off")
                .font(CapType.caption)
                .foregroundStyle(CyberTheme.dim)
        }
    }

    private var capacity: Int { backend.settings.replayDurationSeconds }
    private var bufferedSeconds: Int { min(capacity, Int(max(0, backend.status.bufferDurationSeconds))) }
    private var isLive: Bool { backend.status.isRecording || isSaving }

    private var isSaving: Bool {
        if case .savingClip = backend.status.captureState { return true }
        return false
    }

    static func replayDurations(limit: Int) -> [Int] {
        Array(Set([15, 30, 60].filter { $0 < limit } + [limit].filter { $0 > 0 })).sorted()
    }
}

/// Rows rise into place one after another when the HUD opens, and drop out together when it closes.
private struct StaggerIn: ViewModifier {
    var index: Int
    var shown: Bool
    var reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 10)
            .animation(reduceMotion ? nil : shown ? .spring(response: 0.42, dampingFraction: 0.8).delay(0.06 + Double(index) * 0.045)
                                                  : .easeIn(duration: 0.1), value: shown)
    }
}

/// LIVE / SAVING / STANDBY, with a ping ring around the dot while live.
private struct StatusPill: View {
    enum Kind { case live, saving, standby }
    var kind: Kind
    var pulses: Bool
    @State private var ping = false

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .background(Circle().stroke(color, lineWidth: 1.5).scaleEffect(ping ? 2.8 : 1).opacity(ping ? 0 : 0.8))
            Text(kind == .live ? "LIVE" : kind == .saving ? "SAVING" : "STANDBY")
                .font(CapType.rounded(11, .heavy))
                .tracking(0.8)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(kind == .standby ? 0.14 : 0.22)))
        .foregroundStyle(kind == .standby ? CyberTheme.muted : CyberTheme.text)
        .animation(.easeOut(duration: 0.2), value: kind)
        .onChange(of: pulses, initial: true) { _, on in
            if on {
                withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { ping = true }
            } else {
                var stop = Transaction()
                stop.disablesAnimations = true
                withTransaction(stop) { ping = false }
            }
        }
    }

    private var color: Color {
        switch kind {
        case .live: CyberTheme.red
        case .saving: CyberTheme.warning
        case .standby: CyberTheme.dim
        }
    }
}

/// The buffer as a dial that fills clockwise, with a green ring that bursts outward on every saved replay.
private struct BufferDial: View {
    var seconds: Int
    var capacity: Int
    var isLive: Bool
    var saves: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Burst { var ring = 1.0, ringOpacity = 0.0, dial = 1.0 }

    var body: some View {
        let fraction = capacity > 0 ? min(Double(seconds) / Double(capacity), 1) : 0
        let tint = isLive ? CyberTheme.red : CyberTheme.dim
        ZStack {
            Circle().stroke(CyberTheme.text.opacity(0.1), lineWidth: 9)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .opacity(fraction > 0 ? 1 : 0) // a round cap would show a dot at zero
                .rotationEffect(.degrees(-90))
                .shadow(color: isLive ? tint.opacity(0.55) : .clear, radius: 5)
            VStack(spacing: -3) {
                Text("\(seconds)")
                    .font(CapType.number(28))
                    .contentTransition(.numericText(value: Double(seconds)))
                Text("of \(capacity)s")
                    .font(CapType.caption)
                    .foregroundStyle(CyberTheme.muted)
            }
        }
        .padding(5)
        .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: seconds)
        .animation(.easeOut(duration: 0.25), value: isLive)
        .keyframeAnimator(initialValue: Burst(), trigger: saves) { content, burst in
            content
                .scaleEffect(burst.dial)
                .overlay(Circle().stroke(CyberTheme.success, lineWidth: 3).scaleEffect(burst.ring).opacity(burst.ringOpacity))
        } keyframes: { _ in
            KeyframeTrack(\.ring) { LinearKeyframe(1, duration: 0.01); CubicKeyframe(1.5, duration: 0.6) }
            KeyframeTrack(\.ringOpacity) { LinearKeyframe(0.95, duration: 0.01); CubicKeyframe(0, duration: 0.6) }
            KeyframeTrack(\.dial) { CubicKeyframe(1.08, duration: 0.12); SpringKeyframe(1, duration: 0.4, spring: .bouncy) }
        }
        .accessibilityElement()
        .accessibilityLabel("Replay buffer")
        .accessibilityValue("\(seconds) of \(capacity) seconds")
    }
}

/// A chunky toy key: a glossy face that sinks into a darker lip when pressed, with a light sweep while busy.
struct KeycapButtonStyle: ButtonStyle {
    var face: Color
    var legend: Color
    var radius: CGFloat = 14
    var depth: CGFloat = 4
    var isEnabled = true
    var isBusy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let color = isEnabled ? face : CyberTheme.panelRaised
        return configuration.label
            .foregroundStyle(isEnabled ? legend : CyberTheme.muted)
            .background {
                shape.fill(color)
                    .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.22), .clear], startPoint: .top, endPoint: .center)))
                    .overlay { if isBusy && !reduceMotion { KeySweep().clipShape(shape) } }
            }
            .brightness(isHovered && isEnabled && !pressed ? 0.05 : 0)
            .offset(y: pressed ? depth - 1 : 0)
            .background { shape.fill(color).brightness(-0.3).offset(y: depth) }
            .padding(.bottom, depth)
            .opacity(isEnabled ? 1 : 0.6)
            .animation(reduceMotion ? nil : .spring(response: 0.16, dampingFraction: 0.55), value: pressed)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .onHover { isHovered = $0 }
            .contentShape(shape)
    }
}

private struct KeySweep: View {
    @State private var phase: CGFloat = -1

    var body: some View {
        GeometryReader { proxy in
            LinearGradient(colors: [.clear, .white.opacity(0.3), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: proxy.size.width * 0.45)
                .rotationEffect(.degrees(14))
                .offset(x: phase * proxy.size.width * 1.4)
        }
        .allowsHitTesting(false)
        .onAppear { withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { phase = 1.2 } }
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
