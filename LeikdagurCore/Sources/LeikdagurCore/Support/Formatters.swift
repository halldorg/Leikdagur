import Foundation

/// The canonical `yyyy-MM-dd` key for a calendar day in a given timezone — the
/// exact string API-Football's `date` query param uses. Both the networking layer
/// (for requests) and the view model (for its per-day cache) go through here so a
/// cached day can never drift from the day that was actually fetched.
public enum DayKey {
    public static func string(for date: Date, timezone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timezone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 1, c.day ?? 1)
    }
}

/// Shared, timezone-aware formatters. Kept in one place so the whole app renders
/// kickoff times consistently in the user's selected zone.
public enum DisplayFormat {
    public static func kickoffTime(_ date: Date, timezone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale.autoupdatingCurrent
        f.timeZone = timezone
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: date)
    }

    public static func fullDay(_ date: Date, timezone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale.autoupdatingCurrent
        f.timeZone = timezone
        f.dateStyle = .full
        f.timeStyle = .none
        return f.string(from: date)
    }

    /// A compact weekday + day + month, e.g. "Mon 16 Jun" — sized for the narrow
    /// menu-bar header where the full date would truncate.
    public static func mediumDay(_ date: Date, timezone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale.autoupdatingCurrent
        f.timeZone = timezone
        f.setLocalizedDateFormatFromTemplate("EEEdMMM")
        return f.string(from: date)
    }

    /// A friendly relative-day word for the day-pager: "Today" / "Yesterday" /
    /// "Tomorrow", and beyond ±1 a short weekday + day ("Sat 21"). Day distance is
    /// measured in `timezone` so it agrees with the fixtures shown.
    ///
    /// The three relative words are intentionally English literals (the app's UI is
    /// not yet localized). If this is ever localized, revisit the consuming pill's
    /// fixed `.frame(width:)` so a longer translation doesn't clip.
    public static func relativeDay(_ date: Date, timezone: TimeZone, now: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timezone
        let days = cal.dateComponents(
            [.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: date)
        ).day ?? 0
        switch days {
        case 0: return "Today"
        case -1: return "Yesterday"
        case 1: return "Tomorrow"
        default:
            let f = DateFormatter()
            f.locale = Locale.autoupdatingCurrent
            f.timeZone = timezone
            f.setLocalizedDateFormatFromTemplate("EEEd")
            return f.string(from: date)
        }
    }
}
