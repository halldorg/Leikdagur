# Leikdagur

[![CI](https://github.com/halldorg/Leikdagur/actions/workflows/ci.yml/badge.svg)](https://github.com/halldorg/Leikdagur/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Platforms](https://img.shields.io/badge/platforms-macOS%2014%20%C2%B7%20iOS%2017%20%C2%B7%20watchOS%2010-lightgrey.svg)

**Match day, everywhere you glance.** Football fixtures for the macOS menu bar, iPhone & iPad, and Apple Watch — favorites-first, live scores, widgets, and complications. Powered by [API-Football v3](https://www.api-football.com) with **your own free key**.

*Leikdagur* is Icelandic for "match day".

| Platform | What you get |
|---|---|
| **macOS 14+** | Menu-bar panel with your favorite countries' games today (day paging ±7), full browser window, match detail (events · lineups · stats), launch at login |
| **iOS / iPadOS 17+** | Favorites-first app, Home Screen widget (per-country configurable), Lock Screen widgets, budget-aware background refresh |
| **watchOS 10+** | Live favorite games at a glance, next kickoffs with countdowns, goal haptics, watch-face complications — no timers or background fetch; it loads when there is something new to show, or when you tap ↻ or shake your wrist |

> **Leikdagur is built from source.** It is not on the App Store. You need a Mac with Xcode and a free API-Football key; everything else is in this repository.

**Contents:** [Get it running](#get-it-running) · [Using it](#using-it) · [The request budget](#the-request-budget) · [Architecture](#architecture) · [Tests](#tests) · [Documentation](#documentation) · [Contributing](#contributing)

## Get it running

### 1. What you need

- A Mac with **Xcode 16 or newer** (Swift 6).
- **[XcodeGen](https://github.com/yonaskolb/XcodeGen)** — the Xcode projects are generated from YAML specs, not committed.
- A free **API-Football key** from [dashboard.api-football.com](https://dashboard.api-football.com/register). The free plan allows 100 requests a day, which the apps are designed around.
- Only for a real iPhone, iPad or Apple Watch: an Apple developer team. The Mac app and the iOS Simulator need none.

### 2. Clone and generate the projects

```bash
brew install xcodegen

git clone https://github.com/halldorg/Leikdagur.git
cd Leikdagur

xcodegen generate                          # macOS app   → Leikdagur.xcodeproj
xcodegen generate --spec project-ios.yml   # iOS + watch → LeikdagurMobile.xcodeproj
```

### 3. Run it

**Mac.** Open `Leikdagur.xcodeproj` and press ⌘R. It builds with "Sign to Run Locally", so no team is needed. A football appears in the menu bar; there is no Dock icon until you open the browser window.

**iPhone or iPad Simulator.** Open `LeikdagurMobile.xcodeproj`, pick the **Leikdagur** scheme and a simulator, and press ⌘R. That one scheme builds the app, its widgets, the watch app and the complications together.

**A real iPhone, iPad or Apple Watch.** The bundle identifiers and App Group in the spec belong to the maintainer's developer team, so you change them to your own first — the short list is in [BUILDING.md](ProjectKnowledge/BUILDING.md#run-on-your-own-iphone-ipad-or-apple-watch).

### 4. Add your key

Each app asks for the key the first time it opens. Paste it and save. The key is stored in your Keychain and handed to a paired watch over WatchConnectivity — [SECURITY.md](SECURITY.md) says exactly where it rests.

Then pick **favorite countries**: they are what the menu-bar panel, the iOS main screen, the widgets and the watch all show.

Full build instructions, the command-line builds and troubleshooting are in **[BUILDING.md](ProjectKnowledge/BUILDING.md)**.

## Using it

| | How |
|---|---|
| **Add a favorite country** | Mac: right-click a country in the sidebar → *Add to Favorites*. iPhone/iPad: tap 🔍, then swipe a country to the right. The watch follows the phone. |
| **Change day** | Mac panel and iPhone: the ‹ › arrows, seven days either way; tap the day name to return to today. In the Mac panel ← → and T do the same. The Mac browser window has a full date picker. |
| **Open a match** | Click or tap it for the timeline, lineups and statistics, as far as the competition provides them. |
| **Refresh** | Mac: ↻ in the panel or the toolbar. iPhone/iPad: pull down. Watch: ↻, or shake your wrist. |
| **Add widgets** | iPhone/iPad Home Screen: *Today's Fixtures* (small, medium, large); edit it to narrow to one favorite. Lock Screen: *Fixtures*. Watch face: *Live Fixtures*. |
| **See what is left of today's 100 requests** | Mac: the footer of the panel, and Settings → Usage. iPhone/iPad: Settings → Usage & Plan. |
| **Hide friendlies, show club crests, launch at login** | Settings. Friendlies are hidden and crests are off until you change them. |

The complete walkthrough for each device — every screen, what each widget state means, and what to do when something shows nothing — is in **[USER-GUIDE.md](ProjectKnowledge/USER-GUIDE.md)**.

## The request budget

The free tier is 100 requests a day, shared by every device using your key, so every layer is built to spend as little as possible:

- **One `/fixtures?date=…` call fetches every fixture worldwide.** Country lists, favorites, and per-country views are all derived locally — switching countries costs **zero** requests.
- **Per-day caches** mean revisiting a day costs nothing; today quietly revalidates on a short TTL, and two triggers for the same day share one request. On the Mac the menu-bar panel and the browser window share one cache, so opening one after the other costs nothing.
- **Widgets and complications never fetch.** The apps write a shared snapshot (fixtures + your favorites + filters, versioned) into the App Group; every extension renders from it. The snapshot is scoped to your favorites *before* it's written, so a memory-capped extension decodes a few dozen fixtures instead of the day's ~1,500 worldwide.
- **A cross-process budget gate** (`FetchGate` + quota bands from the API's rate headers) keeps the iOS background refresh polite even near the daily limit.
- **The watch has no timers and no background fetch.** ↻ and a wrist shake always load. Bringing the app to the front loads the first board of the day, and after that only when a favorite is in play or due to have kicked off — at most every five minutes, and never when the day's requests are nearly gone.
- **Nothing shows a stale minute as live.** A widget or complication can sit on one snapshot for hours, so five minutes after it was loaded a live match keeps its score but trades the running minute for the time it was loaded (↻ 14:32).

## Architecture

```
LeikdagurCore/            Shared Swift package (macOS · iOS · watchOS, zero dependencies)
  Models/                 Match, League, Team, Country, MatchStatus, MatchDetail
  Networking/             FootballService protocol → APIFootballService (DTOs, mapper, typed errors)
  Security/               KeychainStore + observable APIKeyStore
  ViewModels/             FixturesViewModel (browse) · LiveBoardViewModel (watch)
  Shared/                 WidgetSnapshot store, pure widget projections, FetchGate, sync payload
  Support/                Timezone-aware formatting, PreferencesStore

Sources/                  macOS app          Sources-iOS/           iOS app
Sources-Widgets/          iOS widgets        Sources-Watch/         watch app
Sources-WatchWidgets/     complications
project.yml · project-ios.yml                XcodeGen specs (the .xcodeproj files are generated)
```

**[ProjectKnowledge/ARCHITECTURE.md](ProjectKnowledge/ARCHITECTURE.md) is the full tour** — the provider seam, the snapshot pipeline that lets widgets render without networking, the fetch gate, and where the API key lives.

Everything depends on the `FootballService` **protocol**; only one file knows the provider's host and one file knows its JSON shape. Swapping providers — or mocking for tests — is a one-line change at the composition root. (RapidAPI, for instance: point `baseURL` at `https://api-football-v1.p.rapidapi.com/v3` and swap the auth header to `x-rapidapi-key` + `x-rapidapi-host`.)

## Tests

```bash
swift test --package-path LeikdagurCore
```

180+ tests cover the mapper's edge cases, error classification (API-Football reports auth/quota errors inside HTTP 200 bodies), caching and day-rollover rules, the request-sharing rules, widget projections, watch sync payloads, and goal detection. They need no simulator, no signing identity and no API key.

## Documentation

| | |
|---|---|
| **[BUILDING.md](ProjectKnowledge/BUILDING.md)** | Every way to build and run it, on a Mac, a simulator or your own devices |
| **[USER-GUIDE.md](ProjectKnowledge/USER-GUIDE.md)** | How to use the Mac app, the iPhone/iPad app, the widgets and the watch app |
| **[ARCHITECTURE.md](ProjectKnowledge/ARCHITECTURE.md)** | How the shipped app works |
| **[CONTRIBUTING.md](CONTRIBUTING.md)** | What fits the project, tests, code style, what CI checks |
| **[SECURITY.md](SECURITY.md)** | Where your API key lives, which hosts the app contacts, and how to report a vulnerability |
| **[ProjectKnowledge/](ProjectKnowledge/)** | Dated design records from building it, each labelled with what shipped and what didn't |

The API research in [API-Key-Capabilities-Exploration.md](ProjectKnowledge/API-Key-Capabilities-Exploration.md) may be useful even if you never run this app: it establishes that API-Football plans **don't** gate endpoints — every tier including Free can call everything, and only request volume and historical depth vary.

## Contributing

Bug reports and PRs are welcome — please read [CONTRIBUTING.md](CONTRIBUTING.md) first, and open an issue before starting anything larger than a bug fix. Three constraints shape what fits: the 100 requests/day free tier, zero third-party dependencies, and no network calls to anything but API-Football.

**Never paste your API key into an issue or PR.**

## License

[MIT](LICENSE). Club names and fixture data belong to their respective owners; data is provided by API-Football under your own account and their terms.
