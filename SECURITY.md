# Security

## Reporting a vulnerability

Please report security issues privately, not as a public GitHub issue.

Use GitHub's [private vulnerability reporting](https://github.com/halldorg/Leikdagur/security/advisories/new) on this repository. If that isn't available to you, open a normal issue saying only that you have a security report and asking for a contact address — **no details**.

Please include what you'd expect: the platform and version, what an attacker can do, and the steps to reproduce it. This is a single-maintainer hobby project with no bug-bounty program and no guaranteed response window, but reports are read and taken seriously.

## Never share your API key

**Do not paste your API-Football key into an issue, a pull request, a log excerpt, a screenshot, or a commit.** It's tied to your account and your daily quota.

If you think you've exposed a key, revoke and regenerate it at [dashboard.api-football.com](https://dashboard.api-football.com). Rotating it is free and instant; the app will simply ask for the new one.

Contributors editing `ProjectKnowledge/AppStore-Submission.md` should note that it contains a *placeholder* for a demo reviewer key. It must stay a placeholder — the real value belongs in App Store Connect's review-notes field, which is not public.

## What the app does with your key

- It's stored in the **Keychain** as a generic-password item (`service: io.halldor.FootballAPI`, `account: api-football-key`), added with `kSecAttrAccessibleAfterFirstUnlock`.
- It's sent as the `x-apisports-key` header to API-Football over HTTPS, and nowhere else.
- If you use the Apple Watch app, it's transferred to your watch via **WatchConnectivity** (`updateApplicationContext`), because Keychain items and App Group containers don't cross the phone↔watch boundary. WatchConnectivity persists the latest application context in its own container on both devices — so once a watch is paired, a copy of the key rests outside the Keychain on both.
- It is never logged. The one log line that mentions it prints only whether a key was present, never its value.
- Deleting it in Settings removes the Keychain item.

## What the app does with everything else

There is no analytics, no telemetry, no crash reporting, no remote configuration, and no third-party SDK in any target. Favorites and display preferences live in `UserDefaults` and an App Group container on your device.

The app makes network requests to exactly two hosts:

| Host | When |
|---|---|
| `v3.football.api-sports.io` | Every fixture, country, status, and match-detail request |
| API-Football's media CDN | **Only if** you turn on "Show team crests" in Settings — off by default |

## Scope

In-scope: anything that could expose a user's API key, cause the app to contact a host it shouldn't, or let another process on the device read data it shouldn't through the App Group or Keychain items.

Out of scope: vulnerabilities in API-Football itself (report those to [api-football.com](https://www.api-football.com)), and the accuracy of fixture data, which comes from a third party.

## Supported versions

This project has not yet made a tagged release. Until it does, only the current `main` branch is supported.
