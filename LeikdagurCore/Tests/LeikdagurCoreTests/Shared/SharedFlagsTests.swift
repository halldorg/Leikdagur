@testable import LeikdagurCore
import Foundation
import Testing

@Suite("SharedFlags")
struct SharedFlagsTests {
    private func freshDefaults(_ name: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func defaultsToHideWhenUnset() {
        let defaults = freshDefaults("test.sharedflags.unset")
        #expect(SharedFlags.readHideFriendlies(from: defaults) == true)
    }

    @Test func roundTripsTheValue() {
        let defaults = freshDefaults("test.sharedflags.roundtrip")
        SharedFlags.persistHideFriendlies(false, into: defaults)
        #expect(SharedFlags.readHideFriendlies(from: defaults) == false)
        SharedFlags.persistHideFriendlies(true, into: defaults)
        #expect(SharedFlags.readHideFriendlies(from: defaults) == true)
    }
}
