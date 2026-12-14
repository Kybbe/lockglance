# LockGlance

Widgets on the macOS lock screen. Set them up once in a layout editor, close the window, and they appear whenever you lock the Mac and disappear when you unlock.

LockGlance is a small menu bar app (no Dock icon) written in Swift and SwiftUI. It builds with the Xcode Command Line Tools; full Xcode isn't needed.

## Widgets

Sizes follow a grid of square tiles: **Small** is one tile, **Medium** two side by side, **Large** three, plus **Tall** (1×2), **Big** (2×2) and **Mini** (a quarter tile). **Bars** are one or two tiles long and can lie horizontally or stand vertically. Every widget can have the glass card or **no background** (straight on the wallpaper), per widget or for all of them in General. Agent Status, Next Event and Devices bars can **fit to content**: they're only as long as what they show, e.g. one spinner per running chat.

| Widget | Sizes | Data |
|---|---|---|
| Clock | Small, Medium, Bars | Digital or analogue, optional seconds |
| World Clocks | Small, Medium, Large, Long bar | Any cities (list or dials), with day and hour offset |
| Calendar | Small, Medium, Large, Big | Date, Agenda or Month style. Titles can be hidden ("Busy") |
| Next Event | Bars, Small | The time of your next event ("Next 14:30 · in 40 min"). The title only if you turn it on |
| Photos | Small, Medium, Large, Tall, Big | Apple Photos Favourites, an album, or a folder. Rotates |
| Now Playing | Medium, Small, Large, Bars | Music and Spotify, with artwork and progress |
| Weather | Small, Medium, Large, Mini, Bar | Current conditions, hourly, 5-day |
| Rain | Bars, Medium, Large | 15-minute precipitation bars: when it starts, how heavy (mm/h), chance |
| Day Bar | Bars, Medium, Large, Tall | Today's daylight as a sky-coloured bar with sunrise, sunset and *now* |
| Battery | Mini, Small, Bars | This Mac's charge and time left |
| System | Small, Medium | CPU (with history), memory, disk, network, uptime |
| Devices | Small, Medium, Bars | Bluetooth keyboard, mouse, trackpad, AirPods (L/R/case) |
| Ticker Bar | Bars, Medium, Large | Your symbols' prices and change, scrolling if they don't fit |
| Stocks | Small, Medium, Large, Big | One symbol's chart (today, 5 days, month, year) or a watchlist |
| Agent Status | Bars, Small, Medium | Claude Code / OpenCode chats: working, needs you, done, failed. Titles only if you turn them on |
| Claude Usage | Small, Medium, Bars | Your Claude 5-hour and weekly limits, with reset times |

Several widgets can hide themselves when they have nothing to show (no next event, nothing playing, no rain coming, no agents running).

## Install

```sh
./scripts/create-signing-cert.sh   # once: a local signing identity, so macOS remembers permissions across rebuilds
./scripts/build-app.sh --install   # builds, copies to /Applications (or ~/Applications) and launches
```

The first launch opens Settings. Then:

1. **General → Location**: search for your city (needed for weather, rain and the day bar).
2. **General → Calendars / Music, Spotify and Photos**: allow access for the widgets you want. macOS can't show these prompts while the Mac is locked, so do it here.
3. Pick widgets from the list on the left (filter by tiles or bars and size), click or drag them onto the layout, arrange them, and pick sizes and styles on the right. The dashed areas are where macOS draws its own clock and login.
4. **Preview** shows the layout over your wallpaper. Lock with ⌃⌘Q (or *Lock Screen Now* in the menu) to see the real thing.
5. Menu bar icon → **Launch at Login**. Under General you can also show LockGlance in the Dock and hide the menu bar icon; opening the app again always brings up Settings.

## Keeping the display on while locked

macOS has only one "turn display off when inactive" timer. If your Mac requires the password as soon as the display turns off (often set by a work profile), that one timer is both how soon the Mac locks and how long the lock screen stays lit.

**General → Display while locked** sets a separate time for the second part: 2 minutes to 2 hours, or until you unlock. It counts from when the Mac locks, or from when you wake the display while it's locked. Optionally it also stays on while a coding agent is working or waiting for you. It only applies on power unless you turn on *Also on battery*.

It never keeps anything on with the lid closed: closing the lid sleeps the Mac as usual (a display assertion can't prevent that), and in clamshell mode with an external display LockGlance lets the display turn off as soon as it sees the lid is closed.

It works by holding a "prevent idle display sleep" power assertion (like `caffeinate -d`), and **only while the Mac is locked**, so the time until the Mac locks still follows System Settings and any profile. You can see it with `pmset -g assertions` while locked.

## How it works

- macOS has no public API for lock-screen widgets. Like the other apps that do this, LockGlance uses **SkyLight**, the private framework of the window server: it creates a space at the level macOS uses for notifications on the lock screen and moves its windows into it (`Sources/LockGlance/LockScreen/SkyLight.swift`, ~70 lines, based on the MIT-licensed [SkyLightWindow](https://github.com/Lakr233/SkyLightWindow)).
- Those windows **ignore the mouse and never take the keyboard**. Unlocking with your password or Touch ID stays entirely with macOS; nothing in LockGlance can see or touch it.
- It listens for the system's `com.apple.screenIsLocked` / `screenIsUnlocked` notifications. Data is only fetched while widgets are visible (locked, preview, or the Settings window open), and everything pauses when the display sleeps.
- Because SkyLight is private, a macOS update can break it. Every symbol is looked up at runtime; if one is missing, LockGlance says so in its menu instead of crashing. It can't be on the Mac App Store, since the sandbox doesn't allow this.

## Privacy and security

- **No open ports, no accounts, no analytics, no auto-update.** Nothing listens for connections.
- Network requests, all HTTPS through one ephemeral session (no cookies or cache on disk), and only for widgets you've added:
  - `api.open-meteo.com` / `geocoding-api.open-meteo.com`: your chosen city's coordinates (weather, rain, city search). Location Services aren't used.
  - `query1.finance.yahoo.com`: your ticker symbols. This endpoint is unofficial and may change.
  - `api.anthropic.com/api/oauth/usage`: Claude usage, with the Claude Code login read from your keychain via `/usr/bin/security`. The token is never stored or logged. Also an undocumented endpoint. This needs the `claude` command-line tool, signed in with `/login`; the Claude desktop app's own login can't be used. If it's missing, Settings says so and links to the installer.
  - Spotify's artwork CDN (`i.scdn.co`) for the current cover, if you use Spotify.
- Calendar, Photos, Music and Spotify are read locally and only shown, never sent anywhere.
- Settings live in `~/Library/Application Support/LockGlance/config.json`, readable only by you (0600).
- Agent status shows **only states** unless you turn on chat titles for that widget; never folders, prompts or links. The same goes for event titles in Next Event.
- Hardened runtime, with only three entitlements: Apple Events (Music/Spotify), Calendars and Photos.

## Agent status

The Agent Status widget reads one small JSON file per coding-agent chat from a folder, `~/.claude/cues/sessions/` by default (change it under General → Coding agents). Whatever tracks your agents (Claude Code hooks, an OpenCode plugin, a script) writes and updates these files:

```json
{
  "state": "working",
  "agent": "claude",
  "start": 1765000000,
  "updated": 1765000300,
  "pid": 4242,
  "subagents": 0,
  "project": "Refactor the parser"
}
```

| Field | Meaning |
|---|---|
| `state` | `working`, `asking` (waiting for you), `done` or `failed` |
| `agent` | `claude`, `opencode`, `codex`, … (shown as the chat's name) |
| `start`, `updated` | Unix timestamps: when the chat started, when the state last changed |
| `pid` | The agent's process. If it dies without updating the file, the chat shows as stopped. Optional |
| `subagents` | Running subagents, shown as a small badge. Optional |
| `project` | The chat's title. Only shown if the widget's *Show chat titles* is on. Optional |

Deleting a file means the chat was stopped or closed.

When the Mac locks, the chats that are working or waiting are noted. While locked, those and any that start later stay on the widget, so a chat that finishes shows ✓ (or ✗) instead of vanishing. Chats that had already finished before you locked aren't shown.

If the Mac goes to sleep while locked, the agents pause too. Keep it awake while agents run (for example with `caffeinate -i`), and see *Keep on while agents are working* above for the display.

## Sharing a build

Building from source (the two scripts above) is the simplest, and lets people read what they run first.

To hand someone a ready-made app, `./scripts/build-app.sh --zip` makes `build/LockGlance.zip`. It's signed with your local certificate, not notarized by Apple, so the first time they'll need to right-click it → **Open** (or allow it under System Settings → Privacy & Security).

Agent Status and Claude Usage show "not set up" on a Mac without session files or a Claude Code login; everything else works on its own.

## Troubleshooting

```sh
/Applications/LockGlance.app/Contents/MacOS/LockGlance --check
```

runs every data source once and prints what it got (no tokens or event titles). If widgets don't appear when locked, check that LockGlance is running (menu bar icon), *Show Widgets When Locked* is on, and the first line says SkyLight is available.

`--render out.png` draws every widget in every size into one image with live data, which is useful when working on layouts.

## Requirements

macOS 15 or later (built and tested on macOS 27), Swift 6 (Command Line Tools are enough).

## License

[MIT](LICENSE). The lock screen window code is based on [SkyLightWindow](https://github.com/Lakr233/SkyLightWindow) (MIT).
