# Installing Gesto on Linux

This guide covers the Linux version of Gesto for Ubuntu 22.04+ and Zorin OS 17+ (`amd64`). There are two ways to install it:

- the **Debian package** (`gesto_X.Y.Z_amd64.deb`), updated with `apt` (sections 1 to 4), or
- the **home folder install** (`gesto-X.Y.Z-linux-amd64.tar.gz`) in `~/.local/opt/gesto`, which can **update itself** (section "Home folder install").

For macOS, see [README.md](README.md#macos).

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

## Profiles

Bundled app profiles are in `/usr/share/gesto/profiles` (for example Brave and VS Code). Your own profiles go into `~/.config/gesto/profiles` as JSON files. Profiles are plain JSON; the window class of an application selects its profile.

## Update

For the Debian package, Gesto tells you when a newer version exists (see "Update hint" below) and shows the command. Install the newer package over the old one, then restart Gesto:

```sh
sudo apt install ./gesto_X.Y.Z_amd64.deb
pkill -x gesto
gesto
```

If autostart is on, logging out and back in does the same. Only one `gesto` process runs at a time; if it does not restart, log out and back in.

### Update hint (optional)

In **Gesto Einstellungen → Allgemein → Updates**, **Nach Updates suchen** is off by default. When you turn it on, Gesto asks GitHub once at start and when you click **Jetzt prüfen** whether a newer version exists (GitHub sees your IP address; nothing else is sent). If there is one, the tray menu gets an entry at the top and the Updates section shows a link to the release page. For the Debian package it also shows the `apt` command above, and Gesto installs nothing itself. A home folder install (above) can install the update with **Jetzt installieren**, and downloads only after you click it. The check runs in the helper `gesto-update`, which starts only while the setting is on and a check runs; it needs `libcurl4`, which `apt` installs with the package. With the setting off, no network access happens at all.

## Uninstall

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

- X11 only. Wayland is not supported and was not tested. Under Wayland, app profiles and the overlay are not available.
- Mouse only: no touchpad gestures and no keyboard input.
- Memory: the background service uses about 18–25 MB. The tray and settings process (`gesto-agent`) measured about 100 MB on a test laptop; the target is 35 MB and is not met yet.

## Reporting problems

Open an issue at <https://github.com/paulp143/Gesto/issues>. Include your Ubuntu or Zorin version, the output of `echo $XDG_SESSION_TYPE`, and the terminal output of `gesto`.
