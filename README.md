<p align="center">
  <img src="Gesto_logo.png" alt="Gesto app icon" width="128">
</p>

# Gesto

System-wide mouse gestures for macOS. Draw a gesture with your mouse and trigger an action in any app, without the keyboard.

> **Status:** Early development. The core and a first macOS app work: you can draw gestures with the right mouse button and trigger the global core actions. App profiles for VS Code and Finder ship with the app, and so does an app menu that launches your favorite apps (↓); the help bar overlay is available in Debug builds (automatic display on app activation follows).

## Features

Available now:

- Four-direction gesture recognition with fixed angle sectors and a minimum stroke length
- Global core actions: back, forward, undo, redo, close window, open settings, open app menu (each can be switched off individually)
- App menu: ↓ opens a ring of up to eight app icons at the pointer; click an icon to start or activate that app. You choose the apps in the settings (see below)
- Live feedback while drawing: a trail follows the pointer, and a small HUD at the bottom of the screen shows the recognized directions as arrows plus the bound action, and below it up to three possible next gestures from the active profile (or global gestures)
- System functions: volume, mute, brightness and Mission Control, each bound to a gesture you draw yourself in the settings (see below)
- Menu-bar app with a settings window (General, Gestures, App menu, Permissions), launch at login, and a pause switch
- Shortcuts resolved for the current keyboard layout (e.g. German QWERTZ)
- App profiles as JSON files: the profile of the frontmost app adds or overrides gestures (VS Code and Finder so far, see below)
- Low resource usage as a top priority

Planned:

- Shortcut help bar overlay: available now via the Debug menu item "Hilfeleiste zeigen" (duration 1–15 s configurable in the General tab of settings, default 4 s); automatic display when Gesto or an app is activated follows in #29

See [`gesto_features.md`](gesto_features.md) (German) for the full scope and the planned order of work.

## Usage

Hold the **right mouse button** (trackpad: two-finger click) and drag to draw a gesture, then release. A plain right-click without a gesture is replayed, so context menus keep working.

Open the settings from the Gesto menu-bar icon.

## Requirements

- macOS 14 or later
- Xcode 16 or later (for building the macOS app)
- Swift 6 toolchain

## Project structure

```
Gesto/
├── GestoCore/        # Platform-independent core: gesture recognition, action mapping, profiles
├── GestoMac/         # macOS app: event tap, keyboard shortcuts, permissions, UI
│   └── project.yml   # XcodeGen spec, source of truth for the Xcode project
├── Profiles/         # App profiles as JSON files, copied into the app bundle (VS Code and Finder so far)
└── gesto_features.md # Product scope, gesture list, order of work
```

Core tests and fixtures (recorded mouse paths, profile files) live in `GestoCore/Tests/`.

`GestoCore` has no dependency on AppKit or other Apple UI frameworks. This keeps it testable from the command line and reusable for a future Windows version.

## Development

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

## Gesture recognition

`GestoCore` turns a stroke of mouse points into a sequence of the directions ↑ ↓ ← → and resolves it to an abstract action (`back`, `forward`, `undo`, `redo`, `closeWindow`, `openSettings`, `openAppMenu`). Recognition happens when the stroke ends.

Coordinates use the screen convention: origin top-left, `y` grows downward.

Parameters (`RecognizerConfiguration`):

| Parameter | Default | Meaning |
|---|---|---|
| `minimumSegmentLength` | 20 pt | Minimum movement before a segment produces a direction. Shorter jitter is ignored. Clamped to ≥ 1. |
| `boundaryTolerance` | 10° | Half-width of the ambiguity band around each 45° sector boundary. Inside the band the previous direction is kept if possible, otherwise the dominant axis wins. Clamped to 0–44°. |
| `maximumDirections` | 8 | Upper limit of directions per stroke. Longer strokes (scribbles, a missed mouse-up) are discarded and trigger no action. Clamped to ≥ 1. |

Non-finite parameter values fall back to the defaults.

If macOS disables the event tap during a stroke (timeout or secure input), or a mouse-up gets lost, the stroke is discarded and triggers no action. The next right-button press starts a new stroke.

Default bindings (`ActionMap.globalDefaults`) and the shortcuts GestoMac sends to the frontmost app: ← back (⌘[), → forward (⌘]), ↑← undo (⌘Z), ↑→ redo (⌘⇧Z), ↓→ close window (⌘W), ↑↓ open settings (⌘,), ↓ open the app menu (no shortcut, see "App menu"). Unbound gestures do nothing.

**Side effects of ← and →:** they send ⌘[ and ⌘] to the frontmost app, also where these shortcuts edit instead of navigating: in Xcode and many other text editors they indent or outdent the current line. A slightly sloppy right or left drag is enough to trigger them. Undo (↑←) reverts it. Both can be switched off individually in the settings ("Vorwärts" and "Zurück"), and profiles can override them (VS Code does).

Shortcuts are resolved for the current keyboard layout, so ⌘Z hits the Z key on German (QWERTZ) keyboards too. Back tries "[" first and then "ö", Forward tries "]" first and then "ä", because Finder and Safari use ⌘Ö and ⌘Ä on German keyboards. If a layout can type none of the candidates, the US key position is used.

Gesto sends ⌘W without its own confirmation and relies on the target app to ask before discarding unsaved work (e.g. the save sheet). Apps without such a prompt, like most browsers, close the tab or window immediately.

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

- **Matching:** by bundle identifier, case-insensitive.
- **Overlay:** a profile entry replaces only its own gesture. All other global gestures keep working.
- **Actions:** either a known action name (`back`, `forward`, `undo`, `redo`, `closeWindow`, `openSettings`, `openAppMenu`) or a custom shortcut with a title. Custom shortcuts need a key from `a–z`, `0–9` or one of `- = [ ] \ ; ' , . /` or a backtick (`` ` ``), plus `command` or `control` as a modifier.
- **Errors:** a broken entry is skipped, a broken file is ignored. Both are logged under the category `profile` in Console.app (subsystem `com.paulp143.gesto`). The app keeps running.
- **Duplicates:** if two files name the same bundle identifier, the first file in name order wins.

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

Gestures are lists of `up`, `down`, `left`, `right` without two equal neighbors, at most 8 directions. The format is documented in `GestoCore/Sources/GestoCore/ProfileDecoder.swift`.

### VS Code

`Profiles/com.microsoft.VSCode.json` adds seven gestures in VS Code. ← (Go Back) and → (Go Forward) replace the global ← (Back) and → (Forward). The other global gestures keep working.

| Gesture | HUD title | Shortcut | VS Code command |
|---|---|---|---|
| ↓↑ | Reload Window | ⌃⌥⌘R | `workbench.action.reloadWindow` |
| ←→ | Close Tab | ⌘W | Close Editor (default, no setup) |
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
- **Close Tab:** sends ⌘W. VS Code closes the active editor and asks before discarding unsaved changes. The global ↓→ (close window, also ⌘W) stays active. The "Fenster schließen" switch in the settings does not turn off Close Tab.
- **Run in Terminal:** runs the selected editor text as shell commands in the active terminal, immediately, with your user's rights and **without a confirmation from Gesto**, exactly like the VS Code command. It only fires while the editor has focus and text is selected. Check the selection first: →↓ is the mirror image of ↓→ (close window), so a mix-up runs the selected text, and text from untrusted sources (a cloned README, a pasted snippet) can contain harmful commands. There is no undo. To turn the gesture off, remove the `ctrl+alt+cmd+t` entry from your keybindings.
- **Duplicate Workspace:** opens a new window with the same folders.
- **New File:** opens an untitled file. To choose the file type, change `languageId` in the keybindings entry (for example `markdown` or `python`). The default is `plaintext`. Gesto has no picker for this.
- VS Code Insiders (`com.microsoft.VSCodeInsiders`) has no profile. The ⌃⌥⌘ shortcuts are not known to clash with macOS or VS Code defaults, but ⌃⌘D is "Look Up" in macOS, so check ⌃⌥⌘D and your own hotkey tools for clashes.

### Finder

`Profiles/com.apple.finder.json` adds three gestures in Finder. It replaces no global gesture, so ← (Back), → (Forward) and all other global gestures keep working.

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
- Mix-ups are harmless: →↓ is the mirror image of ↓→ (close window), ↓↑ of ↑↓ (Finder settings).
- Open and save dialogs in other apps belong to those apps and keep their gestures. The Gestures tab in the settings lists only the global gestures.

## App menu

Draw **↓** (down) to open the menu at the pointer. It shows up to eight app icons on a ring, one per direction (↑ ↗ → ↘ ↓ ↙ ← ↖). The icon under the pointer grows by 30 %. **Click an icon** with the left mouse button to start that app, or to bring it to the front if it is already running. Clicking an empty slot, the middle of the ring or anywhere outside it only closes the menu.

The menu also closes when you press **Escape**, click with another mouse button (including a right-click), or switch to another app. Escape and the closing click are swallowed while the menu is open, so the app below never sees them. Escape together with ⌘, ⌥ or ⌃ (for example ⌥⌘⎋, Force Quit) always passes through. Near a screen edge the ring is moved so that it stays fully on screen.

### Choosing the apps

Open the settings (Gesto menu-bar icon) and go to the **App-Menü** tab. Every direction has a row with a button to choose an app (a file dialog for `.app` bundles) and a button to remove it. The choice is stored right away. With no app chosen, ↓ does not open a menu. The switch "App-Menü öffnen" in the Gestures tab turns the menu off completely, and a profile can bind ↓ to something else.

- Gesto stores only the bundle identifier and the name of each app, in its settings on your Mac. It resolves the app by its bundle identifier when you click, so an app that was moved or updated still starts.
- An app that is no longer installed is shown dimmed ("nicht gefunden"). Clicking it logs a warning and plays the system beep.
- The icons are loaded when you change the apps and when Gesto starts, never while you move the mouse. While the menu is open, Gesto also receives pointer moves for the hover enlargement (one cheap hit-test per move, redrawn only when the icon under the pointer changes). When the menu is closed Gesto sees no mouse movement at all.
- Problems are reported in the log, with bundle identifiers marked private. To read them: `log show --predicate 'subsystem == "com.paulp143.gesto" AND category == "menu"' --last 5m`.

Clicks are matched against the same ring geometry (`AppMenuRing` in `GestoCore`) that the panel draws, and the eight sectors come from `MenuDirectionClassifier`: 45° each, clicks closer than 28 pt to the centre or farther than 112 pt hit nothing.

## System functions

Six system functions can be bound to gestures of your own: **volume up**, **volume down**, **mute**, **brightness up**, **brightness down** and **Mission Control**. They have no default gesture, so nothing changes until you bind one.

### Binding a gesture

Open the settings (Gesto menu-bar icon), go to the **Gesten** tab and find the section **Systemfunktionen**. Press **Aufnehmen** next to a function, then draw the gesture with the right mouse button (trackpad: two-finger click and drag). The directions Gesto recognizes are taken over and stored right away. **Abbrechen** (or Escape, while the settings window is in front) ends a recording, and **Entfernen** removes a gesture.

- While Gesto waits for the stroke, the HUD shows "Aufnahme" and the stroke is not sent to any app and triggers no action. One right-click without a drag is swallowed too, with a hint.
- A gesture that is already in use is **rejected** and nothing is changed: you get a hint like "← ist bereits belegt mit „Zurück“". This covers the default gestures (including ↓ for the app menu) and the gestures of the other system functions. Only an exact match counts: ←↑ and ← are different gestures.
- A single direction (for example ↑) is a valid gesture. Up to eight directions are allowed.
- Recording needs gestures to be running (not paused under "Allgemein") and the Accessibility permission. Otherwise the section says so.
- App profiles win in their app: if a profile binds the same gesture (see "App profiles"), the profile's action runs there. The section says so under the list.
- Your gestures are stored in Gesto's settings on your Mac. Nothing leaves the computer.

### How each function is carried out

Volume and brightness do not use the same mechanism, so they behave differently:

| Function | How Gesto triggers it | Limits |
|---|---|---|
| Volume up, down, mute | Simulated media keys. macOS shows its own volume HUD. | Acts on the current output device. Devices without software volume (some HDMI and USB audio interfaces) show "not available". One step is 1/16. |
| Brightness up, down | Simulated media keys. macOS shows its own brightness HUD. | Only the built-in display and Apple displays react. Third-party external monitors (DDC) do not change. One step is 1/16. |
| Mission Control | Opens the Mission Control app (`/System/Applications/Mission Control.app`). | None. |

Gesto cannot tell whether a media key had an effect, so it logs nothing about it. The simulated keys carry a marker that Gesto's own event tap ignores.

## Permissions

Gesto needs **Accessibility** access to read global mouse events and send keyboard shortcuts to other apps. Grant it in:

System Settings → Privacy & Security → Accessibility

Gesto asks once on first launch, shows the path in its menu, and starts gestures automatically once access is granted. No restart is needed.

Gesto does not collect or transmit any data. Gesture data stays on your machine.

## Contributing

The repository is currently private and for personal use. Please open an issue before starting larger changes.

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE) for details.
