import Foundation

/// Resolves the on-disk location shared between the app and its extensions. Uses the
/// App Group container when the entitlement is present; otherwise falls back to the
/// app's own Application Support directory so the code builds and runs (single
/// process) before signing/provisioning is set up.
public enum SharedContainer {
    public static let appGroupID = "group.io.halldor.leikdagur"

    /// Whether the App Group container actually resolved in *this* process.
    ///
    /// `false` means the entitlement or provisioning profile isn't carrying the group,
    /// so `directory()` has fallen back to this process's private storage — the app and
    /// its extensions are then reading and writing *different* files and no snapshot
    /// ever crosses. That degradation is deliberate (it keeps unsigned local builds
    /// working) but silent, and a widget stuck on "Open Leikdagur" is the only symptom.
    /// Readers can consult this to say so out loud instead of blaming the data.
    public static var isAppGroupAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil
    }

    public static func directory() -> URL {
        let fm = FileManager.default
        if let group = fm.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            return group
        }
        let base = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                appropriateFor: nil, create: true)) ?? fm.temporaryDirectory
        return base.appendingPathComponent("Leikdagur", isDirectory: true)
    }

    /// A file URL within the shared container, ensuring the directory exists.
    public static func fileURL(_ name: String) -> URL {
        let dir = directory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }

    /// Shared `UserDefaults` for preferences the widget needs (favorites, etc.),
    /// falling back to `.standard` when the App Group isn't available.
    public static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }
}
