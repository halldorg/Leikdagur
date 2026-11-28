import Foundation
import Observation

/// Lightweight, observable app preferences backed by `UserDefaults`.
/// (Non-secret settings live here; the API key lives in the Keychain.)
@MainActor
@Observable
public final class PreferencesStore {
    private static let favoritesKey = "favoriteCountryNames"
    private static let legacyDefaultKey = "defaultCountryName"
    private static let hideFriendliesKey = "hideFriendlies"
    private static let showCrestsKey = "showCrests"

    /// Countries the user has favorited. Their fixtures drive the menu-bar panel,
    /// and they're pinned to the top of the browser sidebar.
    public var favoriteCountryNames: Set<String> {
        didSet { persist() }
    }

    public var hasFavorites: Bool { !favoriteCountryNames.isEmpty }

    /// A stable, display-friendly ordering of the favorites.
    public var sortedFavorites: [String] { favoriteCountryNames.sorted() }

    /// Leave friendlies/exhibitions out of the fixture lists. On by default.
    public var hideFriendlies: Bool {
        didSet {
            UserDefaults.standard.set(hideFriendlies, forKey: Self.hideFriendliesKey)
            // Mirror into the App Group so the widget hides/shows friendlies like the app.
            SharedFlags.persistHideFriendlies(hideFriendlies)
        }
    }

    /// Render team/league crest artwork. Off by default: crests are loaded from
    /// the data provider's media CDN (an extra remote contact, and club artwork
    /// is trademarked) — showing them is a deliberate opt-in.
    public var showCrests: Bool {
        didSet { UserDefaults.standard.set(showCrests, forKey: Self.showCrestsKey) }
    }

    /// Whether the app launches itself (as a menu-bar agent) at login. The system
    /// owns this state, so it's mirrored from `LoginItem` rather than persisted in
    /// `UserDefaults`; toggling it registers/unregisters the login item.
    public var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != oldValue else { return }
            if !LoginItem.setEnabled(launchAtLogin) {
                // The register/unregister failed — fall back to the real state.
                launchAtLogin = LoginItem.isEnabled
            }
        }
    }

    public init() {
        let defaults = UserDefaults.standard
        if let saved = defaults.stringArray(forKey: Self.favoritesKey) {
            favoriteCountryNames = Set(saved)
        } else if let legacy = defaults.string(forKey: Self.legacyDefaultKey), !legacy.isEmpty {
            // Migrate the old single "default country" into the favorites set.
            favoriteCountryNames = [legacy]
        } else {
            favoriteCountryNames = []
        }
        // Default to hiding friendlies; only honor an explicit opt-out.
        hideFriendlies = defaults.object(forKey: Self.hideFriendliesKey) == nil
            ? true
            : defaults.bool(forKey: Self.hideFriendliesKey)
        // Crests are opt-in (bool(forKey:) is false when unset, which is the default).
        showCrests = defaults.bool(forKey: Self.showCrestsKey)
        launchAtLogin = LoginItem.isEnabled
        // Seed the shared store on launch so the widget has current favorites and the
        // friendlies setting even if they don't change this session (didSet only fires
        // on a change).
        SharedFavorites.persist(favoriteCountryNames)
        SharedFlags.persistHideFriendlies(hideFriendlies)
    }

    /// Re-read the login-item state from the system (the user may have changed it
    /// in System Settings while the app was running).
    public func refreshLaunchAtLogin() {
        let actual = LoginItem.isEnabled
        if launchAtLogin != actual { launchAtLogin = actual }
    }

    public func isFavorite(_ name: String) -> Bool {
        favoriteCountryNames.contains(name)
    }

    public func toggleFavorite(_ name: String) {
        if favoriteCountryNames.contains(name) {
            favoriteCountryNames.remove(name)
        } else {
            favoriteCountryNames.insert(name)
        }
    }

    public func removeFavorite(_ name: String) {
        favoriteCountryNames.remove(name)
    }

    public func clearFavorites() {
        favoriteCountryNames = []
    }

    private func persist() {
        UserDefaults.standard.set(sortedFavorites, forKey: Self.favoritesKey)
        // Mirror into the App Group so the widget's favorites stay in sync.
        SharedFavorites.persist(favoriteCountryNames)
    }
}
