import LeikdagurCore
import SwiftUI
import WidgetKit

extension FixturesViewModel {
    /// Publish *today's* fixtures (with the current favorites + friendlies setting) to
    /// the shared App-Group store so the widget can render them without its own fetch —
    /// using today's cached fixtures whatever day is on screen. No-op until today has
    /// been loaded once this session, so a stale or empty snapshot is never written.
    ///
    /// Every path that can produce fresher fixtures must call this. Anything that
    /// refreshes the app without publishing spends an API request the widget never sees,
    /// which is the opposite of the point: the user watches a score tick over in the app
    /// and then finds the old one on their Home Screen.
    func publishWidgetSnapshot() {
        guard let today = cachedTodayForWidget() else { return }
        SharedDayStore().write(
            .scoped(dayKey: DayKey.string(for: Date(), timezone: timezone),
                    fetchedAt: today.fetchedAt,
                    from: today.matches,
                    favoriteCountries: favoriteCountryNames,
                    hideFriendlies: hideFriendlies)
        )
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Reload from the network and republish in one step, so a refresh gesture can't
    /// forget the second half.
    func refreshAndPublish() async {
        await load(forceRefresh: true)
        publishWidgetSnapshot()
    }
}
