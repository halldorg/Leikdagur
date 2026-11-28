# Architecture

**Status:** Describes the shipped app. Kept current with the code — if this document and the code disagree, the code is right and this is a bug.

This is the "how it actually works" document. The other files in `ProjectKnowledge/` are dated design records from before or during implementation; see [README.md](README.md) for how to read them.

---

## The one-sentence version

Every surface — macOS menu bar, iOS app, iPad, widgets, watch app, complications — renders from data produced by **one `GET /fixtures?date=…` call that returns every fixture in the world for a day**, and everything else is derived locally.

That single fact explains almost every structural decision below. The free API tier allows 100 requests per day. Anything that would cost a request per country, per league, or per widget instance is not affordable, so nothing works that way.

---

## Targets

Five bundles across three platforms, from two XcodeGen specs.

| Target | Platform | Spec | Sources |
|---|---|---|---|
| `Leikdagur` | macOS 14+ | `project.yml` | `Sources/` |
| `LeikdagurMobile` | iOS/iPadOS 17+ | `project-ios.yml` | `Sources-iOS/` |
| `LeikdagurWidgets` | iOS extension | `project-ios.yml` | `Sources-Widgets/` |
| `LeikdagurWatch` | watchOS 10+ | `project-ios.yml` | `Sources-Watch/` |
| `LeikdagurWatchWidgets` | watchOS extension | `project-ios.yml` | `Sources-WatchWidgets/` |

The watch app and its complications are embedded in the iOS app; building the `Leikdagur` scheme in `LeikdagurMobile.xcodeproj` builds all four mobile bundles.

`.xcodeproj` files are **generated and not committed**. See [CONTRIBUTING.md](../CONTRIBUTING.md).

## LeikdagurCore

One in-repo Swift package, **zero third-party dependencies**, shared by all five targets. It contains everything that isn't SwiftUI.

```
Models/       Match, League, Team, Country, MatchStatus, MatchDetail, APIUsage
Networking/   FootballService protocol → APIFootballService + DTOs + mapper + errors
Security/     KeychainStore, APIKeyStore
ViewModels/   FixturesViewModel (browse), LiveBoardViewModel (watch)
Shared/       SharedDayStore, WidgetFixtures, SharedContainer/Favorites/Flags/Quota,
              FetchGate, WatchSyncPayload
Support/      Formatters (DayKey, DisplayFormat), PreferencesStore, LoginItem, AccountStores
```

All 160 tests live here and run without a simulator:

```bash
swift test --package-path LeikdagurCore
```

The platform target directories hold SwiftUI views and platform glue only. That's why the test suite covers the mapper, error classification, caching, day rollover, widget projections, sync payloads, and goal detection without any UI testing: those behaviors were deliberately kept out of the view layer.

---

## The provider seam

Everything depends on the `FootballService` **protocol**, never on the concrete service.

```swift
public protocol FootballService: Sendable {
    func fixtures(on date: Date, timezone: TimeZone) async throws -> [Match]
    func countries() async throws -> [Country]
    func status() async throws -> APIAccountStatus
    func fixtureDetail(id: Int) async throws -> MatchDetail
}
```

Provider knowledge is confined to three files:

- `APIFootballService.swift` — the host and the auth header. Nothing else knows the URL.
- `APIFootballDTOs.swift` — the wire shapes.
- `APIFootballMapper.swift` — DTO → domain model. Nothing downstream sees a DTO.

Swapping providers, or injecting a mock, is a change at the composition root. To route through RapidAPI instead of the direct API-Sports host, point `baseURL` at `https://api-football-v1.p.rapidapi.com/v3` and swap the auth header to `x-rapidapi-key` + `x-rapidapi-host`.

### Errors arrive inside HTTP 200

API-Football reports auth, plan, and quota problems in the **body** of a 200 response, not in the status code. `APIFootballService.classify(_:)` handles this and it is the single most-tested piece of the networking layer.

It classifies on the error **key** first (`requests` → rate limited, `token`/`subscription`/`plan`/`access` → unauthorized), falling back to message text, because the keys are stable and the prose is not. Everything unrecognized becomes `APIError.provider(messages:)` rather than being silently swallowed.

### Quota comes free with every response

Each response carries rate-limit headers. `quotaSnapshot(from:)` parses them and hands a `QuotaSnapshot` to a reporter closure, which persists it via `SharedQuota`. Reading your remaining budget therefore never costs a request. `/status` is also free of quota charge and supplies the plan name. The persisted bounds are stamped with the day they were recorded and ignored once that day is over, so a day that ended red doesn't keep the background refresh shut out after the counter resets.

`BudgetBand` reduces the snapshot to **green / amber / red**, which is what the fetch gate consumes.

---

## Request frugality

The design constraint, in order of importance.

**1. One call fetches the world.** `fixtures(on:timezone:)` returns every fixture for a date — roughly 1,000–1,800 matches. Country lists, favorites, per-country views, and league sections are all derived from that array in `FixturesViewModel`. **Switching countries costs zero requests.**

**2. Per-day caches.** `FixturesViewModel` caches by `DayKey` (a timezone-aware `yyyy-MM-dd` string, shared with the service so the cache and the query can never disagree). Revisiting a day is free; today revalidates on a short TTL. Overlapping loads of the same day join one request instead of cancelling and reissuing it, and days further back than the pager reaches are evicted. The cache itself is a separate object, `FixturesCache`: on macOS the menu-bar panel's and the browser window's view models are handed the same one, so whichever loads a day first pays for it and the other reads it.

**3. Extensions never fetch.** Widgets and complications have no networking code — they don't construct `APIFootballService` and don't import a fetch path at all. This is structural, not a promise.

**4. One request hydrates four data types.** `GET /fixtures?id=` returns events, lineups, statistics, and players in a single response. Tapping into a match detail spends one request, not four. A finished match's detail is cached for the session; a live or upcoming one is reused only for the same short TTL, so reopening it later shows the newer events.

**5. The watch has no timers and no background refresh.** ↻ and a wrist shake always load. Coming to the front — which on a watch includes every wrist raise while the app is showing — goes through `LiveBoardViewModel.shouldLoadOnActivation`: the first board of the day always loads; after that only when a favorite is in play or due to have kicked off, at most every five minutes, and never on a red budget (the watch persists the rate-limit headers through `SharedQuota` for this). The board labels when it last updated rather than hiding staleness.

---

## The snapshot pipeline

This is how extensions render without networking.

```
                    ┌──────────────────────┐
   iOS app ─────────▶                      │
   background task ─▶   App Group container │──────▶ TodayWidget
                    │   day-snapshot.json   │──────▶ LockScreenWidget
   watch app ───────▶   (WidgetSnapshot v2) │──────▶ LiveComplication
                    └──────────────────────┘
                          writers │ readers
```

`WidgetSnapshot` deliberately bundles **the matches together with the favorites and the friendlies flag** that scope them. A reader can therefore never filter fresh data against stale preferences, or vice versa — the two always travel as one versioned unit.

**Scoped at write time.** `WidgetSnapshot.scoped(…)` applies the favorites and friendlies predicates *before* the file is written. Readers project through `WidgetFixtures`, which applies exactly the same two predicates, so this changes nothing a reader sees — but it means a memory-capped extension decodes a few dozen fixtures instead of the day's ~1,500. The favorites list itself is stored **in full**, including favorites with no fixtures today, so a widget can still distinguish "no favorites set" from "favorites have no games."

**Coordination.** `SharedDayStore` reads and writes under `NSFileCoordinator`. `SharedContainer` resolves the App Group container, falling back to per-process private storage when the entitlement isn't present — which keeps unsigned local builds working, at the cost of app and extension silently not sharing. `SharedContainer.isAppGroupAvailable` exists so a reader can say that out loud instead of misreporting it as "no fixtures."

**Versioning.** Snapshots carry `schemaVersion`. A v1 payload (written before `favoriteCountries`/`hideFriendlies` existed) still decodes with defaults; a snapshot from a *newer* schema than the reader understands is dropped rather than misread.

**Projections are pure.** `WidgetFixtures` is a set of pure functions over a snapshot — no I/O, no clock beyond an injected `now`. That's what makes the widget rendering rules testable without WidgetKit.

**A live minute has a lifetime.** A snapshot can stay on a widget or a watch face for hours. For `WidgetFixtures.liveMinuteLifetime` (five minutes) after it was captured, a match in play shows its running minute; after that the views keep the score and replace the minute with the time the snapshot was loaded (`loadedAtText`, "↻ 14:32"), or with the period code where the load time is already on screen. Each timeline carries an entry at that moment (`liveMinuteExpiry`), so the change happens on schedule rather than at WidgetKit's next reload.

---

## FetchGate

A cross-process token bucket persisted in the App Group, so that autonomous work can't quietly eat the daily budget.

- **Foreground calls are always granted.** They're bounded by user attention, not by a counter.
- **Autonomous calls** share a `dailyCap` (default 25), spaced by `minInterval` (default 600s), **doubled at an amber band** and **refused entirely at red**.
- `FileFetchLedgerStore.mutate` is an atomic coordinated read-modify-write, so two processes can't both spend the last token.
- `releaseAutonomous(dayKey:restoringLastFetchAt:)` refunds a token exactly when a call turned out to cost the provider nothing — a transport failure that never reached the server. Anything the server answered stays counted, because it was billed.

> **Scope note, honestly stated.** In the shipped app `FetchGate` has exactly one caller: `BackgroundRefresh.handle()` in the iOS app, with `.background`. The `.foreground` and `.widget` cases exist and are tested but are not used by shipping code, because no shipping surface other than background refresh fetches autonomously. See [iOS-Version-Plan.md](iOS-Version-Plan.md) for the abandoned design in which widgets fetched through this gate — that plan is why the enum has three cases.

---

## Secrets and cross-device sync

**The API key lives in the Keychain.** `KeychainStore` is a thin wrapper over a single generic-password item (`service: io.halldor.FootballAPI`, `account: api-football-key`), added with `kSecAttrAccessibleAfterFirstUnlock`. `SecItem*` is thread-safe, so the networking layer reads it off the main actor without ceremony — `APIKeyStore.keychainReader()` hands out a `@Sendable` closure that reads it live, which is why a key entered at runtime takes effect without rebuilding the service.

> The macOS bundle id is `io.halldor.FootballAPI` rather than `io.halldor.leikdagur`, and the Keychain service name matches it. This is deliberate: it preserves the Keychain item, saved favorites, and login-item registration across the rename from "Football" to "Leikdagur."

**The watch gets the key over WatchConnectivity.** Keychain items and App Group containers do not cross the phone↔watch boundary, so `WCSession.updateApplicationContext` is the only bridge. `WatchSyncPayload` carries the key, the favorites, and the friendlies flag; its dictionary is deterministic (favorites sorted) precisely because WCSession skips redelivery of an identical context, which is the desired semantics.

The phone builds the reply to a watch request from **persisted state, not memory**, because that request can background-launch the app where no UI has run.

> **Where the key rests.** The Keychain on each device, plus WatchConnectivity's own application-context store on both devices once a watch is paired. It is never sent anywhere but API-Football.

---

## Platform notes

**macOS** launches as an `.accessory` agent — menu bar only, no Dock icon. Opening the browser window promotes the app to `.regular` (Dock icon, app menu, ⌘-Tab) and closing it demotes back. A minimal `AppDelegate` is the only AppKit in the app.

**iOS** lands on a favorites overview mirroring the macOS panel, with the country browser as a secondary flow. `BrowseView` owns the reload trigger, deep-link routing (`leikdagur://day/…`, `leikdagur://country/…`), and the widget-snapshot publish, so they stay alive whichever screen is pushed on top. Returning from the background revalidates through the same cache rules (only a stale today reaches the network, and not on a red budget).

**watchOS** shows live favorite games and next kickoffs with countdowns, fires goal haptics from a score delta, and loads only on explicit user action or when coming to the front can show something new.

**Concurrency** is Swift 6 strict mode across every target. `@unchecked Sendable` appears in five declarations in shipping code — the in-memory fetch ledger, the two `WCSessionDelegate` classes, and their two `Locked` boxes — each with its mutable state behind an `NSLock` and an invariant documented at the declaration.

---

## What this architecture is not

- **No backend.** No server, no APNs relay, no account system. This bounds what's possible (see the Live Activities discussion in the iOS plan) and is a hard product constraint.
- **No third-party dependencies.** In any target, including tests.
- **No analytics, no tracking, no telemetry.** There is no code path that reports anything anywhere. Every bundle ships a `PrivacyInfo.xcprivacy` that says so: no tracking, no collected data types, and one required-reason declaration for `UserDefaults` (`CA92.1` for the app's own preferences, `1C8F.1` for the App Group suite it shares with its extensions).
- **No plan-tier feature gating.** Every API-Football plan can call every endpoint; only volume and historical depth vary. See [API-Key-Capabilities-Exploration.md](API-Key-Capabilities-Exploration.md) for the research behind that.
