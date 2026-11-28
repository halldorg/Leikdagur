import LeikdagurCore
import AppKit

/// Stable identifiers for `openWindow(id:)`.
enum WindowID {
    static let browser = "browser"
}

/// Minimal AppKit bridge — the one place we drop below SwiftUI, purely to make the
/// app a menu-bar agent that promotes itself to a regular app only while the
/// browser window is open.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Always launch as a menu-bar agent — no Dock icon, no window. (The no-key
    /// onboarding window is opened later, from the menu-bar label's task, once the
    /// app is up and the Keychain is reliably readable; reading it this early is
    /// flaky on freshly-signed builds and would wrongly open a window every launch.)
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    /// Closing the browser returns to menu-bar-only rather than quitting.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Promote to a regular app (Dock icon, app menu, ⌘-Tab) and bring the browser
    /// window forward.
    static func activateRegular() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Demote back to a menu-bar agent once the browser window is gone.
    static func resignToAccessory() {
        NSApp.setActivationPolicy(.accessory)
    }
}
