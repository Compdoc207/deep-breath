# Deep Breath

A native SwiftUI Mac app that gives memory back without a reboot. It lives in the menu bar and
has a main window, both in the Tactile Scandinavian Paper look.

This is **phase 1: Breathe, apps only** from the spec: the live memory gauge, the memory pressure scale,
the never-close keep list, quitting idle apps with a normal Quit, before and after results, and chimes.

## Get it onto the Mac

You need Xcode. Swift comes with it, so there is nothing else to install.

```bash
mkdir -p ~/Developer
cd ~/Developer
git clone https://github.com/Compdoc207/deep-breath.git DeepBreath
cd DeepBreath
./scripts/run.sh
```

`run.sh` builds `build/Deep Breath.app` and opens it. Look for the small ring in the menu bar.
To work on the code in Xcode, run `open Package.swift` and press Run.

To pick up later changes: `cd ~/Developer/DeepBreath && git pull && ./scripts/run.sh`.

## Safe first run

**Practice run is on by default.** A breath shows the full Inhale list, runs through it and shows the
results, but quits nothing. Turn it off in **Rules** once the list looks right.

Even with practice off, nothing quits until you press **Exhale**, and every quit is a normal Quit
(the same as Command-Q). If an app asks to save, Deep Breath leaves it for you and lists it as
"waiting on you".

## How it decides

- **Never close:** Claude, ChatGPT and Grok (every app with those names), Terminal, iTerm, Warp, Ghostty,
  VS Code, Cursor, Windsurf, Xcode, Zed, Sublime Text, Nova, BBEdit, JetBrains editors, Vektor, RepairDesk,
  Screen Sharing, Finder and Deep Breath itself. Chrome, Safari and Edge are kept too until the tab phase
  can close stale tabs inside them. Edit the list in Rules.
- **Idle:** not in front for the idle time (4 hours by default, changeable in Rules). macOS keeps no history
  of this, so Deep Breath starts watching the first time it runs. Apps it has not seen yet are listed but left unticked.
- **Memory:** measured the way Activity Monitor does: app memory, wired and compressed, out of 48 GB.
  Each app's figure includes its helper processes.

## A moment for you

When you press Exhale, a **guided breath** starts alongside the clean: three rounds of breathe in for 4,
hold for 4, breathe out for 6 (about 42 seconds). The tree in the logo fades as you breathe in and returns as
you breathe out, with a very soft tone counting each second and a slightly higher tone at each change, so you can close your eyes. The results wait for you
to finish, or press Skip.

Each breath also shows a **Stoic reflection** (Marcus Aurelius most often, with Seneca and Epictetus, from
public-domain translations). On the results you can **star** it and write **one line** in your journal.
The **Journal** button shows the week's lines beside their reflections, and your favourites, which can come
round more often.

## Closing stale tabs

Chrome and Edge cannot say when a tab was last looked at, so a small companion extension
(`Resources/BrowserExtension`) keeps that clock and closes the tabs a breath asks it to. Set it up in
**Rules > Browser tabs**: press Set up, then in the browser turn on Developer mode, click Load unpacked and choose
the folder Finder shows. Do it once per browser profile.

A tab is stale after 12 hours without a look (change it in Rules). Pinned tabs, tabs playing sound, private
windows and kept sites (claude.ai, chatgpt.com, grok.com, vektortms.com, repairdesk.co to start) never close.
Windows left with only new-tab pages close too. Command-Shift-T reopens a tab closed by mistake.
Safari comes later: it needs its extension built inside the app with Xcode.

## Sweeping the Desktop

**Sweep the Desktop** on Home files Desktop and Downloads items into local homes for T Raye Trucking,
Computer Doctor and Personal.

1. **Protect:** folders with `.git`, `CLAUDE.md`, `.claude`, `node_modules` and the like, projects Claude Code
   knows, and folders where a process is running are locked and never moved. Open files, links, workspace files
   and anything downloaded in the last 24 hours wait.
2. **Homes:** it scores the folders you already have on the Desktop and in Documents, and you pick one per business
   (or create Documents > name).
3. **Cards:** each item shows a Quick Look preview and a suggestion with its reason (your rules, the name, where it
   was downloaded from, the PDF's text). Keys 1 to 6 pick T Raye Trucking, Computer Doctor, Personal, Archive,
   Trash or Leave. Tick **Do this for files like this** to make a rule.
4. **Rounds** of 10 end with a chime and a reflection. Later sweeps file what your rules cover and only ask about
   the rest. A name clash stops and asks: overwrite (the old file goes to Archive), rename with the date, or archive.

Every move is logged. Undo a sweep from its results or from **Rules > Desktop sweep > History**. Trash is the
Mac's Trash. Duplicates, untitled folders and older versions come next.

## Also in the app

- **Memory today:** a timeline since midnight, one reading a minute, with each breath marked.
- **Growing through the day:** apps that have grown by 1 GB or more since their lowest point today.
- **Live Dock icon:** the Dock icon's ring follows the clean score, red to green.
- **Shortcut:** Control Option B starts a breath from any app.
- **Open at login:** in Rules. Works best once `Deep Breath.app` is in your Applications folder.
- **Gentle reminders:** a small pop-up from the menu bar when pressure stays elevated (10 minutes by default)
  or turns critical, at most every 2 hours, never while screen sharing or full screen. macOS gives apps no way
  to read whether a Focus is on, so Focus is not checked.

Everything is in Rules, and the journal and history are kept in `~/Library/Application Support/Deep Breath`.

## The logo

`Resources/logo.png` is the power tree (154 × 174 px, transparent). The app icon (`Resources/AppIcon.icns`,
drawn by `scripts/make-app-icon.py`) is the logo in brand green on a paper tile, and Deep Breath shows in the
Dock while it runs as well as in the menu bar.

In the app the logo is the memory gauge. Its outer ring is drawn as a vector (`LogoGeometry` in `Theme.swift`)
and fills with the clean score: red when the Mac is loaded, working round to green as a breath frees memory.
The tree (`Resources/logo-tree.png`, made by `scripts/make-logo-parts.py`) carries the same colour.
The menu bar icon is a small copy of the same gauge.

## Layout

| Path | What it is |
| --- | --- |
| `Sources/DeepBreath/Memory.swift` | Memory used, swap, pressure, per-app footprint |
| `Sources/DeepBreath/BreathEngine.swift` | Inhale (preview), Exhale (run), settle, results |
| `Sources/DeepBreath/KeepList.swift` | The never-close list and matching |
| `Sources/DeepBreath/ActivityTracker.swift` | When each app was last in front |
| `Sources/DeepBreath/Theme.swift` | Colours, clean tree colours, type, buttons |
| `Sources/DeepBreath/Views/` | Home, Inhale, Exhale, Results, Rules, menu bar |
| `Resources/Fonts/` | Newsreader, Plus Jakarta Sans, IBM Plex Mono (SIL Open Font License) |
| `scripts/build-app.sh` | Builds and ad-hoc signs `build/Deep Breath.app` |
