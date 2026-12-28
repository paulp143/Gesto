<p align="center">
  <img src="Gesto_logo.png" alt="Gesto app icon" width="128">
</p>

# Gesto

> [!NOTE]
> Gesto is not notarized by Apple: notarization needs a paid Apple Developer account, which this free project does not have. See [Why is Gesto not notarized?](#why-is-gesto-not-notarized).

System-wide mouse gestures for macOS and Linux (X11, and since 1.4.0 Wayland with GNOME 46). Draw a gesture with your mouse and trigger an action in any app, without the keyboard.

Website: <https://paulp143.github.io/Gesto/>

## Status

Releases are on the [releases page](https://github.com/paulp143/Gesto/releases/latest). Draw gestures with the right mouse button to trigger actions in any app: global core actions, an app menu, a shortcut help bar and app profiles ship with the app. It is a personal project, so issues may not get a response.

Since 1.0, Gesto follows [Semantic Versioning](https://semver.org): profiles, stored settings and the default gestures only change incompatibly with a new major version. Details (German): [dev-docs/public-interface.md](dev-docs/public-interface.md). Installing an older version over a newer one is not supported; settings added later may be lost.

## Download and installation

Download the latest release from the [releases page](https://github.com/paulp143/Gesto/releases/latest), or install it on macOS with Homebrew. To build it yourself, see [Building from source](#building-from-source).

### macOS

With Homebrew: `brew install --cask paulp143/gesto/gesto`. The [first-launch steps](#first-launch) below still apply.

1. Download the latest `Gesto-X.Y.Z.dmg` and its `Gesto-X.Y.Z.dmg.sha256` from the [releases page](https://github.com/paulp143/Gesto/releases/latest).
2. Optional: verify the download. Put both files in the same folder and run `shasum -a 256 -c Gesto-X.Y.Z.dmg.sha256` there. It must print `Gesto-X.Y.Z.dmg: OK`.
3. Open the `.dmg` and drag Gesto into your Applications folder.
4. Start Gesto from Applications. Because Gesto is not notarized, macOS blocks the first start; see [First launch](#first-launch).

Optional, for releases after 1.5.0: check that the file was built by the release workflow of this repository. This needs the [GitHub CLI](https://cli.github.com/), signed in to a GitHub account.

```sh
gh attestation verify Gesto-X.Y.Z.dmg --repo paulp143/Gesto --signer-workflow paulp143/Gesto/.github/workflows/release.yml --source-ref refs/tags/vX.Y.Z
```

This shows where the file comes from. It does not show that the code is harmless, and it does not replace notarization.

### Linux (X11 or Wayland with GNOME 46, amd64)

Ubuntu 22.04+ or Zorin OS 17+, in an X11 session, or, since 1.4.0, in a Wayland session with GNOME 46 (tested only on Zorin OS 18 with Brave; Ubuntu 24.04 and other setups are not tested). Under Wayland, turn on the included GNOME extension in Settings › General › GNOME Extension (“GNOME-Erweiterung”) and log in again once; without it, Gesto runs the right-button drag only. See [Wayland with GNOME 46](INSTALLING.md#wayland-with-gnome-46). Download `gesto_X.Y.Z_amd64.deb` from the [releases page](https://github.com/paulp143/Gesto/releases/latest), then:

```sh
sudo apt install ./gesto_X.Y.Z_amd64.deb
sudo /usr/share/gesto/setup-permissions.sh
```

Or install into your home folder, where Gesto can install its updates itself (`gesto-X.Y.Z-linux-amd64.tar.gz`, then `./install-user.sh`, see [INSTALLING.md](INSTALLING.md#home-folder-install-updates-itself)).

After installing, start **Gesto** from the application menu.

The full guide (verification, permissions, autostart, Wayland with GNOME 46, website blocking, updating, uninstalling, switching between the two installs, known limits) is in [INSTALLING.md](INSTALLING.md). Before you uninstall, turn off website blocking and the GNOME extension in the settings; removing the package does not undo them.

## First launch

<!-- Keep in sync with README.md / docs/index.html; checked by scripts/tests/test-first-launch-guide.sh. One block per line. -->
<!-- first-launch:start -->

### Verify the download

Every release includes a checksum file next to the disk image. Put `Gesto-X.Y.Z.dmg` and `Gesto-X.Y.Z.dmg.sha256` in the same folder, run this command there, and check that it prints `Gesto-X.Y.Z.dmg: OK`.

```sh
shasum -a 256 -c Gesto-X.Y.Z.dmg.sha256
```

### Install

- Open the `.dmg` file.

- Drag Gesto onto Applications.

- Eject the disk image.

### Allow the first launch

1. Open Gesto from your Applications folder.

2. macOS says it cannot verify Gesto. Click "Done".

3. Open System Settings › Privacy & Security and scroll down to the Security section.

4. Click "Open Anyway" next to the message about Gesto.

5. Confirm with your password or Touch ID, then click "Open Anyway" or "Open" again if asked.

The Open Anyway button only appears for a while after you try to open Gesto. If it is gone, open Gesto again.

### Grant Accessibility access

Gesto needs Accessibility access to see mouse movements and to send keyboard shortcuts to the app you are using. Gesto asks for it when it starts. If you missed the prompt, open System Settings › Privacy & Security › Accessibility and switch Gesto on.

### Why is Gesto not notarized?

Notarization needs a paid Apple Developer account, which this free project does not have. Every release is signed with the same own certificate, so the Accessibility permission stays in place when you update. Details (German): [docs/signing.md](docs/signing.md)

### Advanced: Terminal

Only run this after you have verified the checksum. It removes the quarantine flag and so skips the Gatekeeper check for this app.

```sh
xattr -d com.apple.quarantine /Applications/Gesto.app
```

<!-- first-launch:end -->

## Permissions

Gesto needs **Accessibility** access to read global mouse events, send keyboard shortcuts to other apps and, when websites are blocked, read the address of the page in Safari, Chrome and Brave. Grant it in:

System Settings → Privacy & Security → Accessibility

Gesto asks once on first launch, shows the path in its menu, and starts gestures automatically once access is granted. No restart is needed.

To revoke it, remove or switch off Gesto in the same list. Gestures then stop working until you grant it again.

## Privacy

Gesto does not collect or transmit any data. The app makes no network connections, with one optional exception described below. Gesture data stays on your machine. Gesto keeps local statistics for Gesto Wrapped: per day, how often each gesture was used, which action it triggered, in which app, and which apps you launched from the app ring. It counts no websites: it records no domains, no URLs and no times of day. Versions up to 1.5.0 counted the domain of the page while something was blocked; Gesto removes those domains from its statistics files at the next start. A damaged statistics file that cannot be read, or a copy of one that Gesto set aside, is left as it is and may still hold old domains until you delete the statistics. The titles of shortcuts from app profiles are cut at 64 characters. The statistics are kept in `~/Library/Application Support/com.gesto.app/Statistics`, readable by you only, excluded from Time Machine backups, and never leave this Mac. You can switch them off and delete them under Settings › General › Statistik. Gesto Wrapped sends one notification on 1 December, which contains no data, and writes a PNG only to a place you choose when you save it. Of the websites, only the domains and links you block yourself are stored, on this Mac.

The search menu is the other exception in a sense: selecting text and choosing a web search sends the search text to your default browser, as part of the search address you chose. It happens only after a click, and Gesto itself makes no request for it. Spotlight and Finder get the text as keystrokes, never through the clipboard.

Settings › Über Gesto sums this up in a short text and has three buttons: report a bug, report a security problem privately, and star the project on GitHub. The buttons only open your default browser; Gesto itself makes no request for them.

The only exception is the optional update check. It is off by default (General → Updates → “Nach Updates suchen”). When you turn it on, Gesto sends one HTTPS request to `api.github.com` at launch and when you click “Jetzt prüfen”. GitHub sees your IP address. Gesto sends no cookies and no account or device identifier, follows no redirects, and apart from the usual HTTP headers it sends only the app version in the User-Agent. Only when you click “Jetzt installieren” does Gesto download the update: it fetches the release's zip from `api.github.com` and follows exactly one HTTPS redirect to GitHub's download host (`release-assets.githubusercontent.com` or `objects.githubusercontent.com`), with the same headers. The file stays on your Mac and is deleted after the update, on failure or when you cancel. Nothing is downloaded automatically. With the setting off, Gesto makes no network access at all, and turning it off cancels a request or download that is still running.

The function menu (↓→↓) counts only that the menu was opened on macOS, never the entry you chose.

On macOS, Gesto sees keyboard events only while one of your triggers is a key or a set of modifiers. The one exception: while the app menu is open, Gesto checks key presses for Escape, which closes it. With a key as trigger or second trigger, every key press is compared with that key and not kept. With modifiers only, Gesto sees modifier changes and, while you draw, only that another key was pressed, not which one. Nothing typed is stored, logged, counted or transmitted.

On Linux under Wayland with GNOME (since 1.4.0), the optional extension runs inside GNOME Shell and talks only to Gesto, through a local socket that only your account can open; the socket separates users, not programs of the same user. It reads selected text (the primary selection, never the clipboard) only for the search menu. The text stays in memory of the Gesto daemon only while the menu is open, also for a web search, and is never stored, logged or counted; a web search passes the search address to your default browser as an argument, and Gesto itself makes no request. Key triggers see only the key codes of the trigger; nothing typed is stored, logged or transmitted. Website blocking (Linux, since 1.4.0, off by default) reads the host and path of the page in front over the accessibility services of the desktop, and nothing else of the page: no title, no text, no query and no fragment of the address. Host and path are never stored or logged. While blocking is on and a Chromium browser is in front, the change notices of other elements and apps on the accessibility bus (a tab or selection changed, a title changed, a page loaded, a window became active) also reach the Gesto agent; it drops them unread, without looking at what they carry, and only the notices of the browser in front trigger a new read. If Gesto has to turn the accessibility services on for it, it asks first, remembers that in a small file in `~/.config/gesto`, and turns them off again only when you turn the blocking off and no screen reader runs (it only reads that value, never sets it). Linux has no statistics.

## Updating

With the update check on (Settings › General), Gesto shows a hint when a new version is published. Click “Jetzt installieren”: Gesto downloads the update, checks that it is signed with the same certificate as the running app, asks once, then quits and restarts as the new version. The Accessibility permission stays in place because every release is signed with the same certificate.

After an update, Gesto shows the new features once, at the first start of the new version (see Features).

If Gesto cannot replace itself (for example when it runs from the disk image or from a folder you cannot write to), it opens the download page instead: download the new `.dmg`, quit Gesto and replace the app in Applications. If you ran an older build with another bundle identifier, remove its old Accessibility entry and enable the new one once.

With Homebrew, `brew upgrade --cask gesto` works as before. The cask is marked `auto_updates`, so Homebrew leaves an app that updated itself alone.

## Uninstalling

1. In Gesto's settings, switch off "launch at login" (General), then quit Gesto from its menu-bar icon.
2. Delete Gesto from Applications.
3. Remove your settings: `defaults delete com.gesto.app`
4. Remove Gesto from System Settings → Privacy & Security → Accessibility.

## Features

Available now:

- Four-direction gesture recognition with fixed angle sectors and a minimum stroke length (adjustable: 5–80 px, default 20)
- Configurable global gestures: map any gesture to built-in actions, the app menu, system functions, or custom shortcuts. Multiple gestures can trigger the same action
- Global core actions: back, forward, undo, redo, close tab, reopen tab, hide app (no default gesture), open settings, open app menu, search menu (each can be switched off individually); close window has no default gesture but can be bound
- App menu: opens at the pointer (default: ↓, configurable); click an icon to start or activate that app. You choose the apps in the settings (see below)
- Function menu: ↓→↓ opens a text menu at the pointer with the functions of the frontmost app (Mail, Finder, VS Code, Brave, Safari, Chrome and Firefox on macOS, with icons; other apps with a profile show their own shortcuts). You can switch it off under Gestures
- Live feedback while drawing: a trail follows the pointer, and a small HUD (bottom center by default) shows the recognized directions as arrows plus the bound action, and below it up to three possible next gestures from the active profile (or global gestures) The trail has an arrow at its tip and can glow (macOS since 1.1.0, Linux since 1.5.0); on Linux the glow is off by default and needs noticeably more processing power
- System functions: volume, mute, brightness and Mission Control can be bound to any gesture in the unified global gestures list
- Blocked apps and websites: gestures stay off in chosen apps and on chosen websites (see below). Since 1.4.0, websites can be blocked on Linux too, in the Websites tab (off by default, needs the accessibility services of the desktop, restart the browser after turning it on; Chromium browsers are detected, only Brave is tested)
- Wayland with GNOME 46 (Linux, since 1.4.0): a small GNOME Shell extension gives app profiles, HUD, trail line, help bar, function menu, search menu and custom triggers under Wayland; without it only the right-button drag works
- Appearance settings: position of the HUD and the help bar (presets, at the pointer, or a custom place dragged in a small screen preview), trail width and colour, and the stroke tolerance; the same options on macOS and Linux
- Editing on Linux (since 1.5.0): draw new gestures, record key combinations, and edit, create and delete app profiles in the settings, without writing JSON. Combinations the desktop uses itself do not reach the recorder
- Gesture search: filter the gesture list by directions (arrows or words such as "rechts") or by action name
- Menu-bar app with a settings window (General, Appearance, Gestures, Apps, App menu, Search menu, Blocked, Permissions, About), launch at login, and a pause switch
- Shortcuts resolved for the current keyboard layout (e.g. German QWERTZ)
- App profiles as JSON files: the profile of the frontmost app adds or overrides gestures (VS Code, Finder, Brave, Safari, Chrome, Firefox and Apple Mail so far, see below)
- Shortcut help bar (bottom center by default, position adjustable): shown whenever another app is activated and hidden when Gesto itself is activated (can be switched off in the General tab; duration 1–15 s, default 4 s)
- First-launch tutorial: practise the trigger (right-button drag by default), the four directions, back and undo; pick the apps of the app menu; a short tour of the settings; shown once per installation, skippable, restartable from the General tab
- Gesto Wrapped (macOS, English interface): a yearly review of your gestures, with top gestures, time saved, your most used apps, a month-by-month table, a gesture title, tips for gestures you never used, and a 1080×1920 PNG to share. It runs on your Mac only and is ready on 1 December; the first full year is 2027.
- English and German interface (macOS and Linux): follows the system language and shows English for any other language. Settings › General › Language switches it (System Language, Deutsch, English) and takes effect after a restart. Gesto Wrapped always stays English
- Low resource usage as a top priority

See [`gesto_features.md`](gesto_features.md) (German) for the full scope and the planned order of work.
- **What’s new:** after an update, Gesto shows the new features once (macOS and Linux). Settings › About › “What’s New” (“Neuerungen” in German) shows the full history; the notes follow the language of the interface (German or English).

## Usage

Hold the **trigger** and drag to draw a gesture, then release. By default the trigger is the **right mouse button** (trackpad: two-finger click). A plain click with the trigger and no gesture is replayed, so context menus and the other clicks keep working.

### Triggers

Choose the trigger in **General › Gesten › Auslöser**. The five presets are the right button (default), the middle button, and **⌥**, **⌃** or **⇧** with the left button. macOS also offers **hold ⌃⌥** (since 1.8.0): hold both keys and move the mouse or one finger on the trackpad, without a click. **Eigener Auslöser …** records your own: a mouse button (including side buttons), a button with modifiers, a single key such as F13, or a set of modifiers alone. Both platforms offer the same kinds.

| Kind | Example | Notes |
|---|---|---|
| Mouse button | middle, side button 4 | A click without a stroke is replayed with that button. |
| Button with modifiers | ⌥⌘ + middle button | The modifiers must be held exactly at the press. |
| Key | F13 | Holding the key and drawing starts the stroke. A short tap is replayed. |
| Modifiers only | ⌃⌥ | Hold the modifiers and draw. Typing shortcuts with them does not start a stroke. |

A plain left click cannot be a trigger, because every normal click would be delayed. Warnings explain clashes with system gestures (for example ⌃ + left click on macOS, or Alt + left drag on Linux), and they never block a choice.

On macOS you can add a **second trigger** (since 1.8.0) in **General › Gesten › Zweiter Auslöser**. It is off by default. Both triggers are active at the same time and perform the same gestures, for example the right button for the mouse and ⌃⌥ for the trackpad. Gesto does not tell the devices apart: both triggers work with either. The same trigger cannot be chosen twice, and a warning explains pairs that overlap.

Limits: on macOS some function keys belong to the system and may never reach Gesto. On Linux, key and modifier triggers need X11 with XInput 2.2, or (since 1.4.0) Wayland with GNOME 46 and its extension turned on; under any other Wayland, or without XInput 2.2, Gesto runs the right-button drag and says so. Under Wayland there is no Super trigger, a single modifier key costs its other uses while held (Alt+click, for example), other keys and clicks do not reach the app while a gesture with a key or modifier trigger is drawn, and apps that take over shortcuts themselves (virtual machines, remote desktop) do not pass a single-key trigger on. On Linux, a key trigger with modifiers (for example Control + F13) does not end its stroke when you press another key during it. A downgrade to an older version turns a custom trigger into the right-button drag.

Open the settings from the Gesto menu-bar icon.

### Tutorial

On the first launch with Accessibility access (or as soon as access is granted), Gesto opens a short tutorial: "Grundgesten" (practise the trigger, →, ←, ↑, ↓, back and undo), then "App-Menü" (a 3×3 grid laid out like the app menu: click a slot to pick an app, × clears it; stored like in the App menu tab, "Weiter" also works without picking) and "Einstellungen" (one line each about the Gestures, App menu and General tabs, plus a button that opens the settings). While the tutorial window is active, every gesture counts, even outside the window, and triggers no action. Each attempt is confirmed; a wrong gesture, a plain click or too many direction changes show a hint. Back and undo use your current gestures; an action you removed or switched off is left out.

The tutorial appears only once per installation, also across updates. Finishing, "Überspringen" or closing the window ends it for good. The state is a single flag in the local user defaults (`tutorialFinished`); nothing is sent anywhere. Settings → General → "Tutorial erneut starten" opens it again at step 1 at any time; this does not change the flag.

## Gesture recognition

`GestoCore` turns a stroke of mouse points into a sequence of the directions ↑ ↓ ← → and resolves it to an abstract action (`back`, `forward`, `undo`, `redo`, `closeTab`, `reopenTab`, `hideApp`, `openSettings`, `openAppMenu`, `searchMenu`, `appFunctionMenu`). Recognition happens when the stroke ends.

Coordinates use the screen convention: origin top-left, `y` grows downward.

Parameters (`RecognizerConfiguration`):

| Parameter | Default | Meaning |
|---|---|---|
| `minimumSegmentLength` | 20 pt | Minimum movement before a segment produces a direction. Shorter jitter is ignored. Clamped to ≥ 1. |
| `boundaryTolerance` | 10° | Half-width of the ambiguity band around each 45° sector boundary. Inside the band the previous direction is kept if possible, otherwise the dominant axis wins. Clamped to 0–44°. |
| `maximumDirections` | 8 | Upper limit of directions per stroke. Longer strokes (scribbles, a missed mouse-up) are discarded and trigger no action. Clamped to ≥ 1. |

Non-finite parameter values fall back to the defaults.

If macOS disables the event tap during a stroke (timeout or secure input), or a mouse-up gets lost, the stroke is discarded and triggers no action. The next right-button press starts a new stroke.

Default bindings (`ActionMap.globalDefaults`) and the shortcuts GestoMac sends to the frontmost app: ← back (⌘[), → forward (⌘]), ↑← undo (⌘Z), ↑→ redo (⌘⇧Z), ↓→ search menu for selected text (no shortcut; hide app ⌘H has no default gesture), ←→ close tab (⌘W; apps without tabs close the window), →← reopen the last closed tab (⇧⌘T), ↑↓ open settings (⌘,), ↓ open the app menu (no shortcut, see "App menu"), ↑↓↑← quit app (⌘Q, confirmed by ↑↓↑→, see "Quit confirmation"). Unbound gestures do nothing.

**Side effects of ← and →:** they send ⌘[ and ⌘] to the frontmost app, also where these shortcuts edit instead of navigating: in Xcode and many other text editors they indent or outdent the current line. A slightly sloppy right or left drag is enough to trigger them. Undo (↑←) reverts it. Both can be switched off individually in the settings ("Vorwärts" and "Zurück"), and profiles can override them (VS Code does).

Shortcuts are resolved for the current keyboard layout each time a gesture fires, so switching layouts takes effect with the next gesture, without restarting Gesto. US and German are supported and covered by tests for every built-in action: ⌘Z hits the Z key on German (QWERTZ) keyboards too; Back tries "[" first and then "ö", Forward tries "]" first and then "ä", because Finder and Safari use ⌘Ö and ⌘Ä on German keyboards; Help tries "ß" first and then "/". These characters are fixed in Gesto; it does not read the target app's menus. If a layout can type none of the candidates (e.g. Back and Forward on French), the US key position is used.

Gesto sends ⌘W without its own confirmation and relies on the target app to ask before discarding unsaved work (e.g. the save sheet). Apps without such a prompt, like most browsers, close the tab or window immediately.

**Side effects of ←→ and →←:** a ← or → drag that swings back by roughly 20 to 40 px or more is recognized as ←→ or →← (the exact length depends on where the last recognized segment started), and an aborted ←→↑ (Finder) or ←→↓ (toggle sidebar) whose last stroke is too short counts as ←→. ←→ then closes the tab (⌘W). →← reopens the last closed tab (⇧⌘T), so it is the undo of ←→ in browsers and VS Code. The 20 px direction threshold is unchanged. Both gestures can be switched off individually in the settings ("Tab schließen" and "Tab wieder öffnen").

**Upgrading:** before ←→ closed tabs, "Fenster schließen" was the only switch for gestures that send ⌘W. If you had switched it off, "Tab schließen" starts off too, once, so that no ⌘W gesture comes back unasked. You can switch it on in the settings; it stays on afterwards.

### Test paths

Test paths live in `GestoCore/Tests/GestoCoreTests/Fixtures/`. The synthetic ones are generated with:

```bash
cd GestoCore
swift Scripts/generate_fixtures.swift Tests/GestoCoreTests/Fixtures
```

### Recording real strokes (Debug builds only)

Debug builds of the app have a "Mausbahnen aufzeichnen" toggle in the menu-bar menu. Release builds contain no recording code.

- Recording only starts when you switch the toggle on. Gestures do not trigger actions while recording; plain right-clicks still open context menus.
- Switching the toggle off asks for a folder and writes one file per stroke (`recording_001.json`, `recording_002.json`, …). Existing files are never overwritten. Cancel discards the recording.
- The export is local, with no network access. Coordinates are relative (bounding-box minimum at 0, 0) and timestamps start at 0, so no absolute screen position or system uptime is stored.
- A recording holds at most 50 strokes of 4096 points each.
- Gesto stores nothing automatically and does not clean up exported files; delete the ones you do not need.
- `expected` and `expectedAction` are filled from the recognizer. If it misrecognized the stroke, correct them by hand.
- To use a recording, copy the file to `GestoCore/Tests/GestoCoreTests/Fixtures/`, add its name to `Fixtures.names` in `FixtureTests.swift` and run `swift test`.

## App profiles

A profile is one JSON file per app in `Profiles/`. When an app becomes active, Gesto uses its profile; otherwise the global gestures apply.

How to create a profile for an AI app (shortcut-based, no API key or login in Gesto): [dev-docs/ki-app-profile.md](dev-docs/ki-app-profile.md) (German).

- **Matching:** by bundle identifier, case-insensitive.
- **Overlay:** a profile entry replaces only its own gesture. All other global gestures keep working.

- **Function menu (`menu`, from 1.3.0):** an optional list of entries that ↓→↓ shows as a menu. Each entry has a `title`, a `shortcut` (same format as above) and an optional `icon`, the name of an SF Symbol such as `"envelope"`. Up to 20 entries; an invalid entry is skipped and reported, the file is still used. `"menu": []` switches the menu off for that app. Without a `menu` key, the menu lists the profile's own shortcuts, without icons. Older versions ignore `menu`. Example:

  ```json
  "menu": [
    { "title": "New Message", "icon": "square.and.pencil", "shortcut": { "key": "n", "modifiers": ["command"] } },
    { "title": "Archive", "icon": "archivebox", "shortcut": { "key": "a", "modifiers": ["control", "command"] } }
  ]
  ```
- **Actions:** either a known action name (`back`, `forward`, `undo`, `redo`, `closeTab`, `reopenTab`, `closeWindow`, `hideApp`, `openSettings`, `openAppMenu`, `quitApp`, `newWindow`, `save`, `saveAs`, `newFolder`, `rename`, `selectAll`, `copy`, `paste`, `cut`, `italic`, `toggleSidebar`, `openHelp`, `spotlight`, `find`, `switchApp`, `screenshot`, `openGestoSettings`, `searchMenu`, `appFunctionMenu`) or a custom shortcut with a title. Custom shortcuts need a key from `a–z`, `0–9` or one of `- = [ ] \ ; ' , . /` or a backtick (`` ` ``), plus `command` or `control` as a modifier. Special keys are `leftArrow`, `rightArrow`, `upArrow`, `downArrow`, `tab`, `space`, `escape`, `pageUp`, `pageDown`, `home` and `end`. Arrows, `escape`, `pageUp`, `pageDown`, `home` and `end` need no modifier; `tab` and `space` need `command` or `control`, like printable keys. Example: `{ "key": "leftArrow", "modifiers": ["command", "option"] }`.
- **Errors:** a broken entry is skipped, a broken file is ignored. Both are logged under the category `profile` in Console.app (subsystem `com.gesto.app`). The app keeps running.
- **Duplicates:** if two files name the same bundle identifier, the first file in name order wins.
- **Templates:** an entry with `"enabled": false` is loaded as an inactive template. It does not apply at runtime until you activate it in the **Apps** tab.

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.example.editor",
  "bindings": [
    { "gesture": ["down"], "action": "undo" },
    { "gesture": ["down", "up"], "title": "Reload Window",
      "shortcut": { "key": "r", "modifiers": ["control", "option", "command"] } }
  ]
}
```

Gestures are lists of `up`, `down`, `left`, `right` without two equal neighbors, at most 8 directions. The format is stable since 1.0 (`formatVersion` 1). The full reference (German) is in [dev-docs/public-interface.md](dev-docs/public-interface.md).

### VS Code

`Profiles/com.microsoft.VSCode.json` adds six gestures in VS Code. ← (Go Back) and → (Go Forward) replace the global ← (Back) and → (Forward). The other global gestures keep working.

- **Function menu (↓→↓):** New Text File, Command Palette, Quick Open, Find in Files, Toggle Panel, Toggle Sidebar, Go to Line, Close Editor.

| Gesture | HUD title | Shortcut | VS Code command |
|---|---|---|---|
| ↓↑ | Reload Window | ⌃⌥⌘R | `workbench.action.reloadWindow` |
| →↓ | Run in Terminal | ⌃⌥⌘T | `workbench.action.terminal.runSelectedText` |
| →↑ | Duplicate Workspace | ⌃⌥⌘D | `workbench.action.duplicateWorkspaceInNewWindow` |
| ←↓ | New File | ⌃⌥⌘N | `workbench.action.files.newUntitledFile` |
| ← | Go Back | ⌃- | `workbench.action.navigateBack` (default, no setup) |
| → | Go Forward | ⌃⇧- | `workbench.action.navigateForward` (default, no setup) |

**Setup:** Three of these commands have no default shortcut in VS Code: Reload Window, Run in Terminal and Duplicate Workspace. New File does have ⌘N, but Gesto sends ⌃⌥⌘N so that the file type can be set with `languageId`. Run "Preferences: Open Keyboard Shortcuts (JSON)" in VS Code and add these entries to the array. Without them, ↓↑, →↓, →↑ and ←↓ do nothing.

```json
[
  { "key": "ctrl+alt+cmd+r", "command": "workbench.action.reloadWindow" },
  { "key": "ctrl+alt+cmd+t", "command": "workbench.action.terminal.runSelectedText", "when": "editorTextFocus && editorHasSelection" },
  { "key": "ctrl+alt+cmd+d", "command": "workbench.action.duplicateWorkspaceInNewWindow" },
  { "key": "ctrl+alt+cmd+n", "command": "workbench.action.files.newUntitledFile", "args": { "languageId": "plaintext" } }
]
```

- **Go Back:** replaces the global ← (⌘[), which is "Outdent Line" in VS Code and would change your code. ⌃- is VS Code's default shortcut for navigating back through the cursor history. The "Zurück" switch in the settings does not apply to Go Back in VS Code, and the Gestures tab in the settings still lists the global ← (⌘[).
- **Go Forward:** replaces the global → (⌘]), which is "Indent Line" in VS Code and would change your code. ⌃⇧- is VS Code's default shortcut for navigating forward through the cursor history. The "Vorwärts" switch in the settings does not apply to Go Forward in VS Code, and the Gestures tab in the settings still lists the global → (⌘]).
- **Close Tab:** has no profile entry. The global ←→ (close tab, ⌘W) closes the active editor, and VS Code asks before discarding unsaved changes. The "Tab schließen" switch in the settings applies.
- **Run in Terminal:** runs the selected editor text as shell commands in the active terminal, immediately, with your user's rights and **without a confirmation from Gesto**, exactly like the VS Code command. It only fires while the editor has focus and text is selected. Check the selection first: →↓ is the mirror image of ↓→ (search menu), so a mix-up runs the selected text, and text from untrusted sources (a cloned README, a pasted snippet) can contain harmful commands. There is no undo. To turn the gesture off, remove the `ctrl+alt+cmd+t` entry from your keybindings.
- **Duplicate Workspace:** opens a new window with the same folders.
- **New File:** opens an untitled file. To choose the file type, change `languageId` in the keybindings entry (for example `markdown` or `python`). The default is `plaintext`. Gesto has no picker for this.
- VS Code Insiders (`com.microsoft.VSCodeInsiders`) has no profile. The ⌃⌥⌘ shortcuts are not known to clash with macOS or VS Code defaults, but ⌃⌘D is "Look Up" in macOS, so check ⌃⌥⌘D and your own hotkey tools for clashes.

### Finder

`Profiles/com.apple.finder.json` adds three gestures in Finder. It replaces no global gesture, so ← (Back), → (Forward) and all other global gestures keep working.

- **Function menu (↓→↓):** New Finder Window, New Folder, Get Info, Duplicate, Quick Look, Go to Folder, Connect to Server, Show Hidden Files, Move to Trash.

| Gesture | HUD title | Shortcut | Finder menu item |
|---|---|---|---|
| ↓↑ | Get Info | ⌘I | File > Get Info |
| ←↓ | Copy | ⌘C | Edit > Copy |
| →↓ | Move Item Here | ⌥⌘V | Edit > Move Item Here (shown while ⌥ is held) |

No setup is needed: all three are Finder's default shortcuts. The gestures act on the current selection, not on the item under the pointer; drawing a gesture does not change the selection.

- **Previous folder:** the global ← (Back) sends ⌘[ (⌘Ö on German keyboards), which is Go > Back in Finder. The profile has no entry for it. The "Zurück" switch in the settings turns it off in Finder too.
- **Next folder:** the global → (Forward) sends ⌘] (⌘Ä on German keyboards), which is Go > Forward in Finder. The profile has no entry for it. The "Vorwärts" switch in the settings turns it off in Finder too.
- **Get Info:** sends ⌘I without checking the selection. With items selected, Finder opens one info window per item, so many selected items open many windows. With nothing selected, Finder shows the info of the current folder.
- **Move (cut and paste):** Finder has no cut for files, so moving takes two gestures. Select the items and draw ←↓ (Copy), then open the target folder and draw →↓ (Move Item Here). Gesto keeps no state between the two gestures and never pastes on its own. Finder removes the items from their old place only as part of the move. If the clipboard holds no Finder items or the move fails, nothing happens and the originals stay where they were. Gesto deletes nothing. If an item with the same name exists in the target, Finder asks before replacing it. ↑← (Undo, ⌘Z) undoes the move in Finder. Gesto adds no confirmation of its own here, because Finder asks on name conflicts, undo is available and Gesto keeps no state.
- Mix-ups are harmless: →↓ is the mirror image of ↓→ (search menu), ↓↑ of ↑↓ (Finder settings).
- Open and save dialogs in other apps belong to those apps and keep their gestures. The Gestures tab in the settings lists only the global gestures.

### Brave

`Profiles/com.brave.Browser.json` adds five active Chromium gestures in Brave (following Gestura) and three inactive templates. ← (Back), → (Forward) and ←→ (Close Tab) stay global, and scrolling and site menus are not included.

- **Function menu (↓→↓):** New Tab, New Window, New Private Window, Reopen Closed Tab, Reload, Bookmark This Tab, Bookmark Manager, History, Downloads, Developer Tools.

| Gesture | HUD title | Shortcut | Brave menu item |
|---|---|---|---|
| ↑← | Previous Tab | ⌥⌘← | Window > Select Previous Tab |
| ↑→ | Next Tab | ⌥⌘→ | Window > Select Next Tab |
| ←↑ | Reload | ⌘R | View > Reload This Page |
| →← | Reopen Closed Tab | ⇧⌘T | File > Reopen Closed Tab |
| →↑ | New Tab | ⌘T | File > New Tab |

**Templates (off by default):** Listed in the **Apps** tab as dimmed „Vorlage: … (aus)“ rows with an „Aktivieren“ button:
- **←↓ – Close All Tabs** (`⌥⌘W`)
- **↓← – Stop Loading** (`Esc`) — while off, ↓← sends the global „Neuer Ordner“ (`⇧⌘N`), which opens a private window in Brave.
- **→↓←↑ – Brave Settings** (`⌘,`) — while off, →↓←↑ opens Gesto settings.

### Safari

`Profiles/com.apple.Safari.json` adds four active gestures in Safari (macOS only). ← (Back), → (Forward), ←→ (Close Tab) and →← (Reopen Closed Tab) stay global, so their switches in the settings work in Safari too. In Safari, ↑← and ↑→ replace the global Undo and Redo, and ←↑ replaces the global Rename.

- **Function menu (↓→↓):** New Tab, Close Tab, Reopen Closed Tab, Reload, Previous Tab, Next Tab.

| Gesture | HUD title | Shortcut |
|---|---|---|
| ↑← | Previous Tab | ⌃⇧⇥ |
| ↑→ | Next Tab | ⌃⇥ |
| ←↑ | Reload | ⌘R |
| →↑ | New Tab | ⌘T |

### Mail

`Profiles/com.apple.mail.json` adds eight active gestures in Apple Mail (macOS only). ← (Back), → (Forward) and ←→ (Close Tab) stay global. In Mail, ←↑ replaces the global Rename and ↓← replaces the global New Folder.

- **Function menu (↓→↓):** New Message, Get New Mail, Reply, Reply All, Forward, Archive, Mark as Read or Unread, Flag, Move to Junk, Move to Trash.

| Gesture | HUD title | Shortcut | Mail menu item |
|---|---|---|---|
| ←↑ | Get New Mail | ⇧⌘N | Mailbox > Get New Messages |
| →↑ | New Message | ⌘N | File > New Message |
| ←↓ | Reply | ⌘R | Message > Reply |
| →↓ | Reply All | ⇧⌘R | Message > Reply All |
| ↓← | Forward | ⇧⌘F | Message > Forward |
| ↑←↓ | Archive | ⌃⌘A | Message > Archive |
| ↓→↑ | Move to Trash | ⌘⌫ | Message > Move to Trash |
| ↓←↓ | Mark as Read or Unread | ⇧⌘U | Message > Mark |

- **Trash:** Move to Trash sends ⌘⌫ at once, without a confirmation of Gesto's own. Mail moves the messages to the Trash and does not empty it.
- **Global gestures:** the rest of the global gestures keep working in Mail, including the ones for opening and closing windows.
- The menu item names are those of the English menus. Verify them in your language's menu if they differ.

### Claude (local profile)

Gesto ships no profile for Claude Desktop (`com.anthropic.claudefordesktop`). You create it yourself in the settings, so it stays on your Mac and needs no file:

1. In the **Apps** tab, click **App hinzufügen …** and choose `Claude.app`.
2. Click **Geste hinzufügen**, draw →↑ in the drawing field, click **Kürzel aufnehmen** and press ⌘N, name it `New Chat`, then **Sichern**.
3. Click **Geste hinzufügen** again, draw →↓, record ⌘N once more, name it `New Code Session` and **Sichern**. Two shortcuts with the same keys are allowed; the names are what the HUD and help bar show.

| Gesture | HUD title | Shortcut | Claude Desktop menu item |
|---|---|---|---|
| →↑ | New Chat | ⌘N | New Chat |
| →↓ | New Code Session | ⌘N | New Session (in Code mode) |

- Claude Desktop names its ⌘N item after the current mode: New Chat, New Task or New Session. Both gestures send ⌘N, so →↓ starts a new chat while Claude is in chat mode and a new code session while it is in Code mode.
- Neither gesture replaces a global gesture; all global gestures keep working in Claude.
- New Project and voice mode are not included, because Claude Desktop has no keyboard shortcut for them.

### Chrome

`Profiles/com.google.Chrome.json` adds four active gestures in Chrome on macOS. ← (Back), → (Forward), ←→ (Close Tab) and →← (Reopen Closed Tab) stay global, so their switches in the settings work in Chrome too. The tab switches use ⌥⌘← and ⌥⌘→, as in Chrome's help.

- **Function menu (↓→↓):** New Tab, New Window, New Private Window, Reopen Closed Tab, Reload, Bookmark This Tab, Bookmark Manager, History, Downloads, Developer Tools.
- **Not tested on a Mac:** Chrome follows Google's keyboard shortcut help and the shortcuts of the Brave profile. Only Brave and Safari have been checked on a Mac. On Linux, the Chrome profile (`google-chrome`) has the same gestures and menu as the Chromium profile and is not tested.

| Gesture | HUD title | Shortcut |
|---|---|---|
| ↑← | Previous Tab | ⌥⌘← |
| ↑→ | Next Tab | ⌥⌘→ |
| ←↑ | Reload | ⌘R |
| →↑ | New Tab | ⌘T |

**Template (off by default):** Listed in the **Apps** tab as dimmed „Vorlage: … (aus)“ row with an „Aktivieren“ button:
- **↓← – Stop Loading** (`Esc`) — while off, ↓← does what the global gesture does.

### Firefox

`Profiles/org.mozilla.firefox.json` adds four active gestures in Firefox on macOS. On Linux, Firefox gets the function menu (since 1.7.0, not tested) with its own keys for private window and downloads. ← (Back), → (Forward), ←→ (Close Tab) and →← (Reopen Closed Tab) stay global, so their switches in the settings work in Firefox too. The tab switches use ⌥⌘← and ⌥⌘→.

- **Function menu (↓→↓):** New Tab, New Window, New Private Window, Reopen Closed Tab, Reload, Bookmark This Tab, Bookmark Manager, History, Downloads, Developer Tools.
- **Not tested on a Mac:** Firefox follows Mozilla's shortcut documentation. Only Brave and Safari have been checked on a Mac.

| Gesture | HUD title | Shortcut |
|---|---|---|
| ↑← | Previous Tab | ⌥⌘← |
| ↑→ | Next Tab | ⌥⌘→ |
| ←↑ | Reload | ⌘R |
| →↑ | New Tab | ⌘T |

**Template (off by default):** Listed in the **Apps** tab as dimmed „Vorlage: … (aus)“ row with an „Aktivieren“ button:
- **↓← – Stop Loading** (`Esc`) — while off, ↓← does what the global gesture does.

### Changing the bundled profiles

Bundled profiles (VS Code, Finder, Brave, Safari, Chrome, Firefox, Apple Mail) can be customized or turned off in the **Apps** tab of the settings:

- **Enable/disable switch:** Turning a bundled profile off keeps the profile in the list, but disables all of its app-specific gestures. While off, only global gestures apply in that app.
- **Customizations:** Every gesture in a bundled profile can be changed, removed, supplemented with new gestures, or re-recorded just like global bindings. Changes are stored as an overlay diff over the bundled defaults, referencing profile shortcuts by their title. If you previously created a user profile for an app that later gains a bundled profile, your existing overrides automatically become customizations on top of the bundled defaults.
- **Templates:** Inactive bundled templates appear as „Vorlage: <Titel> (aus)“ with an „Aktivieren“ button. Activating a template stores it in your profile diff; removing it returns it to a template.
- **Browser group (1.7.0):** The browsers with a bundled profile are listed in a "Browser" group below the other apps, closed when the settings open. On the Mac, a bundled profile is listed only when its app is installed or the profile has changes.
- **Treat as Browser (1.7.0):** A profile you created yourself has a switch "Treat as Browser". It gets the browser gestures (switch tabs, reload, new tab) and the function menu, while your own gestures take precedence. Switching off removes the browser gestures; your own gestures stay, and the profile can still be renamed and deleted.
- **Factory reset:** The "Auf Werkseinstellung zurücksetzen …" button restores the profile to its bundled defaults (turning templates back off) and turns it back on after confirmation.
- **Updates:** App updates preserve your customizations. New default gestures added in an update appear automatically alongside your existing modifications. If an update changes key combinations for a shortcut title, your modified gestures using that title automatically use the updated keys. Titles in shipped profiles are identifiers: renaming one detaches user changes that use it.

## App menu

By default, draw **↓** (down) to open the menu at the pointer (this gesture can be remapped or augmented in the **Gesten** tab). It shows up to eight app icons on a ring, one per direction (↑ ↗ → ↘ ↓ ↙ ← ↖). The icon under the pointer grows by 30 %. **Click an icon** with the left mouse button to start that app, or to bring it to the front if it is already running. Clicking an empty slot, the middle of the ring or anywhere outside it only closes the menu.

The menu also closes when you press **Escape**, click with another mouse button (including a right-click), or switch to another app. Escape and the closing click are swallowed while the menu is open, so the app below never sees them. Escape together with ⌘, ⌥ or ⌃ (for example ⌥⌘⎋, Force Quit) always passes through. Near a screen edge the ring is moved so that it stays fully on screen.

### Choosing the apps

Open the settings (Gesto menu-bar icon) and go to the **App-Menü** tab. The intro text dynamically lists all gestures currently mapped to opening the app menu. Every direction has a row with a button to choose an app (a file dialog for `.app` bundles) and a button to remove it. The choice is stored right away. With no app chosen, the gesture does not open a menu. The switch "App-Menü öffnen" in the Gestures tab turns the menu off completely, and you can map any gesture to it or remove its gesture entirely.

- Gesto stores only the bundle identifier and the name of each app, in its settings on your Mac. It resolves the app by its bundle identifier when you click, so an app that was moved or updated still starts.
- An app that is no longer installed is shown dimmed ("nicht gefunden"). Clicking it logs a warning and plays the system beep.
- The icons are loaded when you change the apps and when Gesto starts, never while you move the mouse. While the menu is open, Gesto also receives pointer moves for the hover enlargement (one cheap hit-test per move, redrawn only when the icon under the pointer changes). When the menu is closed Gesto sees no mouse movement at all.
- Problems are reported in the log, with bundle identifiers marked private. To read them: `log show --predicate 'subsystem == "com.gesto.app" AND category == "menu"' --last 5m`.

Clicks are matched against the same ring geometry (`AppMenuRing` in `GestoCore`) that the panel draws, and the eight sectors come from `MenuDirectionClassifier`: 45° each, clicks closer than 28 pt to the centre or farther than 112 pt hit nothing.

## Global gestures and actions

All global gestures are listed and configured in the **Gesten** tab of the settings.

### Adding a gesture

**+ Neue Geste** in the **Gesten** tab and **Geste hinzufügen** in an app profile open the same dialog. Gesture and action can be entered in either order, and nothing changes until you press **Sichern**.

- **Gesture:** draw it in the field with any mouse button or the trackpad, or build it with the arrow buttons. You do not need your trigger there, and a stroke in the dialog performs no action.
- **Action:** choose one in the action picker, activate an app, or record a keyboard shortcut with **Kürzel aufnehmen**. The name is optional; without one the key combination is the name. A shortcut with the same keys is reused unless you type a different name.
- **Occupied gestures:** the dialog shows what the gesture does and offers **Ersetzen**. The confirmation gesture of Quit App cannot be replaced. In an app profile, a global gesture does not count as occupied; the dialog says that it is replaced in that app.

### Action per gesture

Every row in the global gesture list has an action picker:
- **Built-in actions:** Back, Forward, Undo, Redo, Close Tab, Reopen Tab, Close Window, Hide App, Open Settings, Open App Menu, and Quit App.
- **System functions:** Volume Up, Volume Down, Mute, Brightness Up, Brightness Down, and Mission Control.
- **Activate app („App aktivieren…”):** Opens a file dialog to choose any `.app` bundle. Stored as bundle identifier and display name, resolved at perform time so moved or updated apps still open. Launches the app if not running or brings it to the front if running, and shows a transient HUD notice („App nicht verfügbar: \<Name\>“) if the app is missing or cannot be opened. Has no disable toggle; by default **←→↑** activates Finder. Available in both global gestures and app profiles.
- **User shortcuts:** Custom key combinations, recorded when you add or change a gesture (see below).

Multiple gestures can be mapped to the same action. When choosing an action that is already assigned to another gesture, a confirmation dialog appears: **Zusätzlich belegen** assigns the action to the new gesture as well, while **Abbrechen** reverts the picker.

Rows support context-specific actions:
- **Aufnehmen:** Re-records the gesture by drawing with the right mouse button while keeping its assigned action.
- **Entfernen:** Removes the gesture from active recognition. For default gestures, this marks them as removed.
- **Wiederherstellen:** Restores a previously removed default gesture.
- **Auf Standard zurücksetzen:** Resets a modified gesture back to its original factory action.
- **Alle Gesten auf Standard zurücksetzen…:** Reverts all global gesture customizations back to the default mappings after confirmation.

### Quit confirmation

**Quit App** (⌘Q) is a built-in action, bound to ↑↓↑← by default. With the confirmation on, the gesture does not quit at once:

- The gesture HUD at the bottom of the screen shows "Zum Beenden bestätigen: ↑↓↑→" and keeps showing it. There is no timer.
- Only the confirmation gesture (↑↓↑→ by default) sends ⌘Q.
- Any other recognized stroke cancels the confirmation and performs nothing, not even its own action. A plain right-click cancels too, but the context menu still opens. So do a discarded stroke, switching to another app, and input being paused.
- In the **Gesten** tab, the row **Bestätigungsgeste** under "App beenden" turns the confirmation on or off and records a new gesture with **Neu aufnehmen**. The confirmation gesture cannot be the same as a global gesture that quits.
- With the confirmation off, the quit gesture sends ⌘Q immediately.

### Own shortcuts

You record a custom key combination where you need it: in the dialog for a new gesture, or with **Eigenes Tastenkürzel aufnehmen…** in the action picker of an existing gesture. The **Eigene Tastenkürzel** section below the global list renames, re-records and deletes them; it appears once you have a shortcut.
- **Record the keys by pressing them**, as in macOS keyboard settings. The key is read through your current keyboard layout, so the letter you see on the key is the one that is recorded. Press **Escape** to cancel. Escape with a modifier (for example ⇧⎋) can be recorded.
- **Name the shortcut.** The name appears in the bottom help bar. Names longer than 40 characters are cut off. In the new gesture dialog the name is optional; renaming to an empty name is refused.
- **Refused combinations:** a printable key needs ⌘ or ⌃, and so do Tab and Space; keypad keys, F-keys and Return are not supported yet; and the macOS system shortcuts ⌘Q, ⇧⌘Q, ⌥⇧⌘Q, ⌃⌘Q, ⇧⌘3, ⇧⌘4, ⇧⌘5, ⌃⇧⌘3, ⌃⇧⌘4 and ⌥⌘D are reserved. The hint explains the refusal and recording continues.
- **⌘Tab and ⌘Space:** these are accepted, but macOS usually handles them before Gesto sees the key press, so they may not be recordable by pressing them.
- **Duplicates are allowed:** two shortcuts may use the same keys or the same name.
- **Unused shortcuts stay:** a shortcut that lost its gesture remains until you delete it.
- **Deleting** a shortcut that is still used asks first and reports how many gestures use it. After confirmation, those bindings are removed; default gestures return to their default action.

Shortcuts are saved in the settings and need no file. Assign one to a gesture in the action picker under **Eigene Kürzel**.

### Re-recording a gesture

Every active row in the global gesture list has an **Aufnehmen** button:
- Clicking **Aufnehmen** prompts to draw the replacement gesture with the right mouse button held down.
- Drawing replaces the row's gesture while keeping its assigned action intact.
- Conflicting gestures are rejected with a hint ("... ist bereits belegt mit ..."), even if already assigned to the same action. Nothing is silently overwritten or merged.
- Re-recording does not require a duplicate confirmation since the total number of gestures mapped to the action stays the same.
- Removed rows or rows with missing shortcuts cannot be recorded directly (restore them first).
- Pressing **Escape** or clicking **Abbrechen** cancels the recording.
- Re-recorded gestures take effect immediately upon saving and persist across app restarts.

Previously recorded system function gestures from earlier versions are automatically migrated into the unified global bindings list on update.

### How each system function is carried out

Volume and brightness do not use the same mechanism, so they behave differently:

| Function | How Gesto triggers it | Limits |
|---|---|---|
| Volume up, down, mute | Simulated media keys. macOS shows its own volume HUD. | Acts on the current output device. Devices without software volume (some HDMI and USB audio interfaces) show "not available". One step is 1/16. |
| Brightness up, down | Simulated media keys. macOS shows its own brightness HUD. | Only the built-in display and Apple displays react. Third-party external monitors (DDC) do not change. One step is 1/16. |
| Mission Control | Opens the Mission Control app (`/System/Applications/Mission Control.app`). | None. |

Gesto cannot tell whether a media key had an effect, so it logs nothing about it. The simulated keys carry a marker that Gesto's own event tap ignores.

## Blocked apps and websites

In the **Gesperrt** tab you can switch gestures off in chosen apps and on chosen websites. The trigger then goes straight to the app or page.

- **Lists:** apps and websites are two lists like the ones in System Settings. Every entry has a switch: switched off, it stays in the list but blocks nothing. Select a row and click **−** to remove it.
- **Apps:** **+** below the app list opens the app picker. Gesto itself cannot be blocked. The help bar does not appear in blocked apps.
- **Websites:** **+** below the website list opens a menu with **Website eingeben …** (type or paste a domain or a link) and **Aktuelle Seite**. Safari, Chrome and Brave are read through macOS Accessibility. If the page cannot be read, gestures stay on (fail-open). Other browsers (e.g. Firefox or Arc) are never read; gestures stay on there.
- **Domain or link:** the input is recognized by its path. `example.com` (or any URL without a path) is a **domain** and blocks the website with all its subdomains. An input with a path, such as `youtube.com/watch`, is a **link**: it blocks that exact host (no subdomains) and the pages below that path (`/watch` and `/watch/x`, not `/watchlist`). Scheme, port, `www.`, query and fragment are ignored (a link cannot target a hash-routed page such as `/app/#/inbox`), so pasting `https://www.youtube.com/watch?v=abc` blocks every page under `/watch`. Paths are compared as written (case-sensitive). The list holds at most 1000 websites.
- **Current page:** **Aktuelle Seite** in the **+** menu, or **Gesten auf dieser Seite deaktivieren** in the status menu, blocks the domain of the website of the last app other than Gesto.
- Changes take effect on the next right-button press, without a restart.
- **On a blocked page:** only the press is checked. The trigger reaches the page unchanged, and a tab switch counts from the next press.
- **Limits:** unknown pages (start page, `about:` or `file:` pages, a browser that does not answer within about 40 ms) stay allowed. In the manual test Safari returned a page address in 14 of 17 reads; the other reads stayed allowed. Gesto sets `AXManualAccessibility` once per Chrome or Brave process when a read fails; Brave was read without it in the manual test, Chrome was not measured.
- **Latency:** measured on a Mac16,1 with macOS 27.2.1, per right-button press in a browser with blocked sites: Safari median 8.4 ms, at most 42.6 ms; Brave median 0.5 ms, at most 8.5 ms. In other apps, or with no blocked site, Gesto reads nothing. A blocked link needs the same Accessibility read as a blocked domain, no additional call.
- **Privacy:** Gesto reads the page address only on a right-button press in Safari, Chrome or Brave while at least one website is blocked. It uses the domain, and the path only while a link is blocked, and keeps neither: nothing about the pages you visit is stored. It stores only the domains and links you enter (or the domain of the current page you block), on this Mac, transmits nothing and never writes page addresses, domains or paths to the log. Paused entries cause no read.
- **Debug builds:** the status menu shows "Seitenerkennung (Test #114)" with read count, detection rate and latency per browser, a switch for `AXManualAccessibility` and a reset button. Release builds contain none of this.

## Screenshots

<!-- screenshots: docs/images/*.png, added by the maintainer -->

## Requirements

- **macOS:** Target macOS 14 or later, Apple silicon or Intel (universal binary). Tested only on macOS 27.2.1 (Mac16,1); macOS 14, 15 and 26 are untested. To build from source: Xcode 26 or 27, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and a Swift 6 toolchain.
- **Linux:** Ubuntu 22.04+ / Zorin OS 17+ (`amd64`, GTK 4.6+) in an **X11 session**, or in a **Wayland session with GNOME 46** with the included GNOME extension (since 1.4.0; tested only on Zorin OS 18 with GNOME 46.0 and Brave, Ubuntu 24.04 is not tested; other Wayland desktops get the right-button drag only). Mouse only (no touchpad gestures), no media keys (volume/brightness); the app menu and onboarding tutorial are currently macOS-only. Blocked websites work on Linux too, since 1.4.0 (Websites tab, off by default; Chromium browsers are detected, only Brave is tested). The update check is opt-in on Linux too (Settings → General → Updates → “Nach Updates suchen”, off by default): Gesto then points to a new version and shows a link to the release page; for the Debian package it also shows the `sudo apt install ./gesto_X.Y.Z_amd64.deb` command. A home folder install can install the update itself: “Jetzt installieren” downloads the archive only after the click, checks its signature against the release key shipped in the install and its contents, asks once, and restarts Gesto. Installs outside your home folder, or without a signed release, are told why and get the release page only. The requests come from the small helper `gesto-update`, which runs only while the setting is on and a check is running; the daemon `gesto` contains no network code. The settings window has an “Über Gesto” tab with the version, the three GitHub buttons and the same privacy summary as on macOS (without a build number and without statistics). Linux profiles live in `GestoLinux/Resources/profiles/` (`/usr/share/gesto/profiles/` plus user drop-ins in `~/.config/gesto/profiles/`, matched by X11 `WM_CLASS`, or under GNOME Wayland by the window class that the extension reports). To build from source: Swift 6 toolchain plus `libgtk-4-dev`, `libxcb1-dev`, `libxext-dev`, `libcairo2-dev` and `pkg-config`.

## Building from source

### Project structure

```
Gesto/
├── GestoCore/        # Platform-independent core: gesture recognition, action mapping, profiles
├── GestoMac/         # macOS app: event tap, keyboard shortcuts, permissions, UI
│   └── project.yml   # XcodeGen spec, source of truth for the Xcode project
├── GestoLinux/       # Linux layer (X11, amd64): daemon, profiles, GTK 4 agent and settings
│   └── Desktop/      # Separate Swift package for GTK 4 processes (gesto-agent, gesto-settings)
├── Profiles/         # App profiles as JSON files, copied into the app bundle
├── docs/             # Website (GitHub Pages) and the signing guide
├── dev-docs/         # Internal developer notes (German), e.g. creating AI app profiles
└── gesto_features.md # Product scope, gesture list, order of work
```

Core tests and fixtures (recorded mouse paths, profile files) live in `GestoCore/Tests/`.

`GestoCore` has no dependency on AppKit or other Apple UI frameworks. This keeps it testable from the command line and reusable for Linux and a future Windows version.

### Development

Test the core without Xcode:

```bash
cd GestoCore
swift build
swift test
```

Build the macOS app:

```bash
open GestoMac/Gesto.xcodeproj
```

Then build and run from Xcode. After changing `GestoMac/project.yml` or adding files to the target, regenerate the project with `cd GestoMac && xcodegen generate`. Run the app unit tests from the command line (no signing needed):

```bash
cd GestoMac
xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test
```

Local builds report version `0.0.0`, so with the update check turned on they always show an available update.

Build and test the Linux layer in Docker (Ubuntu 22.04 with GTK 4.6 and xcb):

```bash
scripts/ci/test-linux.sh
```

Or install locally from source on a Linux machine:

```bash
GestoLinux/scripts/install-local.sh
```

#### Debug builds and the Accessibility permission

Debug builds are a separate app: `Gesto Debug.app` with the bundle identifier `com.gesto.app.debug`, an orange app icon, an orange menu bar symbol and the menu title "Gesto Debug …". Release builds and the app in Applications stay `com.gesto.app`. The two get separate Accessibility entries, settings (UserDefaults domain) and login items, so a Debug build never overwrites the permission of the installed release.

Debug settings start empty. To copy the release settings once, quit both builds and run the commands below. `defaults import` replaces the whole target domain, so keep the order of the two identifiers: the release (`com.gesto.app`) is only read, the Debug domain is overwritten. The import only runs if the export worked.

```bash
defaults export com.gesto.app "$TMPDIR/gesto-release.plist" &&
    defaults import com.gesto.app.debug "$TMPDIR/gesto-release.plist"
defaults delete com.gesto.app.debug accessibilityPromptShown   # otherwise Gesto Debug never asks
```

Run only one of the two at a time. Both would react to every gesture otherwise.

The Dock and the app switcher show an app under its file name, so the Debug build is named `Gesto Debug.app` there. An older Debug build named `Gesto.app` under `DerivedData/…/Debug/` can be deleted; it has the same bundle identifier and would otherwise compete for the Accessibility entry (issue #141).

macOS stores the Accessibility permission per bundle identifier together with the signing certificate of the copy that asked first. If another copy under the same identifier is signed differently, System Settings hides that entry: Gesto shows the prompt, but it does not appear in the Accessibility list (issue #141). This still applies between Debug copies, for example an Xcode build with your local certificate and an unsigned build under `build/` or `GestoMac/build/`. A Mac with only the release in Applications is not affected.

To get back to a clean state, quit Gesto, delete the build copies you no longer need and reset the entry. Use `com.gesto.app.debug` for the Debug build and `com.gesto.app` for the release:

```bash
tccutil reset Accessibility com.gesto.app.debug
tccutil reset ListenEvent com.gesto.app.debug
defaults delete com.gesto.app.debug accessibilityPromptShown   # Gesto asks only once otherwise
```

Then start the copy you want to use and confirm the prompt. A build signed with another certificate needs the same reset before it gets access.

Resetting `com.gesto.app` removes the permission of the installed release as well; it asks again on its next start.

## Contributing

This is a personal project, and issues and pull requests may not get a response. If you still want to contribute, please read [CONTRIBUTING.md](CONTRIBUTING.md) and open an issue before starting larger changes.

## Security

Please report vulnerabilities privately; see [SECURITY.md](SECURITY.md).

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE) for details.
