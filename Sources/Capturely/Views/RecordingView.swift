import AppKit
import SwiftUI

struct RecordingView: View {
    var status: RecordingDisplayStatus = RecordingDisplayStatus()
    var recordingState: RecordingState = .waitingForGame
    var health: CaptureHealthSnapshot = .empty
    var settings: AppSettings = .defaults
    var isDebugVisible: Bool = false
    var recentEvents: [CaptureDiagnosticEvent] = []
    var lastBookmarkAt: Date?
    var startCapture: () -> Void = {}
    var stopCapture: () -> Void = {}
    var saveClip: () -> Void = {
        NotificationCenter.default.post(name: .capturelySaveClipRequested, object: nil)
    }
    var toggleDebug: () -> Void = {}
    var exportDiagnostics: () throws -> URL = { URL(fileURLWithPath: "/tmp/Capturely-Diagnostics.txt") }
    var openClip: (RecentClipDisplay) -> Void = { clip in
        if let clipURL = clip.clipURL {
            NSWorkspace.shared.open(clipURL)
        }
    }
    var recentClips: [RecentClipDisplay]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let clipColumns = [
        GridItem(.adaptive(minimum: 170, maximum: 320), spacing: 12)
    ]

    init(
        status: RecordingDisplayStatus = RecordingDisplayStatus(),
        recordingState: RecordingState = .waitingForGame,
        health: CaptureHealthSnapshot = .empty,
        settings: AppSettings = .defaults,
        isDebugVisible: Bool = false,
        recentEvents: [CaptureDiagnosticEvent] = [],
        recentClips: [RecentClipDisplay] = RecentClipDisplay.samples,
        lastBookmarkAt: Date? = nil,
        startCapture: @escaping () -> Void = {},
        stopCapture: @escaping () -> Void = {},
        saveClip: @escaping () -> Void = {
            NotificationCenter.default.post(name: .capturelySaveClipRequested, object: nil)
        },
        toggleDebug: @escaping () -> Void = {},
        exportDiagnostics: @escaping () throws -> URL = { URL(fileURLWithPath: "/tmp/Capturely-Diagnostics.txt") },
        openClip: @escaping (RecentClipDisplay) -> Void = { clip in
            if let clipURL = clip.clipURL {
                NSWorkspace.shared.open(clipURL)
            }
        }
    ) {
        self.status = status
        self.recordingState = recordingState
        self.health = health
        self.settings = settings
        self.isDebugVisible = isDebugVisible
        self.recentEvents = recentEvents
        self.startCapture = startCapture
        self.stopCapture = stopCapture
        self.saveClip = saveClip
        self.toggleDebug = toggleDebug
        self.exportDiagnostics = exportDiagnostics
        self.openClip = openClip
        self.recentClips = recentClips
        self.lastBookmarkAt = lastBookmarkAt
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if ThemePreferences.shared.isCyberpunk {
                        replayDesk
                    } else {
                        classicControls
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            CyberSectionTitle(title: "Recent clips")
                            Spacer()
                            Button {
                                toggleDebug()
                            } label: {
                                Image(systemName: isDebugVisible ? "stethoscope.circle.fill" : "stethoscope")
                                    .font(CapType.headline)
                                    .frame(width: 18, height: 16)
                            }
                            .buttonStyle(CyberButtonStyle(tone: .ghost))
                            .accessibilityLabel("Diagnostics")
                            .help("Toggle capture diagnostics")
                            Button("View all", systemImage: "arrow.up.right") {
                                NotificationCenter.default.post(name: .capturelyOpenPageRequested, object: CapturelyPage.library)
                            }
                            .buttonStyle(CyberButtonStyle(tone: .ghost))
                        }

                        if ThemePreferences.shared.isCyberpunk {
                            VStack(spacing: 2) { clipButtons }
                        } else {
                            LazyVGrid(columns: clipColumns, alignment: .leading, spacing: 8) { clipButtons }
                        }
                        if recentClips.isEmpty {
                            HStack(spacing: 16) {
                                Image(systemName: "film.stack")
                                    .font(CapType.title)
                                    .foregroundStyle(CyberTheme.red)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("Nothing saved. Yet.")
                                        .font(CapType.headline)
                                        .foregroundStyle(CyberTheme.text)
                                    Text("Start capture, play, then press \(settings.saveClipHotkey.compactDisplayValue) to save.")
                                        .font(CapType.caption)
                                        .foregroundStyle(CyberTheme.muted)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 20)
                        }
                    }
                    if isDebugVisible {
                        DebugStatusPanel(
                            health: health,
                            recordingState: recordingState,
                            recentEvents: recentEvents,
                            exportDiagnostics: exportDiagnostics
                        )
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var clipButtons: some View {
        ForEach(recentClips.prefix(3)) { clip in
            RecentClipCard(clip: clip) { openClip(clip) }
        }
    }

    @ViewBuilder private var classicControls: some View {
        CyberPanel(padding: 22, cut: 14, isHot: status.isRecording) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 8) {
                    Text("Replay buffer").font(CapType.headline).foregroundStyle(CyberTheme.text)
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(status.isRecording ? CyberTheme.success : CyberTheme.dim)
                            .frame(width: 7, height: 7)
                        Text(status.isRecording ? "Live" : "Standby")
                            .font(CapType.label)
                            .foregroundStyle(CyberTheme.muted)
                    }
                }
                HStack(alignment: .center, spacing: 28) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(status.isRecording ? "Replay armed" : "Ready to record")
                            .font(CapType.headline)
                            .foregroundStyle(CyberTheme.muted)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(String(format: "%02d", displayedBufferSeconds))
                                .font(CapType.title.monospacedDigit())
                                .foregroundStyle(CyberTheme.text)
                                .contentTransition(.numericText())
                                .modifier(CandyCane())
                            Text("sec")
                                .font(CapType.headline)
                                .foregroundStyle(CyberTheme.muted)
                        }
                        Text("of \(settings.replayDurationSeconds) seconds")
                            .font(CapType.label)
                            .foregroundStyle(CyberTheme.muted)
                    }
                    .fixedSize()
                    Rectangle()
                        .fill(CyberTheme.dim.opacity(0.35))
                        .frame(width: 1, height: 96)
                    heroStatus
                        .frame(maxWidth: .infinity, alignment: .leading)
                    heroControls
                }
                ReplayTape(
                    bufferedSeconds: Double(displayedBufferSeconds),
                    capacitySeconds: settings.replayDurationSeconds,
                    isLive: status.isRecording
                )
            }
        }

        Button {
            NotificationCenter.default.post(name: .capturelyOpenPageRequested, object: CapturelyPage.settings)
        } label: {
            HStack(spacing: 20) {
                metric("Profile", value: activePreset.displayName, detail: activePreset.codec.rawValue)
                metric("Video", value: "\(activePreset.maximumHeight)p", detail: "\(activePreset.maximumFramesPerSecond) fps cap")
                metric("Bitrate", value: activePreset.bitrateDescription, detail: activePreset.storageEstimateDescription)
                Image(systemName: "slider.horizontal.3")
                    .font(CapType.headline)
                    .foregroundStyle(CyberTheme.red)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(CyberTheme.panel)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Configure capture. \(activePreset.displayName), \(activePreset.maximumHeight)p, \(activePreset.maximumFramesPerSecond) frames per second.")
        .help("Configure capture")

    }

    private var replayDesk: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Rectangle().fill(status.isRecording ? CyberTheme.red : CyberTheme.cyan)
                    .frame(width: 5, height: 15).rotationEffect(.degrees(18))
                Text(recordingState.displayTitle)
                    .font(CapType.pageHeading)
                    .accessibilityAddTraits(.isHeader)
                    .help(recordingState.detail)
                Spacer()
                CaptureRunControl(isRecording: status.isRecording, reduceMotion: reduceMotion,
                                  startCapture: startCapture, stopCapture: stopCapture)
                    .frame(width: 150)
            }
            switch recordingState {
            case .permissionsNeeded, .failed, .warning:
                Text(recordingState.detail).font(CapType.body).foregroundStyle(CyberTheme.warning)
            default:
                EmptyView()
            }
            HStack(spacing: 16) {
                Text("Replay buffer").font(CapType.control)
                ReplayRuler(seconds: displayedBufferSeconds, capacity: settings.replayDurationSeconds)
                HStack(spacing: 4) {
                    Text("\(displayedBufferSeconds)s").font(CapType.control)
                    Text("/ \(settings.replayDurationSeconds)s").font(CapType.body).foregroundStyle(CyberTheme.muted)
                }
                .monospacedDigit().fixedSize()
                .accessibilityHidden(true)
            }
            HStack(spacing: 14) {
                Button(action: performSaveClip) {
                    Label("Save replay  \(settings.saveClipHotkey.compactDisplayValue)", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(CyberButtonStyle(tone: status.canSaveClip ? .primary : .ghost, isEnabled: status.canSaveClip))
                .disabled(!status.canSaveClip)
                Spacer()
                Button {
                    NotificationCenter.default.post(name: .capturelyBookmarkRequested, object: nil)
                } label: {
                    Label("Bookmark  ⌃⌥⌘B", systemImage: lastBookmarkAt == nil ? "bookmark" : "bookmark.fill")
                }
                .buttonStyle(CyberButtonStyle(tone: .ghost, isEnabled: status.isRecording))
                .disabled(!status.isRecording)
            }
            profileSummary.padding(.top, 6)
        }
    }

    private var profileSummary: some View {
        Button {
            NotificationCenter.default.post(name: .capturelyOpenPageRequested, object: CapturelyPage.settings)
        } label: {
            HStack(spacing: 20) {
                ProfileLayers().frame(width: 38, height: 38).accessibilityHidden(true)
                profileField("Profile", activePreset.displayName)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Divider().frame(height: 28)
                profileField("Video", "\(activePreset.maximumHeight)p · \(activePreset.maximumFramesPerSecond) fps")
                    .frame(width: 142, alignment: .leading)
                Divider().frame(height: 28)
                profileField("Bitrate", activePreset.bitrateDescription)
                    .frame(width: 100, alignment: .leading)
                Image(systemName: "slider.horizontal.3")
                    .font(CapType.headline).foregroundStyle(CyberTheme.cyan)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            .contentShape(CyberHousing())
        }
        .buttonStyle(ProfileButtonStyle())
        .help("Configure capture · \(activePreset.codec.rawValue.uppercased()) · \(activePreset.storageEstimateDescription)")
    }

    private func profileField(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased())
                .font(CapType.technicalLabel)
                .tracking(0.8).foregroundStyle(CyberTheme.muted)
            Text(value).font(CapType.control)
                .foregroundStyle(CyberTheme.text).lineLimit(1).minimumScaleFactor(0.85)
        }
    }

    private func performSaveClip() {
        saveClip()
    }

    var displayedBufferSeconds: Int {
        status.isRecording ? Int(min(health.currentBufferDurationSeconds, Double(settings.replayDurationSeconds))) : 0
    }

    private var activePreset: CapturePreset {
        if case .recording(_, let preset) = status.captureState { return preset }
        return CapturePreset.preset(id: settings.selectedPresetID, settings: settings)
    }

    private func metric(_ label: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(CapType.label)
                .foregroundStyle(CyberTheme.muted)
            Text(value)
                .font(CapType.headline)
                .foregroundStyle(CyberTheme.text)
                .lineLimit(1)
            Text(detail)
                .font(CapType.caption)
                .foregroundStyle(CyberTheme.muted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heroStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(status.subtitle)
                .font(CapType.caption)
                .foregroundStyle(CyberTheme.muted)
            RecordingStateLine(recordingState: recordingState)
            if status.isRecording {
                AudioWaveformStrip(health: health, reduceMotion: reduceMotion)
            }
        }
    }

    private var heroControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            SaveClipControl(
                isEnabled: status.canSaveClip,
                reduceMotion: reduceMotion,
                hotkey: settings.saveClipHotkey,
                saveClip: performSaveClip
            )
            CaptureRunControl(
                isRecording: status.isRecording,
                reduceMotion: reduceMotion,
                startCapture: startCapture,
                stopCapture: stopCapture
            )
            Button {
                NotificationCenter.default.post(name: .capturelyBookmarkRequested, object: nil)
            } label: {
                Label(lastBookmarkAt.map { "Bookmarked at \($0.formatted(date: .omitted, time: .standard))" } ?? "Bookmark  ⌃⌥⌘B",
                      systemImage: lastBookmarkAt == nil ? "bookmark" : "bookmark.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(CyberButtonStyle(tone: .ghost, isEnabled: status.isRecording))
            .disabled(!status.isRecording)
            .accessibilityLabel("Bookmark moment")
            .help("Mark this moment without saving a replay. Bookmarks appear in clips that include it.")
        }
        .frame(width: 220)
    }
}

struct RecordingStateLine: View {
    var recordingState: RecordingState

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon)
                .font(CapType.headline)
                .foregroundStyle(tint)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(recordingState.displayTitle)
                    .font(CapType.headline)
                    .foregroundStyle(CyberTheme.text)
                Text(recordingState.detail)
                    .font(CapType.caption)
                    .foregroundStyle(CyberTheme.muted)
                    .lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var icon: String {
        switch recordingState {
        case .permissionsNeeded:
            return "lock.shield"
        case .waitingForGame, .stopped:
            return "hourglass"
        case .startingCapture, .bufferWarming:
            return "timer"
        case .recording, .readyToSave:
            return "record.circle"
        case .saving:
            return "square.and.arrow.down"
        case .saved:
            return "checkmark.circle"
        case .warning:
            return "exclamationmark.triangle"
        case .failed:
            return "xmark.octagon"
        }
    }

    private var tint: Color {
        switch recordingState {
        case .failed, .permissionsNeeded:
            return CyberTheme.coral
        case .warning:
            return CyberTheme.warning
        case .saved, .readyToSave:
            return CyberTheme.success
        default:
            return CyberTheme.muted
        }
    }
}

struct RecordingHeader: View {
    var status: RecordingDisplayStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Circle()
                    .fill(status.isRecording ? CyberTheme.red : CyberTheme.dim)
                    .frame(width: 8, height: 8)

                Text(status.primaryLine)
                    .font(CapType.label)
                    .foregroundStyle(status.isRecording ? CyberTheme.red : CyberTheme.muted)
            }

            Text(status.title)
                .font(CapType.title)
                .foregroundStyle(CyberTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.86)

            Text(status.subtitle)
                .font(CapType.caption)
                .foregroundStyle(CyberTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
    }
}

struct AudioWaveformStrip: View {
    var health: CaptureHealthSnapshot
    var reduceMotion: Bool

    var body: some View {
        HStack(spacing: 7) {
            AudioLevelBars(
                levels: health.recentAudioLevels,
                isActive: health.hasLiveAudioSamples,
                reduceMotion: reduceMotion,
                height: 13
            )

            Text(health.audioMonitorDescription)
                .font(CapType.caption)
                .foregroundStyle(health.hasLiveAudioSamples ? CyberTheme.text.opacity(0.72) : CyberTheme.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .frame(height: 13)
        .accessibilityLabel("Audio monitor")
        .accessibilityValue(health.audioMonitorDescription)
    }
}

struct SaveClipControl: View {
    var isEnabled: Bool
    var reduceMotion: Bool
    var hotkey: SaveClipHotkey = .optionCommandC
    var saveClip: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button {
            guard isEnabled else { return }
            saveClip()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Save replay")
                    .font(CapType.title)
                Text(hotkey.compactDisplayValue)
                    .font(CapType.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isEnabled ? CyberTheme.red.opacity(isHovering ? 0.9 : 1) : CyberTheme.text.opacity(0.06))
            )
            .overlay { PresentRibbon().opacity(isEnabled ? 1 : 0.25) }
            .overlay(alignment: .trailing) {
                if ThemePreferences.shared.isCyberpunk {
                    Image(systemName: "backward.end.fill").font(.title2).padding(.trailing, 18)
                }
            }
            .modifier(CyberBezel())
        }
        .buttonStyle(SaveKeyStyle(isEnabled: isEnabled))
        .foregroundStyle(isEnabled ? CyberTheme.onAccent : CyberTheme.muted)
        .disabled(!isEnabled)
        .animation(reduceMotion ? nil : .smooth(duration: 0.14, extraBounce: 0), value: isHovering)
        .onHover { isHovering = $0 }
        .accessibilityLabel("Save replay")
        .accessibilityHint("Save the most recent buffered footage")
    }
}

/// The save button is the app's big toy key: it sits on a darker lip and presses into it.
private struct SaveKeyStyle: ButtonStyle {
    var isEnabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        return configuration.label
            .offset(y: pressed ? 3 : 0)
            .background {
                if isEnabled {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(CyberTheme.red).brightness(-0.28).offset(y: 4)
                }
            }
            .padding(.bottom, 4)
            .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

struct CaptureRunControl: View {
    var isRecording: Bool
    var reduceMotion: Bool
    var startCapture: () -> Void
    var stopCapture: () -> Void

    var body: some View {
        Button {
            if isRecording {
                stopCapture()
            } else {
                startCapture()
            }
        } label: {
            Label(isRecording ? "Stop capture" : "Start capture", systemImage: isRecording ? "stop.fill" : "record.circle")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(CyberButtonStyle(tone: ThemePreferences.shared.isCyberpunk && !isRecording ? .primary : .secondary))
    }
}

struct QuickSettingDisplay: Identifiable, Equatable, Sendable {
    var id: String { label }
    var label: String
    var value: String
    var systemImage: String
    var meterFraction: Double
    var meterStyle: MeterBar.Style = .neutral
    var audioLevels: [Double] = []
    var tint: Color = .white.opacity(0.68)

    static let compactDefaults = [
        QuickSettingDisplay(label: "Quality", value: "Balanced", systemImage: "slider.horizontal.3", meterFraction: 0.62, tint: .green),
        QuickSettingDisplay(label: "Video", value: "1080p60", systemImage: "display", meterFraction: 0.76),
        QuickSettingDisplay(label: "Audio", value: "Game Audio", systemImage: "waveform", meterFraction: 0.82, meterStyle: .qualityRamp),
        QuickSettingDisplay(label: "Hotkey", value: "⌥⌘C", systemImage: "keyboard", meterFraction: 1.0)
    ]

    @MainActor static func compact(status: RecordingDisplayStatus, health: CaptureHealthSnapshot, settings: AppSettings = .defaults) -> [QuickSettingDisplay] {
        let preset = CapturePreset.preset(id: settings.selectedPresetID, settings: settings)
        return [
            QuickSettingDisplay(
                label: "Quality",
                value: preset.kind == .storageSaver ? "Performance Mode" : preset.displayName,
                systemImage: "slider.horizontal.3",
                meterFraction: preset.qualityScore,
                tint: qualityTint(for: preset.kind)
            ),
            QuickSettingDisplay(
                label: "Video",
                value: status.isRecording ? "\(preset.maximumHeight)p" : "Standby",
                systemImage: "display",
                meterFraction: status.isRecording ? max(0.18, status.bufferFillFraction) : 0.08,
                tint: CyberTheme.cyan
            ),
            QuickSettingDisplay(
                label: "Audio",
                value: health.audioMonitorDescription,
                systemImage: "waveform",
                meterFraction: health.audioQualityScore,
                meterStyle: .qualityRamp,
                audioLevels: health.recentAudioLevels,
                tint: CyberTheme.cyan.opacity(0.82)
            ),
            QuickSettingDisplay(
                label: "Hotkey",
                value: settings.saveClipHotkey.compactDisplayValue,
                systemImage: "keyboard",
                meterFraction: 1.0,
                tint: CyberTheme.warning.opacity(0.84)
            )
        ]
    }

    private static func qualityTint(for kind: CapturePreset.Kind) -> Color {
        switch kind {
        case .storageSaver, .maximumPerformance:
            return Color(red: 0.20, green: 0.50, blue: 1.0)
        case .balanced, .competitiveRivals:
            return Color(red: 0.18, green: 0.78, blue: 0.42)
        case .editing, .montage, .slowMotion:
            return Color(red: 1.0, green: 0.25, blue: 0.18)
        case .custom:
            return Color(red: 0.98, green: 0.78, blue: 0.16)
        }
    }
}

struct RecentClipDisplay: Identifiable, Equatable, Sendable {
    var id = UUID()
    var gameName: String
    var experienceName: String
    var time: String
    var duration: String
    var preset: String
    var accent: Color
    var thumbnailURL: URL?
    var clipURL: URL?

    @MainActor static var samples: [RecentClipDisplay] { [
        RecentClipDisplay(gameName: "ROBLOX", experienceName: "Rivals", time: "11:43:29", duration: "60s", preset: "Balanced", accent: CyberTheme.red, thumbnailURL: nil, clipURL: nil),
        RecentClipDisplay(gameName: "ROBLOX", experienceName: "Rivals", time: "11:41:08", duration: "60s", preset: "Balanced", accent: CyberTheme.deepRed, thumbnailURL: nil, clipURL: nil),
        RecentClipDisplay(gameName: "ROBLOX", experienceName: "Rivals", time: "11:39:55", duration: "60s", preset: "Balanced", accent: CyberTheme.dim, thumbnailURL: nil, clipURL: nil)
    ] }

    static func savedNow(status: RecordingDisplayStatus) -> RecentClipDisplay {
        RecentClipDisplay(
            gameName: status.detectedGameLabel,
            experienceName: status.windowTitle ?? "Rivals",
            time: Self.timeFormatter.string(from: Date()),
            duration: "60s",
            preset: "Balanced",
            accent: .red,
            thumbnailURL: nil,
            clipURL: nil
        )
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
}

struct RecentClipCard: View {
    var clip: RecentClipDisplay
    var openClip: () -> Void = {}
    @State private var isHovering = false
    @State private var thumbnailImage: NSImage?

    var body: some View {
        Button(action: openClip) {
            if ThemePreferences.shared.isCyberpunk { replayRow } else { content }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(clip.gameName), \(clip.experienceName), \(clip.duration)")
        .help(clip.clipURL == nil ? "Clip unavailable" : "Open clip")
        .task(id: clip.thumbnailURL) {
            await loadThumbnail()
        }
    }

    private var replayRow: some View {
        HStack(spacing: 14) {
            ZStack {
                if let image = thumbnailImage {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    CyberTheme.panelRaised
                }
                Image(systemName: "play.fill").font(.system(size: 10)).foregroundStyle(.white)
                    .shadow(color: .black, radius: 2)
            }
            .frame(width: 56, height: 32)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            Text(clip.gameName).font(CapType.label)
            Text(clip.experienceName).font(CapType.control).foregroundStyle(CyberTheme.text)
            Spacer(minLength: 4)
            Text(clip.preset).font(CapType.label)
            Text(clip.duration).foregroundStyle(CyberTheme.cyan).frame(width: 48, alignment: .trailing)
            Text(clip.time)
            Image(systemName: "arrow.up.right").foregroundStyle(isHovering ? CyberTheme.red : CyberTheme.muted)
        }
        .lineLimit(1)
        .font(.system(size: 12, weight: .medium, design: .monospaced))
        .foregroundStyle(CyberTheme.muted)
        .padding(.trailing, 12)
        .frame(height: 40)
        .background(isHovering ? CyberTheme.panel : .clear)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack {
                if let image = thumbnailImage {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(CyberTheme.panelRaised)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 84)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .clipped()
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(CyberTheme.text.opacity(0.07), lineWidth: 1)
            )

            Text(clip.gameName)
                .font(CapType.label)
                .foregroundStyle(isHovering ? CyberTheme.text : CyberTheme.muted)

            Text(clip.experienceName)
                .font(CapType.headline)
                .foregroundStyle(CyberTheme.text)
                .lineLimit(1)

            Text("\(clip.time), \(clip.duration)")
                .font(CapType.caption)
                .foregroundStyle(CyberTheme.muted)
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 102, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isHovering ? CyberTheme.panelRaised : CyberTheme.panel)
        )
        .animation(.smooth(duration: 0.14, extraBounce: 0), value: isHovering)
        .onHover { isHovering = $0 }
    }

    @MainActor
    private func loadThumbnail() async {
        guard let data = await ClipPreviewLoader.thumbnailData(at: clip.thumbnailURL) else {
            thumbnailImage = nil
            return
        }
        thumbnailImage = NSImage(data: data)
    }
}

struct DebugStatusPanel: View {
    var health: CaptureHealthSnapshot
    var recordingState: RecordingState
    var recentEvents: [CaptureDiagnosticEvent]
    var exportDiagnostics: () throws -> URL
    @State private var exportMessage: String?

    var body: some View {
        ConsoleCard(padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Capture diagnostics")
                        .font(CapType.headline)
                        .foregroundStyle(CyberTheme.text)
                    Spacer()
                    Button {
                        do {
                            let url = try exportDiagnostics()
                            exportMessage = url.lastPathComponent
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        } catch {
                            exportMessage = error.localizedDescription
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                    .buttonStyle(CyberButtonStyle(tone: .ghost))
                    .help("Export capture diagnostics")
                }
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                    DebugRow(label: "Detected app", value: health.detectedAppName ?? "None")
                    DebugRow(label: "Capture state", value: recordingState.displayTitle)
                    DebugRow(label: "Segments", value: "\(health.activeSegmentCount)")
                    DebugRow(label: "Buffer", value: String(format: "%.1fs", health.currentBufferDurationSeconds))
                    DebugRow(label: "Frames encoded", value: "\(health.performance.videoSamplesAppended)")
                    DebugRow(label: "Encoder drops", value: "\(health.performance.videoInputBackpressureDrops)")
                    DebugRow(label: "Append cost", value: String(format: "%.2f ms (sampled)", health.performance.averageVideoAppendMilliseconds))
                    DebugRow(label: "Segment finish", value: String(format: "%.1f ms", health.performance.lastSegmentFlushMilliseconds))
                    DebugRow(label: "Last video", value: Self.timestamp(health.lastVideoSampleAt))
                    DebugRow(label: "Last audio", value: Self.timestamp(health.lastAudioSampleAt))
                    DebugRow(label: "Audio tracks", value: health.audioStatus.rawValue)
                    DebugRow(label: "Audio level", value: Self.percent(health.audioLevel))
                    DebugRow(label: "Audio quality", value: Self.percent(health.audioQualityScore))
                    DebugRow(label: "Audio format", value: Self.audioFormat(health))
                    DebugRow(label: "Save status", value: Self.saveStatus(health.lastSaveResult))
                    DebugRow(label: "Output folder", value: health.outputFolder?.path(percentEncoded: false) ?? "Unset")
                    DebugRow(label: "Last error", value: health.lastError ?? "None")
                }
                if let exportMessage {
                    Text(exportMessage)
                        .font(CapType.caption)
                        .foregroundStyle(CyberTheme.muted)
                        .lineLimit(1)
                }
                Divider()
                    .overlay(CyberTheme.deepRed.opacity(0.72))
                Text("Recent events")
                    .font(CapType.label)
                    .foregroundStyle(CyberTheme.muted)
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(recentEvents.suffix(8)) { event in
                        HStack(spacing: 6) {
                            Text(Self.eventTimestamp(event.date))
                                .font(CapType.caption)
                                .foregroundStyle(CyberTheme.muted)
                            Text(event.kind.rawValue)
                                .font(CapType.caption)
                                .foregroundStyle(CyberTheme.text)
                            Text(event.message)
                                .font(CapType.caption)
                                .foregroundStyle(CyberTheme.muted)
                                .lineLimit(1)
                        }
                    }
                    if recentEvents.isEmpty {
                        Text("No events yet")
                            .font(CapType.caption)
                            .foregroundStyle(CyberTheme.muted)
                    }
                }
            }
        }
    }

    private static func timestamp(_ date: Date?) -> String {
        guard let date else { return "None" }
        return DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .medium)
    }

    private static func saveStatus(_ result: SaveResult?) -> String {
        switch result {
        case .saved:
            return "Saved"
        case .failed(let message):
            return "Failed: \(message)"
        case nil:
            return "Ready"
        }
    }

    private static func eventTimestamp(_ date: Date) -> String {
        DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .medium)
    }

    private static func percent(_ value: Double) -> String {
        "\(Int((min(max(value, 0), 1) * 100).rounded()))%"
    }

    private static func audioFormat(_ health: CaptureHealthSnapshot) -> String {
        let sampleRate = health.audioSampleRate.map { "\(Int($0.rounded())) Hz" } ?? "Unknown Hz"
        let channels = health.audioChannelCount > 0 ? "\(health.audioChannelCount) ch" : "Unknown ch"
        return "\(sampleRate), \(channels)"
    }
}

struct DebugRow: View {
    var label: String
    var value: String

    var body: some View {
        GridRow {
            Text(label)
                .font(CapType.label)
                .foregroundStyle(CyberTheme.muted)
            Text(value)
                .font(CapType.caption)
                .foregroundStyle(CyberTheme.text)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}
