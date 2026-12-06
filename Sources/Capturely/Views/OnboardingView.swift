import SwiftUI

struct OnboardingReadiness: Equatable {
    enum PrimaryAction: Equatable {
        case requestScreenRecording
        case requestMicrophone
        case enterCapturely
    }

    enum ItemStatus: String, Equatable {
        case required = "REQUIRED"
        case ready = "READY"
        case optional = "OPTIONAL"
        case later = "LATER"
        case armed = "ARMED"
    }

    var primaryAction: PrimaryAction
    var screenRecordingStatus: ItemStatus
    var microphoneStatus: ItemStatus
    var notificationsStatus: ItemStatus

    var primaryTitle: String {
        switch primaryAction {
        case .requestScreenRecording:
            return "Request Access"
        case .requestMicrophone:
            return "Request Microphone"
        case .enterCapturely:
            return "Enter Capturely"
        }
    }

    var canEnterCapturely: Bool {
        primaryAction == .enterCapturely
    }

    static func evaluate(settings: AppSettings, permissionSummary: PermissionSummary) -> OnboardingReadiness {
        let screenStatus: ItemStatus = permissionSummary.screenCaptureGranted ? .ready : .required
        let microphoneStatus: ItemStatus
        if settings.recordsMicrophone {
            microphoneStatus = permissionSummary.microphoneGranted ? .ready : .required
        } else {
            microphoneStatus = .optional
        }

        let primaryAction: PrimaryAction
        if !permissionSummary.screenCaptureGranted {
            primaryAction = .requestScreenRecording
        } else if settings.recordsMicrophone && !permissionSummary.microphoneGranted {
            primaryAction = .requestMicrophone
        } else {
            primaryAction = .enterCapturely
        }

        return OnboardingReadiness(
            primaryAction: primaryAction,
            screenRecordingStatus: screenStatus,
            microphoneStatus: microphoneStatus,
            notificationsStatus: permissionSummary.notificationsGranted ? .ready : .optional
        )
    }

    static func bufferLabel(settings: AppSettings) -> String {
        switch settings.replayDurationSeconds {
        case 30:
            return "30s buffer"
        case 60:
            return "60s buffer"
        case 120:
            return "2m buffer"
        case 300:
            return "5m buffer"
        default:
            return "\(settings.replayDurationSeconds)s buffer"
        }
    }

    static func hotkeyLabel(settings: AppSettings) -> String {
        settings.saveClipHotkey.displayValue
    }

    static func saveLocationLabel(settings: AppSettings) -> String {
        settings.clipLibraryURL?.path(percentEncoded: false) ?? "~/Movies/Capturely/Clips"
    }
}

enum OnboardingPage: String, CaseIterable, Identifiable {
    case welcome = "Welcome"
    case access = "Access"
    case replay = "Replay"
    case ready = "Ready"

    var id: String { rawValue }

    /// Position in the guided sequence. Tests pin this value; the UI shows studs instead.
    var number: String {
        switch self {
        case .welcome:
            return "01"
        case .access:
            return "02"
        case .replay:
            return "03"
        case .ready:
            return "04"
        }
    }

    var title: String {
        rawValue
    }

    var headline: String {
        switch self {
        case .welcome:
            return "Capture every play."
        case .access:
            return "Grant access."
        case .replay:
            return "Set your replay."
        case .ready:
            return "Ready to record."
        }
    }

    var subtitle: String {
        switch self {
        case .welcome:
            return "Instant replay for your best moments."
        case .access:
            return "Just the essentials."
        case .replay:
            return "Choose how clips are saved."
        case .ready:
            return "Replay engine armed."
        }
    }
}

enum OnboardingReplayGroup: String, CaseIterable, Identifiable, Hashable {
    case length = "Length"
    case quality = "Quality"
    case hotkey = "Hotkey"
    case storage = "Storage"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .length:
            return "timer"
        case .quality:
            return "slider.horizontal.3"
        case .hotkey:
            return "keyboard"
        case .storage:
            return "folder"
        }
    }

    var detail: String {
        switch self {
        case .length:
            return "How far back the replay buffer reaches."
        case .quality:
            return "Balance sharpness, storage, and capture overhead."
        case .hotkey:
            return "The shortcut that saves the current replay."
        case .storage:
            return "Where clips land after they are saved."
        }
    }
}

struct OnboardingView: View {
    var settings: AppSettings = .defaults
    var permissionSummary: PermissionSummary = PermissionSummary(microphoneGranted: false, screenCaptureStatus: "Not checked")
    var completeOnboarding: () -> Void = {}
    var openSettings: () -> Void = {}
    var requestScreenCapturePermission: () -> Void = {}
    var requestMicrophonePermission: () -> Void = {}
    var requestNotificationsPermission: () -> Void = {}
    var setReplayDuration: (Int) -> Void = { _ in }
    var setSaveClipHotkey: (SaveClipHotkey) -> Void = { _ in }
    var setSelectedPreset: (CapturePreset.ID) -> Void = { _ in }
    var chooseClipLibrary: () -> Void = {}
    var resetClipLibrary: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOnline = false
    @State private var selectedPage: OnboardingPage = .welcome
    @State private var selectedReplayGroup: OnboardingReplayGroup = .length

    init(
        settings: AppSettings = .defaults,
        permissionSummary: PermissionSummary = PermissionSummary(microphoneGranted: false, screenCaptureStatus: "Not checked"),
        completeOnboarding: @escaping () -> Void = {},
        openSettings: @escaping () -> Void = {},
        requestScreenCapturePermission: @escaping () -> Void = {},
        requestMicrophonePermission: @escaping () -> Void = {},
        requestNotificationsPermission: @escaping () -> Void = {},
        setReplayDuration: @escaping (Int) -> Void = { _ in },
        setSaveClipHotkey: @escaping (SaveClipHotkey) -> Void = { _ in },
        setSelectedPreset: @escaping (CapturePreset.ID) -> Void = { _ in },
        chooseClipLibrary: @escaping () -> Void = {},
        resetClipLibrary: @escaping () -> Void = {},
        initialPage: OnboardingPage = .welcome,
        initialReplayGroup: OnboardingReplayGroup = .length
    ) {
        self.settings = settings
        self.permissionSummary = permissionSummary
        self.completeOnboarding = completeOnboarding
        self.openSettings = openSettings
        self.requestScreenCapturePermission = requestScreenCapturePermission
        self.requestMicrophonePermission = requestMicrophonePermission
        self.requestNotificationsPermission = requestNotificationsPermission
        self.setReplayDuration = setReplayDuration
        self.setSaveClipHotkey = setSaveClipHotkey
        self.setSelectedPreset = setSelectedPreset
        self.chooseClipLibrary = chooseClipLibrary
        self.resetClipLibrary = resetClipLibrary
        _selectedPage = State(initialValue: initialPage)
        _selectedReplayGroup = State(initialValue: initialReplayGroup)
    }

    var readiness: OnboardingReadiness {
        OnboardingReadiness.evaluate(settings: settings, permissionSummary: permissionSummary)
    }

    func performPrimaryAction() {
        switch readiness.primaryAction {
        case .requestScreenRecording:
            requestScreenCapturePermission()
        case .requestMicrophone:
            requestMicrophonePermission()
        case .enterCapturely:
            completeOnboarding()
        }
    }

    func performPagePrimaryAction() {
        switch selectedPage {
        case .welcome, .replay:
            advancePage()
        case .access:
            switch readiness.primaryAction {
            case .requestScreenRecording, .requestMicrophone:
                performPrimaryAction()
            case .enterCapturely:
                advancePage()
            }
        case .ready:
            completeOnboarding()
        }
    }

    func advancePage() {
        guard let index = Self.pageIndex(selectedPage), index < OnboardingPage.allCases.count - 1 else { return }
        setPage(OnboardingPage.allCases[index + 1])
    }

    func retreatPage() {
        guard let index = Self.pageIndex(selectedPage), index > 0 else { return }
        setPage(OnboardingPage.allCases[index - 1])
    }

    private static func pageIndex(_ page: OnboardingPage) -> Int? {
        OnboardingPage.allCases.firstIndex(of: page)
    }

    private func setPage(_ page: OnboardingPage) {
        if reduceMotion {
            selectedPage = page
        } else {
            withAnimation(.smooth(duration: 0.24, extraBounce: 0)) {
                selectedPage = page
            }
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompact = proxy.size.width < 720
            VStack(alignment: .leading, spacing: 16) {
                OnboardingStepRail(selectedPage: selectedPage, selectPage: setPage)
                    .onboardingReveal(isOnline: isOnline, index: 0, reduceMotion: reduceMotion)

                contentLayout(isCompact: isCompact)
                    .padding(.vertical, 2)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .onboardingReveal(isOnline: isOnline, index: 1, reduceMotion: reduceMotion)

                Spacer(minLength: 0)

                OnboardingCommandRail(
                    selectedPage: selectedPage,
                    primaryTitle: commandRailPrimaryTitle,
                    primaryAction: performPagePrimaryAction,
                    back: retreatPage
                )
                .onboardingReveal(isOnline: isOnline, index: 2, reduceMotion: reduceMotion)
            }
            .padding(.horizontal, 20)
            .padding(.top, 34)
            .padding(.bottom, 12)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .background(CyberTheme.void)
        .onAppear {
            guard !isOnline else { return }
            if reduceMotion {
                isOnline = true
            } else {
                withAnimation(.smooth(duration: 0.52, extraBounce: 0)) {
                    isOnline = true
                }
            }
        }
    }
}

private extension OnboardingView {
    @ViewBuilder
    func contentLayout(isCompact: Bool) -> some View {
        if isCompact {
            VStack(alignment: .leading, spacing: 14) {
                leftPane
                clipPreview
            }
        } else {
            HStack(alignment: .top, spacing: 24) {
                leftPane
                    .frame(minWidth: 320, idealWidth: leftPaneIdealWidth, maxWidth: leftPaneMaxWidth, alignment: .topLeading)
                clipPreview
                    .frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }

    var leftPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(selectedPage.headline)
                    .font(CapType.display)
                    .foregroundStyle(CyberTheme.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.70)
                    .fixedSize(horizontal: false, vertical: true)

                Text(selectedPage.subtitle)
                    .font(CapType.body)
                    .foregroundStyle(CyberTheme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            pageControls
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    func welcomePoint(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(CapType.headline)
                .foregroundStyle(CyberTheme.red)
                .frame(width: 34, height: 34)
                .background(CyberTheme.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(CapType.headline).foregroundStyle(CyberTheme.text)
                Text(detail).font(CapType.caption).foregroundStyle(CyberTheme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    var leftPaneIdealWidth: CGFloat {
        selectedPage == .replay ? 430 : 360
    }

    var leftPaneMaxWidth: CGFloat {
        selectedPage == .replay ? 470 : 400
    }

    @ViewBuilder
    var pageControls: some View {
        switch selectedPage {
        case .welcome:
            VStack(alignment: .leading, spacing: 14) {
                welcomePoint("arrow.counterclockwise.circle", "Always rolling", "The last \(settings.replayDurationSeconds)s of play stays ready to keep.")
                welcomePoint("keyboard", "One key from your game", "Press \(settings.saveClipHotkey.compactDisplayValue) mid-match. No alt-tab.")
                welcomePoint("scissors", "Cut & Mix", "Trim, fade and balance game and mic audio before you share.")
            }
            .padding(.top, 10)
        case .access:
            VStack(alignment: .leading, spacing: 8) {
                OnboardingAccessRow(
                    title: "Screen Recording",
                    detail: "Lets Capturely record your game window.",
                    status: readiness.screenRecordingStatus,
                    systemImage: "display",
                    actionTitle: permissionSummary.screenCaptureGranted ? nil : "Request",
                    action: requestScreenCapturePermission
                )
                .accessibilityIdentifier("onboarding.access.screen-recording")
                OnboardingAccessRow(
                    title: "System Audio",
                    detail: "Saves game sound with each clip.",
                    status: settings.recordsSystemAudio ? .ready : .optional,
                    systemImage: "speaker.wave.2",
                    actionTitle: nil,
                    action: {}
                )
                .accessibilityIdentifier("onboarding.access.system-audio")
                OnboardingAccessRow(
                    title: "Microphone",
                    detail: "Adds your voice to saved clips.",
                    status: readiness.microphoneStatus,
                    systemImage: "mic",
                    actionTitle: permissionSummary.microphoneGranted ? nil : permissionSummary.microphoneActionTitle,
                    action: requestMicrophonePermission
                )
                .accessibilityIdentifier("onboarding.access.microphone")
                OnboardingAccessRow(
                    title: "Notifications",
                    detail: "Tells you when a clip is saved.",
                    status: readiness.notificationsStatus,
                    systemImage: "bell",
                    actionTitle: permissionSummary.notificationsGranted ? nil : permissionSummary.notificationsActionTitle,
                    action: requestNotificationsPermission
                )
                .accessibilityIdentifier("onboarding.access.notifications")
            }
        case .replay:
            VStack(alignment: .leading, spacing: 10) {
                OnboardingReplayGroupPicker(
                    selectedGroup: selectedReplayGroup,
                    selectGroup: setReplayGroup
                )
                OnboardingReplayGroupDetail(
                    group: selectedReplayGroup,
                    value: replayGroupValue(selectedReplayGroup),
                    controls: replayGroupControls(selectedReplayGroup)
                )
            }
        case .ready:
            VStack(alignment: .leading, spacing: 10) {
                OnboardingHeroButton(
                    title: "Start Capturing",
                    tone: .primary,
                    accessibilityIdentifier: "onboarding.ready.start-capturing",
                    action: completeOnboarding
                )
                OnboardingAccessRow(
                    title: "Replay Engine",
                    detail: "Keeps the replay buffer running.",
                    status: .armed,
                    systemImage: "record.circle",
                    actionTitle: nil,
                    action: {}
                )
                OnboardingAccessRow(
                    title: "Storage",
                    detail: "Clips are saved to your chosen folder.",
                    status: .ready,
                    systemImage: "externaldrive",
                    actionTitle: nil,
                    action: {}
                )
            }
        }
    }

    var clipPreview: some View {
        OnboardingClipPreviewStack(page: selectedPage)
    }

    var currentPreset: CapturePreset {
        CapturePreset.preset(id: settings.selectedPresetID, settings: settings)
    }

    func setReplayGroup(_ group: OnboardingReplayGroup) {
        if reduceMotion {
            selectedReplayGroup = group
        } else {
            withAnimation(.smooth(duration: 0.18, extraBounce: 0)) {
                selectedReplayGroup = group
            }
        }
    }

    func replayGroupValue(_ group: OnboardingReplayGroup) -> String {
        switch group {
        case .length:
            return OnboardingReadiness.bufferLabel(settings: settings)
        case .quality:
            return currentPreset.displayName
        case .hotkey:
            return settings.saveClipHotkey.compactDisplayValue
        case .storage:
            return OnboardingReadiness.saveLocationLabel(settings: settings)
        }
    }

    func replayGroupControls(_ group: OnboardingReplayGroup) -> AnyView {
        switch group {
        case .length:
            return AnyView(replayDurationControls)
        case .quality:
            return AnyView(qualityControls)
        case .hotkey:
            return AnyView(hotkeyControls)
        case .storage:
            return AnyView(saveLocationControls)
        }
    }

    var replayDurationControls: some View {
        OnboardingSegmentedControl(
            options: [30, 60, 120, 300].map { seconds in
                OnboardingSegmentedOption(id: "\(seconds)", title: durationChoiceLabel(seconds), value: seconds)
            },
            selection: settings.replayDurationSeconds,
            select: setReplayDuration
        )
        .frame(maxWidth: 250, alignment: .leading)
        .accessibilityLabel("Clip length")
        .accessibilityIdentifier("onboarding.replay.length.segmented")
    }

    var qualityControls: some View {
        OnboardingSegmentedControl(
            options: [CapturePreset.storageSaver, .balanced, .editing].map { preset in
                OnboardingSegmentedOption(id: preset.id, title: qualityChoiceLabel(preset), value: preset.id)
            },
            selection: settings.selectedPresetID,
            select: setSelectedPreset
        )
        .frame(maxWidth: 300, alignment: .leading)
        .accessibilityLabel("Quality")
        .accessibilityIdentifier("onboarding.replay.quality.segmented")
    }

    var hotkeyControls: some View {
        OnboardingSegmentedControl(
            options: SaveClipHotkey.choices.prefix(3).map { choice in
                OnboardingSegmentedOption(id: hotkeyIdentifier(choice), title: choice.compactDisplayValue, value: choice)
            },
            selection: settings.saveClipHotkey,
            select: setSaveClipHotkey
        )
        .frame(maxWidth: 250, alignment: .leading)
        .accessibilityLabel("Hotkey")
        .accessibilityIdentifier("onboarding.replay.hotkey.segmented")
    }

    var saveLocationControls: some View {
        HStack(spacing: 8) {
            Button("Pick folder", action: chooseClipLibrary)
                .buttonStyle(CyberButtonStyle(tone: .secondary))
                .accessibilityLabel("Pick save location")
                .accessibilityIdentifier("onboarding.replay.storage.pick")
                .help("Choose where saved clips are stored")
            Button("Use default", action: resetClipLibrary)
                .buttonStyle(CyberButtonStyle(tone: .ghost))
                .accessibilityLabel("Reset save location")
                .accessibilityIdentifier("onboarding.replay.storage.reset")
                .help("Use the default clip folder")
        }
    }

    func durationChoiceLabel(_ seconds: Int) -> String {
        switch seconds {
        case 30:
            return "30s"
        case 60:
            return "60s"
        case 120:
            return "2m"
        case 300:
            return "5m"
        default:
            return "\(seconds)s"
        }
    }

    func qualityChoiceLabel(_ preset: CapturePreset) -> String {
        switch preset.kind {
        case .storageSaver:
            return "Saver"
        case .balanced:
            return "Balanced"
        case .editing:
            return "Editing"
        case .custom:
            return "Custom"
        }
    }

    func hotkeyIdentifier(_ choice: SaveClipHotkey) -> String {
        ([choice.key] + choice.modifiers.map(\.rawValue)).joined(separator: "-")
    }
}

extension OnboardingView {
    var commandRailPrimaryTitle: String? {
        switch selectedPage {
        case .welcome:
            return "Get Started"
        case .ready:
            return nil
        case .access:
            return readiness.canEnterCapturely ? "Continue" : readiness.primaryTitle
        case .replay:
            return "Continue"
        }
    }
}

struct OnboardingHeroButton: View {
    enum Tone {
        case primary
        case secondary
    }

    var title: String
    var tone: Tone
    var accessibilityIdentifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
        }
        .buttonStyle(CyberButtonStyle(tone: tone == .primary ? .primary : .secondary))
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityIdentifier)
        .help(title)
    }
}

private extension View {
    func onboardingReveal(isOnline: Bool, index: Int, reduceMotion: Bool) -> some View {
        opacity(isOnline ? 1 : 0)
            .offset(y: reduceMotion || isOnline ? 0 : 10)
            .animation(
                reduceMotion ? nil : .smooth(duration: 0.38, extraBounce: 0).delay(Double(index) * 0.07),
                value: isOnline
            )
    }

    /// Flat rounded tile on the panel colour. No outline, no shadow.
    func onboardingTile(cornerRadius: CGFloat = 12) -> some View {
        background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(CyberTheme.panel)
        )
    }
}

struct OnboardingStepRail: View {
    var selectedPage: OnboardingPage
    var selectPage: (OnboardingPage) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(OnboardingPage.allCases) { page in
                Button {
                    selectPage(page)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule()
                            .fill(isReached(page) ? CyberTheme.red : CyberTheme.panelRaised)
                            .frame(height: 6)
                        Text(page.title)
                            .font(CapType.label)
                            .foregroundStyle(isSelected(page) ? CyberTheme.text : CyberTheme.muted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected(page) ? .isSelected : [])
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(page.title)
                .accessibilityIdentifier("onboarding.step.\(page.rawValue.lowercased())")
                .help(page.title)
            }
        }
    }

    private func isSelected(_ page: OnboardingPage) -> Bool {
        selectedPage == page
    }

    /// Filled studs mark the current step and every step already passed.
    private func isReached(_ page: OnboardingPage) -> Bool {
        let current = OnboardingPage.allCases.firstIndex(of: selectedPage) ?? 0
        let index = OnboardingPage.allCases.firstIndex(of: page) ?? 0
        return index <= current
    }
}

struct OnboardingAccessRow: View {
    var title: String
    var detail: String
    var status: OnboardingReadiness.ItemStatus
    var systemImage: String
    var actionTitle: String?
    var action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(CapType.headline)
                .foregroundStyle(CyberTheme.red)
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(CyberTheme.panelRaised)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(CapType.headline)
                    .foregroundStyle(CyberTheme.text)
                    .lineLimit(1)
                Text(detail)
                    .font(CapType.caption)
                    .foregroundStyle(CyberTheme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(CyberButtonStyle(tone: .secondary))
                    .accessibilityLabel("\(actionTitle) \(title)")
                    .accessibilityIdentifier("onboarding.access.\(identifierSlug(title)).action")
                    .help(actionTitle)
            } else {
                OnboardingStatusChip(status: status)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onboardingTile()
    }

    private func identifierSlug(_ value: String) -> String {
        value.lowercased().replacingOccurrences(of: " ", with: "-")
    }
}

struct OnboardingReplayGroupPicker: View {
    var selectedGroup: OnboardingReplayGroup
    var selectGroup: (OnboardingReplayGroup) -> Void

    var body: some View {
        OnboardingSegmentedControl(
            options: OnboardingReplayGroup.allCases.map { group in
                OnboardingSegmentedOption(id: group.id, title: group.rawValue, value: group)
            },
            selection: selectedGroup,
            select: selectGroup
        )
        .frame(maxWidth: 380, alignment: .leading)
        .accessibilityLabel("Replay setup group")
        .accessibilityIdentifier("onboarding.replay.group.segmented")
        .help(selectedGroup.detail)
    }
}

struct OnboardingSegmentedOption<Value: Hashable>: Identifiable {
    var id: String
    var title: String
    var value: Value
}

struct OnboardingSegmentedControl<Value: Hashable>: View {
    var options: [OnboardingSegmentedOption<Value>]
    var selection: Value
    var select: (Value) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                Button {
                    select(option.value)
                } label: {
                    Text(option.title)
                        .font(CapType.label)
                        .foregroundStyle(isSelected(option) ? CyberTheme.onAccent : CyberTheme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .background(Capsule().fill(isSelected(option) ? CyberTheme.red : Color.clear))
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(isSelected(option) ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(CyberTheme.panel))
        .contentShape(Capsule())
    }

    private func isSelected(_ option: OnboardingSegmentedOption<Value>) -> Bool {
        option.value == selection
    }
}

struct OnboardingReplayGroupDetail: View {
    var group: OnboardingReplayGroup
    var value: String
    var controls: AnyView

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: group.systemImage)
                    .font(CapType.headline)
                    .foregroundStyle(CyberTheme.red)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text(group.rawValue)
                            .font(CapType.headline)
                            .foregroundStyle(CyberTheme.text)
                        Text(value)
                            .font(CapType.label)
                            .foregroundStyle(CyberTheme.muted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Text(group.detail)
                        .font(CapType.caption)
                        .foregroundStyle(CyberTheme.muted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            controls
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onboardingTile()
    }
}

struct OnboardingClipPreviewStack: View {
    var page: OnboardingPage

    var body: some View {
        VStack(spacing: 12) {
            OnboardingClipCard(
                size: .large,
                timestamp: page == .ready ? "00:00:47" : "00:00:23",
                overlayTitle: page == .ready ? "Victory" : nil,
                overlaySubtitle: page == .ready ? "Clip saved" : nil
            )
            HStack(spacing: 12) {
                OnboardingClipCard(size: .small, timestamp: "00:00:18", overlayTitle: nil, overlaySubtitle: nil)
                OnboardingClipCard(size: .small, timestamp: "00:00:31", overlayTitle: nil, overlaySubtitle: nil)
            }
        }
    }
}

struct OnboardingClipCard: View {
    enum Size {
        case large
        case small
    }

    var size: Size
    var timestamp: String
    var overlayTitle: String?
    var overlaySubtitle: String?

    var body: some View {
        let corner: CGFloat = size == .large ? 18 : 12
        VStack {
            HStack(alignment: .top) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(CyberTheme.red)
                        .frame(width: 7, height: 7)
                    Text("Rec")
                        .font(CapType.label)
                        .foregroundStyle(CyberTheme.red)
                }
                Spacer()
                Text(timestamp)
                    .font(CapType.label.monospacedDigit())
                    .foregroundStyle(CyberTheme.text)
            }
            Spacer()
            if let overlayTitle {
                VStack(spacing: 4) {
                    Text(overlayTitle)
                        .font(size == .large ? CapType.display : CapType.headline)
                        .foregroundStyle(CyberTheme.red)
                        .lineLimit(1)
                        .minimumScaleFactor(0.56)
                    if let overlaySubtitle {
                        Text(overlaySubtitle)
                            .font(CapType.label)
                            .foregroundStyle(CyberTheme.text.opacity(0.86))
                            .lineLimit(1)
                    }
                }
                .padding(.bottom, size == .large ? 14 : 4)
            }
            Spacer()
            HStack {
                Image(systemName: "video")
                Text("4K")
                Spacer()
            }
            .font(CapType.label)
            .foregroundStyle(CyberTheme.muted)
        }
        .padding(size == .large ? 14 : 9)
        .frame(maxWidth: .infinity)
        .frame(height: size == .large ? 150 : 62)
        .background(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(CyberTheme.panel)
        )
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// Retired from the layout with the viewfinder styling. Kept because OnboardingViewTests
/// checks that it never animates continuously.
struct OnboardingClipScanLine: View {
    nonisolated static let usesContinuousAnimation = false

    var body: some View {
        Capsule()
            .fill(CyberTheme.red)
            .allowsHitTesting(false)
    }
}

struct OnboardingStatusChip: View {
    var status: OnboardingReadiness.ItemStatus

    var body: some View {
        Text(status.rawValue)
            .font(CapType.caption.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(background))
    }

    private var foreground: Color {
        switch status {
        case .required:
            return CyberTheme.warning
        case .ready, .armed:
            return CyberTheme.success
        case .optional, .later:
            return CyberTheme.muted
        }
    }

    private var background: Color {
        switch status {
        case .required:
            return CyberTheme.warning.opacity(0.16)
        case .ready, .armed:
            return CyberTheme.success.opacity(0.16)
        case .optional, .later:
            return CyberTheme.panelRaised
        }
    }
}

struct OnboardingCommandRail: View {
    var selectedPage: OnboardingPage
    var primaryTitle: String?
    var primaryAction: () -> Void
    var back: (() -> Void)? = nil

    /// Back always sits on the left and the next step on the right, so the eye and pointer learn one spot.
    var body: some View {
        HStack(spacing: 12) {
            if let back, selectedPage != .welcome {
                Button("Back", systemImage: "chevron.left", action: back)
                    .buttonStyle(CyberButtonStyle(tone: .ghost))
                    .accessibilityIdentifier("onboarding.nav.back")
            }
            Spacer(minLength: 0)
            if let primaryTitle {
                if selectedPage == .welcome {
                    OnboardingHeroButton(
                        title: primaryTitle,
                        tone: .primary,
                        accessibilityIdentifier: "onboarding.welcome.get-started",
                        action: primaryAction
                    )
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button(primaryTitle, action: primaryAction)
                        .buttonStyle(CyberButtonStyle(tone: .primary))
                        .accessibilityIdentifier("onboarding.nav.primary")
                        .help(primaryTitle)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
    }
}
