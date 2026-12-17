import AppKit
import SwiftUI

enum CapturelyPage: String, CaseIterable, Identifiable {
    case recording = "Recording"
    case library = "Library"
    case settings = "Settings"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .recording:
            return "viewfinder"
        case .library:
            return "film.stack"
        case .settings:
            return "gearshape"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var backend: CaptureBackend
    @State private var selectedPage: CapturelyPage = .recording
    @State private var isOnboardingSettingsOpen = false
    @State private var isRecordingWindowVisible = true
    @State private var isWindowFocused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var navigation

    var body: some View {
        Group {
            if backend.settings.hasCompletedOnboarding || isOnboardingSettingsOpen {
                mainInterface
            } else {
                OnboardingView(
                    settings: backend.settings,
                    permissionSummary: backend.permissionSummary,
                    completeOnboarding: {
                        backend.completeOnboarding()
                        isOnboardingSettingsOpen = false
                        selectedPage = .recording
                    },
                    openSettings: {
                        isOnboardingSettingsOpen = true
                        selectedPage = .settings
                    },
                    requestScreenCapturePermission: backend.requestScreenCapturePermission,
                    requestMicrophonePermission: backend.requestMicrophonePermission,
                    requestNotificationsPermission: backend.requestNotificationsPermission,
                    setReplayDuration: backend.setReplayDuration,
                    setSaveClipHotkey: backend.setSaveClipHotkey,
                    setSelectedPreset: backend.setSelectedPreset,
                    chooseClipLibrary: backend.chooseClipLibrary,
                    resetClipLibrary: backend.resetClipLibrary
                )
            }
        }
        .environment(\.captureWindowFocused, isWindowFocused)
        .background(RecordingWindowVisibility(onVisibilityChanged: { isRecordingWindowVisible = $0 },
                                              onFocusChanged: { isWindowFocused = $0 }))
        .onChange(of: isAudioPresentationActive, initial: true) { _, active in
            backend.setAudioPresentationActive(active)
        }
        .ignoresSafeArea(.container, edges: .top)
        .preferredColorScheme(ThemePreferences.shared.isLight ? .light : .dark)
        .onReceive(NotificationCenter.default.publisher(for: .capturelyOpenPageRequested)) { notification in
            if let page = notification.object as? CapturelyPage {
                withAnimation(.smooth(duration: 0.18, extraBounce: 0)) {
                    selectedPage = page
                }
            }
        }
    }

    private var isAudioPresentationActive: Bool {
        isRecordingWindowVisible || !backend.settings.hasCompletedOnboarding || backend.editingClip != nil
    }

    private var mainInterface: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                VStack(spacing: 4) {
                    ForEach(CapturelyPage.allCases) { page in
                        Button {
                            withAnimation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.18)) {
                                selectedPage = page
                            }
                        } label: {
                            Image(systemName: page.systemImage)
                                .font(.system(size: 20, weight: .regular))
                                .foregroundStyle(selectedPage == page ? CyberTheme.onAccent : CyberTheme.muted)
                                .frame(width: 48, height: 48)
                                .background {
                                    if selectedPage == page {
                                        let shape = ThemePreferences.shared.isCyberpunk ? AnyShape(CyberHousing()) : AnyShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        shape.fill(CyberTheme.red)
                                            .background(shape.fill(CyberTheme.red).brightness(-0.28).offset(y: 3))
                                            .matchedGeometryEffect(id: "selection", in: navigation)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(page.rawValue)
                        .accessibilityAddTraits(selectedPage == page ? .isSelected : [])
                        .help(page.rawValue)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 54)

                Spacer(minLength: 0)
                Button {
                    NotificationCenter.default.post(name: .capturelyToggleOverlayRequested, object: nil)
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "rectangle.on.rectangle").font(.system(size: 20))
                        Text("⌥⌘O").font(CapType.caption)
                    }.foregroundStyle(CyberTheme.muted).frame(width: 48, height: 56)
                }
                .buttonStyle(.plain)
                .help("Toggle in-game overlay · ⌥⌘O")
                .accessibilityLabel("Toggle in-game overlay")
                .padding(.bottom, 24)
            }
            .frame(
                minWidth: CapturelyWindowMetrics.sidebarMinWidth,
                idealWidth: CapturelyWindowMetrics.sidebarIdealWidth,
                maxWidth: CapturelyWindowMetrics.sidebarMaxWidth
            )
            .background(CyberTheme.panel)

            VStack(spacing: 0) {
                detailView
                    .id(selectedPage)
                    .transition(.opacity.combined(with: .offset(x: reduceMotion ? 0 : 10)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let message = backend.libraryMessage {
                    Text(message).font(CapType.caption).foregroundStyle(CyberTheme.muted).padding(8)
                }
                PerformancePanel(backend: backend)
            }.padding(.top, 28)
            .background {
                // Snow drifts only while you're looking at the window and not capturing, so it never costs CPU in-game.
                if ThemePreferences.shared.isWorkshop {
                    Snowfall(isActive: isWindowFocused && !reduceMotion && !backend.status.isRecording).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .overlay(alignment: .top) {
                HStack(spacing: 0) {
                    ZStack {
                        if ThemePreferences.shared.isWorkshop {
                            KnitBand()
                        } else if ThemePreferences.shared.isCyberpunk {
                            CyberpunkRail()
                        } else {
                            Capsule().fill(CyberTheme.muted.opacity(0.45)).frame(width: 52, height: 4)
                        }
                        WindowDragSurface().help("Drag to move Capturely")
                    }
                    SessionTimerButton(backend: backend)
                }
                .frame(height: 28)
            }
        }
        .background(CyberTheme.void)
        .foregroundStyle(CyberTheme.text)
        .tint(CyberTheme.red)
        .transaction { if reduceMotion { $0.animation = nil } }
        .sheet(item: $backend.editingClip) { clip in
            ClipEditorView(clip: clip, comparisonClips: backend.clips) { start, end, gains, fadeIn, fadeOut in
                try await backend.saveEditedClip(clip, start: start, end: end, gains: gains, fadeIn: fadeIn, fadeOut: fadeOut)
            }
        }
        .overlay(alignment: .topLeading) {
            CyberWindowControls()
                .padding(.leading, 12)
                .padding(.top, 11)
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selectedPage {
        case .recording:
            // Occlusion can change during a drag. Suspend audio telemetry separately
            // without tearing down the page, its scroll position or its controls.
            VStack(spacing: 0) {
                RecordingView(
                    status: backend.status,
                    recordingState: backend.recordingState,
                    health: backend.health,
                    settings: backend.settings,
                    isDebugVisible: backend.isDebugVisible,
                    recentEvents: backend.recentEvents,
                    recentClips: backend.recentClips,
                    lastBookmarkAt: backend.lastBookmarkAt,
                    startCapture: backend.startCaptureRequested,
                    stopCapture: backend.stopCaptureRequested,
                    saveClip: backend.saveClipRequested,
                    toggleDebug: backend.toggleDebugVisibility,
                    exportDiagnostics: backend.exportDiagnostics
                )
            }
        case .library:
            LibraryView(
                clips: backend.clips,
                reveal: backend.reveal,
                play: backend.play,
                export: { backend.export($0, preset: $1) },
                share: backend.share,
                delete: backend.delete,
                edit: { backend.editingClip = $0 },
                toggleStar: backend.toggleStar,
                updateMetadata: backend.updateClipMetadata,
                isBusy: backend.isLibraryBusy
            )
        case .settings:
            SettingsView(
                settings: backend.settings,
                permissionSummary: backend.permissionSummary,
                displayOptions: backend.displayOptions,
                microphoneOptions: backend.microphoneOptions,
                runningAudioApplications: backend.runningAudioApplications,
                isLocked: backend.isCaptureConfigurationLocked,
                games: backend.games,
                scannedApplications: backend.scannedApplications,
                message: backend.gameRegistryMessage,
                setSelectedPreset: backend.setSelectedPreset,
                setReplayDuration: backend.setReplayDuration,
                setCaptureSourceMode: backend.setCaptureSourceMode,
                setSelectedDisplayID: backend.setSelectedDisplayID,
                setRecordsSystemAudio: backend.setRecordsSystemAudio,
                setRecordsMicrophone: backend.setRecordsMicrophone,
                setMicrophoneDeviceID: backend.setMicrophoneDeviceID,
                setSaveClipHotkey: backend.setSaveClipHotkey,
                setCustomPreset: backend.setCustomPreset,
                setSystemAudioMix: backend.setSystemAudioMix,
                setMicrophoneMix: backend.setMicrophoneMix,
                addIsolatedAudioSource: backend.addIsolatedAudioSource,
                removeIsolatedAudioSource: backend.removeIsolatedAudioSource,
                requestScreenCapturePermission: backend.requestScreenCapturePermission,
                chooseClipLibrary: backend.chooseClipLibrary,
                resetClipLibrary: backend.resetClipLibrary,
                refreshCaptureDevices: {
                    Task { await backend.refreshCaptureDevices() }
                },
                addRunningApp: backend.addRunningApp,
                chooseApp: backend.addChosenApp,
                scanApplications: backend.scanApplications,
                addScannedApplication: backend.addScannedApplication,
                removeGame: backend.removeGame,
                setAutomaticGameSessions: backend.setAutomaticGameSessions,
                setKeepsEditableAudio: backend.setKeepsEditableAudio,
                setLibraryLimitGB: backend.setLibraryLimitGB,
                setLogsGameProcess: backend.setLogsGameProcess,
                microphoneLevel: backend.microphoneLevel,
                setReactionClippingEnabled: backend.setReactionClippingEnabled,
                setReactionThreshold: backend.setReactionThreshold,
                setReactionCooldown: backend.setReactionCooldown
            )
        }
    }
}

private struct CyberWindowControls: View {
    var body: some View {
        HStack(spacing: 8) {
            WindowCommandButton(
                accessibilityLabel: "Hide window",
                color: Self.trafficRed,
                symbol: "xmark",
                action: closeWindow
            )
            WindowCommandButton(
                accessibilityLabel: "Minimize window",
                color: Self.trafficYellow,
                symbol: "minus",
                action: minimizeWindow
            )
            WindowCommandButton(
                accessibilityLabel: "Zoom window",
                color: Self.trafficGreen,
                symbol: "plus",
                action: zoomWindow
            )
        }
    }

    /// The standard macOS window-button colors; fixed by the system, so they are not theme tokens.
    private static let trafficRed = Color(red: 1.0, green: 0.37, blue: 0.34)
    private static let trafficYellow = Color(red: 0.996, green: 0.737, blue: 0.18)
    private static let trafficGreen = Color(red: 0.157, green: 0.784, blue: 0.251)

    private func closeWindow() {
        CapturelyWindowPresenter.hideMainWindow()
    }

    private func minimizeWindow() {
        activeWindow?.miniaturize(nil)
    }

    private func zoomWindow() {
        activeWindow?.zoom(nil)
    }

    private var activeWindow: NSWindow? {
        NSApp.keyWindow ?? NSApp.mainWindow
    }
}

private struct WindowCommandButton: View {
    var accessibilityLabel: String
    var color: Color
    var symbol: String
    var action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(color)
                .frame(width: 12, height: 12)
                .overlay {
                    // Symbols only while the pointer is over the group, as on macOS.
                    if isHovering {
                        Image(systemName: symbol)
                            .font(.system(size: 7, weight: .black))
                            .foregroundStyle(CyberTheme.void.opacity(0.7))
                    }
                }
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel(accessibilityLabel)
        .help(accessibilityLabel)
    }
}

struct SidebarRow: View {
    var page: CapturelyPage
    var isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: page.systemImage)
                .font(CapType.rounded(13, .semibold))
                .foregroundStyle(isSelected ? CyberTheme.red : CyberTheme.muted)
                .frame(width: 18)

            Text(page.rawValue)
                .font(isSelected ? CapType.headline : CapType.label)
                .foregroundStyle(isSelected ? CyberTheme.text : CyberTheme.muted)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? CyberTheme.red.opacity(0.18) : Color.clear)
        )
        .contentShape(Rectangle())
    }
}

struct SidebarStatusFooter: View {
    var status: RecordingDisplayStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Circle()
                    .fill(status.isRecording ? CyberTheme.red : CyberTheme.dim)
                    .frame(width: 7, height: 7)
                Text(status.isRecording ? "Buffering" : "Standby")
                    .font(CapType.headline)
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 5) {
                SidebarStatusLine(systemImage: "timer", text: status.bufferLengthDescription)
                SidebarStatusLine(systemImage: "mic", text: status.micStatusDescription)
                SidebarStatusLine(systemImage: "internaldrive", text: status.storageFreeDescription)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CyberTheme.panelRaised.opacity(0.7))
        )
    }
}

struct SidebarStatusLine: View {
    var systemImage: String
    var text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: systemImage)
                .font(CapType.rounded(11, .semibold))
                .foregroundStyle(CyberTheme.muted)
                .frame(width: 14)

            Text(text)
                .font(CapType.caption)
                .monospacedDigit()
                .foregroundStyle(CyberTheme.muted)
                .lineLimit(1)
        }
        .frame(height: 15, alignment: .leading)
    }
}
