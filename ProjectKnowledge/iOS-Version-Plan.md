# Leikdagur for iOS & iPadOS — Implementation Plan

> **Status: Superseded.** Prepared 2026-06 and built substantially as written — this plan produced the iOS app, the widgets, the watch app, and the `LeikdagurCore` extraction. But its **central architectural decision was reversed during implementation**: the plan argues at length that widgets should be allowed to fetch through a shared `FetchGate`, explicitly rejecting a "widgets never fetch" rule. The shipped app does the opposite. Widget and complication targets contain no networking code, and `FetchGate` has exactly one caller — the iOS background-refresh task. Read this for its reasoning about WidgetKit reload budgets versus a 100 requests/day ceiling, which is still sound. Do not read it as a description of the widget layer.
>
> For the shipped design, see **[ARCHITECTURE.md](ARCHITECTURE.md)**.

## Executive summary

Leikdagur is a privacy-first, local-only football-fixtures app (today a macOS 14 menu-bar + window app reading API-Football v3 with the user's own key in the Keychain). This plan brings it to iPhone and iPad as three surfaces: a **configurable Home Screen widget (the primary new surface)**, a **Lock Screen accessory list**, and a **full iOS/iPadOS app** built on a `NavigationSplitView` that reuses the existing `FixturesViewModel` derivations. The single most important architectural decision: **extract the existing model/networking/view-model layer into one in-repo Swift Package, `LeikdagurCore`, then route _every_ network call — from the app, the background task, and the widget alike — through one shared, cross-process rate-limiter (`FetchGate`) persisted in the App Group.** The widget is cache-first and refreshes from a shared App-Group cache, but it _is_ allowed to fetch on its own when its data is stale — only ever through the gate, which enforces a configurable minimum inter-fetch interval and a daily cap so the **combined** call rate across all surfaces stays well under API-Football's 100 requests/day. This layered gate — not a "widget never fetches" rule — is what reconciles WidgetKit's system-controlled, per-instance reload cadence (Apple cites ~40–70/day for a *frequently-viewed* instance, fewer when rarely seen, and the developer cannot cap it) with the hard 100/day ceiling, and it is the spine of everything below.

## Goals & non-goals

### Goals
- Ship a native iOS/iPadOS app that reuses the provider-agnostic `FootballService`, the `Models/*` structs, `APIFootballMapper`, and `FixturesViewModel` logic unchanged.
- Deliver a configurable Home Screen widget (country / league / favorites / date-mode) as the flagship new surface.
- Deliver Lock Screen accessory widgets (`.accessoryRectangular`, `.accessoryInline`, `.accessoryCircular`) sharing the same cache.
- Stay under 100 API requests/day across all surfaces, on the free tier, with no backend server and the key in the user's Keychain.
- Keep the existing macOS app green throughout the refactor; preserve its bundle id and Keychain item so existing users lose nothing.

### Non-goals
- No backend, no push server, no APNs relay. (This is a hard product constraint, and it bounds Live Activities — see §6c.)
- No real-time minute-by-minute scores on always-on surfaces. Freshness equals "last time _any_ surface was allowed through the gate."
- No Mac Catalyst. The macOS app stays a native AppKit menu-bar agent; iOS is native SwiftUI.
- **No _un-gated_ networking on any surface.** The widget may fetch, but only through the shared `FetchGate`; nothing — app, background task, or widget — calls API-Football outside it. The over-spend ceiling is therefore structural, not a matter of one surface promising to be quiet.
- Live Activities, Control widgets, and StandBy-specific work are explicitly deferred or treated as free side-effects (§6c, §7).

## The binding constraint: 100 requests/day vs. widget refresh budgets

This is the spine of the plan; read it before any architecture.

**Two independent budgets are in tension.** API-Football's free tier allows **100 requests/day (~10/min)**. WidgetKit, per Apple's *Keeping a widget up to date*, reloads each **widget instance** on a budget the *system* controls — Apple cites **~40–70 refreshes/day for a frequently-viewed instance** (every ~15–60 min, *fewer* when rarely seen), and **each configured instance has its own budget**. The developer cannot set or cap that cadence, and reloads that happen while the app is foreground / during an app-intent / animation don't count against it.

The collision: the reload cadence is system-driven and *per-instance*, so it cannot be equated to "N API calls/day." If a `TimelineProvider` fetched on every reload, two instances (e.g. two favorite countries) could each spend tens of calls a day — the *sum* is unbounded from the developer's side and can approach or exceed 100/day before the app itself runs. We need to make API spend a quantity **we** control, independent of how often WidgetKit chooses to reload.

**The resolution — one shared `FetchGate` every surface fetches through (the layer you asked for):**

> **There is a single rate-limiter, `FetchGate`, persisted in the shared App Group and honored by all three callers — the foreground app, the `BGAppRefreshTask`, and the widget provider. Before any of them calls `APIFootballService`, it asks the gate for a token. The gate enforces a configurable minimum inter-fetch interval *and* a daily cap across the whole product, driven by the live `QuotaSnapshot`/`BudgetBand`. Granted → fetch, write the shared snapshot, `WidgetCenter.shared.reloadTimelines(ofKind:)`. Denied → render last-known-good from the cache. Because every surface debits the same gate, the combined call rate is structurally bounded — and the widget keeps the freshness it needs even when the app is never opened.**

The widget therefore **may** fetch (Apple supports `URLSession` in a widget extension — *Making network requests in a widget extension*), but it self-throttles by going through the gate. This is strictly better than "the widget never fetches": that older model only stays fresh if the user opens the app or `BGAppRefreshTask` happens to run, both unreliable; the gated model lets a stale widget refresh itself the moment its budget allows.

The levers the gate composes, in order of importance:

1. **Cache-first, fetch-on-stale.** Every surface reads the App-Group cache first (keyed by `DayKey` so app and widget can never disagree) and only *requests a token* when its data is stale for the day being shown. A fresh cache → zero tokens spent, regardless of how often WidgetKit reloads.
2. **The gate = a cross-process token bucket.** Configurable knobs: `minInterval` (e.g. ≥10–15 min between any two network calls product-wide), `dailyCap` (e.g. reserve ≤25/day for autonomous fetching, leaving headroom for user-driven calls), and an optional per-surface sub-allotment (foreground user actions get priority; the widget/background share a smaller slice). All persisted in the App Group; see the `FetchGate` design in §5.
3. **`BudgetBand` backstop.** `APIFootballService` already parses `x-ratelimit-requests-remaining` into `QuotaSnapshot`/`BudgetBand` (`Sources/Models/APIUsage.swift`). Persist the latest snapshot to the App Group; the gate hard-denies at `.red` (≤3 remaining) and lengthens `minInterval` at `.amber`, so even a misconfiguration can't blow the real quota.
4. **One fetch feeds many entries.** When a fetch *is* granted, the provider builds a *timeline of many entries* keyed to today's kickoffs (a scheduled match flips "19:00" → "LIVE" at kickoff as a pre-baked future entry) with a `.after(nextMeaningfulDate)` policy, so WidgetKit's intervening reloads re-render from cache for free and rarely need a fresh token.
5. **Serve last-known-good, always.** A denied token (or offline, or no app run today) still renders the cached snapshot dimmed with an "Updated HH:mm" stamp — never a blank. Mirrors `performLoad`'s catch-branch philosophy.

**Budget allocation under 100/day (the contract the gate enforces):** `/countries` ~1/day (session-cached); user foreground actions draw first from the day's pool (naturally bounded by attention); autonomous refresh (widget tokens + `BGAppRefreshTask`), sharing one `dailyCap` of ~20–25/day spaced by `minInterval`, with a tighter cadence allowed only inside a live-match window and only while `BudgetBand` is green/amber. The cap and interval are **configuration**, so the freshness/quota trade-off is tunable (and could even be user-exposed as "widget update frequency"). Polling cannot deliver per-minute scores under this ceiling, and the plan does not pretend otherwise — staleness is surfaced honestly via `fetchedAt`.

This is why the gate is **load-bearing, not optional**: it is the one place that makes over-spend impossible no matter how many widgets the user installs or how aggressively WidgetKit reloads them.

## Architecture

### The shared core package (the key decision)

Extract a local Swift Package **`LeikdagurCore`** that lives in the repo and is referenced by every target via XcodeGen's `packages:` / `dependencies:`. Not an XcodeGen framework target (that compiles per-platform and forces hand-managed target memberships), and not a binary/XCFramework (you own the source and want previews + `swift test`). A package declares `platforms: [.macOS(.v14), .iOS(.v17)]` once and the build system produces the right slice for each consumer.

The fault line already exists in the codebase: `FootballService`, `APIFootballService`/`APIFootballMapper`/`APIFootballDTOs`/`APIError`, `Models/*`, `DayKey`/`DisplayFormat`, and `FixturesViewModel` import only `Foundation`/`Observation`/`Security` — **zero AppKit**. The only macOS-bound pieces are `App/AppSupport` (`NSApplicationDelegate`, `setActivationPolicy`), `App/LeikdagurApp` (`@main`, `MenuBarExtra`, `Window`), `Support/LoginItem` (`SMAppService`), and `Views/*`.

**Into `LeikdagurCore`** (`platforms: [.macOS(.v14), .iOS(.v17)]`, `swiftLanguageModes: [.v6]`):

| Source | Move notes |
|---|---|
| `Models/*` (Match, MatchStatus, League, Country, Team, MatchDetail, APIUsage) | Already `Sendable`. Move verbatim; mark `public`, add `public init`s, add `Codable` (mechanical) so they serialize into the App-Group snapshot. |
| `Networking/*` (FootballService, APIFootballService, APIFootballMapper, DTOs, APIError, QuotaSnapshot/BudgetBand) | Move verbatim. `FootballService` and models `public`; DTOs/mapper stay `internal`. `APIFootballService` is a `struct` with `@Sendable` closures — implicitly `Sendable`, already off-main-actor-safe. |
| `Support/Formatters` (`DayKey`, `DisplayFormat`) | `public`. `DayKey` guarantees the widget cache key matches the API request day. |
| `Security/KeychainStore` + `APIKeyStore` | Move; **parameterize the access group** (see below). |
| `ViewModels/FixturesViewModel` + `LeagueSection`/`CountryMatches` | Highest-value reuse: per-day cache, friendly filter, favorites pinning, country/league derivation. `@MainActor @Observable`, portable. |
| `Support/PreferencesStore` | Move, but back it with App-Group `UserDefaults(suiteName:)`; **lift `launchAtLogin` out** behind `#if os(macOS)` (it couples to macOS-only `LoginItem`). |

**New shared code worth writing — `FixtureProjection`:** extract the *pure* derivations (`favoriteCountryMatches`, `rebuildCountries`, friendly-filtered `visibleMatches`, league-section grouping) out of the `@MainActor` class into a `Sendable` value type that is a pure function of `([Match], favorites, hideFriendlies)`. The class keeps thin wrappers delegating to it (macOS/iOS UI unchanged). This lets the widget's non-main-actor `getTimeline` call the derivation **without an actor hop and without standing up `@Observable` state it can't use** — the Swift-6-clean design that removes the `@MainActor`-capture foot-gun.

**Stays platform-specific** (macOS app target): `App/LeikdagurApp`, `App/AppSupport`, `Support/LoginItem`, `Views/*`. The shared layer is **model + logic, not views** — deliberately. iOS gets its own `Sources/iOS/` views over the same view model.

### Targets & dependency graph

- **`Leikdagur` (macOS, existing)** — `Sources/App`, `Sources/Views`, `Sources/Support/LoginItem.swift`; depends on `LeikdagurCore`.
- **`LeikdagurMobile` (iOS/iPadOS, new)** — `Sources/iOS/` UI; depends on `LeikdagurCore`.
- **`LeikdagurWidgets` (App Extension, iOS, new)** — `Sources/Widgets/`; depends on `LeikdagurCore` and **may use `FootballService` + `URLSession`, but only behind `FetchGate`** (and so reads the key from the shared Keychain access group). It is cache-first; a network call happens only when the gate grants a token.
- **`LeikdagurCoreTests`** — the existing 92 Swift Testing tests, run via `swift test` on both platforms; UI tests stay in the Xcode project.

```
                         ┌────────────────────────┐
                         │   LeikdagurCore (pkg)  │
                         │  Models (Codable),     │
                         │  Networking, Mapper,   │
                         │  DayKey, KeychainStore,│
                         │  PreferencesStore,     │
                         │  FixturesViewModel,    │
                         │  FixtureProjection,    │
                         │  SharedDayStore,       │
                         │  FetchGate             │
                         └───────────▲────────────┘
              ┌──────────────────────┼───────────────────────┐
              │                      │                        │
   ┌──────────┴─────────┐  ┌─────────┴────────┐   ┌───────────┴──────────┐
   │ Leikdagur (macOS)  │  │ LeikdagurMobile  │   │ LeikdagurWidgets     │
   │ App/AppSupport,    │  │ (iOS/iPadOS)     │   │ (WidgetKit ext)      │
   │ MenuBarContentView,│  │ NavigationSplit, │   │ cache-first; fetches │
   │ LoginItem, Views   │  │ day-pager, intro │   │ only via FetchGate   │
   └─────────┬──────────┘  └────────┬─────────┘   └──────────┬───────────┘
             │  all calls go through FetchGate (token bucket)│
             └───────────────► App Group container ◄─────────┘
              snapshot (SharedDayStore) + QuotaSnapshot + prefs
                  + FetchGate ledger (NSFileCoordinator-guarded)

   LeikdagurCoreTests (swift test, both platforms)
```

All three surfaces are **both readers and (gated) writers**: each renders from `SharedDayStore` and may refresh it, but only after `FetchGate` grants a token. App and extensions share the **App Group + Keychain access group**.

### The shared `FetchGate` (cross-process rate limiter)

`FetchGate` is a small `Sendable` type in `LeikdagurCore`, wrapping a **token-bucket ledger persisted in the App Group** that every surface debits before calling `APIFootballService`. Because the app and the widget extension are **separate processes** sharing the container, the read-modify-write of the ledger must be cross-process-safe: `UserDefaults(suiteName:)` is *not* transactionally safe for RMW across processes, so the ledger is a file in the App Group guarded by **`NSFileCoordinator`** (with a coordinated barrier write) — or an `flock`-based lock file — so two processes can't both spend the "last" token.

The ledger holds, per `DayKey`: `tokensSpent`, `lastFetchAt`, and the latest `QuotaSnapshot`. `tryAcquire(surface:)` returns a token only if **all** hold: `now - lastFetchAt ≥ minInterval`; `tokensSpent < dailyCap` (with an optional per-surface sub-cap so foreground user actions can't be starved by background/widget); and `BudgetBand != .red`. On grant it stamps `lastFetchAt` and increments under the coordinator; the caller fetches, writes `SharedDayStore`, then `WidgetCenter.shared.reloadTimelines(ofKind:)`. On deny the caller renders cache. `minInterval`/`dailyCap` are **configuration** (sane defaults, optionally surfaced as a "widget update frequency" preference), which is exactly the "control how frequently it calls the API / the widget throttles itself" lever. Foreground, explicitly user-initiated actions (pull-to-refresh, opening a match) may use a small priority reserve so the human always wins over the background.

Testability: inject the clock (the view model already takes `now: () -> Date`) and an in-memory ledger so a unit test can simulate a day of mixed app/widget/background calls and assert the total never exceeds `dailyCap` and spacing never violates `minInterval`.

### App Group + Keychain access group

- **App Group** `group.com.halldorgislason.leikdagur`: holds (a) the day-cache snapshot file (`SharedDayStore`, written atomically), (b) the latest `QuotaSnapshot`, (c) preferences via `UserDefaults(suiteName:)` so the widget sees favorites / `hideFriendlies` / a "widget country" pref, and (d) the per-`DayKey` budget counter. Since you need shared `UserDefaults` for favorites anyway, **a single App Group is the least-ceremony choice** — it also grants keychain sharing on iOS.
- **Keychain access group** (e.g. `$(AppIdentifierPrefix)com.halldorgislason.leikdagur.shared`): added to the app, the background-fetch path, **and the widget extension** so app + `BGAppRefreshTask` + widget all read one key item — the widget needs it because it may fetch through `FetchGate`. Change `KeychainStore.baseQuery()` to include `kSecAttrAccessGroup` and (on macOS) `kSecUseDataProtectionKeychain: true`; set accessibility to `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` on iOS (device-bound, available to background after first unlock, never iCloud-synced). Keep `AfterFirstUnlock`-class accessibility so background work while locked can still read.
- **macOS Keychain migration (riskiest step):** moving the existing macOS item to an access group + data-protection keychain changes its identity. Do a one-time, idempotent, gated migration on first launch of the new build: read legacy item (no access group) → re-save into the shared group → delete legacy. Test on a build signed with the real team ID (`errSecMissingEntitlement` otherwise). **iOS starts fresh** (re-enter key) rather than attempting cross-platform Keychain sync — the iOS app uses the clean `…leikdagur` namespace while macOS keeps `com.halldorgislason.FootballAPI`.

### XcodeGen coexistence (keep macOS green throughout)

`project.yml` stays the source of truth. Order: (1) create `LeikdagurCore/Package.swift`; (2) `git mv` the layer files in and add `public`; (3) wire `packages: { LeikdagurCore: { path: LeikdagurCore } }` and add the dependency to `Leikdagur`, trimming its `sources:` to App/Views/LoginItem and adding `import LeikdagurCore`; (4) retarget tests to `import LeikdagurCore` / `swift test`; (5) `xcodegen generate` + build macOS — behaviorally identical; (6) only then add `LeikdagurMobile` and `LeikdagurWidgets`. Fill in `DEVELOPMENT_TEAM` (currently empty) before any sharing works.

## Feature surfaces

### (a) Home Screen widgets — the flagship

**Platform note (load-bearing):** Home Screen widgets are an iOS/iPadOS surface. The macOS app has no WidgetKit surface as a pure AppKit agent; widgets are a feature of the new iOS companion. On macOS they would only appear by running the iOS build on Apple Silicon — out of scope; the existing `MenuBarExtra` is macOS's native glanceable surface.

**Two widget kinds in one `WidgetBundle`** (independent reload budgets):
- `com.halldorgislason.FootballAPI.today` — favorites/country/league day widget. Families `.systemSmall` (one focus: a tracked league's next/live match or top favorite's next kickoff), `.systemMedium` (today across favorites, 3–4 rows, busiest first — mirrors the menu-bar panel, backed by `favoriteCountryMatches(limit:)`), `.systemLarge` (a country's full day or one league section, grouped via `leagueSections`).
- `com.halldorgislason.FootballAPI.match` — a single tracked match (small + accessory families), the natural home for a near-live scoreline.

**Configuration — App Intents.** Use `AppIntentConfiguration` + `AppIntentTimelineProvider` (not the legacy SiriKit `IntentConfiguration`). The configuration intent is a `WidgetConfigurationIntent` struct with `@Parameter`s: `mode` (favorites/country/league via `AppEnum`), `country` (`AppEntity` + `EntityQuery`, id = country name since `Country` has no numeric id), `league` (`AppEntity`, id = `League.id`), `dateMode` (today/tomorrow/liveOnly), `hideFriendlies` (maps 1:1 to `League.isFriendly` and `PreferencesStore.hideFriendlies`). **Crucially, the `EntityQuery` reads the App-Group cache, not the network** — configuration is offline, zero API cost. Seed sensible gallery presets via `AppIntentRecommendation` ("Today — Favorites", "Live now", one per favorite country).

**TimelineProvider.** `placeholder` returns a redacted skeleton (no I/O). `snapshot` reads the cache once, projects via `FixtureProjection`, returns one entry (no network — gallery/transient must be instant). `timeline` loads `SharedDayStore`; **if the cached day is stale and `FetchGate.tryAcquire(surface: .widget)` grants a token, it fetches via `URLSession` (Apple's *Making network requests in a widget extension*), writes the shared snapshot, and projects the fresh data; otherwise it projects the cached snapshot** — either way it then generates entries ≥5 min apart at meaningful instants (now, each kickoff, each likely full-time). Reload policy by content: any live match → `.after(now + max(15min, FetchGate.minInterval))`; upcoming none-live → `.after(nextKickoff)`; finished/future stable day → `.after(nextLocalMidnight)`; cache empty/no-key/stale-and-denied → still a real state entry with `.after(30–60min)` to self-heal (**never `.never`** for no-data). Optionally set `relevance()` higher around kickoffs for Smart Stack float-up at no budget cost.

**States** (a single `WidgetState` enum, computed once): `.noKey` ("Add your API key in Leikdagur", deep-link `leikdagur://setup`); `.empty` ("No matches today for {scope}"); `.stale(asOf:)` (last-known-good dimmed + "Updated {relative}"); `.coldStart` (skeleton + "Open Leikdagur to load fixtures"). Never blank good data — mirrors `performLoad`'s catch-branch philosophy.

**Deep links.** `Link(destination:)` per row (system families) + `widgetURL(_:)` for the whole-widget tap target. Scheme: `leikdagur://match/{id}`, `leikdagur://country/{name}`, `leikdagur://day/{yyyy-MM-dd}`, `leikdagur://setup`. The iOS app handles them in `.onOpenURL`, routing into `selectedDate`/`selectedCountry`/`loadDetail(id:)` (the recent single-call hydrate maps cleanly to `leikdagur://match/{id}`). No network cost.

### (b) Lock Screen accessory widgets

Same cache, same `FetchGate`-mediated provider (accessory widgets rarely need their own token — they share whatever the Home Screen widget or app most recently fetched). Families and content:
- `.accessoryInline` — one line: `⚽ ARS 1–0 CHE 67'` (live) or `⚽ ARS–CHE 19:45` (upcoming) or `No fixtures today`.
- `.accessoryCircular` — a **count**, not a scoreline (no room for two names): live-favorite count over `AccessoryWidgetBackground()`, or a single tracked match's minute. When zero live, a next-kickoff countdown via `Text(kickoff, style: .timer)` — the one place you get "live" motion **for free, off-budget**, with no reload.
- `.accessoryRectangular` — the only family with room for a real list: 2–3 rows of `HOME–AWAY score/time`, top row promoting any live match.

Render for **monochrome/vibrant**: read `\.widgetRenderingMode`, encode meaning in weight/shape not color (no "green = win"), use `AccessoryWidgetBackground`, prefer Unicode regional-indicator flags (from `Country.code`) over bitmaps that flatten under tint. These appear in **StandBy** automatically — no dedicated work; just keep layouts legible at dim brightness.

### (c) Live Activities / Dynamic Island — honest verdict

**Verdict: defer to a clearly-scoped, opt-in Phase, framed as a best-effort second-screen feature — not real-time.** The reasoning is decisive: ActivityKit's *efficient* update path is APNs push (`pushType: .token`), which **requires a server you have deliberately chosen not to run**. Without push, updates come only from `Activity.update(_:)` while the app is foregrounded (or the sparse `BGAppRefreshTask` grace window). Each poll of `fixtureDetail(id:)` is one API request: a 90-minute match polled every 5 min ≈ 18–20 requests — **a fifth of the entire daily quota for one match**; every minute would consume nearly the whole day.

If/when shipped, the constrained-but-honest shape: start from match detail with `pushType: nil`; `ActivityAttributes` holds static identity (fixture id, league, team short codes, kickoff), `ContentState` holds volatile bits (goals, `elapsed`, phase, last `MatchEvent` string, `staleDate`); update locally on a 5-min default cadence, gated on `QuotaSnapshot.dailyRemaining` with a hard reserve (~15) and a visible "live updates paused — quota" state; mark `ActivityState.stale` when backgrounded; end at full-time with `.after(date)`. Use `Text(timerInterval:)` to tick the **clock** locally for free while the **score** only refreshes on a real fetch. `DynamicIsland(compactLeading: score, expanded: teams+clock+last-event, minimal: ⚽+score)`. UI copy must say "best-effort," or it reads as broken. Caps realistically to **one** concurrent followed match.

### (d) The iPhone/iPad app

Native iOS, **not Catalyst** (deliberate: keeps macOS a true menu-bar agent; reuses the model/VM layer, which is what matters). Single shared `FixturesViewModel` injected at the app root across iPad scenes (so the per-day `dayCache` protects the budget — two models would cold-fetch the same day and double spend).

- **Scene structure:** reuse `ContentView`'s `NavigationSplitView { CountrySidebarView } detail: { MatchListView }` nearly verbatim. On **iPad** it shows the balanced split (`.navigationSplitViewStyle(.balanced)`); on **iPhone** it auto-collapses to a stack — but the better iPhone primary surface is a single scrolling "today" view with the day-pager pinned and the country list reached via a toolbar picker/sheet bound to `viewModel.filteredCountries` / `selectedCountry`. Switching country is pure local derivation (`matchesForSelectedCountry`, `leagueSections`) — **zero API calls**, the headline reuse win.
- **Day paging / filters / favorites:** a segmented day-pager bound to `step(±1)` with `canStepBackward/Forward` gating + swipe + "Today" (`goToToday()`), `±7` clamp and `DisplayFormat.relativeDay` carry over. `hideFriendlies` `Toggle` in Settings re-projects cache (no fetch). Favorites via swipe/context menu → `PreferencesStore.toggleFavorite`. `.refreshable` → `load(forceRefresh: true)` is the primary intentional network trigger.
- **Onboarding:** full-screen `NavigationStack` when `!apiKeyStore.hasKey` — privacy explanation, `SecureField`, "get a free key" link, `APIKeyStore.update(_:)` → one `load()`, optionally one `status()` call to validate/show plan.
- **iPad multitasking:** `NavigationSplitView` handles Split View / Stage Manager / external-display resize automatically; size-class flips are free because the picker is data-driven; on `scenePhase == .active` do a budget-gated revalidation of today only.

## Phased roadmap

**Phase 0 — Extract `LeikdagurCore` (refactor, no behavior change).**
Scope: create the package, move the layer files, add `public`/`Codable`/`FixtureProjection`, wire into `project.yml`, retarget tests, regenerate, fill `DEVELOPMENT_TEAM`. *Exit:* macOS app builds and behaves identically; the full test suite passes via `swift test` on macOS and iOS.

**Phase 1 — iOS/iPadOS app (shippable on its own).**
Scope: `LeikdagurMobile` target, adaptive `NavigationSplitView` + iPhone today-feed, day-pager, country picker, onboarding, Settings, deep-link handler; iOS Keychain access-group change (fresh key on iOS). *Exit:* a person can enter a key and browse fixtures by country/date on iPhone and iPad, fully reusing `FixturesViewModel`; budget unchanged from macOS behavior.

**Phase 2 — The `FetchGate` + shared-cache backbone (lands before any always-on surface).**
Scope: App Group; `SharedDayStore` + `WidgetSnapshot` (`Codable`, App-Group file, atomic); the cross-process `FetchGate` ledger (`NSFileCoordinator`-guarded) with `minInterval`/`dailyCap`/per-surface caps + `BudgetBand` integration; route the app's existing fetches through the gate; hook `FixturesViewModel.present(...)` (today) to write snapshot + `reloadTimelines`; `BGAppRefreshTask` registration that also acquires via the gate; "Updated HH:mm" surfacing. *Exit:* every network call goes through one gate; a request-count test over a simulated day of mixed app/background/widget calls proves the total stays ≤ `dailyCap` and spacing ≥ `minInterval`.

**Phase 3 — Home Screen widget (the flagship).**
Scope: `LeikdagurWidgets` extension; `WidgetBundle` with `today` + `match` kinds; `AppIntentConfiguration` (country/league/favorites/date-mode/hideFriendlies) with cache-backed `EntityQuery`; `AppIntentTimelineProvider` reading `SharedDayStore` only; system families; `WidgetState` states; deep links; gallery recommendations. *Exit:* configurable widgets render from cache, never fetch; multi-instance install spends zero extra API calls; deep links route correctly.

**Phase 4 — Lock Screen accessory widgets.**
Scope: `.accessoryInline/.accessoryCircular/.accessoryRectangular` for both kinds; vibrant/tint-safe layouts; countdown via dynamic dates; StandBy verified as a free side-effect. *Exit:* accessory widgets render correctly tinted, fetch-free, on Lock Screen and StandBy.

**Phase 5 (optional, gated) — Live Activity + Control widget.**
Scope: opt-in local-update Live Activity for one followed match (quota-gated, `.stale` when backgrounded, "best-effort" copy); optionally a `StaticControlConfiguration` "open today's fixtures"/"start live activity" control (App Intent, zero API cost). *Exit:* a followed live match shows a coarse, honestly-labeled scoreline; control launches/intents only, never displays data.

## Risks & open questions

**Risks**
- **Keychain migration on macOS** is the riskiest single step (access group + data-protection keychain change item identity → could force key re-entry). Mitigate with the gated, idempotent read-legacy→re-save→delete dance, tested under real signing.
- **Quota starvation between surfaces** — the App-Group cache + `FetchGate` is load-bearing; without it an always-on widget locks the user out of their own app.
- **Cross-process race on the `FetchGate` ledger** — app and widget are separate processes; an unguarded read-modify-write could let both spend the "last" token and exceed the cap. Mitigate with `NSFileCoordinator` barrier writes (or an `flock` lock file) around every ledger mutation; never back the ledger with plain `UserDefaults` RMW. Cover with a concurrent-acquire test.
- **Background refresh is opportunistic, not guaranteed** (Low Power Mode, throttling); widgets can be hours stale if the app is rarely opened. Mitigate with honest "Updated HH:mm" and refresh-on-open as the reliable path.
- **`@MainActor` accidental capture in `getTimeline`** — avoided by the `FixtureProjection` split.
- **Tinted accessory rendering loses color semantics** — re-encode in weight/shape.
- **Cache schema drift** — version `WidgetSnapshot` (`schemaVersion`) since app and extension update independently.
- **App Store review for an API-key-required app:** the app is non-functional until the user supplies a third-party key, which can trigger rejection. Mitigate: provide demo/review credentials in App Review notes; make onboarding clearly explain the free key and link to api-football.com; ensure all surfaces render a graceful "Open Leikdagur to set up" state rather than an error or blank screen; state the privacy posture (key stays in Keychain, no servers, no tracking) explicitly in the review notes and the listing.
- **macOS/iOS shared-build coexistence under XcodeGen:** `project.yml` remains the single source of truth; the package is consumed by all targets but per-platform code stays gated behind `#if os(...)` (`LoginItem`, `AppSupport`, `PreferencesStore.launchAtLogin`, the Keychain access-group additions). Empty `DEVELOPMENT_TEAM` must be filled before any App Group / access-group / widget sharing resolves. Keep the macOS build green at each step by adding iOS targets only after Phase 0 lands.

**Open questions**
1. iOS deployment floor — `.iOS(.v17)` for clean `AppEntity`/`AppIntentConfiguration` ergonomics, or target the current generation to unlock newer WidgetKit/ActivityKit/Control widgets? (Recommendation: target current generation; floor at 17.)
2. Confirm iOS starts with a fresh Keychain key (no cross-platform sync) and the `…leikdagur` App Group namespace while macOS keeps `com.halldorgislason.FootballAPI`.
3. Background cadence: confirm the ~20–25/day cap and a waking-hours window (pause overnight to save budget?).
4. Does `/fixtures` mapping populate `League.season` (needed for any future standings deep-link)?
5. Live Activity in v1 (opt-in best-effort) or deferred to the key-gated roadmap? (Recommendation: defer.)
6. iPad UX: full three-column browser, or mirror the iPhone "today feed + picker" for consistency?

## Build this first

**Do Phase 0 (extract `LeikdagurCore`) then Phase 1 (the iOS/iPadOS app), in that order — and nothing else until they ship.** Phase 0 is a pure, test-backed refactor that keeps the macOS app byte-for-byte behaviorally identical while turning the existing model/networking/view-model layer into the reusable spine every later surface depends on. Phase 1 then delivers a complete, shippable iOS product on top of that spine with no new budget risk (it reuses the exact fetch/cache logic the macOS app already runs). Only once the app exists do you add Phase 2's budget backbone, and only after that the always-on widget surfaces — because the single-fetcher + shared-cache contract must be in place and verified before any widget is allowed to exist. Resist building the widget first: without the backbone it cannot respect the 100-requests/day ceiling, and that ceiling — not the UI — is the real product.
