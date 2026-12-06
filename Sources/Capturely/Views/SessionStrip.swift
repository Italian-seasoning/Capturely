import ServiceManagement
import SwiftUI

/// Match stopwatch, stop time, and the switches that make Capturely ready before Roblox opens.
struct SessionStrip: View {
    @ObservedObject var backend: CaptureBackend
    @State private var opensAtLogin = false
    @State private var loginMessage: String?

    var body: some View {
        HStack(spacing: 14) {
            MatchTimerRow(startedAt: backend.matchStartedAt, deadline: deadline, reset: backend.resetMatchTimer)
                .frame(width: 210)
            Toggle("Stop at", isOn: deadlineEnabled)
                .help("Counts down in FrameBar's overlay and notifies you 5 minutes before")
            if deadline != nil {
                DatePicker("Stop time", selection: deadlineTime, displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .datePickerStyle(.field)
                    .frame(width: 84)
            }
            Spacer(minLength: 8)
            Toggle("Auto-start with Roblox", isOn: Binding(get: { backend.settings.automaticGameSessions }, set: { backend.setAutomaticGameSessions($0) }))
                .help("Start the replay buffer and match timer when Roblox opens")
            Toggle("Open at login", isOn: Binding(get: { opensAtLogin }, set: { setOpensAtLogin($0) }))
                .help(loginMessage ?? "Keep Capturely in the menu bar so it is running before Roblox opens")
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
        .font(CapType.label)
        .padding(.horizontal, 18)
        .frame(height: 38)
        .background(CyberTheme.panel)
        .overlay(alignment: .bottom) { Rectangle().fill(CyberTheme.text.opacity(0.07)).frame(height: 1) }
        // Read once: the status is an XPC call and this view redraws with every capture update.
        .task { opensAtLogin = SMAppService.mainApp.status == .enabled }
    }

    private var deadline: Date? { backend.settings.activeMatchDeadline() }

    private var deadlineEnabled: Binding<Bool> {
        Binding(get: { deadline != nil }, set: { on in
            // Default to an hour from now, on a 5-minute mark.
            let start = Date().addingTimeInterval(3600)
            let rounded = Date(timeIntervalSinceReferenceDate: (start.timeIntervalSinceReferenceDate / 300).rounded() * 300)
            backend.setMatchDeadline(on ? rounded : nil)
        })
    }

    private var deadlineTime: Binding<Date> {
        Binding(get: { deadline ?? Date() }, set: { backend.setMatchDeadline($0) })
    }

    private func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginMessage = nil
        } catch {
            loginMessage = error.localizedDescription
        }
        if SMAppService.mainApp.status == .requiresApproval {
            loginMessage = "Approve Capturely in System Settings › Login Items"
            SMAppService.openSystemSettingsLoginItems()
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
