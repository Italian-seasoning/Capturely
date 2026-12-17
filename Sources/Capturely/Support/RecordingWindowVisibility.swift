import AppKit
import Combine
import SwiftUI

struct RecordingWindowVisibility: NSViewRepresentable {
    var onVisibilityChanged: (Bool) -> Void
    var onFocusChanged: (Bool) -> Void = { _ in }

    func makeNSView(context: Context) -> RecordingWindowVisibilityView {
        let view = RecordingWindowVisibilityView()
        view.onVisibilityChanged = onVisibilityChanged
        view.onFocusChanged = onFocusChanged
        return view
    }

    func updateNSView(_ view: RecordingWindowVisibilityView, context: Context) {
        view.onVisibilityChanged = onVisibilityChanged
        view.onFocusChanged = onFocusChanged
    }
}

final class RecordingWindowVisibilityView: NSView {
    var onVisibilityChanged: (Bool) -> Void = { _ in }
    var onFocusChanged: (Bool) -> Void = { _ in }
    private var wasFocused = false
    private var observation: AnyCancellable?
    private var wasVisible = true

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observation = nil
        guard let window else { return }
        let events = [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                      NSWindow.didDeminiaturizeNotification, NSWindow.didMiniaturizeNotification]
        let appEvents = [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification]
        observation = Publishers.MergeMany(events.map { NotificationCenter.default.publisher(for: $0, object: window) }
            + appEvents.map { NotificationCenter.default.publisher(for: $0) })
            .sink { [weak self] _ in self?.reportVisibility() }
        reportVisibility()
    }

    private func reportVisibility() {
        Task { @MainActor [weak self] in
            guard let self, let window = self.window else { return }
            let visible = window.isVisible && !window.isMiniaturized && window.occlusionState.contains(.visible)
            let focused = visible && window.isKeyWindow && NSApp.isActive
            if focused != self.wasFocused {
                self.wasFocused = focused
                self.onFocusChanged(focused)
            }
            guard visible != self.wasVisible else { return }
            self.wasVisible = visible
            self.onVisibilityChanged(visible)
        }
    }
}
