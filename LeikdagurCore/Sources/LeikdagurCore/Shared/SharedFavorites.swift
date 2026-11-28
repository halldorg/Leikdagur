import Foundation

/// The user's favorite country names, mirrored into the shared App-Group defaults so
/// the widget (a separate process) can scope its fixtures to them. The app is the
/// writer; the widget reads. Falls back to standard defaults when the App Group is
/// unavailable, like the rest of `SharedContainer`.
public enum SharedFavorites {
    private static let key = "favoriteCountryNames"

    public static func persist(_ names: Set<String>, into defaults: UserDefaults = SharedContainer.defaults) {
        defaults.set(names.sorted(), forKey: key)
    }

    public static func read(from defaults: UserDefaults = SharedContainer.defaults) -> Set<String> {
        Set(defaults.stringArray(forKey: key) ?? [])
    }
}
