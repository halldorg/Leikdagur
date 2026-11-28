import Foundation

/// Widget-relevant display preferences mirrored into the shared App-Group store, so the
/// widget renders the same way the app does (e.g. honoring "hide friendlies"). Reads
/// default to the app's defaults when nothing has been written yet.
public enum SharedFlags {
    private static let hideFriendliesKey = "hideFriendlies"

    public static func persistHideFriendlies(_ on: Bool, into defaults: UserDefaults = SharedContainer.defaults) {
        defaults.set(on, forKey: hideFriendliesKey)
    }

    /// Defaults to `true` (hide) when unset, matching the app's hide-by-default behavior.
    public static func readHideFriendlies(from defaults: UserDefaults = SharedContainer.defaults) -> Bool {
        defaults.object(forKey: hideFriendliesKey) == nil ? true : defaults.bool(forKey: hideFriendliesKey)
    }
}
