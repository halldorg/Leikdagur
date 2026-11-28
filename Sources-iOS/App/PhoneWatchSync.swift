import Foundation
import LeikdagurCore
import WatchConnectivity

/// Pushes the API key + favorites scope to the paired watch. The watch cannot read
/// the phone's Keychain (no shared access group) and App-Group containers don't
/// cross the phone↔watch boundary, so WatchConnectivity is the only bridge.
///
/// Application context is the right channel: latest-value semantics, delivered
/// even when the watch app isn't running, and identical payloads are skipped by
/// the system (our dictionary is deterministic for exactly that reason).
/// `@unchecked Sendable` is sound: the only mutable state is behind `Locked`,
/// and WCSession itself serialises its delegate callbacks.
final class PhoneWatchSync: NSObject, WCSessionDelegate, @unchecked Sendable {
    static let shared = PhoneWatchSync()

    /// The most recent payload, kept so activation callbacks (which arrive after
    /// our first push attempt) can deliver what they missed.
    private let pending = Locked<WatchSyncPayload?>(nil)

    private override init() {
        super.init()
    }

    /// Activate once at launch. Safe no-op on devices with no paired watch.
    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// Ship the latest state to the watch. Called at launch and whenever the API
    /// key, favorites, or the friendlies filter changes.
    func push(_ payload: WatchSyncPayload) {
        pending.set(payload)
        guard WCSession.isSupported() else { return }
        deliverPending(via: WCSession.default)
    }

    private func deliverPending(via session: WCSession) {
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
              let payload = pending.get() else { return }
        do {
            try session.updateApplicationContext(payload.dictionary)
        } catch {
            print("❌ Watch sync: failed to update application context — \(error.localizedDescription)")
        }
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        if let error {
            print("❌ Watch sync: activation failed — \(error.localizedDescription)")
            return
        }
        deliverPending(via: session)
    }

    /// The watch asks for a fresh payload when it launches without one (first
    /// install, or the context was lost). Build the reply from persisted state,
    /// never from memory: this request can background-launch the app, where no
    /// UI has run and `pending` is still nil.
    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        let payload = WatchSyncPayload(
            apiKey: KeychainStore.read(),
            favoriteCountryNames: SharedFavorites.read(),
            hideFriendlies: SharedFlags.readHideFriendlies()
        )
        replyHandler(payload.dictionary)
    }

    // iOS must implement these for watch switching; re-deliver after reactivation.
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        // A watch was just paired or the app was just installed — deliver now.
        deliverPending(via: session)
    }
}

/// Minimal lock box: WCSession delegate callbacks arrive on a background queue
/// while pushes come from the main actor.
private final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    init(_ value: Value) {
        self.value = value
    }

    func get() -> Value {
        lock.lock(); defer { lock.unlock() }
        return value
    }

    func set(_ newValue: Value) {
        lock.lock(); defer { lock.unlock() }
        value = newValue
    }
}
