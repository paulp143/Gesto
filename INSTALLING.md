# Installing Gesto on Linux

This guide covers the Linux version of Gesto for Ubuntu 22.04+ and Zorin OS 17+ (`amd64`) under X11, and since 1.4.0 under Wayland with GNOME 46 (see "Wayland with GNOME 46" below). There are two ways to install it:

- the **Debian package** (`gesto_X.Y.Z_amd64.deb`), updated with `apt` (sections 1 to 4), or
- the **home folder install** (`gesto-X.Y.Z-linux-amd64.tar.gz`) in `~/.local/opt/gesto`, which can **update itself** (section "Home folder install").

For macOS, see [README.md](README.md#macos).

## Requirements

- Ubuntu 22.04 or later, or Zorin OS 17 or later (GTK 4.6+). Other distributions are not tested.
- An **X11 session** (check with `echo $XDG_SESSION_TYPE`; it prints `x11`), or a **Wayland session with GNOME 46** (it prints `wayland`; see "Wayland with GNOME 46"). Other Wayland desktops (KDE, Sway and others) are not supported with their own features; there Gesto runs the right-button drag only.
- Mouse gestures only: no touchpad gestures, no media keys.
- Tested (1.4.0): Zorin OS 18 only, under X11 and under Wayland with GNOME 46.0, with the Brave browser. Everything else, including Ubuntu 24.04, other distributions and other browsers, is **not tested**.

## 1. Download and verify

Download `gesto_X.Y.Z_amd64.deb` and `gesto_X.Y.Z_amd64.deb.sha256` from the [latest release](https://github.com/paulp143/Gesto/releases/latest) into the same folder, then run:

```sh
sha256sum -c gesto_X.Y.Z_amd64.deb.sha256
```

The output must be `gesto_X.Y.Z_amd64.deb: OK`.

Optional, for releases after 1.5.0: check that the file was built by the release workflow of this repository. This needs the [GitHub CLI](https://cli.github.com/), signed in to a GitHub account. It shows where the file comes from, not that the code is harmless.

```sh
gh attestation verify gesto_X.Y.Z_amd64.deb --repo paulp143/Gesto --signer-workflow paulp143/Gesto/.github/workflows/release.yml --source-ref refs/tags/vX.Y.Z
```

## 2. Install

```sh
sudo apt install ./gesto_X.Y.Z_amd64.deb
```

`apt` installs the required GTK and X11 libraries automatically. The package contains three programs:

| Program | Purpose |
| --- | --- |
| `gesto` | Background service: reads the mouse and sends the shortcuts. Also listed as **Gesto** in the application menu (issue #252). |
| `gesto-agent` | Tray icon, gesture overlay (HUD) and help bar. Started by `gesto`. |
| `gesto-settings` | Settings window. Also listed as **Gesto Einstellungen** in the application menu. |

The package has no root scripts. It does not change your system beyond the files under `/usr/bin`, `/usr/share/gesto` and `/usr/share/applications`.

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

- Open **Gesto** from the application menu. It starts Gesto without a terminal. Or open **Gesto Einstellungen**, or run `gesto` in a terminal (add `--no-agent` to run the service without the tray icon, HUD and help bar).
- In **Gesto Einstellungen › Allgemein**, the row under Start shows whether Gesto runs. When it does not, the button **Starten** starts it.
- Turn on **autostart** in **Gesto Einstellungen** so Gesto starts with your session.

After starting, a Gesto icon appears in the top panel. Draw a gesture with the right mouse button held down, for example ← then → to close a tab in Brave.

### Terminal output

Messages from `gesto` go to the terminal. If a gesture does nothing, start `gesto` in a terminal and read its status line. `status: permissionMissing` means step 3 is not done.

## Home folder install (updates itself)

Use this install if you want Gesto to install its updates itself. It needs no root rights for the program files; only the input permissions in step 3 use `sudo`, once.

### 1. Download and verify

Download these three files of the release into one folder: `gesto-X.Y.Z-linux-amd64.tar.gz`, `gesto-X.Y.Z-linux-amd64.tar.gz.sha256` and `gesto-X.Y.Z-linux-amd64.tar.gz.sig`.

```sh
sha256sum -c gesto-X.Y.Z-linux-amd64.tar.gz.sha256
```

The output must be `gesto-X.Y.Z-linux-amd64.tar.gz: OK`.

Optional, for releases after 1.5.0, with the [GitHub CLI](https://cli.github.com/) signed in to a GitHub account: check that the archive was built by the release workflow of this repository.

```sh
gh attestation verify gesto-X.Y.Z-linux-amd64.tar.gz --repo paulp143/Gesto --signer-workflow paulp143/Gesto/.github/workflows/release.yml --source-ref refs/tags/vX.Y.Z
```

Then check the signature **before you unpack the archive**. Take the public key of the release from the repository at the same tag, and compare the signer with the fingerprint stored there:

```sh
curl -fLO https://raw.githubusercontent.com/paulp143/Gesto/vX.Y.Z/GestoLinux/Resources/update-key.gpg
curl -fL https://raw.githubusercontent.com/paulp143/Gesto/vX.Y.Z/scripts/release/linux-signing-key.fingerprint
gpgv --homedir "$(mktemp -d)" --keyring ./update-key.gpg --status-fd 1 \
    gesto-X.Y.Z-linux-amd64.tar.gz.sig gesto-X.Y.Z-linux-amd64.tar.gz | grep '^\[GNUPG:\] VALIDSIG'
```

The last field of the `VALIDSIG` line must be the same 40 characters as in `linux-signing-key.fingerprint`. Anything else means the archive is not from the release key: do not install it.

### 2. Install

```sh
tar -xzf gesto-X.Y.Z-linux-amd64.tar.gz
cd gesto-X.Y.Z
./install-user.sh
```

`install-user.sh` copies Gesto to `~/.local/opt/gesto`, adds **Gesto** and **Gesto Einstellungen** to the application menu and prints the next step. It refuses to run while Gesto is running (`pkill -x gesto` stops it), while the Debian package is installed, and when `libcurl4` is missing (`sudo apt install libcurl4`). It never uses `sudo`.

The home-folder installation also needs `libxcb-xinput0` for the trigger keys (issue #282). If it is missing, `install-user.sh` says so and names the command: `sudo apt install libxcb-xinput0`.

### 3. Grant input permissions

Same as section 3, with the path of the home folder install:

```sh
sudo ~/.local/opt/gesto/share/gesto/setup-permissions.sh
```

### 4. Start

Open **Gesto** from the application menu, or run `~/.local/opt/gesto/bin/gesto`. Turn on autostart in the settings as usual.

### Updates

With the update check on (Settings → General → Updates → "Nach Updates suchen"), Gesto shows a new version as described in "Update" below. Click **Jetzt installieren**: Gesto downloads the archive and its signature, checks the signature with the release key in the install, checks the contents of the archive and its version, and then asks **Installieren und neu starten**. Click it and Gesto restarts as the new version. **Abbrechen** or closing the dialog removes the download and changes nothing.

Gesto refuses to update itself, and shows the reason in the Updates section, when the install is not a folder of its own (it must be named `gesto` and contain only `bin/` and `share/`), when the folder is not writable for you, or when the install was made without a signed release. In that case the release page link still works: install the new archive by hand as above.

An update installed with **Jetzt installieren** does not add the **Gesto** menu entry (issue #252). Once after updating from 0.2.x, quit Gesto and run `./install-user.sh` from the new archive (section 2) to add it.

### Switching from the .deb to a home folder install

1. Turn off **autostart** in **Gesto Einstellungen**. The autostart entry points to the program in `/usr/bin`, which the package removes.
2. Stop Gesto and remove the input permissions of the package:

   ```sh
   pkill -x gesto; pkill -x gesto-agent; pkill -x gesto-settings
   sudo /usr/share/gesto/setup-permissions.sh --uninstall
   ```
3. Remove the package: `sudo apt remove gesto`.
4. Follow the home folder install above, sections 2 to 4.
5. Turn on **autostart** again, so the entry points to `~/.local/opt/gesto`.

Your own profiles in `~/.config/gesto/` are kept.

## Wayland with GNOME 46

Since 1.4.0 Gesto also runs in a Wayland session with **GNOME 46** (for example Zorin OS 18). GNOME does not let a program draw on the screen or see the active window, so Gesto brings a small **GNOME Shell extension** for that. It is tested only on Zorin OS 18 with GNOME 46.0; other GNOME versions are refused (an older one such as GNOME 42 gets a hint and runs the right-button drag only), and Ubuntu 24.04 is **not tested**. Check your session with `echo $XDG_SESSION_TYPE` and your version with `gnome-shell --version`.

**Without the extension**, under Wayland, gestures work with the right mouse button (or another mouse button without modifier keys) and mean the same in every app. There are no app profiles, no HUD, no trail line, no help bar and no menus, and no key or modifier triggers.

**With the extension**, app profiles, HUD, trail line, help bar, function menu and search menu work as under X11, and so do the custom triggers: a mouse button with modifier keys, a single key, and modifier keys alone.

### Turn it on, step by step

1. Install and start Gesto as described above.
2. Open **Gesto Einstellungen › Allgemein**. At the bottom is the section **GNOME-Erweiterung**, shown only in a GNOME Wayland session.
3. Turn on **GNOME-Erweiterung verwenden**. Gesto copies the extension to `~/.local/share/gnome-shell/extensions/gesto@paulp143.github.io` and adds only its own entry to the list of enabled extensions. Your other extensions and the global switch for extensions are not touched.
4. **Log out and log in again.** GNOME loads extensions only at login. Afterwards the status line says **Aktiv**.
5. If the status says that extensions are turned off in GNOME, turn them on in the **Extensions** app and log in again.

Turning the switch off removes the entry and the copy again. The extension only talks to Gesto on your computer, through a socket in `$XDG_RUNTIME_DIR` that only your account can open. It reads selected text (the primary selection, never the clipboard) only for the search menu. It is not active while the screen is locked and works again after unlocking.

### Limits under Wayland

- **Super as a trigger is not available.** GNOME uses the key itself, and Gesto cannot see its release reliably. Gesto runs the right-button drag instead and says so in the settings.
- **A single modifier key** (for example Alt alone) as the trigger works, but after holding it and moving the mouse, clicking, the scroll wheel, dragging and shortcuts with that key are lost, for example Alt+click. The settings warn about this; a combination such as Ctrl+Alt is better.
- **While a gesture is drawn with a key or modifier trigger, and until the key is released, other keys and clicks do not reach the app.** After a gesture with a modifier key plus a mouse button, other keys and clicks reach the app only once the modifier key is released.
- **While a mouse button is held, the trigger key does nothing.** If you press the trigger key while a mouse button is held down, no gesture starts, and the key does not reach the app either.
- **Apps that take over keyboard shortcuts** (virtual machines, remote desktop) do not pass a single-key trigger to Gesto. It does not work there.
- Under other Wayland desktops (KDE, Sway and others) only the right-button drag works, without profiles or overlay.

## Blocking gestures on websites

Since 1.4.0 gestures can be turned off on single websites on Linux, too, under X11 and under Wayland with GNOME. It is off by default; without turning it on, nothing changes.

1. Open **Gesto Einstellungen › Websites**.
2. Add a domain (`example.com`, which blocks the site with all its subdomains) or a link (blocks only that page and the pages below it).
3. Turn on **Gesten auf diesen Websites abschalten**. Gesto reads the address of the page in front for this, and only while a Chromium browser is in front. Of that address only host and path are read, and none of it is stored or logged.
4. The detection needs the **accessibility services of the desktop** (AT-SPI). If they are off, Gesto asks first and turns them on for all apps of your account, which can cost memory and processing time. When you turn the blocking off again, Gesto turns them off again, but only if it turned them on itself and no screen reader runs. If they were already on, Gesto never changes them.
5. **Restart your browser** afterwards. Chromium builds the information that Gesto reads only when it starts with the accessibility services on, so the blocking works only after the restart.

Detected are Chromium browsers (Brave, Chrome, Chromium, Edge, Vivaldi and Opera). **Only Brave is tested**; the other browsers are not tested. Firefox is not detected.

## Profiles

Bundled app profiles are in `/usr/share/gesto/profiles` (for example Brave, Chrome and VS Code). Your own profiles go into `~/.config/gesto/profiles` as JSON files. Profiles are plain JSON; the window class of an application selects its profile.

Since 1.5.0 you do not have to write JSON: in the settings, the **Apps** tab edits the bundled profiles and creates new ones from the installed programs (under X11 also from the open windows), and **Gestures** adds gestures with an action or a key combination. Changes apply at once. JSON files you put into the folder are read when Gesto starts; the settings never change them. A profile created from a program entry may need another identifier: if the help bar shows “Gestures · identifier” when you switch to the app, it is right.

## Update

For the Debian package, Gesto tells you when a newer version exists (see "Update hint" below) and shows the command. Install the newer package over the old one, then restart Gesto:

```sh
sudo apt install ./gesto_X.Y.Z_amd64.deb
pkill -x gesto
gesto
```

If autostart is on, logging out and back in does the same. Only one `gesto` process runs at a time; if it does not restart, log out and back in.

Under Wayland with GNOME 46 and the GNOME Shell extension, a later update of the extension takes effect only after you restart Gesto and then log out and back in: first quit and start Gesto, then log out and back in, because GNOME loads the extension only at login.

### Update hint (optional)

In **Gesto Einstellungen → Allgemein → Updates**, **Nach Updates suchen** is off by default. When you turn it on, Gesto asks GitHub once at start and when you click **Jetzt prüfen** whether a newer version exists (GitHub sees your IP address; nothing else is sent). If there is one, the tray menu gets an entry at the top and the Updates section shows a link to the release page. For the Debian package it also shows the `apt` command above, and Gesto installs nothing itself. A home folder install (above) can install the update with **Jetzt installieren**, and downloads only after you click it. The check runs in the helper `gesto-update`, which starts only while the setting is on and a check runs; it needs `libcurl4`, which `apt` installs with the package. With the setting off, no network access happens at all.

## Uninstall

**Before you remove Gesto (both installs), turn off two things in Gesto Einstellungen**, because removing the program does not undo them:

- **Website blocking** (tab **Websites**). If Gesto turned on the accessibility services of the desktop for it, turning the blocking off turns them off again. `apt remove` does not, and then they stay on.
- **GNOME-Erweiterung verwenden** (tab **Allgemein**, Wayland with GNOME only). The extension is a copy in your home folder, `~/.local/share/gnome-shell/extensions/gesto@paulp143.github.io`, so the package does not remove it either. Turning the switch off removes the entry and the copy.

If Gesto is already gone, do it by hand:

```sh
gnome-extensions disable gesto@paulp143.github.io
rm -rf ~/.local/share/gnome-shell/extensions/gesto@paulp143.github.io
```

If the file `~/.config/gesto/accessibility-enabled-by-gesto` exists, Gesto turned the accessibility services on, and they may still be on. If you use a screen reader, leave them on. Otherwise turn them off with `gsettings set org.gnome.desktop.interface toolkit-accessibility false` and delete that file. If the file does not exist, the services were on before Gesto and are not Gesto's to change.

### Debian package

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

### Home folder install

1. Turn off autostart in **Gesto Einstellungen**.
2. Stop Gesto and drop the input permissions:

   ```sh
   pkill -x gesto; pkill -x gesto-agent; pkill -x gesto-settings
   sudo ~/.local/opt/gesto/share/gesto/setup-permissions.sh --uninstall
   ```
3. Remove the program and its menu entry:

   ```sh
   rm -rf ~/.local/opt/gesto ~/.local/share/applications/gesto-settings.desktop ~/.local/share/applications/gesto.desktop
   ```

Your own profiles in `~/.config/gesto/` are kept in both cases. Delete that folder if you no longer need them.

## Migrating from a local install

Earlier test builds were installed with `GestoLinux/scripts/install-local.sh` into `~/.local/opt/gesto`. Remove that installation before installing the package:

```sh
pkill -x gesto; pkill -x gesto-agent; pkill -x gesto-settings
rm -rf ~/.local/opt/gesto
rm -f ~/.config/autostart/gesto.desktop ~/.local/share/applications/gesto-settings.desktop ~/.local/share/applications/gesto.desktop
```

Then follow steps 2 to 4 above.

## Known limits

- X11, and Wayland with GNOME 46 (since 1.4.0, tested only on Zorin OS 18 with Brave). Other Wayland desktops get the right-button drag only, without profiles or overlay. Ubuntu 24.04 and other distributions are not tested.
- The limits of the Wayland triggers are listed under "Wayland with GNOME 46": no Super trigger, a single modifier key costs its other uses while held, other keys and clicks do not reach the app during a key or modifier trigger, the trigger key does nothing while a mouse button is held, and apps that take over shortcuts do not pass a single-key trigger on.
- Website blocking needs a restart of the browser after turning it on, and detects only Chromium browsers (tested: Brave).
- Mouse only: no touchpad gestures. Keys work only as triggers.
- A recorded key combination needs Ctrl for letters, digits, Tab, Space and Backspace. Super, AltGr, function keys, Delete and Return cannot be recorded, and combinations the desktop uses itself do not arrive.
- The glow of the line (off by default) needs noticeably more processing power than the line alone.
- Memory: the background service uses about 18–25 MB. The tray and settings process (`gesto-agent`) measured about 100 MB on a test laptop; the target is 35 MB and is not met yet.

## Reporting problems

Open an issue at <https://github.com/paulp143/Gesto/issues>. Include your Ubuntu or Zorin version, the output of `echo $XDG_SESSION_TYPE`, and the terminal output of `gesto`.
