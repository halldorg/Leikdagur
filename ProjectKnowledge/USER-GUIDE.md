# Using Leikdagur

> **Status: Current.** Maintained against the code. Disagreement with the code is a bug in this document.

How to use the Mac app, the iPhone and iPad app, the widgets, and the Apple Watch app. To build them first, see [BUILDING.md](BUILDING.md).

## Before you start: the API key

Leikdagur shows data from [API-Football](https://www.api-football.com), using an account that is yours.

1. Create a free account at [dashboard.api-football.com](https://dashboard.api-football.com/register).
2. Copy the API key from your dashboard.
3. Paste it into Leikdagur when it asks. On the Mac that is Settings → Key; on iPhone and iPad it is the first screen. The Apple Watch gets it from the iPhone.

The free plan allows **100 requests a day**. That allowance belongs to the key, so a Mac, a phone and a watch using the same key share it. Leikdagur is built to stay well inside it — see [What spends a request](#what-spends-a-request).

## The idea: favorite countries

Leikdagur is organised around **countries**. You mark the ones you follow as favorites, and those are what you see at a glance: the Mac menu-bar panel, the iPhone main screen, every widget, and the watch. Everything else is one step away in the country browser.

Competitions that span countries appear under the name API-Football gives them, such as *World* or *Europe*, and can be favorited like any other.

Friendlies are hidden until you turn them on in Settings.

## Mac

### The menu-bar panel

Click the football in the menu bar.

- **What it shows:** today's matches in your favorite countries, grouped by country, up to 16 matches. Each row has the kickoff time, the live minute, or the result.
- **Change day:** the ‹ › arrows, or the ← and → keys, up to seven days either way. Click the day name, or press **T**, to return to today. The panel always opens on today.
- **Refresh:** ↻ in the footer reloads the day you are looking at. Opening the panel refreshes today on its own if what it has is more than a minute old.
- **Requests left:** the footer shows *remaining/limit* with a coloured dot — see [Reading the budget dot](#reading-the-budget-dot).
- **Open Leikdagur** opens the browser window. **⏻** quits. **Esc** closes the panel.

The panel and the browser window share what they have loaded: opening one after the other does not fetch the same day twice.

### The browser window

- **Sidebar:** a calendar for any date, and below it every country with fixtures that day and how many. Favorites are pinned to the top. The search field filters the list.
- **Add or remove a favorite:** right-click a country.
- **Matches:** the selected country's fixtures, grouped by competition and round. Click a match for its detail.
- **Toolbar:** ↻ reloads the day; the key icon opens Settings.

Closing the window puts Leikdagur back in the menu bar. It does not quit.

### Match detail

Up to three tabs, depending on what the competition provides: **Timeline** (goals, cards, substitutions, VAR), **Lineups** (formation, starting eleven, substitutes, coach) and **Stats**. Lower leagues often have none of these, and the sheet says so.

### Settings

| Tab | What is there |
|---|---|
| **Key** | Paste, replace or remove the API key. |
| **Usage** | Requests used and remaining today, the per-minute limit, and the plan and account behind the key. |
| **Favorites** | The list of favorites, with *Remove* and *Clear all*. |
| **General** | *Hide friendly matches* (on by default), *Show team crests* (off by default — crests are downloaded from API-Football's media server), *Launch at login*. |

## iPhone and iPad

### First run

Paste your key and tap **Save key**. Then tap 🔍 and add favorites: **swipe a country to the right** and tap the star.

### The main screen

- **What it shows:** the selected day's matches in every favorite country, grouped by country.
- **Change day:** the ‹ › arrows in the bar at the top, up to seven days either way. Tap the day name to return to today.
- **Refresh:** pull down. Returning to the app from the background also refreshes today if what it has is more than a minute old.
- **Tap a match** for the same detail as on the Mac.
- **🔍** opens the country browser: every country with fixtures that day, searchable. Tap one for its fixtures by competition; swipe right to favorite or unfavorite it.
- **⚙︎** opens Settings: the key, *Usage & Plan*, your favorites (swipe left to remove one), *Hide friendly matches* and *Show team crests*.

### Widgets

Widgets never contact API-Football. They draw what the app last loaded, so they are as fresh as the app's last refresh — yours, or one made in the background.

**Home Screen — *Today's Fixtures*** (small, medium, large: 3, 4 or 9 matches). Live matches come first, then the next kickoffs, then results. The time in the corner is when the data was loaded. A live match shows its minute in green for five minutes after that; then the minute gives way to the period (1H, 2H, HT) in grey, because the widget can no longer know what minute it is. Touch and hold the widget → *Edit Widget* → **Country** to show a single favorite instead of all of them. Tapping the widget opens the app on today.

**Lock Screen — *Fixtures*.** Inline: the live or next match on one line. Circular: how many matches your favorites have today. Rectangular: the three most relevant matches. Once a live score is more than five minutes old, the inline line ends with the time it was loaded (↻ 14:32) instead of the minute.

What the Home Screen widget is telling you:

| It says | It means |
|---|---|
| **Open Leikdagur** | It has nothing for today yet. Open the app once. |
| **No favorites** | You have not favorited a country. |
| **No matches** | Your favorites (or the one country you picked) have no fixtures today. |
| **Not shared** | The app and the widget cannot see each other's data. This is a build problem — see [BUILDING.md](BUILDING.md#troubleshooting). |

### Background refresh

When iOS lets the app run in the background, it reloads today's fixtures and updates the widgets. This is deliberately limited: at most 25 times a day, never more often than every ten minutes, half as often when the day's requests are running low, and not at all when they are nearly gone. iOS decides when the app gets the chance; turning off *Background App Refresh* in iOS Settings stops it altogether.

## Apple Watch

### Setting up

There is nothing to enter on the watch. Open Leikdagur on the iPhone, with a key saved and the watch nearby, and the key and your favorites are sent across. Until that has happened the watch says *Open Leikdagur on your iPhone*. Changing favorites or the key on the phone updates the watch the same way; removing the key on the phone removes it from the watch.

### The board

Today's matches in your favorite countries, in three groups: **Live**, **Up Next** (with a countdown to kickoff) and **Earlier**. Tap a match for the score, status, kickoff time and venue.

- **Refresh:** tap ↻, or **shake your wrist**. Both always load.
- **On its own**, the watch loads when you open the app or raise your wrist with it showing, but only when that can show something new: the first time each day, and after that when one of your favorites is in play or due to have kicked off, no more often than every five minutes, and not when the day's requests are nearly gone. On a day with nothing being played, looking at the watch costs nothing. It has no timers and does nothing in the background.
- **Updated** at the bottom tells you how old the board is.
- **Goal tap:** if a refresh finds that a favorite has scored since the last one, the watch taps your wrist.

### Complications

Add **Live Fixtures** to a watch face (rectangular, circular, corner or inline). It shows the most relevant favorite match: one in progress, otherwise the next kickoff, otherwise the latest result. Like the phone widgets it draws what the watch app last loaded, so refresh the app to update it. A live match shows its minute for five minutes after the load; after that the score stays and the minute is replaced by the time it was loaded, shown as **↻ 14:32**.

## What spends a request

| Action | Requests |
|---|---|
| Loading a day's fixtures | 1, for every country at once |
| Switching country, searching, favoriting, toggling friendlies | 0 |
| Going back to a day you have already loaded | 0 — except today, which is reloaded after a minute |
| Opening a match's detail | 1; reopening a finished match is free |
| The country list (flags) | 1 each time an app is launched |
| Checking your plan in Settings | 0 — API-Football does not count it |
| Opening the Mac browser window after the panel, or the reverse | 0 — they share what is loaded |
| Raising your wrist with the watch app showing | 0, unless a favorite is in play or due — then at most 1 every five minutes |
| Widgets and complications | 0, always |

### Reading the budget dot

| Dot | Meaning |
|---|---|
| 🟢 Green | Plenty left. |
| 🟠 Amber | 15 requests or 15% left, whichever comes first. Background refresh slows down. |
| 🔴 Red | 3 requests or 3% left. Background refresh stops; your own refreshes still go through. |

The counter is API-Football's and resets daily on their side.

## When something shows nothing

| What you see | What to do |
|---|---|
| **"The API key was rejected"** | Paste the key again in Settings — check for a missing character. If you regenerated it on the dashboard, the old one no longer works. |
| **A rate-limit message** | Today's requests are used up, or too many were made in one minute. The message shown is API-Football's own. Wait, and check Settings → Usage. |
| **"No matches"** on a day you expected some | Check whether they are friendlies (hidden by default) and whether the country is a favorite. Dates far from today can be outside what the free plan covers; API-Football's message is shown when that is the case. |
| **Match detail is empty** | That competition does not publish events, lineups or statistics. |
| **A widget or complication looks old**, or shows ↻ and a time instead of the minute | It shows the app's last load, and that load is more than five minutes old. Open the app and refresh. |
| **Kickoff times look wrong** | Times are shown in your device's time zone. |
| **Crests are missing** | They are off by default. Turn on *Show team crests* in Settings. |

One known open problem: the iPhone Home Screen widget has been seen staying empty on a device while the app itself showed fixtures. Two causes have been fixed since; it has not yet been confirmed gone on that device. If you see it, an issue describing which message the widget shows is useful.

For where the key is stored and which hosts the apps contact, see [SECURITY.md](../SECURITY.md).
