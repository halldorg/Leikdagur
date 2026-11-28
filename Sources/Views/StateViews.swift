import LeikdagurCore
import SwiftUI

/// Shown before any key is entered — the entry point into Settings.
struct OnboardingView: View {
    var openSettings: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("An API-Football key is required", systemImage: "key.fill")
        } description: {
            Text("Leikdagur needs a free API-Football key to load fixtures. The free tier allows 100 requests per day.")
        } actions: {
            Button("Add API Key…", action: openSettings)
                .buttonStyle(.borderedProminent)
            Link("Get a free key at api-football.com ↗",
                 destination: URL(string: "https://dashboard.api-football.com/register")!)
        }
    }
}

struct LoadingView: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text("Loading fixtures…")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ErrorView: View {
    let message: String
    var retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't load fixtures", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Try Again", action: retry)
                .buttonStyle(.borderedProminent)
        }
    }
}

/// No matches for the chosen country/day (or no fixtures at all that day).
struct EmptyDayView: View {
    var country: String? = nil
    let timezone: TimeZone
    let date: Date

    var body: some View {
        ContentUnavailableView {
            Label("No matches", systemImage: "calendar.badge.exclamationmark")
        } description: {
            if let country {
                Text("No fixtures in \(country) on \(DisplayFormat.fullDay(date, timezone: timezone)).")
            } else {
                Text("No fixtures anywhere on \(DisplayFormat.fullDay(date, timezone: timezone)).")
            }
        }
    }
}
