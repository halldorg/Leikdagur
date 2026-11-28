#if os(macOS)
import ServiceManagement
#endif

/// Thin wrapper over `SMAppService.mainApp` (macOS 13+), the modern, sandbox-safe
/// way to register the app itself as a login item. The system is the source of
/// truth — the user can also flip this in System Settings › General › Login Items —
/// so we always read `status` rather than caching a flag of our own.
///
/// Login items are a macOS concept; on other platforms this is a no-op so
/// `PreferencesStore.launchAtLogin` can stay in the shared core without `#if`s.
enum LoginItem {
    /// Whether the app is currently registered to launch at login.
    static var isEnabled: Bool {
        #if os(macOS)
        SMAppService.mainApp.status == .enabled
        #else
        false
        #endif
    }

    /// Register or unregister the app as a login item. Returns `false` (and leaves
    /// the system state untouched) if the call throws, so callers can resync their
    /// UI to the real `isEnabled` value.
    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        #if os(macOS)
        let service = SMAppService.mainApp
        do {
            if enabled {
                guard service.status != .enabled else { return true }
                try service.register()
            } else {
                guard service.status == .enabled else { return true }
                try service.unregister()
            }
            return true
        } catch {
            print("❌ Launch-at-login \(enabled ? "register" : "unregister") failed: \(error.localizedDescription)")
            return false
        }
        #else
        return false
        #endif
    }
}
