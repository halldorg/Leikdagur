# Contributing to Leikdagur

Thanks for taking a look. This is a small, single-maintainer project with a deliberately narrow scope, so the most useful thing to know up front is what it is and isn't trying to be.

## What this project is

A football fixtures app for macOS, iOS/iPadOS, and watchOS, built on API-Football with the user's own key. Three constraints shape almost every decision:

1. **The free API tier allows 100 requests per day.** Any change that spends more requests needs to justify itself against that ceiling. See [Request frugality](ProjectKnowledge/ARCHITECTURE.md#request-frugality).
2. **Zero third-party dependencies.** In any target, including tests. A PR adding a package will be declined unless it removes more code than it adds and there's no reasonable alternative.
3. **Nothing leaves the device except API-Football calls.** No analytics, no telemetry, no crash reporting, no remote config.

If you're planning anything more than a bug fix, open an issue first. It saves us both the disappointment of a well-built PR that doesn't fit.

## Setup

You need **Xcode 16 or newer** (developed on Xcode 26, Swift 6) and XcodeGen:

```bash
brew install xcodegen
```

The `.xcodeproj` files are **generated, not committed**. `project.yml` and `project-ios.yml` are the source of truth.

```bash
git clone https://github.com/halldorg/Leikdagur.git
cd Leikdagur

# macOS app
xcodegen generate                        # → Leikdagur.xcodeproj
open Leikdagur.xcodeproj

# iOS + watchOS apps (one project, four targets)
xcodegen generate --spec project-ios.yml # → LeikdagurMobile.xcodeproj
open LeikdagurMobile.xcodeproj
```

In `LeikdagurMobile.xcodeproj`, run the **`Leikdagur`** scheme. It builds the iOS app, the widget extension, the watch app, and the complications together — the watch app rides along inside the iOS bundle.

[BUILDING.md](ProjectKnowledge/BUILDING.md) has the full version of everything in this section, including what to change to run on your own devices.

> **Never edit the `.xcodeproj` directly.** Regenerating will silently discard your change. Edit the YAML spec instead. Both `.xcodeproj` bundles and the `Info.plist` files XcodeGen writes are gitignored for the same reason.

### Signing

**To build and run, you don't need to sign at all** — the simulator works without a team:

```bash
xcodebuild -project LeikdagurMobile.xcodeproj -scheme Leikdagur \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

**To run on a real device**, note that `project-ios.yml` pins the maintainer's `DEVELOPMENT_TEAM`. A team ID isn't a secret, and pinning it is deliberate — leaving it blank made every regenerate wipe signing, which breaks watch installs. But it isn't your team, so pick one:

- Set your own team in Xcode under **Signing & Capabilities** after generating. This sticks until the next `xcodegen generate`.
- Or change the one line in `project-ios.yml` locally and keep it out of your commits:
  ```bash
  git update-index --skip-worktree project-ios.yml
  ```

(XcodeGen doesn't expand environment variables in spec values, so there's no `DEV_TEAM=…` shortcut — it would be written into the project literally.)

The team alone is not enough for someone other than the maintainer: the bundle identifiers and the App Group are registered to the maintainer's team too. The list of what to change is in [BUILDING.md](ProjectKnowledge/BUILDING.md#run-on-your-own-iphone-ipad-or-apple-watch).

### Running it

You need an API-Football key — [get a free one](https://dashboard.api-football.com/register) (100 requests/day). The app asks for it on first launch and stores it in the Keychain. There is no fixture data checked into the repo and no offline mode; the app needs a real key to show real matches.

## Tests

```bash
swift test --package-path LeikdagurCore
```

172 tests across 23 suites, all in `LeikdagurCore`, all runnable without a simulator or a signing identity. They cover the API mapper's edge cases, error classification, caching and day-rollover rules, widget projections, watch sync payloads, and goal detection.

This is deliberate: logic that matters lives in the package, not in views, so it can be tested cheaply. **A PR that adds behavior to `LeikdagurCore` should add tests.** A PR that only touches SwiftUI views generally can't be, and that's fine.

Tests use [Swift Testing](https://developer.apple.com/documentation/testing) (`@Test`, `#expect`), not XCTest. `MockFootballService` in `Tests/…/Support/Doubles.swift` is the seam for anything that would otherwise hit the network — **no test may make a real API call.**

## What CI checks

`.github/workflows/ci.yml` runs on every push to `main` and every PR:

1. `swift test --package-path LeikdagurCore`
2. `xcodegen generate` for both specs
3. `xcodebuild` for the macOS app
4. `xcodebuild` for the iOS scheme (which covers the widgets, watch app, and complications)

Both builds are currently **warning-free**. Please keep them that way.

## Code style

Match the surrounding code. Briefly:

- Swift 6 strict concurrency across every target. `@unchecked Sendable` is acceptable where genuinely needed, but the mutable state must be behind a lock and the invariant documented at the declaration.
- `// MARK: -` to separate sections.
- `@MainActor` `@Observable` classes for UI-facing state.
- Log with emoji markers (`❌`, `✅`).
- **Comments explain why, not what.** This codebase leans on doc comments that record the reasoning behind a non-obvious decision — why cancellation refunds a budget token, why the favorites list is stored unfiltered, why the macOS bundle id still says `FootballAPI`. That's the house style; a comment restating the code isn't.

Commit messages follow the same principle: say why the change was made, not what changed. The diff already says what changed.

## Where things live

| Path | What |
|---|---|
| `LeikdagurCore/` | Shared Swift package — models, networking, view models, all tests |
| `Sources/` | macOS app (menu bar + browser window) |
| `Sources-iOS/` | iOS/iPadOS app |
| `Sources-Widgets/` | iOS Home Screen and Lock Screen widgets |
| `Sources-Watch/` | watchOS app |
| `Sources-WatchWidgets/` | Watch face complications |
| `Tools/` | Standalone scripts for generating app icons |
| `ProjectKnowledge/` | Design documents — start with [ARCHITECTURE.md](ProjectKnowledge/ARCHITECTURE.md) |

## Reporting bugs

Include your platform and OS version, what you expected, and what happened. If the API was involved, the error the app displayed is more useful than a screenshot of an empty list.

**Never paste your API key into an issue, a PR, a log excerpt, or a screenshot.** See [SECURITY.md](SECURITY.md).

## Security

Please don't open a public issue for a security problem — see [SECURITY.md](SECURITY.md) for how to report one.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
