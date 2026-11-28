# ProjectKnowledge

Design documents for Leikdagur. Most of these are **dated records of thinking at a point in time**, not descriptions of the current app — they are published because how a thing got built is often more useful than a tidy summary of what it became.

**If you want to build or use the app, read [BUILDING.md](BUILDING.md) and [USER-GUIDE.md](USER-GUIDE.md). If you want to know how it works today, read [ARCHITECTURE.md](ARCHITECTURE.md).** Those three are the only documents here that are maintained against the code.

Every other file carries a status banner at the top. The statuses mean:

| Status | Meaning |
|---|---|
| **Current** | Maintained against the code. Disagreement with the code is a bug in the document. |
| **Shipped** | Described a change that was built substantially as written. Details may have moved on. |
| **Superseded** | Was built, but a load-bearing decision was reversed. **Read the banner before the body.** |
| **Exploration** | Research and proposals. Not implemented, and may never be. |
| **Snapshot** | A status report, true on its date and not updated since. |
| **Working** | A live checklist, still being filled in. |

## The documents

**[BUILDING.md](BUILDING.md)** — *Current.* From a fresh clone to a running app: generating the projects, the Mac app, the simulator, your own devices, command-line builds, tests, and troubleshooting.

**[USER-GUIDE.md](USER-GUIDE.md)** — *Current.* How to use the Mac app, the iPhone and iPad app, the widgets, and the watch app, and what each one is telling you when it shows nothing.

**[ARCHITECTURE.md](ARCHITECTURE.md)** — *Current.* How the shipped app is put together: the provider seam, the snapshot pipeline that lets widgets render without networking, `FetchGate`, and where the API key lives.

**[API-Key-Capabilities-Exploration.md](API-Key-Capabilities-Exploration.md)** — *Exploration.* Research into what an API-Football key actually gates. The headline finding is worth knowing before you build anything on this API: **plans do not gate endpoints.** Every tier, including Free, can call every endpoint and every competition; only request volume and historical depth vary. The real per-feature signal is the `coverage` object on `/leagues`, which is identical across tiers. Includes a scored feature catalog and a roadmap, largely unbuilt.

**[iOS-Version-Plan.md](iOS-Version-Plan.md)** — *Superseded.* The plan that produced the iOS app, the widgets, and the `LeikdagurCore` extraction. Its central architectural argument — that widgets should fetch through a shared `FetchGate` rather than never fetching — **was reversed during implementation.** Shipped widgets have no networking code at all. Read it for the reasoning about WidgetKit's reload budgets versus a 100/day API ceiling, which is still sound; do not read it as a description of the widget layer.

**[Menubar-Feature-Plan.md](Menubar-Feature-Plan.md)** — *Shipped.* The plan that turned the macOS app into a menu-bar-first agent. The activation-policy mechanism it describes is exactly what shipped. Its "default country" (singular) was later generalized to multiple favorite countries.

**[Executive-Report.md](Executive-Report.md)** — *Snapshot, 2026-07-18.* A status report written before the repo went public. Several of its open items have since been closed. Useful as a picture of the project mid-flight.

**[AppStore-Submission.md](AppStore-Submission.md)** — *Working.* Draft copy for an App Store Connect record, plus a pre-submission checklist.

> **Note for anyone editing that last file:** the App Review notes contain a placeholder for a demo API key. **Never paste a real key into this repository.** Reviewer credentials belong in App Store Connect's own review-notes field, which is not public.
