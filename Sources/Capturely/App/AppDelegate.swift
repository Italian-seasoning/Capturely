import AppKit
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var launchedAsLoginItem = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // The launch Apple event is only readable here; a login launch should stay in the menu bar.
        let event = NSAppleEventManager.shared().currentAppleEvent
        launchedAsLoginItem = event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if NotificationService().isEnabled {
            UNUserNotificationCenter.current().delegate = ForegroundNotificationPresenter.shared
        }
        if !launchedAsLoginItem {
            CapturelyWindowPresenter.showMainWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            CapturelyWindowPresenter.showMainWindow()
        }
        return true
    }
}
