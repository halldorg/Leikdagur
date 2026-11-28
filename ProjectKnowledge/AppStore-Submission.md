# App Store submission pack — Leikdagur (iOS + watchOS, free)

> **Status: Working checklist.** Draft copy for an App Store Connect record, filled in as submission approaches.
>
> ⚠️ **Never paste a real API key into this file.** This repository is public. The demo key for App Review goes into App Store Connect's own review-notes field, which is not.

Working drafts for the App Store Connect record. Fill the placeholders (⟨…⟩) at submission time.

## App record

- **Name:** Leikdagur (fallback if taken: "Leikdagur — Match Day")
- **Bundle ID:** `io.halldor.leikdagur` (watch app `…​.watchkitapp` ships inside)
- **Price:** Free, no IAP
- **Category:** Sports
- **Age rating:** 4+
- **Privacy policy URL:** `https://corixa.io/leikdagur/privacy` (text below)

## App Review notes (paste into the "Notes" field)

> Leikdagur displays football fixtures from API-Football (api-football.com). Users
> supply their own free API key; the app ships none and has no accounts.
>
> **To review:** on first launch, paste this working API key when prompted:
> `⟨demo API-Football key⟩`
> Then add favorite countries (e.g. England, Spain) from the country list — the
> main screen, widgets, and the watch app all follow the favorites.
>
> The Apple Watch app receives the key automatically from the iPhone app; open
> the iPhone app once with the watch app installed. The watch refreshes only on
> user action (open, refresh button, or wrist shake) by design.
>
> No data is collected. The app contacts only api-football.com (and, if the
> user enables the optional "Show team crests" setting — off by default — the
> provider's media CDN for artwork).

## App Privacy questionnaire

**Data Not Collected** — no analytics, no tracking, no identifiers, no third-party SDKs. The API key is user-provided and stored in the device Keychain only (synced to the paired watch via WatchConnectivity).

## Privacy policy (publish at corixa.io/leikdagur/privacy)

> **Leikdagur Privacy Policy**
>
> Leikdagur does not collect, store, or transmit any personal data. There are no
> analytics, no advertising, no tracking, and no third-party frameworks.
>
> The app requests football fixture data directly from API-Football
> (api-football.com) using an API key that you provide. Your key is stored in
> your device's Keychain and, if you use the Apple Watch app, transferred to
> your watch over Apple's encrypted WatchConnectivity channel. It is never sent
> anywhere else. Requests to API-Football are governed by API-Football's own
> privacy policy and terms.
>
> If you enable the optional "Show team crests" setting (off by default), club
> artwork is loaded from API-Football's media server.
>
> Questions: ⟨contact email⟩

## Remaining pre-submission checklist

- [ ] **Fix the iOS Home Screen widget "no fixtures" bug** (release blocker)
- [ ] Verify "Leikdagur" name availability when creating the record
- [ ] Obtain a demo API key for the review notes (a dedicated free account, not the personal key)
- [ ] Read API-Football ToS once; note the conclusion here
- [ ] Screenshots: iPhone 6.9″, iPad 13″ (mandatory — app supports iPad), watch (optional)
- [ ] Publish the privacy policy page
- [ ] TestFlight round on personal iPhone + Ultra
- [ ] Archive → validate → submit (export compliance is pre-answered via `ITSAppUsesNonExemptEncryption`)

## Export compliance / signing (already in the repo)

- `ITSAppUsesNonExemptEncryption: false` in both app Info.plists (HTTPS-only exemption)
- `DEVELOPMENT_TEAM` pinned in `project-ios.yml` so regenerates keep signing intact; CI uses `CODE_SIGNING_ALLOWED=NO`
- Crests are **opt-in and off by default** (IP-risk fallback already the shipped behavior)
