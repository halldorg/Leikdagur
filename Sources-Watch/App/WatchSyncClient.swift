import Foundation
import LeikdagurCore
import WatchConnectivity

/// The watch side of the phone↔watch bridge: receives the API key + favorites
/// scope, persists them locally (the watch has its own Keychain and defaults),
/// and notifies the running UI. Persisting first means a cold launch — including
/// the complication's background refresh — works without the phone in reach.
///
/// `@unchecked Sendable` is sound: the only mutable state is behind `Locked`,
/// and WCSession itself serialises its delegate callbacks.
final class WatchSyncClient: NSObject, WCSessionDelegate, @unchecked Sendable {
    static let shared = WatchSyncClient()

    /// UI hook, invoked on the main actor whenever a payload lands. Assign before
    /// calling `activate()`.
    private let onPayload = Locked<(@MainActor (WatchSyncPayload) -> Void)?>(nil)

    private enum DefaultsKey {
        static let favorites = "favoriteCountryNames"
        static let hideFriendlies = "hideFriendlies"
    }

    private override init() {
        super.init()
    }

    // MARK: - Locally persisted scope (readable before any session activity)

    static func storedFavorites() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: DefaultsKey.favorites) ?? [])
    }

    static func storedHideFriendlies() -> Bool {
        UserDefaults.standard.object(forKey: DefaultsKey.hideFriendlies) as? Bool ?? true
    }

    // MARK: - Session

    func activate(onPayload handler: @escaping @MainActor (WatchSyncPayload) -> Void) {
        onPayload.set(handler)
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        if let error {
            print("❌ Watch sync: activation failed — \(error.localizedDescription)")
            return
        }
        // Apply whatever arrived while we weren't running; if nothing ever has and
        // we still lack a key, ask the phone directly (first launch after install).
        if !session.receivedApplicationContext.isEmpty {
            apply(session.receivedApplicationContext)
        } else {
            requestPayloadIfNeeded(session)
        }
    }

    /// Reachability often flips true only moments *after* activation completes —
    /// without this retry, the one-shot request at activation would silently miss
    /// and the watch would stay keyless until the phone app's next foreground push.
    func sessionReachabilityDidChange(_ session: WCSession) {
        requestPayloadIfNeeded(session)
    }

    private func requestPayloadIfNeeded(_ session: WCSession) {
        guard session.isReachable, KeychainStore.read() == nil else { return }
        session.sendMessage(["request": "payload"], replyHandler: { [weak self] reply in
            self?.apply(reply)
        }, errorHandler: { error in
            print("❌ Watch sync: payload request failed — \(error.localizedDescription)")
        })
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        apply(applicationContext)
    }

    private func apply(_ dictionary: [String: Any]) {
        guard let payload = WatchSyncPayload(dictionary: dictionary) else { return }
        // Mirror the phone's key state exactly — a payload without a key means the
        // phone has none (cleared), not "keep whatever you had".
        if let key = payload.apiKey {
            _ = KeychainStore.save(key)
        } else {
            _ = KeychainStore.delete()
        }
        UserDefaults.standard.set(payload.favoriteCountryNames.sorted(), forKey: DefaultsKey.favorites)
        UserDefaults.standard.set(payload.hideFriendlies, forKey: DefaultsKey.hideFriendlies)
        print("✅ Watch sync: applied payload (key: \(payload.apiKey != nil), favorites: \(payload.favoriteCountryNames.count))")
        if let handler = onPayload.get() {
            Task { @MainActor in handler(payload) }
        }
    }
}

/// Minimal lock box: WCSession delegate callbacks arrive on a background queue
/// while the UI hook is assigned from the main actor.
final class Locked<Value>: @unchecked Sendable {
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
