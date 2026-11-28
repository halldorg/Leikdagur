# Feature Plan — Menu Bar Mode

> **Status: Shipped.** Prepared 2026-06-14 and built as written — the activation-policy mechanism described here (`.accessory` at launch, promoting to `.regular` only while the browser window is open) is exactly what the macOS app does today. One thing has since been generalized: the "default country" this plan assumes, singular, became a set of **favorite countries**. For the shipped design, see **[ARCHITECTURE.md](ARCHITECTURE.md)**.

**Prepared:** 2026-06-14
**Status:** Approved for implementation (decisions confirmed with owner)
**Scope:** Add a menu-bar presence and make it the app's default launch mode; keep the existing window as an on-demand "browser."

---

## 1. Goal & confirmed behavior

The app becomes a **menu-bar-first** macOS app:

| Decision | Choice |
|---|---|
| **Launch mode** | Starts as a menu-bar agent — **no Dock icon, no window**. Just a ⚽ status item. |
| **Menu content** | Clicking the status item opens a panel showing **all of today's fixtures for the default country**, grouped by league. |
| **Dock icon** | Appears **only while the browser window is open** (app switches to a regular app), and hides again when the window closes. |
| **No default set** | Panel shows a **hint** ("No default country — open Football and pick one"); no matches until a default is chosen. |
| **Refresh** | **Manual only** — loads when the panel first appears and via a Refresh button. **No background polling** (protects the 100 req/day budget). |
| **Browser** | A button in the panel opens the existing full UI (`ContentView`) in a window for date/country browsing. |

---

## 2. Architecture

### Scenes (SwiftUI-first)

```
FootballAPIApp
├── MenuBarExtra (.window style)     → MenuBarContentView   [the default mode]
└── Window("Football", id: browser)  → ContentView          [opened on demand]
```

- **`MenuBarExtra`** with `.menuBarExtraStyle(.window)` hosts a rich SwiftUI panel (list with league sections), not a plain text menu.
- **`Window`** (single, id-based) hosts the unchanged `ContentView`. Because the app launches as an `.accessory` agent (see below), this window does **not** auto-open at launch — verified empirically (0 windows at launch). It is created on demand with `openWindow(id:)`. (This avoids needing the macOS-15-only `.defaultLaunchBehavior(.suppressed)`, keeping the 14.0 floor.)

### Activation policy (the menu-bar-first mechanism)

A tiny `AppDelegate` (`@NSApplicationDelegateAdaptor`) — the only AppKit needed:

- `applicationWillFinishLaunching` → `NSApp.setActivationPolicy(.accessory)` — no Dock icon at launch.
- `applicationShouldTerminateAfterLastWindowClosed` → `false` — closing the browser returns to menu-bar-only instead of quitting.
- **Open browser**: set `.regular` → `openWindow(id:)` → `NSApp.activate()` (Dock icon + app menu appear, ⌘-Tab works).
- **Close browser**: `ContentView.onDisappear` → back to `.accessory`.

### Data flow

- **Two `FixturesViewModel` instances**, sharing one `APIFootballService` and the `APIKeyStore`/`PreferencesStore`:
  - `menuModel` — pinned to **today**, snapped to the **default country**. Drives the panel.
  - `browserModel` — free date/country navigation. Drives `ContentView` (unchanged).
- The menu panel reuses the model's existing `leagueSections`/`selectedCountry` derivation — **no new view-model logic**, and it's already unit-tested.
- On each panel refresh: `menuModel.preferredCountryName = preferences.defaultCountryName; menuModel.selectedDate = Date()` then `load()` — so it always reflects the current default and current day.

> **Known v1 trade-off:** the menu (today) and the browser (today) fetch today's fixtures independently → up to 2 requests for the same data. Acceptable for v1; see Follow-ups for the shared date-cache that eliminates it.

---

## 3. New / changed files

| File | Change |
|---|---|
| `Sources/App/FootballAPIApp.swift` | Rewrite: `MenuBarExtra` + `Window` scenes, two view models, delegate adaptor. |
| `Sources/App/AppSupport.swift` | New: `AppDelegate` (activation policy) + `WindowID` constants. |
| `Sources/Views/MenuBarContentView.swift` | New: the panel (header, state-driven content, footer). Reuses `MatchRowView`/`CrestImage`. |
| `ContentView`, `SettingsView`, view models, networking | **Unchanged.** Onboarding/Settings still reached through the browser. |

The test target excludes `App/` and `Views/`, so the existing 50 tests are unaffected.

---

## 4. Panel UX

```
┌──────────────────────────────┐
│ ⚽  England            🏴      │   header: default country + today's date
│    Saturday, 14 June 2026     │
├──────────────────────────────┤
│ Premier League                │   league section
│  15:00  Arsenal   vs  Chelsea │   reused MatchRowView
│  17:30  Spurs     2 - 1  …     │
│ Championship                   │
│  ...                           │
├──────────────────────────────┤
│ [Open Football]   ⟳    ⏻       │   footer: open browser / refresh / quit
└──────────────────────────────┘
```

**States:** no key → "open Football to add your key"; no default → hint; loading → spinner; failed → message; empty → "No fixtures in {country} today"; loaded → list.

---

## 5. Edge cases

- **No API key** → panel prompts to open the browser (which shows onboarding → Settings).
- **Default country has no fixtures today** → "No fixtures in {country} today" (consistent with the browser's empty-day rule).
- **Default changed while panel closed** → reconciled on next open (refresh re-reads `preferences`).
- **Past midnight** → `selectedDate = Date()` on each refresh keeps "today" current.
- **Quit** → explicit "Quit" button (no Dock icon to quit from).

---

## 6. Testing & verification

- **Unit:** existing `FixturesViewModel` suite already covers the menu's data derivation (default-country snapping, today's `leagueSections`, graceful degradation). No new logic to unit-test; the panel is presentation.
- **Manual/CI build:** `xcodegen generate` + `xcodebuild build` must succeed; unit suite stays green.
- **Launch verification:** launch the built app → screenshot → confirm ⚽ status item present and **no window at launch** (menu-bar-first). Confirm "Open Football" opens the window and a Dock icon appears.

---

## 7. Follow-ups (out of scope for v1)

1. **Shared date-keyed fixtures cache** (with refresh invalidation) so menu + browser don't double-fetch today — also delivers the executive report's "same-day cache" item.
2. **Refresh on every panel open** if SwiftUI's `.task` doesn't re-fire per open (fall back to an `NSWindow`-visibility observer).
3. **`LSUIElement` in Info.plist** to remove any launch-time Dock flicker (currently handled at runtime).
4. **Live auto-refresh** (budget-aware, only while matches are live) — deferred per the manual-refresh decision.
5. **Compact menu row** if the reused `MatchRowView` is too wide for the panel.
6. **Live count badge** on the status item (e.g. ⚽ 3) when matches are in play.
