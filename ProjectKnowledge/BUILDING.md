# Building and running Leikdagur

> **Status: Current.** Maintained against the code. Disagreement with the code is a bug in this document.

Everything needed to get from a fresh clone to a running app on a Mac, in the iOS Simulator, or on your own iPhone, iPad and Apple Watch. For how to *use* the apps once they run, see [USER-GUIDE.md](USER-GUIDE.md).

## Requirements

| | |
|---|---|
| **Mac with Xcode 16 or newer** | Swift 6 with strict concurrency in every target. |
| **[XcodeGen](https://github.com/yonaskolb/XcodeGen)** | `brew install xcodegen`. The `.xcodeproj` bundles are generated, not committed. |
| **An API-Football key** | Free at [dashboard.api-football.com](https://dashboard.api-football.com/register). Needed to *use* the apps, not to build them or run the tests. |
| **An Apple developer team** | Only for real iOS, iPadOS and watchOS devices. Not needed for the Mac app or the simulator. |

There are no third-party packages to resolve. The only dependency is the local Swift package `LeikdagurCore`, which every target links.

## Clone and generate

```bash
git clone https://github.com/halldorg/Leikdagur.git
cd Leikdagur

xcodegen generate                          # → Leikdagur.xcodeproj        (macOS app)
xcodegen generate --spec project-ios.yml   # → LeikdagurMobile.xcodeproj  (iOS, widgets, watch, complications)
```

| Spec | Project | Schemes |
|---|---|---|
| `project.yml` | `Leikdagur.xcodeproj` | `Leikdagur` (the Mac app) |
| `project-ios.yml` | `LeikdagurMobile.xcodeproj` | `Leikdagur` (iOS app, embeds everything else), `LeikdagurWidgets`, `LeikdagurWatch`, `LeikdagurWatchWidgets` |

Generating the iOS project also writes four `Info.plist` files (one per iOS/watchOS target). They are gitignored along with the projects.

> **Never edit a `.xcodeproj` directly.** The next `xcodegen generate` discards the change without a word. Edit the YAML spec and regenerate. Re-run the generate commands whenever you pull a change to either spec or add or remove a source file.

## Run the Mac app

1. Open `Leikdagur.xcodeproj`.
2. Select the **Leikdagur** scheme and **My Mac**, then press ⌘R.

The spec leaves the team empty, and the app then signs with **Sign to Run Locally** (an ad-hoc signature), which is enough to run it on the Mac that built it. A football appears in the menu bar. With no key saved yet, the browser window opens once so you can add one.

Things worth knowing:

- **It is a menu-bar agent.** No Dock icon and no window until you choose *Open Leikdagur* in the panel. Closing that window returns it to the menu bar; quit with the power button in the panel.
- **The bundle identifier is `io.halldor.FootballAPI`**, the project's original name. It is kept so that the Keychain item, saved favorites and the login-item registration carry over between builds.
- **It is not sandboxed.** That is fine for a build you run yourself and would have to change for the Mac App Store.
- **To keep a copy outside Xcode**, use *Product → Show Build Folder in Finder* and copy `Leikdagur.app` to `/Applications`. *Launch at login* (Settings → General) registers whichever copy is running.
- With an ad-hoc signature macOS can ask again for access to the saved key after a rebuild, because each build is a new identity to the Keychain. Setting your own team under *Signing & Capabilities* gives the app a stable identity.

## Run in the iOS Simulator

1. Open `LeikdagurMobile.xcodeproj`.
2. Select the **Leikdagur** scheme and any iPhone or iPad simulator, then press ⌘R.

The **Leikdagur** scheme builds four targets in one go: the iOS app, the widget extension, the watch app and the watch complications. Simulator builds need no provisioning profile. If Xcode stops on a signing error because it cannot find the team pinned in the spec, choose your own team for the targets under *Signing & Capabilities* (any Apple ID will do for the simulator).

To try the widgets, run the app once, add a key and at least one favorite country, then add the widget from the simulator's Home Screen. Widgets draw only what the app has already loaded.

## Run on your own iPhone, iPad or Apple Watch

Bundle identifiers and App Group identifiers are unique across all Apple developer teams. The ones in this repository are registered to the maintainer's team, so Xcode cannot provision them for yours. Change these to identifiers of your own, then regenerate:

**In `project-ios.yml`**

| Setting | Shipped value | Change to |
|---|---|---|
| `DEVELOPMENT_TEAM` | the maintainer's team ID | your team ID |
| iOS app `PRODUCT_BUNDLE_IDENTIFIER` | `io.halldor.leikdagur` | e.g. `com.example.leikdagur` |
| Widgets `PRODUCT_BUNDLE_IDENTIFIER` | `io.halldor.leikdagur.widgets` | *your app id* + `.widgets` |
| Watch app `PRODUCT_BUNDLE_IDENTIFIER` | `io.halldor.leikdagur.watchkitapp` | *your app id* + `.watchkitapp` |
| Complications `PRODUCT_BUNDLE_IDENTIFIER` | `io.halldor.leikdagur.watchkitapp.widgets` | *your watch app id* + `.widgets` |
| `WKCompanionAppBundleIdentifier` | `io.halldor.leikdagur` | your iOS app id |

The prefixes matter: an extension's identifier must start with its host app's, and the watch app's must start with the iOS app's.

**The App Group** — `group.io.halldor.leikdagur` appears in five places and all five must agree:

- `Sources-iOS/Leikdagur.entitlements`
- `Sources-Widgets/LeikdagurWidgets.entitlements`
- `Sources-Watch/LeikdagurWatch.entitlements`
- `Sources-WatchWidgets/LeikdagurWatchWidgets.entitlements`
- `SharedContainer.appGroupID` in `LeikdagurCore/Sources/LeikdagurCore/Shared/SharedContainer.swift`

The App Group is how the widgets and complications get their data. If the app and an extension disagree about it, nothing crashes — the widget simply never receives a snapshot. The Home Screen widget says so with a "Not shared" message.

Then:

```bash
xcodegen generate --spec project-ios.yml
open LeikdagurMobile.xcodeproj
```

Select the **Leikdagur** scheme and your iPhone, and run. With automatic signing Xcode registers the identifiers and the App Group for your team on the first build.

To keep these local edits out of your commits:

```bash
git update-index --skip-worktree project-ios.yml
```

(XcodeGen does not expand environment variables in spec values, so there is no `DEV_TEAM=…` shortcut.)

### The watch app

The watch app is embedded in the iOS app, so installing the iOS app on a phone with a paired watch offers the watch app too. You can also run the **LeikdagurWatch** scheme straight to a watch.

The watch has no key entry of its own. It receives the API key and your favorites from the iPhone app over WatchConnectivity, so the iPhone app must have been opened, with a key saved, at least once. Until then the watch shows *Open Leikdagur on your iPhone*.

### Running a widget or complication scheme directly

The **LeikdagurWidgets** and **LeikdagurWatchWidgets** schemes exist for debugging an extension on its own. Each sets the `_XCWidgetKind` environment variable so Xcode knows which widget to show:

| Scheme | Default kind | Other kinds |
|---|---|---|
| `LeikdagurWidgets` | `io.halldor.leikdagur.today` | `io.halldor.leikdagur.lockscreen` |
| `LeikdagurWatchWidgets` | `io.halldor.leikdagur.watch.complication` | — |

For everyday work run the **Leikdagur** scheme instead.

## Build from the command line

These are the commands CI runs. Neither needs a signing identity.

```bash
# macOS app
xcodebuild -project Leikdagur.xcodeproj -scheme Leikdagur \
  CODE_SIGNING_ALLOWED=NO build

# iOS app, widgets, watch app and complications
xcodebuild -project LeikdagurMobile.xcodeproj -scheme Leikdagur \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## Run the tests

```bash
swift test --package-path LeikdagurCore
```

All tests live in the `LeikdagurCore` package and run on the Mac directly: no simulator, no signing, no API key, and no network — every test goes through a mock service. To run one suite, add `--filter`, for example `--filter FixturesPagingTests`.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| A change you made in Xcode's project editor disappeared | The project was regenerated. Make the change in `project.yml` or `project-ios.yml` instead. |
| A new source file isn't compiled | Regenerate — the specs pick up files by folder, at generate time. |
| "Failed to register bundle identifier" or a provisioning error on a device build | The identifiers still belong to the maintainer's team. See [Run on your own iPhone, iPad or Apple Watch](#run-on-your-own-iphone-ipad-or-apple-watch). |
| The Home Screen widget says "Not shared" | The App Group did not resolve in the widget. Check that all five places listed above carry the same group and that the group is enabled for both the app and the extension. |
| The widget says "Open Leikdagur" | It has no snapshot for today yet. Open the app with a key and a favorite set; it writes one on every load. |
| Running a widget scheme fails with "_XCWidgetKind not specified" | The project was regenerated without the shared schemes, or Xcode selected a stale scheme. Regenerate and pick **Leikdagur**. |
| The watch stays on "Open Leikdagur on your iPhone" | The phone app has no key yet, or the two have not been in range since it was saved. Open the phone app with the watch nearby. |
| The Mac app launches but nothing appears | Look in the menu bar for the football — there is no Dock icon by design. |
| Every load fails with "The API key was rejected" | The key was pasted incompletely or has been regenerated. Paste it again in Settings. |

## Where to go next

- [USER-GUIDE.md](USER-GUIDE.md) — using the apps.
- [ARCHITECTURE.md](ARCHITECTURE.md) — how the code is put together, including how to point it at another provider.
- [CONTRIBUTING.md](../CONTRIBUTING.md) — what kind of change fits, and what CI checks.
