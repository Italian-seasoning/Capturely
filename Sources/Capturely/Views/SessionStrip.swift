import ServiceManagement
import SwiftUI

struct SessionTimerButton: View {
    @ObservedObject var backend: CaptureBackend
    @State private var editing = false

    var body: some View {
        Button { editing.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: "stopwatch")
                if let started = backend.matchStartedAt {
                    Text(started, style: .timer).monospacedDigit().fixedSize()
                } else {
                    Text("Match timer")
                }
                if deadline != nil { Image(systemName: "bell.fill").foregroundStyle(CyberTheme.cyan) }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .font(CapType.label).foregroundStyle(CyberTheme.text)
            .padding(.horizontal, 12).frame(height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Match timer and stop time")
        .popover(isPresented: $editing, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Match timer").font(CapType.headline)
                if let started = backend.matchStartedAt {
                    MatchTimerRow(startedAt: started, deadline: deadline, reset: backend.resetMatchTimer)
                } else {
                    Text("Starts when capture begins.").font(CapType.label)
                }
                Toggle("Stop at", isOn: deadlineEnabled).toggleStyle(.switch)
                if deadline != nil {
                    DatePicker("Stop time", selection: deadlineTime, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.field)
                    Text("FrameBar shows a countdown and alerts you five minutes before.").font(CapType.caption)
                }
            }
            .padding(16).frame(width: 270)
        }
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

}

struct LoginItemSetting: View {
    @State private var opensAtLogin = false
    @State private var loginMessage: String?

    var body: some View {
        SettingSwitchRow(title: "Open at login",
                         detail: loginMessage ?? "Keep Capturely in the menu bar so it’s ready when Roblox opens.",
                         isOn: Binding(get: { opensAtLogin }, set: setOpensAtLogin))
            .task { opensAtLogin = SMAppService.mainApp.status == .enabled }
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
