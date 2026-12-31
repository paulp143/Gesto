<p align="center">
  <img src="Gesto_logo.png" alt="Gesto app icon" width="128">
</p>

# Gesto

**Draw a line, get things done.** Gesto brings mouse gestures to your desktop. Hold a mouse button, draw a stroke, and the action runs in any app, without the keyboard. It runs on macOS, Linux and Windows.

Website: <https://paulp143.github.io/Gesto/> · Full manual: [MANUAL.md](MANUAL.md)

## Download

| Platform | Get it | Guide |
|---|---|---|
| **macOS**, Apple silicon and Intel | [Latest release](https://github.com/paulp143/Gesto/releases/latest), or `brew install --cask paulp143/gesto/gesto` | [First launch](MANUAL.md#first-launch) |
| **Linux**, amd64, X11 or Wayland with GNOME 46 | [Latest release](https://github.com/paulp143/Gesto/releases/latest) (`.deb` or home-folder archive) | [INSTALLING.md](INSTALLING.md) |
| **Windows 11**, x64 and ARM64 | [Gesto for Windows](https://github.com/paulp143/Gesto-Windows) | [Installation guide](https://github.com/paulp143/Gesto-Windows/blob/main/docs/installation.md) |

System requirements are in [MANUAL.md](MANUAL.md#requirements).

> [!NOTE]
> **macOS:** Gesto is not notarized by Apple, because notarization needs a paid developer account. On the first launch, macOS needs one extra step: see [First launch](MANUAL.md#first-launch).

## Why Gesto

- **Works in every app.** Gestures are global. A trail follows your pointer, and a small HUD shows the action while you draw.
- **Yours to change.** Assign any gesture to any action, record your own shortcuts, and give each app its own gestures with simple JSON profiles.
- **Quick menus.** An app menu opens your favourite apps at the pointer. The function menu lists the commands of the app in front.
- **Light and private.** It uses very little CPU and memory. No account, no telemetry. The only exception is the optional update check, off by default, which asks `api.github.com` for the latest version. Details: [Privacy](MANUAL.md#privacy).

## Quick start

1. Install Gesto for your system (see the table above).
2. Hold the **right mouse button** (on a trackpad: two-finger click), draw a stroke and release.
3. Try the defaults: ← goes back, → goes forward, ↑← undoes.

Open the settings from the menu-bar icon (macOS), the application menu (Linux) or the notification area (Windows).

## Documentation

- [MANUAL.md](MANUAL.md): all features, gestures, app profiles, triggers and privacy details (macOS and Linux)
- [INSTALLING.md](INSTALLING.md): Linux installation, updates, Wayland with GNOME 46 and uninstalling
- [Gesto for Windows](https://github.com/paulp143/Gesto-Windows): the Windows version, with its own [documentation](https://github.com/paulp143/Gesto-Windows/tree/main/docs)
- [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md)

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE).
