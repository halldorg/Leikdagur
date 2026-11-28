import LeikdagurCore
import SwiftUI

/// Top-level router: onboarding until a key exists, then the browser. Deep links are
/// handled inside `BrowseView`, which owns the navigation path they drive.
struct RootView: View {
    @Environment(APIKeyStore.self) private var apiKeyStore

    var body: some View {
        if apiKeyStore.hasKey {
            BrowseView()
        } else {
            OnboardingView()
        }
    }
}

enum DeepLink {
    /// Parse a `yyyy-MM-dd` key back into a noon-anchored date in `timezone`.
    static func date(fromKey key: String, timezone: TimeZone) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timezone
        return cal.date(from: DateComponents(
            year: parts[0], month: parts[1], day: parts[2], hour: 12
        ))
    }
}
