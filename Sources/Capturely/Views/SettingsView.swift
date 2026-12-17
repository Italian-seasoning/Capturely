import SwiftUI

struct SettingsView: View {
    @ObservedObject private var presence = DiscordPresenceBridge.shared
    var settings: AppSettings = .defaults
    var permissionSummary: PermissionSummary = PermissionSummary(microphoneGranted: false, screenCaptureStatus: "Not checked")
    var displayOptions: [CaptureDisplayOption] = []
    var microphoneOptions: [MicrophoneDeviceOption] = []
    var runningAudioApplications: [AudioSourceDescriptor] = []
    var isLocked: Bool = false
    var games: [Game] = []
    var scannedApplications: [Game] = []
    var message: String?
    var setSelectedPreset: (CapturePreset.ID) -> Void = { _ in }
    var setReplayDuration: (Int) -> Void = { _ in }
    var setCaptureSourceMode: (CaptureSourceMode) -> Void = { _ in }
    var setSelectedDisplayID: (UInt32?) -> Void = { _ in }
    var setRecordsSystemAudio: (Bool) -> Void = { _ in }
    var setRecordsMicrophone: (Bool) -> Void = { _ in }
    var setMicrophoneDeviceID: (String?) -> Void = { _ in }
    var setSaveClipHotkey: (SaveClipHotkey) -> Void = { _ in }
    var setCustomPreset: (CustomCapturePresetSettings) -> Void = { _ in }
    var setSystemAudioMix: (Double) -> Void = { _ in }
    var setMicrophoneMix: (Double) -> Void = { _ in }
    var addIsolatedAudioSource: (AudioSourceDescriptor) -> Void = { _ in }
    var removeIsolatedAudioSource: (AudioSourceDescriptor) -> Void = { _ in }
    var requestScreenCapturePermission: () -> Void = {}
    var chooseClipLibrary: () -> Void = {}
    var resetClipLibrary: () -> Void = {}
    var refreshCaptureDevices: () -> Void = {}
    var addRunningApp: () -> Void = {}
    var chooseApp: () -> Void = {}
    var scanApplications: () -> Void = {}
    var addScannedApplication: (Game) -> Void = { _ in }
    var removeGame: (Game) -> Void = { _ in }
    var setAutomaticGameSessions: (Bool) -> Void = { _ in }
    var setKeepsEditableAudio: (Bool) -> Void = { _ in }
    var setLibraryLimitGB: (Int) -> Void = { _ in }
    var setLogsGameProcess: (Bool) -> Void = { _ in }
    var microphoneLevel: Double = 0
    var setReactionClippingEnabled: (Bool) -> Void = { _ in }
    var setReactionThreshold: (Double) -> Void = { _ in }
    var setReactionCooldown: (Double) -> Void = { _ in }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Settings")
                    .font(CapType.pageHeading)
                    .foregroundStyle(CyberTheme.text)
                    .padding(.bottom, 6)

                CyberSettingsSection(title: "Theme") {
                    PalettePicker()
                    ColorPicker("Accent color", selection: Binding(get: { ThemePreferences.shared.color }, set: { ThemePreferences.shared.color = $0 }), supportsOpacity: false)
                    HStack(spacing: 12) {
                        ForEach([0xFFC83D, 0x7EB0FF, 0xA98BFF, 0xFF6B9A, 0x4FD18B], id: \.self) { rgb in
                            Button {
                                ThemePreferences.shared.rgb = rgb
                            } label: {
                                Circle().fill(Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255))
                                    .frame(width: 24, height: 24)
                                    .padding(4)
                                    .overlay(Circle().stroke(ThemePreferences.shared.rgb == rgb ? CyberTheme.text : .clear, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel([0xFFC83D: "Toy yellow", 0x7EB0FF: "Blue", 0xA98BFF: "Violet", 0xFF6B9A: "Pink", 0x4FD18B: "Green"][rgb] ?? "Accent")
                        }
                    }
                    Text("Applies instantly to the app and overlay.")
                        .font(CapType.caption)
                        .foregroundStyle(CyberTheme.muted)
                }

                CyberSettingsSection(title: "Replay workflow") {
                    SettingSwitchRow(title: "Auto-start when Roblox opens",
                                     detail: "Starts the replay buffer and match timer when Roblox (or another registered game) opens, and stops when it quits. Manual Stop lasts until the next launch.",
                                     isOn: Binding(get: { settings.automaticGameSessions }, set: { setAutomaticGameSessions($0) }))
                    SettingDivider()
                    LoginItemSetting()
                    SettingDivider()
                    SettingSwitchRow(title: "Clip loud microphone reactions",
                                     detail: "Saves the current replay when your mic crosses the threshold. Enable microphone recording and start capture to monitor it.",
                                     isOn: Binding(get: { settings.reactionClippingEnabled }, set: { setReactionClippingEnabled($0) })) {
                        if settings.reactionClippingEnabled {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 12) {
                                    Text("Mic input").frame(width: 120, alignment: .leading)
                                    MeterBar(fraction: microphoneLevel, tint: CyberTheme.cyan)
                                }
                                HStack(spacing: 12) {
                                    Text("Threshold").frame(width: 120, alignment: .leading)
                                    Slider(value: Binding(get: { settings.reactionThreshold }, set: { setReactionThreshold($0) }), in: 0.05...1)
                                    Text("\(Int(settings.reactionThreshold * 100))%")
                                        .monospacedDigit()
                                        .frame(width: 42, alignment: .trailing)
                                }
                                HStack(spacing: 12) {
                                    Text("Cooldown").frame(width: 120, alignment: .leading)
                                    Picker("Reaction cooldown", selection: Binding(get: { settings.reactionCooldownSeconds }, set: { setReactionCooldown($0) })) {
                                        ForEach([10.0, 30, 60, 120], id: \.self) { Text("\(Int($0)) seconds").tag($0) }
                                    }
                                    .labelsHidden()
                                    .fixedSize()
                                    Spacer(minLength: 0)
                                }
                            }
                            .font(CapType.label)
                            .padding(12)
                            .background(CyberTheme.panelRaised.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    SettingDivider()
                    SettingSwitchRow(title: "Discord Rich Presence",
                                     detail: "\(presence.status). Requires the EnhancedPresence Vencord plugin. Shares recording status only; window titles and filenames stay local.",
                                     isOn: $presence.enabled)
                    SettingDivider()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Quick save shortcuts").font(CapType.body)
                        Text("⌥⌘1 = 15s · ⌥⌘2 = 30s · ⌥⌘3 = 60s. Saves available footage while the buffer fills; retains at least 60s for these shortcuts.")
                            .font(CapType.caption)
                            .foregroundStyle(CyberTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                CyberSettingsSection(title: "Storage and logs") {
                    SettingSwitchRow(title: "Keep separate game / mic audio for editing",
                                     detail: "Dual-source saves keep an extra original; allow roughly twice the storage.",
                                     isOn: Binding(get: { settings.keepsEditableAudio }, set: { setKeepsEditableAudio($0) }))
                    SettingDivider()
                    SettingSwitchRow(title: "Log game process while capturing",
                                     detail: "Local CSV: game CPU, memory, traffic and capture health every 2s, with samples beside clips. Traffic is not ping; unavailable counters stay blank. Session logs cap at 10 MB. With FrameBar running, logs also get game FPS, ping, GPU and frame timing for optional performance subtitles in Cut & Mix. FrameBar's own overlay is always hidden from recordings.",
                                     isOn: Binding(get: { settings.logsGameProcess }, set: { setLogsGameProcess($0) }))
                    SettingDivider()
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Automatic library cleanup").font(CapType.body)
                            Text("Oldest unstarred clips move to Trash. Starred and open clips are kept. Trash still occupies disk space.")
                                .font(CapType.caption)
                                .foregroundStyle(CyberTheme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        Picker("Automatic library cleanup", selection: Binding(get: { settings.libraryLimitGB }, set: { setLibraryLimitGB($0) })) {
                            Text("Off").tag(0)
                            ForEach([5, 10, 25, 50, 100, 250, 500, 1000], id: \.self) { Text("\($0) GB").tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }

                if isLocked {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill")
                        Text("Stop capture to change source, quality, or audio devices.")
                    }
                    .font(CapType.label)
                    .foregroundStyle(CyberTheme.muted)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CyberTheme.panelRaised))
                }

                CyberSettingsSection(title: "Capture source") {
                    CyberSegmentedControl(
                        label: "Source",
                        selection: captureSourceBinding,
                        choices: CaptureSourceMode.allCases.map { CyberChoice(value: $0, label: $0.displayName) },
                        isEnabled: !isLocked
                    )

                    CyberMenuPicker(
                        label: "Display",
                        selection: selectedDisplayBinding,
                        choices: [CyberChoice<UInt32?>(value: nil, label: "Auto")] + displayOptions.map {
                            CyberChoice<UInt32?>(value: Optional($0.displayID), label: "\($0.name) · \($0.detail)")
                        },
                        isEnabled: !isLocked && settings.captureSourceMode == .selectedDisplay
                    )

                    Button("Refresh displays", action: refreshCaptureDevices)
                        .buttonStyle(CyberButtonStyle(tone: .secondary, isEnabled: !isLocked))
                        .disabled(isLocked)
                }

                CyberSettingsSection(title: "Quality") {
                    CyberMenuPicker(
                        label: "Capture profile",
                        selection: selectedPresetBinding,
                        choices: CapturePreset.all.map { CyberChoice(value: $0.id, label: $0.menuLabel) },
                        isEnabled: !isLocked
                    )

                    CyberSegmentedControl(
                        label: "Replay duration",
                        selection: replayDurationBinding,
                        choices: [
                            CyberChoice(value: 30, label: "30s"),
                            CyberChoice(value: 60, label: "60s"),
                            CyberChoice(value: 120, label: "2m"),
                            CyberChoice(value: 300, label: "5m")
                        ],
                        isEnabled: !isLocked
                    )

                    if settings.selectedPresetID == CapturePreset.custom.id {
                        CyberSegmentedControl(
                            label: "Codec",
                            selection: Binding(get: { settings.customPreset.codec ?? .hevc }, set: { codec in
                                var custom = settings.customPreset
                                custom.codec = codec
                                setCustomPreset(custom)
                            }),
                            choices: [CyberChoice(value: CapturePreset.Codec.hevc, label: "HEVC · efficient"), CyberChoice(value: .h264, label: "H.264 · compatible")],
                            isEnabled: !isLocked
                        )
                        CyberSegmentedControl(
                            label: "Resolution cap",
                            selection: customHeightBinding,
                            choices: [
                                CyberChoice(value: 720, label: "720p"),
                                CyberChoice(value: 1080, label: "1080p"),
                                CyberChoice(value: 1440, label: "1440p")
                            ],
                            isEnabled: !isLocked
                        )

                        CyberSegmentedControl(
                            label: "Frame rate cap",
                            selection: customFrameRateBinding,
                            choices: ([30, 60] + (settings.customPreset.maximumHeight <= 1080 ? [120] : [])).map {
                                CyberChoice(value: $0, label: "\($0) fps")
                            },
                            isEnabled: !isLocked
                        )

                        CyberStepper(
                            label: "Bitrate",
                            value: customBitrateBinding,
                            range: 5...36,
                            suffix: "Mbps",
                            isEnabled: !isLocked
                        )
                    }

                    CyberInfoRow(label: "Current quality", value: selectedPreset.displayName)
                    Text("Each 1080p profile sets a suggested replay duration. Adjust it above without changing video quality. Microphone and reaction settings stay as configured.")
                        .font(CapType.caption)
                        .foregroundStyle(CyberTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    CyberInfoRow(label: "Resolution cap", value: "\(selectedPreset.maximumHeight)p")
                    CyberInfoRow(label: "Frame rate cap", value: "\(selectedPreset.maximumFramesPerSecond) fps")
                    CyberInfoRow(label: "Bitrate", value: selectedPreset.bitrateDescription)
                    CyberInfoRow(label: "Storage estimate", value: selectedPreset.storageEstimateDescription)
                }

                CyberSettingsSection(title: "Audio") {
                    CyberToggle(label: "System Audio", isOn: recordsSystemAudioBinding, isEnabled: !isLocked)

                    CyberToggle(label: "Microphone", isOn: recordsMicrophoneBinding, isEnabled: !isLocked)

                    CyberMenuPicker(
                        label: "Microphone device",
                        selection: microphoneDeviceBinding,
                        choices: [CyberChoice(value: "", label: "System Default")] + microphoneOptions.map {
                            CyberChoice(value: $0.id, label: $0.name)
                        },
                        isEnabled: !isLocked && settings.recordsMicrophone
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text("System mix \(Self.percent(settings.systemAudioMix))")
                            .font(CapType.label)
                            .monospacedDigit()
                            .foregroundStyle(CyberTheme.muted)
                        CyberSlider(value: systemAudioMixBinding, range: 0...1.5, isEnabled: !isLocked && settings.recordsSystemAudio)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Mic mix \(Self.percent(settings.microphoneMix))")
                            .font(CapType.label)
                            .monospacedDigit()
                            .foregroundStyle(CyberTheme.muted)
                        CyberSlider(value: microphoneMixBinding, range: 0...1.5, isEnabled: !isLocked && settings.recordsMicrophone)
                    }

                    Divider().overlay(CyberTheme.text.opacity(0.07))
                    HStack {
                        Text("Isolated app tracks")
                            .font(CapType.label)
                            .foregroundStyle(CyberTheme.muted)
                        Spacer()
                        Menu("Add running app") {
                            ForEach(availableAudioApplications) { source in
                                Button(source.displayName) { addIsolatedAudioSource(source) }
                            }
                            if availableAudioApplications.isEmpty {
                                Text(settings.isolatedAudioSources.count >= 4 ? "Four app tracks selected" : "No new running apps")
                            }
                        }
                        .disabled(isLocked || !settings.recordsSystemAudio || settings.isolatedAudioSources.count >= 4)
                    }

                    if settings.isolatedAudioSources.isEmpty {
                        Text("Add running apps to record each one on its own track. With none selected, Capturely records the normal system mix.")
                            .font(CapType.caption)
                            .foregroundStyle(CyberTheme.muted)
                    } else {
                        ForEach(settings.isolatedAudioSources) { source in
                            HStack(spacing: 10) {
                                Image(systemName: "waveform")
                                    .foregroundStyle(CyberTheme.muted)
                                Text(source.displayName)
                                    .font(CapType.body)
                                    .foregroundStyle(CyberTheme.text)
                                Spacer()
                                Button {
                                    removeIsolatedAudioSource(source)
                                } label: {
                                    Image(systemName: "minus.circle")
                                }
                                .buttonStyle(.plain)
                                .disabled(isLocked)
                                .accessibilityLabel("Remove \(source.displayName) audio track")
                            }
                        }
                        Text("Only these apps are captured from system audio. The microphone remains a separate track.")
                            .font(CapType.caption)
                            .foregroundStyle(CyberTheme.muted)
                    }

                    CyberInfoRow(label: "Microphone permission", value: permissionSummary.microphoneGranted ? "Granted" : "Not granted")
                }

                CyberSettingsSection(title: "Hotkey") {
                    CyberSegmentedControl(
                        label: "Save clip",
                        selection: hotkeyBinding,
                        choices: SaveClipHotkey.choices.map { CyberChoice(value: $0, label: $0.compactDisplayValue) },
                        isEnabled: !isLocked
                    )

                    CyberInfoRow(label: "Menu display", value: settings.saveClipHotkey.compactDisplayValue)
                }

                CyberSettingsSection(title: "Save location") {
                    CyberInfoRow(label: "Clip folder", value: settings.clipLibraryURL?.path(percentEncoded: false) ?? "~/Movies/Capturely/Clips")
                    HStack {
                        Button("Choose folder...", action: chooseClipLibrary)
                            .buttonStyle(CyberButtonStyle(tone: .secondary, isEnabled: !isLocked))
                        Button("Use default", action: resetClipLibrary)
                            .buttonStyle(CyberButtonStyle(tone: .ghost, isEnabled: !isLocked))
                    }
                    .disabled(isLocked)
                }

                CyberSettingsSection(title: "Games") {
                    HStack {
                        Button("Add running app", action: addRunningApp)
                            .buttonStyle(CyberButtonStyle(tone: .secondary, isEnabled: !isLocked))
                        Button("Choose app...", action: chooseApp)
                            .buttonStyle(CyberButtonStyle(tone: .secondary, isEnabled: !isLocked))
                        Button("Scan applications", action: scanApplications)
                            .buttonStyle(CyberButtonStyle(tone: .ghost, isEnabled: !isLocked))
                    }
                    .disabled(isLocked)

                    if let message {
                        Text(message)
                            .font(CapType.caption)
                            .foregroundStyle(CyberTheme.muted)
                    }

                    if games.isEmpty {
                        Text("No games added")
                            .font(CapType.caption)
                            .foregroundStyle(CyberTheme.muted)
                    } else {
                        ForEach(games) { game in
                            GameSettingsRow(game: game, trailingSystemImage: "minus.circle", action: { removeGame(game) })
                                .disabled(isLocked)
                        }
                    }
                }

                if !scannedApplications.isEmpty {
                    CyberSettingsSection(title: "Scan results") {
                        ForEach(scannedApplications.prefix(20)) { game in
                            GameSettingsRow(game: game, trailingSystemImage: "plus.circle", action: { addScannedApplication(game) })
                                .disabled(isLocked)
                        }
                    }
                }

                CyberSettingsSection(title: "Permissions") {
                    PermissionActionRow(
                        label: "Screen & System Audio",
                        value: permissionSummary.screenCaptureStatus,
                        actionTitle: permissionSummary.screenCaptureActionTitle,
                        systemImage: permissionSummary.screenCaptureGranted ? "checkmark.shield" : "lock.shield",
                        isEnabled: !isLocked && !permissionSummary.screenCaptureGranted,
                        action: requestScreenCapturePermission
                    )
                    CyberInfoRow(label: "Microphone", value: settings.recordsMicrophone ? "Enabled" : "Optional")
                    CyberInfoRow(label: "Notifications", value: "Used for recording and saved-clip alerts")
                    CyberInfoRow(label: "Save clip hotkey", value: settings.saveClipHotkey.displayValue)
                }
            }
            .padding(24)
        }
        .tint(CyberTheme.red)
    }

    private var selectedPreset: CapturePreset {
        CapturePreset.preset(id: settings.selectedPresetID, settings: settings)
    }

    var selectedPresetBinding: Binding<CapturePreset.ID> {
        Binding(
            get: { settings.selectedPresetID },
            set: { setSelectedPreset($0) }
        )
    }

    var replayDurationBinding: Binding<Int> {
        Binding(
            get: { settings.replayDurationSeconds },
            set: { setReplayDuration($0) }
        )
    }

    var captureSourceBinding: Binding<CaptureSourceMode> {
        Binding(
            get: { settings.captureSourceMode },
            set: { setCaptureSourceMode($0) }
        )
    }

    var selectedDisplayBinding: Binding<UInt32?> {
        Binding(
            get: { settings.selectedDisplayID },
            set: { setSelectedDisplayID($0) }
        )
    }

    var recordsSystemAudioBinding: Binding<Bool> {
        Binding(
            get: { settings.recordsSystemAudio },
            set: { setRecordsSystemAudio($0) }
        )
    }

    var recordsMicrophoneBinding: Binding<Bool> {
        Binding(
            get: { settings.recordsMicrophone },
            set: { setRecordsMicrophone($0) }
        )
    }

    var microphoneDeviceBinding: Binding<String> {
        Binding(
            get: { settings.microphoneDeviceID ?? "" },
            set: { setMicrophoneDeviceID($0.isEmpty ? nil : $0) }
        )
    }

    var hotkeyBinding: Binding<SaveClipHotkey> {
        Binding(
            get: { settings.saveClipHotkey },
            set: { setSaveClipHotkey($0) }
        )
    }

    var customHeightBinding: Binding<Int> {
        Binding(
            get: { settings.customPreset.maximumHeight },
            set: { value in
                var customPreset = settings.customPreset
                customPreset.maximumHeight = value
                setCustomPreset(customPreset)
            }
        )
    }

    var customFrameRateBinding: Binding<Int> {
        Binding(
            get: { settings.customPreset.maximumFramesPerSecond },
            set: { value in
                var customPreset = settings.customPreset
                customPreset.maximumFramesPerSecond = value
                setCustomPreset(customPreset)
            }
        )
    }

    var customBitrateBinding: Binding<Int> {
        Binding(
            get: { settings.customPreset.videoBitrateMbps },
            set: { value in
                var customPreset = settings.customPreset
                customPreset.videoBitrateMbps = value
                setCustomPreset(customPreset)
            }
        )
    }

    var systemAudioMixBinding: Binding<Double> {
        Binding(
            get: { settings.systemAudioMix },
            set: { setSystemAudioMix($0) }
        )
    }

    var microphoneMixBinding: Binding<Double> {
        Binding(
            get: { settings.microphoneMix },
            set: { setMicrophoneMix($0) }
        )
    }

    private var availableAudioApplications: [AudioSourceDescriptor] {
        let selected = Set(settings.isolatedAudioSources.map(\.id))
        return runningAudioApplications.filter { !selected.contains($0.id) }
    }

    private static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }
}

/// A setting with its switch on the right, its explanation underneath, and optional controls that belong to it.
struct SettingSwitchRow<Extra: View>: View {
    var title: String
    var detail: String
    @Binding var isOn: Bool
    var extra: Extra

    init(title: String, detail: String, isOn: Binding<Bool>, @ViewBuilder extra: () -> Extra = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self._isOn = isOn
        self.extra = extra()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CyberToggle(label: title, isOn: $isOn)
            Text(detail)
                .font(CapType.caption)
                .foregroundStyle(CyberTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.trailing, 56)
            extra.padding(.top, 4)
        }
    }
}

struct SettingDivider: View {
    var body: some View {
        Rectangle().fill(CyberTheme.text.opacity(0.07)).frame(height: 1)
    }
}

/// A quiet grouped panel: one rounded surface per topic, sentence-case heading, rows inside.
struct CyberSettingsSection<Content: View>: View {
    var title: String
    var content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CyberSectionTitle(title: title)
            content
        }
        .font(CapType.body)
        .foregroundStyle(CyberTheme.text)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, ThemePreferences.shared.isWorkshop ? 8 : 0)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(CyberTheme.panel)
                .overlay(alignment: .top) { WorkshopSnowCap() }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(CyberTheme.text.opacity(0.07), lineWidth: 1)
                )
        )
    }
}

struct CyberInfoRow: View {
    var label: String
    var value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(CapType.body)
                .foregroundStyle(CyberTheme.text)
            Spacer(minLength: 0)
            Text(value)
                .font(CapType.body)
                .foregroundStyle(CyberTheme.muted)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

struct PermissionActionRow: View {
    var label: String
    var value: String
    var actionTitle: String
    var systemImage: String
    var isEnabled: Bool
    var action: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(label)
                .font(CapType.body)
                .foregroundStyle(CyberTheme.text)
            Spacer(minLength: 0)
            Text(value)
                .font(CapType.body)
                .foregroundStyle(CyberTheme.muted)
                .lineLimit(1)
                .truncationMode(.middle)
            Button(action: action) {
                Label(actionTitle, systemImage: systemImage)
                    .labelStyle(.iconOnly)
                    .frame(width: 18, height: 16)
            }
            .buttonStyle(CyberButtonStyle(tone: .ghost, isEnabled: isEnabled))
            .disabled(!isEnabled)
            .accessibilityLabel(actionTitle)
            .help(actionTitle)
        }
    }
}

struct CyberChoice<Value: Hashable>: Identifiable {
    var value: Value
    var label: String

    var id: Value { value }
}

struct CyberSegmentedControl<Value: Hashable>: View {
    var label: String
    @Binding var selection: Value
    var choices: [CyberChoice<Value>]
    var isEnabled: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CyberControlLabel(label)
            HStack(spacing: 4) {
                ForEach(choices) { choice in
                    Button {
                        guard isEnabled else { return }
                        selection = choice.value
                    } label: {
                        Text(choice.label)
                            .font(CapType.label)
                            .foregroundStyle(selection == choice.value ? CyberTheme.onAccent : CyberTheme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .frame(maxWidth: .infinity)
                            .frame(height: 26)
                            .background(Capsule().fill(selection == choice.value ? CyberTheme.red : .clear))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .opacity(isEnabled ? 1 : 0.42)
                    .disabled(!isEnabled)
                    .accessibilityAddTraits(selection == choice.value ? .isSelected : [])
                }
            }
            .padding(3)
            .background(Capsule().fill(CyberTheme.void))
        }
    }
}

struct CyberMenuPicker<Value: Hashable>: View {
    var label: String
    @Binding var selection: Value
    var choices: [CyberChoice<Value>]
    var isEnabled: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CyberControlLabel(label)
            Menu {
                ForEach(choices) { choice in
                    Button(choice.label) {
                        selection = choice.value
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(selectedLabel)
                        .font(CapType.body)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(CapType.rounded(11, .semibold))
                }
                .foregroundStyle(isEnabled ? CyberTheme.text : CyberTheme.dim)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Capsule().fill(CyberTheme.void))
            }
            .menuStyle(.borderlessButton)
            .disabled(!isEnabled)
        }
    }

    private var selectedLabel: String {
        choices.first { $0.value == selection }?.label ?? "None"
    }
}

struct CyberToggle: View {
    var label: String
    @Binding var isOn: Bool
    var isEnabled: Bool = true

    var body: some View {
        Button {
            guard isEnabled else { return }
            isOn.toggle()
        } label: {
            HStack(spacing: 10) {
                Text(label)
                    .font(CapType.body)
                    .foregroundStyle(isEnabled ? CyberTheme.text : CyberTheme.dim)
                Spacer()
                Capsule()
                    .fill(isOn ? CyberTheme.red : CyberTheme.text.opacity(0.14))
                    .frame(width: 38, height: 22)
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Circle()
                            .fill(isOn ? CyberTheme.onAccent : CyberTheme.muted)
                            .frame(width: 16, height: 16)
                            .padding(3)
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.42)
        .disabled(!isEnabled)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

struct CyberSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var isEnabled: Bool = true

    var body: some View {
        Slider(value: $value, in: range)
            .tint(CyberTheme.red)
            .disabled(!isEnabled)
            .accessibilityLabel("Audio gain")
            .accessibilityValue("\(Int(value * 100)) percent")
    }
}

struct CyberStepper: View {
    var label: String
    @Binding var value: Int
    var range: ClosedRange<Int>
    var suffix: String
    var isEnabled: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CyberControlLabel(label)
            HStack(spacing: 8) {
                Button {
                    guard isEnabled else { return }
                    value = max(range.lowerBound, value - 1)
                } label: {
                    Image(systemName: "minus")
                }
                .buttonStyle(CyberButtonStyle(tone: .ghost, isEnabled: isEnabled && value > range.lowerBound))
                .disabled(!isEnabled || value <= range.lowerBound)

                Text("\(value) \(suffix)")
                    .font(CapType.label.monospacedDigit())
                    .foregroundStyle(CyberTheme.text)
                    .frame(width: 92, height: 30)
                    .background(Capsule().fill(CyberTheme.void))

                Button {
                    guard isEnabled else { return }
                    value = min(range.upperBound, value + 1)
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(CyberButtonStyle(tone: .secondary, isEnabled: isEnabled && value < range.upperBound))
                .disabled(!isEnabled || value >= range.upperBound)
            }
        }
    }
}

struct CyberControlLabel: View {
    var text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(CapType.label)
            .foregroundStyle(CyberTheme.muted)
    }
}

struct GameSettingsRow: View {
    var game: Game
    var trailingSystemImage: String
    var action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "app")
                .font(CapType.body)
                .foregroundStyle(CyberTheme.red)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(game.displayName)
                    .font(CapType.rounded(13, .semibold))
                    .foregroundStyle(CyberTheme.text)
                Text(game.bundleIdentifier ?? game.executableURL?.path(percentEncoded: false) ?? "No identifier")
                    .font(CapType.caption)
                    .foregroundStyle(CyberTheme.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Button(action: action) {
                Image(systemName: trailingSystemImage)
            }
            .buttonStyle(CyberButtonStyle(tone: .ghost))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CyberTheme.void))
    }
}

/// Palettes as little window previews instead of a menu: background, a panel or two, and the accent key.
private struct PalettePicker: View {
    private static let palettes: [(tag: String, name: String, void: Int, panel: Int, accent: Int)] = [
        ("daylight", "Daylight", 0xF1F2F8, 0xFFFFFF, 0xD6334A),
        ("harbor", "Harbor", 0x0F2236, 0x17304A, 0xFF6B9A),
        ("neon", "Neon", 0x16172A, 0x20223A, 0x2EE6C9),
        ("graphite", "Graphite", 0x1C1F33, 0x262A42, 0xFFC83D),
        ("cyberpunk", "Cyberpunk", 0x090B13, 0x121622, 0xF5FF32),
        ("workshop", "Christmas", 0x0E2A1E, 0x15382A, 0xE23A3F),
    ]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
            ForEach(Self.palettes, id: \.tag) { palette in
                let isSelected = ThemePreferences.shared.palette == palette.tag
                Button {
                    ThemePreferences.shared.selectPalette(palette.tag)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 5) {
                            Capsule().fill(CyberTheme.color(hex: palette.accent)).frame(width: 30, height: 9)
                            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(CyberTheme.color(hex: palette.panel)).frame(height: 13)
                            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(CyberTheme.color(hex: palette.panel)).frame(width: 38, height: 13)
                        }
                        .padding(8)
                        .padding(.top, palette.tag == "workshop" ? 8 : 0)
                        .frame(maxWidth: .infinity, minHeight: 66, maxHeight: 66, alignment: .topLeading)
                        .background(CyberTheme.color(hex: palette.void))
                        .overlay(alignment: .top) { if palette.tag == "workshop" { KnitBand().frame(height: 12) } }
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        Text(palette.name)
                            .font(CapType.label)
                            .foregroundStyle(isSelected ? CyberTheme.text : CyberTheme.muted)
                            .lineLimit(1)
                    }
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(isSelected ? CyberTheme.red : CyberTheme.text.opacity(0.08), lineWidth: isSelected ? 2 : 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(palette.name) palette")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}
