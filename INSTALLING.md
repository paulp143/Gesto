# Installing Gesto on Linux

This guide covers the Linux version of Gesto: an `amd64` Debian package for Ubuntu 22.04+ and Zorin OS 17+. For macOS, see [README.md](README.md#macos).

## Requirements

- Ubuntu 22.04 or later, or Zorin OS 17 or later (GTK 4.6+). Other distributions are not tested.
- An **X11 session**. Check with `echo $XDG_SESSION_TYPE`; it must print `x11`. Wayland is not supported.
- Mouse gestures only: right-button drag, no touchpad gestures, no media keys.

## 1. Download and verify

Download `gesto_X.Y.Z_amd64.deb` and `gesto_X.Y.Z_amd64.deb.sha256` from the [latest release](https://github.com/paulp143/Gesto/releases/latest) into the same folder, then run:

```sh
sha256sum -c gesto_X.Y.Z_amd64.deb.sha256
```

The output must be `gesto_X.Y.Z_amd64.deb: OK`.

## 2. Install

```sh
sudo apt install ./gesto_X.Y.Z_amd64.deb
```

`apt` installs the required GTK and X11 libraries automatically. The package contains three programs:

| Program | Purpose |
| --- | --- |
| `gesto` | Background service: reads the mouse and sends the shortcuts. |
| `gesto-agent` | Tray icon, gesture overlay (HUD) and help bar. Started by `gesto`. |
| `gesto-settings` | Settings window. Also listed as **Gesto Einstellungen** in the application menu. |

The package has no root scripts. It does not change your system beyond the files under `/usr/bin` and `/usr/share/gesto`.

## 3. Grant input permissions

Gesto needs read access to the mouse and write access to `/dev/uinput`. Keyboards stay closed, so Gesto cannot read what you type.

Either open **Gesto Einstellungen** and click **Einrichten…** (you get a password prompt), or run once in a terminal:

```sh
sudo /usr/share/gesto/setup-permissions.sh
```

This installs a udev rule that gives your login session access to mice and `/dev/uinput`. Check it with:

```sh
getfacl /dev/uinput | grep "user:$USER"
```

A line with `rw` means the grant is active. If the status in the settings still shows missing access, log out and back in.

**Note:** The grant on `/dev/uinput` applies to your whole login session, not only to Gesto. Any program you run can use it to send keys to other applications. This is inherent to sending shortcuts through uinput.

## 4. Start

- Open **Gesto Einstellungen** from the application menu, or run `gesto` in a terminal (add `--no-agent` to run the service without the tray icon, HUD and help bar).
- Turn on **autostart** in **Gesto Einstellungen** so Gesto starts with your session.

After starting, a Gesto icon appears in the top panel. Draw a gesture with the right mouse button held down, for example ← then → to close a tab in Brave.

### Terminal output

Messages from `gesto` go to the terminal. If a gesture does nothing, start `gesto` in a terminal and read its status line. `status: permissionMissing` means step 3 is not done.

## Profiles

Bundled app profiles are in `/usr/share/gesto/profiles` (for example Brave and VS Code). Your own profiles go into `~/.config/gesto/profiles` as JSON files. Profiles are plain JSON; the window class of an application selects its profile.

## Update

Install the newer package over the old one, then restart Gesto:

```sh
sudo apt install ./gesto_X.Y.Z_amd64.deb
pkill -x gesto
gesto
```

If autostart is on, logging out and back in does the same. Only one `gesto` process runs at a time; if it does not restart, log out and back in.

### Update hint (optional)

In **Gesto Einstellungen → Allgemein → Updates**, **Nach Updates suchen** is off by default. When you turn it on, Gesto asks GitHub once at start and when you click **Jetzt prüfen** whether a newer version exists (GitHub sees your IP address; nothing else is sent). If there is one, the tray menu gets an entry at the top and the Updates section shows the `apt` command above and a link to the release page. Gesto does not download or install anything itself. The check runs in the helper `gesto-update`, which the package installs next to `gesto`; it needs `libcurl4`, which `apt` installs with the package. With the setting off, no network access happens at all.

## Uninstall

1. Turn off autostart in **Gesto Einstellungen**.
2. Remove the input permissions and stop Gesto:

   ```sh
   pkill -x gesto; pkill -x gesto-agent
   sudo /usr/share/gesto/setup-permissions.sh --uninstall
   ```

   This drops the granted rights at once. You do not need to log out.
3. Remove the package:

   ```sh
   sudo apt remove gesto
   ```

Your own profiles in `~/.config/gesto/` are kept. Delete that folder if you no longer need them.

## Migrating from a local install

Earlier test builds were installed with `GestoLinux/scripts/install-local.sh` into `~/.local/opt/gesto`. Remove that installation before installing the package:

```sh
pkill -x gesto; pkill -x gesto-agent; pkill -x gesto-settings
rm -rf ~/.local/opt/gesto
rm -f ~/.config/autostart/gesto.desktop ~/.local/share/applications/gesto-settings.desktop
```

Then follow steps 2 to 4 above.

## Known limits

- X11 only. Wayland is not supported and was not tested. Under Wayland, app profiles and the overlay are not available.
- Mouse only: no touchpad gestures and no keyboard input.
- Memory: the background service uses about 18–25 MB. The tray and settings process (`gesto-agent`) measured about 100 MB on a test laptop; the target is 35 MB and is not met yet.

## Reporting problems

Open an issue at <https://github.com/paulp143/Gesto/issues>. Include your Ubuntu or Zorin version, the output of `echo $XDG_SESSION_TYPE`, and the terminal output of `gesto`.
