import Foundation
import Observation

/// Observable wrapper around the persisted API key for the UI to bind to.
/// The Keychain is the source of truth; this just mirrors it for SwiftUI.
@MainActor
@Observable
public final class APIKeyStore {
    public private(set) var key: String?

    public var hasKey: Bool {
        !(key ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init() {
        key = KeychainStore.read()
    }

    /// A `@Sendable` reader for the networking layer — reads the Keychain directly
    /// so it stays correct even off the main actor.
    nonisolated public static func keychainReader() -> @Sendable () -> String? {
        { KeychainStore.read() }
    }

    /// Re-mirror the Keychain after something other than this store wrote it
    /// (e.g. the watch's WatchConnectivity sync saving a key it received).
    public func refreshFromKeychain() {
        key = KeychainStore.read()
    }

    @discardableResult
    public func update(_ newKey: String) -> Bool {
        let trimmed = newKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard KeychainStore.save(trimmed) else { return false }
        key = trimmed
        return true
    }

    public func clear() {
        KeychainStore.delete()
        key = nil
    }
}
