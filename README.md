# Gesto

System-wide mouse gestures for macOS. Draw a gesture with your mouse and trigger an action in any app, without the keyboard.

> **Status:** Early development. Not yet usable. The first milestone is the gesture recognition core.

## Features (planned)

- Four-direction gestures (8 directions in menus)
- Global actions such as back, undo, redo, close window, and open settings
- App-specific profiles defined as JSON files, so new apps can be added without changing the code
- App menu with 8 customizable slots
- Shortcut help bar when Gesto is activated
- Low resource usage as a top priority

See [`intent.md`](gesto_features.md) for the full scope and the planned order of work.

## Requirements

- macOS 14 or later
- Xcode 16 or later (for building the macOS app)
- Swift 6 toolchain

## Project structure

```
Gesto/
├── GestoCore/        # Platform-independent core: gesture recognition, action mapping, profiles
├── GestoMac/         # macOS app: event tap, keyboard shortcuts, permissions, UI
├── Profiles/         # App profiles as JSON files
└── Tests/            # Test fixtures (recorded mouse paths) and unit tests
```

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

Then build and run from Xcode. Run the app unit tests from the command line (no signing needed):

```bash
cd GestoMac
xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test
```

## Gesture recognition

`GestoCore` turns a stroke of mouse points into a sequence of the directions ↑ ↓ ← → and resolves it to an abstract action (`back`, `undo`, `redo`, `closeWindow`, `openSettings`). Recognition happens when the stroke ends.

Coordinates use the screen convention: origin top-left, `y` grows downward.

Parameters (`RecognizerConfiguration`):

| Parameter | Default | Meaning |
|---|---|---|
| `minimumSegmentLength` | 20 pt | Minimum movement before a segment produces a direction. Shorter jitter is ignored. Clamped to ≥ 1. |
| `boundaryTolerance` | 10° | Half-width of the ambiguity band around each 45° sector boundary. Inside the band the previous direction is kept if possible, otherwise the dominant axis wins. Clamped to 0–44°. |
| `maximumDirections` | 8 | Upper limit of directions per stroke. Longer strokes (scribbles, a missed mouse-up) are discarded and trigger no action. Clamped to ≥ 1. |

Non-finite parameter values fall back to the defaults.

Default bindings (`ActionMap.globalDefaults`) and the shortcuts GestoMac sends to the frontmost app: ← back (⌘[), ↑← undo (⌘Z), ↑→ redo (⌘⇧Z), ↓→ close window (⌘W), ↑↓ open settings (⌘,). Unbound gestures do nothing.

Shortcuts are resolved for the current keyboard layout, so ⌘Z hits the Z key on German (QWERTZ) keyboards too. Back tries "[" first and then "ö", because Finder and Safari use ⌘Ö on German keyboards. If a layout can type none of the candidates, the US key position is used.

Gesto sends ⌘W without its own confirmation and relies on the target app to ask before discarding unsaved work (e.g. the save sheet). Apps without such a prompt, like most browsers, close the tab or window immediately.

Test paths live in `GestoCore/Tests/GestoCoreTests/Fixtures/`. They are currently synthetic and generated with:

```bash
cd GestoCore
swift Scripts/generate_fixtures.swift Tests/GestoCoreTests/Fixtures
```

## Permissions

Gesto needs **Accessibility** access to read global mouse events and send keyboard shortcuts to other apps. Grant it in:

System Settings → Privacy & Security → Accessibility

Gesto asks once on first launch, shows the path in its menu, and starts gestures automatically once access is granted. No restart is needed.

Gesto does not collect or transmit any data. Gesture data stays on your machine.

## Contributing

Contributions are welcome once the core is stable. Until then, please open an issue before starting larger changes.

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE) for details.
