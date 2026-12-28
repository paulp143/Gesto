# Öffentliche Schnittstelle von Gesto

Ab Version 1.0.0 gilt Semantic Versioning vollständig (siehe [releasing.md](releasing.md)). Dieses Dokument legt fest, was zur öffentlichen Schnittstelle gehört und welche Änderungen welche Versionsstelle erfordern (Issue #269).

**Gehört dazu:** Profil-Format, Einstellungen und Bindungen auf der Platte, die Standardbelegung der Gesten, der lokale Socket-Vertrag unter Linux, die Namen der Release-Dateien und das Update-Format, `gesto --print-active-app`.

**Gehört nicht dazu:** Oberfläche und Texte, interne Swift-APIs von `GestoCore`, Build-Skripte, die Standard-Einträge des Such-Menüs (Inhalt wie UI-Text), die übrigen Flags des Programms `gesto`.

Die Abschnitte 2 bis 6 folgen mit den Issues #271 bis #274.

## 1. Profilformat

Ein Profil ist eine JSON-Datei pro App. Gesto liest `formatVersion` 1.

**Oberste Schlüssel**

| Schlüssel | Typ | Regel |
| --- | --- | --- |
| `formatVersion` | Zahl | Muss `1` sein, sonst wird die ganze Datei abgelehnt. |
| `bundleIdentifier` | Text | Wird ohne Leerzeichen am Rand übernommen, darf nicht leer sein. |
| `bindings` | Liste | Die Einträge, siehe unten. |
| `menu` | Liste (optional) | Funktionsmenü der App (↓→↓), ab 1.3.0, siehe unten. Ältere Versionen ignorieren den Schlüssel. |

Unbekannte oberste Schlüssel werden ignoriert. Die mitgelieferten Profile nutzen `comment` für Hinweise.

**Eintrag in `bindings`**

- `gesture`: Liste aus `up`, `down`, `left`, `right`. Zwei gleiche Richtungen nebeneinander sind nicht erlaubt, höchstens 8 Richtungen.
- Entweder `action` (Name aus der Aktionsliste unten) oder `shortcut` (`{ "key": …, "modifiers": [...] }`) mit `title`.
- `enabled` (optional, `true` oder `false`): `false` macht den Eintrag zur inaktiven Vorlage.
- `title` zusammen mit `action` ist ein Fehler. Unbekannte Schlüssel im Eintrag werden ignoriert.

**Abschnitt `menu` (ab 1.3.0, Funktionsmenü der App, Geste ↓→↓)**

- Jeder Eintrag: `title` (Pflicht, nach dem Trimmen nicht leer) und `shortcut` (`{ "key": …, "modifiers": [...] }`, gleiche Regeln wie bei `bindings`).
- `title` wird gekürzt auf höchstens 100 Zeichen. Steuerzeichen und Formatzeichen (etwa NUL, Tab, Bidi-Steuerzeichen) werden entfernt.
- `icon` (optional): Name eines SF Symbols, zum Beispiel `"envelope"`, nur Buchstaben, Ziffern, `.` und `_`, höchstens 64 Zeichen. Ein anderer Wert zeigt kein Symbol. Unter Linux wird der Name über eine feste Tabelle auf ein GTK-Symbol abgebildet; ein nicht zugeordneter Name zeigt kein Symbol.
- Höchstens 20 Einträge. Weitere werden ignoriert, mit einer Meldung.
- Ein Menü-Fehler verwirft nur seinen Eintrag oder den Abschnitt. Die Datei wird nie abgelehnt.
- `menu: []` schaltet das Funktionsmenü für diese App bewusst ab. Es gibt dann keinen Ersatz aus den Bindings.
- Enthält `menu` Einträge, und ist davon keiner gültig, zählt das wie ein fehlendes `menu`: Es gilt der Ersatz unten. So schaltet ein Tippfehler das Menü nicht still ab.
- Fehlt `menu`, ist `null` oder keine Liste, zeigt das Menü die eigenen Tastenkürzel-Bindings der App (ohne Symbole), in Hinweis-Reihenfolge, ohne Built-in-Aktionen und Systemfunktionen.
- Nur Tastenkürzel werden gesendet. Menüeinträge, die Bedienungshilfen anderer Apps drücken, gibt es nicht.
- Ältere Versionen (vor 1.3.0) ignorieren `menu` vollständig.

**Fehlerverhalten:** Ein fehlerhafter Eintrag wird einzeln übersprungen, eine fehlerhafte Datei ganz. Bei doppelter Geste innerhalb einer Datei gewinnt der erste Eintrag. Bei zwei Dateien mit derselben Bundle-ID gewinnt die Datei, die zuerst sortiert wird.

**Tasten**

- Modifier: `command`, `shift`, `option`, `control`.
- Druckbare Tasten: `a–z`, `0–9`, `- = [ ] \ ; ' , . /` und Backtick.
- Sondertasten: `leftArrow`, `rightArrow`, `upArrow`, `downArrow`, `tab`, `space`, `escape`, `pageUp`, `pageDown`, `home`, `end`, `backspace`.
- `command` oder `control` ist Pflicht für druckbare Tasten, `tab`, `space` und `backspace`. Pfeile, `escape`, `pageUp`, `pageDown`, `home` und `end` gehen auch ohne Modifier.

**Aktionsnamen** (30, Rohwerte in `GestureAction.swift`):

| Gruppe | Namen |
| --- | --- |
| Navigation | `back`, `forward`, `undo`, `redo`, `closeTab`, `reopenTab`, `closeWindow`, `hideApp`, `quitApp` |
| Fenster und Apps | `openSettings`, `openAppMenu`, `newWindow`, `openGestoSettings`, `switchApp`, `spotlight`, `searchMenu`, `appFunctionMenu` |
| Bearbeiten | `save`, `saveAs`, `newFolder`, `rename`, `selectAll`, `copy`, `paste`, `cut`, `italic`, `find` |
| Ansicht und Hilfe | `toggleSidebar`, `openHelp`, `screenshot` |

Eine Aktion, die Gesto nicht kennt, ist ein Fehler dieses Eintrags. Systemfunktionen (`system`) und App-Aktivierungen (`activateApp`) kann ein Profil nicht setzen.

**Zuordnung**

- macOS: Bundle-Identifier, Vergleich ohne Groß- und Kleinschreibung.
- Linux: Klasse aus `WM_CLASS` (ersatzweise die Instanz), ebenfalls ohne Groß- und Kleinschreibung.
- Linux liest zuerst `~/.config/gesto/profiles`, dann die mitgelieferten Profile. macOS liest nur die mitgelieferten.
- `gesto --print-active-app` zeigt den Wert, der zugeordnet wird.

**Titel mitgelieferter Profile** sind Teil der Schnittstelle: Gespeicherte Änderungen der Nutzer verweisen per Titel auf einen Kürzel-Eintrag (`profileShortcut`). Ein umbenannter Titel bricht diese Änderung.

**Regel für `formatVersion`**

- Die Version bleibt `1` für alle abwärtskompatiblen Änderungen: neue Aktionen, neue Schlüssel, neue optionale Felder. Ältere Versionen überspringen unbekannte Aktionen einzeln.
- Eine neue Version `2` gibt es nur zusammen mit einem MAJOR-Release.
- Neuere Versionen lesen jede frühere `formatVersion` weiter.
- Mitgelieferte Profile nutzen die niedrigste Version, die sie ausdrücken können.
- Jede neue Form bekommt Fixtures unter `GestoCore/Tests/GestoCoreTests/CompatibilityFixtures/profiles/vX.Y.Z/`.

## 2. Einstellungen und Bindungen

**Speicherort**

- macOS: UserDefaults-Schlüssel `settings`, Wert sind die JSON-Bytes von `GestoSettings.encodedData()`.
- Linux: `$XDG_CONFIG_HOME/gesto/settings.json` (gleiche Bytes, Standard `~/.config/gesto/settings.json`). Sperre `settings.lock` (`flock`). Eine Datei, die nicht als JSON-Objekt lesbar ist, wird vor dem nächsten Schreiben nach `settings.json.invalid` umbenannt und nicht still überschrieben.
- Statistik (nur macOS): `usage-JJJJ.json` je Jahr im Ordner `Statistics` unter Application Support der Bundle-ID. Feld `format` mit Wert `1` (`UsageFileFormat.currentFormat`). `sites` bleibt als leere Liste und jede Zeile trägt dort den Index `-1`, damit ältere Versionen die Datei lesen. Linux hat keine Statistik.

**Weitere gespeicherte Werte**

| Ort | Name | Inhalt |
| --- | --- | --- |
| macOS, UserDefaults | `firstLaunchCompleted` | Ersteinrichtung abgeschlossen |
| macOS, UserDefaults | `tutorialFinished` | Einführung abgeschlossen |
| macOS, UserDefaults | `accessibilityPromptShown` | Bedienungshilfen-Hinweis gezeigt |
| macOS, UserDefaults | `legacyDefaultsMigrated` | Übernahme aus der früheren Einstellungsdatei erledigt |
| macOS, UserDefaults | `releaseNotesLastSeenVersion` | zuletzt gesehene Version der Neuerungen |
| macOS, UserDefaults | `wrappedNotificationState` | Zustand der Wrapped-Mitteilung |
| Linux, Konfigurationsordner | `release-notes-seen` | zuletzt gesehene Version der Neuerungen |
| Linux, Konfigurationsordner | `autostart/gesto.desktop` | Autostart |
| Linux, Konfigurationsordner | `accessibility-enabled-by-gesto` | Zustandsdatei (ab 1.4.0): leer, Rechte 0600. Sie besteht nur, solange Gesto die Bedienungshilfen des Desktops für die Website-Sperre selbst eingeschaltet hat. Gesto schreibt sie erst nach der Bestätigung des Nutzers und vor dem Einschalten, setzt `IsEnabled` beim Ausschalten der Sperre nur dann zurück, wenn sie besteht, und löscht sie dann. Sie folgt keinem symbolischen Link. `ScreenReaderEnabled` wird nur gelesen, nie gesetzt |
| Linux, Erweiterungsordner | `gesto@paulp143.github.io` unter `$XDG_DATA_HOME/gnome-shell/extensions` (Standard `~/.local/share/…`) | Kopie der Erweiterung (ab 1.4.0), angelegt und gelöscht vom Schalter „GNOME-Erweiterung verwenden“ in den Einstellungen |

**Schlüssel der Einstellungsdatei** (`GestoSettings.CodingKeys`). „Standard“ gilt, wenn der Schlüssel fehlt oder ungültig ist. „Seit“ ist die erste Version, die den Schlüssel geschrieben hat; ältere Dateien ohne Schlüssel lesen den Standard.

| Schlüssel | Form | Standard | Seit |
| --- | --- | --- | --- |
| `gesturesEnabled` | Wahrheitswert | `true` | 0.0.4 |
| `disabledActions` | Liste von Aktionsnamen (siehe §1) | `[]` | 0.0.4 |
| `disabledSites` | Liste aus Texten oder `{"host", "path"?, "paused"?}` | `[]` | 0.0.4 |
| `disabledApps` | Liste aus `{"bundleIdentifier", "name", "paused"?}` | `[]` | 0.0.4 |
| `liquidGlassEnabled` | Wahrheitswert | `true` | 0.0.4 |
| `checksForUpdates` | Wahrheitswert | `false` | 0.0.4 |
| `collectsStatistics` | Wahrheitswert | `true` | 0.0.8 |
| `closeTabSwitchMigrated` | Wahrheitswert, nur Marker | — | 0.0.4 |
| `launcherApps` | Objekt Richtung → `{"bundleIdentifier", "name"}` | `{}` | 0.0.4 |
| `systemFunctionGestures` | nur gelesen, wird nicht mehr geschrieben | — | 0.0.4 |
| `helpBarDurationSeconds` | Ganzzahl 1–15 | `4` | 0.0.4 |
| `showsHelpBarOnActivation` | Wahrheitswert | `true` | 0.0.4 |
| `globalBindingOverrides` | Liste, siehe unten | `[]` | 0.0.4 |
| `userShortcuts` | Liste `{"id", "title", "shortcut": {"key", "modifiers"}}` | `[]` | 0.0.4 |
| `appProfiles` | Liste `{"bundleIdentifier", "name", "isEnabled"?, "deleted"?, "bindingOverrides"}`. `deleted: true` (ab 1.5.0, nur geschrieben, wenn gesetzt) steht für ein gelöschtes mitgeliefertes Profil, immer mit `isEnabled: false` und ohne Überschreibungen; ältere Versionen lesen „abgeschaltet“. Fixture `settings-v1.5.0.json` Ab 1.7.0 `browser: true` (nur geschrieben, wenn gesetzt) markiert ein eigenes Profil als Browser: es wirkt über die Browser-Vorlage (`BrowserTemplate`), steht in der Gruppe „Browser“ und bleibt umbenenn- und löschbar; ein Wert, der kein Wahrheitswert ist, gilt als `false`. Fixture: `CompatibilityFixtures/settings/settings-v1.7.0.json`. | `[]` | 0.0.4 |
| `quitConfirmation` | `{"enabled", "gesture"}` | an, `["up","down","up","right"]` | 0.0.4 |
| `hudPosition` | `{"mode":"pointer"}` oder `{"mode":"screen","x","y"}` (Tausendstel) | Bildschirmmitte unten, `500/1000` | 0.0.4 |
| `helpBarPosition` | wie `hudPosition` | `500/1000` | 0.0.4 |
| `trailStyle` | `{"color": "accent" oder "#RRGGBB", "width"}` | `accent`, `4` | 0.0.4 |
| `trailEffects` | `{"glow"?, "arrow"?: Wahrheitswert, "arrowSize"?: Ganzzahl 50–200 (Prozent)}`, Schlüssel und jedes Feld nur geschrieben, wenn abweichend; macOS, ab 1.5.0 auch Linux | Leuchten aus, Pfeil an, `100` | 1.1.0 |
| `directionTolerance` | Ganzzahl, begrenzt auf den zulässigen Bereich | `20` | 0.0.4 |
| `gestureTrigger` | 0.5.0: Vorgabename als Text (z. B. `"middleButtonDrag"`); ab 0.6.0: Objekt, für eine Taste `{"key", "label", "modifiers"}` (Beispiel in `settings-v0.6.0.json`) | Rechtsklick ziehen | 0.5.0 |
| `secondGestureTrigger` | wie `gestureTrigger`, nur geschrieben, wenn gesetzt; ungültig oder gleich `gestureTrigger` gilt als aus; nur macOS nutzt ihn, Linux behält ihn beim Speichern (Beispiel in `settings-v1.8.0.json`) | aus | 1.8.0 |
| `searchMenuEntries` | Liste `{"id", "kind": "web"/"spotlight"/"finder", "name", "url"?, "enabled"}`, nur geschrieben, wenn abweichend | Standardliste | 0.0.9 |
| `language` | `"system"`, `"de"` oder `"en"`, nur geschrieben, wenn nicht `system` | `system` | 0.7.0 |
| `linuxSiteBlockingEnabled` | Wahrheitswert, nur geschrieben, wenn `true`; nur Linux nutzt ihn | `false` | 1.4.0 |

Beispiele der verschachtelten Formen stehen in den Fixtures `settings-v1.1.0.json`, `settings-v0.7.0.json` und `settings-v0.0.4.json` (Ordner `CompatibilityFixtures/settings`).

**Globale Überschreibungen** (`globalBindingOverrides`): Jeder Eintrag hat `gesture` (Liste aus `up`, `down`, `left`, `right`) und genau eines von: `action` (Aktionsname), `system` (Systemfunktion), `userShortcut` (Kennung eines Nutzerkürzels), `activateApp` (`{"bundleIdentifier", "name"}`), `profileShortcut` (Titel) oder `removed: true`.

**Deutung**

- Überschreibungen sind ein Unterschied zur Standardbelegung. Eine nicht genannte Geste folgt der jeweils aktuellen Standardbelegung. Beispiel: `↓→` war bis 0.0.8 `hideApp` und ist seit 0.0.9 `searchMenu`. Eine Datei mit einer Überschreibung behält ihren Wert, eine Datei ohne sie folgt der neuen Belegung.
- Fehlende Schlüssel nehmen den Standard, ungültige Werte einzeln ebenso. Nur eine Datei, die gar kein JSON-Objekt ist, wird als Ganzes verworfen (Linux: umbenannt, siehe Speicherort).

**Änderungsregel**

- Nur Schlüssel hinzufügen. Nie einen Schlüssel umbenennen, seinen Typ oder seine Bedeutung ändern.
- Eine neue Wertform muss in älteren Versionen auf den Standard zurückfallen. Beispiel: der Auslöser war in 0.5.0 ein Text, ist seit 0.6.0 ein Objekt; eine Version, die das Objekt nicht kennt, darf dafür nicht die ganze Datei verwerfen.
- Ein Feld, dessen Standard sich ändern kann, wird nur geschrieben, wenn es vom Standard abweicht.
- Entfernte Felder bleiben lesbar. Beispiel: `systemFunctionGestures`.
- Jede Änderung am Schreiber legt `settings-vX.Y.Z.json` in `CompatibilityFixtures/settings` an und verschiebt `latestWriterFixture` in `SettingsCompatibilityTests`. Fixtures werden nie geändert.
- Die Tests in `SettingsCompatibilityTests` und `LinuxSettingsCompatibilityTests` müssen die neue Datei lesen und gleich deuten.

**Downgrade:** nicht zugesagt. Ältere Versionen ignorieren neuere Schlüssel und schreiben ohne sie.

## 3. Standardbelegung

Die Belegung ab 1.0 steht lesbar in `gesto_features.md` (Abschnitt „Endgültige Standardbelegung“) und wird von Snapshots abgesichert:

- `ActionMap.globalDefaults` und die Profile in `Profiles/` und `GestoLinux/Resources/profiles/`: `GestoCore/Tests/GestoCoreTests/CompatibilityFixtures/default-bindings.snapshot` (zusammen mit `QuitConfirmation.defaultGesture` und dem Standard-Auslöser `secondaryButtonDrag`).
- `LinuxActionMap.defaults` (wirksame globale Belegung unter Linux): `GestoLinux/Tests/GestoLinuxKitTests/Fixtures/linux-global-defaults.snapshot`.
- Die Menüeinträge der mitgelieferten Profile stehen als Zeilen `menu\t…` in denselben Snapshots. Sie sind Inhalt: Eine Änderung eines Eintrags ist PATCH (Tasten korrigieren) oder MINOR (neuer Eintrag), eine Änderung des Titels eines Eintrags wie bei Profil-Titeln MAJOR.

| Änderung | SemVer |
|---|---|
| Standardgeste ändern oder entfernen, Quit-Geste, Standard-Auslöser | MAJOR |
| Geste oder **Titel** eines mitgelieferten Profils ändern oder entfernen | MAJOR |
| Neue Standardgeste auf einer bisher freien Geste | MINOR |
| Neues mitgeliefertes App-Profil (in den Release-Notes nennen) | MINOR |
| Tasten eines Profil-Kürzels für denselben Befehl korrigieren | PATCH |

Die Standard-Einträge des Such-Menüs sind Inhalt und kein Teil der Schnittstelle. Ein Snapshot ändert sich nur bewusst, mit der SemVer-Einstufung im Pull Request.

## 4. Linux-Socket-Vertrag

Gelockt durch `GestoLinux/Tests/GestoAgentProtocolTests/WireContractTests.swift` (jede Nachrichtenart als Literal-Zeile) und `LinuxUpdateContractTests.swift`.

**Agent-Socket.** Der Daemon startet den Agenten mit einem `socketpair`; der Agent bekommt sein Ende als fd 0. Eine Nachricht ist eine Zeile, Felder sind durch Tab getrennt, Textfelder escaped (`\` → `\\`, Tab → `\t`, Zeilenumbruch → `\n`). Längste Zeile 16 384 Byte ohne Zeilenumbruch, längere werden bis zum Zeilenumbruch verworfen.

| Richtung | Art | Felder nach der Art |
|---|---|---|
| Daemon → Agent | `hud-show`, `hud-hide`, `help-bar-hide`, `stroke-begin`, `trail-point`, `search-menu-close`, `launch-files` | keine |
| | `hud-update` | Pfeile, Beschriftung |
| | `hud-text` | Text, Millisekunden |
| | `help-bar` | Titel, Sekunden, dann Paare Pfeile und Beschriftung |
| | `tray` | `running` oder `paused` oder `attention` plus Text |
| | `problem` | Titel, Text |
| | `overlay-style` | 8 Felder: HUD-Anker (3), Hilfeleisten-Anker (3), Linienbreite, Farbe (`RRGGBB` oder `accent`) |
| | `update-setting` | `1` oder `0` |
| | `trail-effects` (ab 1.5.0) | Leuchten `1`/`0`, Pfeil `1`/`0`, Pfeilgröße in Prozent (50–200). Folgt auf `overlay-style`; ohne diese Nachricht zeichnet der Empfänger ohne Effekte |
| | `search-menu-open` | Dreiergruppen `web` oder `files`, Titel, Vorlage (leer bei `files`) |
| | `function-menu-open` (ab 1.3.0) | Menü-Nummer, dann Dreiergruppen: GTK-Symbolname (leer für keins), Titel, Kürzel-Text |
| | `function-menu-close` (ab 1.3.0) | keine |
| | `page-watch` (ab 1.4.0) | `1` oder `0`, laufende Nummer: Seitenadresse im vordersten Fenster mitlesen (`1`) oder nicht mehr (`0`) |
| | `page-recheck` (ab 1.4.0) | laufende Nummer: erneut nach der Seite fragen, ohne dass das Fenster vorn gewechselt hat (Druck auf gesperrter Seite durchgelassen) |
| Agent → Daemon | `open-settings`, `toggle-pause`, `quit`, `files-launch-failed` | keine |
| | `ready` | `hud`, `trail` (je `1`/`0`) |
| | `search-files` | Suchtext |
| | `function-menu-choose` (ab 1.3.0) | Menü-Nummer, Index des gewählten Eintrags |
| | `page` (ab 1.4.0) | laufende Nummer, Host (höchstens 255 Byte), Pfad (höchstens 8192 Byte, ohne Abfrage und Anker; kann leer sein) |
| | `page-none` (ab 1.4.0) | laufende Nummer: Seite unbekannt (kein Dokument gefunden, mehr als eine Webseite, Lesefehler) |

**Seitenadresse (ab 1.4.0).** Der Daemon zählt bei jedem `page-watch` (auch beim Beenden) und jedem `page-recheck` die Nummer hoch und nimmt nur Antworten mit der aktuellen Nummer an; ältere Antworten werden verworfen. `page-watch 1` ist eine neue Frage (anderes Fenster vorn, Agent-Neustart, Einstellungen, Fortsetzen): Der Agent vergisst dabei die zuvor gelesene Seite. `page-recheck` wird wie `page-watch 1` beantwortet, behält sie aber. Ob das Fenster ein Chromium-Browser ist, entscheidet der Daemon, nicht der Agent. `page-none` heißt immer „erlaubt“. Der Agent liest die Adresse nur nach `page-watch 1` und meldet bei jeder Änderung `page` oder `page-none`; Nachrichten des Agenten tragen nie Abfrage, Anker, Titel oder Text von Eingabefeldern.

**Shell-Socket (ab 1.4.0).** Nur für die GNOME-Erweiterung unter Wayland. Der Daemon lauscht auf `$XDG_RUNTIME_DIR/gesto-shell.sock` (kein Rückfall auf einen anderen Ordner), nur in GNOME-Wayland-Sitzungen, Rechte 0600, und prüft per `SO_PEERCRED`, dass die Gegenseite derselbe Nutzer ist. Das ist die Grenze: Der Socket trennt Nutzer, nicht Programme desselben Nutzers. Die erste Zeile muss `shell-hello` mit Protokollversion (`1`), Rolle (`main` oder `probe`), Version der Erweiterung und Version der Shell sein; der Daemon antwortet `shell-welcome` oder `shell-reject` und lehnt Shell-Versionen außer 46 ab. Zeilenformat wie beim Agent-Socket, längste Zeile 16 384 Byte, Auswahltext höchstens 4096 Byte. Die Zeichen-Nachrichten (`hud-*`, `help-bar*`, `stroke-begin`, `trail-point`, `overlay-style`, `trail-effects`, `function-menu-*`, `launch-files`) sind Byte für Byte die des Agent-Sockets.

| Richtung | Art | Felder nach der Art |
|---|---|---|
| Shell → Daemon | `shell-hello` | Protokollversion, Rolle, Version der Erweiterung, Version der Shell |
| | `focus` | Fenster-Nummer, normales Fenster (`1`/`0`), `WM_CLASS`, Instanz, Sandbox-App-Kennung, GTK-App-Kennung |
| | `focus-none`, `trigger-down`, `trigger-up`, `trigger-unavailable`, `uri-launch-failed`, `files-launch-failed` | keine |
| | `layout` | Tastaturlayout, Variante |
| | `modifiers-match` | Nummer, `1` oder `0` |
| | `modifiers-released` | Nummer |
| | `selection` | Nummer, markierter Text (PRIMARY) |
| | `selection-none` | Nummer |
| | `search-menu-choose` | Nummer, Zeile |
| | `search-menu-closed` | Nummer |
| | `function-menu-choose` | Menü-Nummer, Zeile |
| Daemon → Shell | `shell-welcome`, `shell-reject` | Protokollversion |
| | `modifiers-query`, `modifiers-wait` | Nummer, Maske der Zusatztasten |
| | `modifiers-wait-cancel` | Nummer |
| | `trigger-watch` | `none`, `key` oder `modifiers`, Tastencode, Maske |
| | `trigger-replay`, `search-menu-hide` | keine |
| | `selection-read` | Nummer |
| | `search-menu-show` | Nummer, dann die Titel |
| | `open-uri` | Adresse (nur http/https) |
| | Zeichen-Nachrichten | wie oben |

Gelockt durch `GestoLinux/Tests/GestoAgentProtocolTests/ShellWireContractTests.swift` mit `GestoLinux/Tests/Fixtures/shell-wire.json`; die JavaScript-Seite liest dieselbe Datei (`GnomeExtension/tests/wire.test.js`).

**Update-Socket.** `$XDG_RUNTIME_DIR/gesto-update.sock` (kein Rückfall auf einen anderen Ordner). Agent → Hilfsprogramm: `update-cmd` mit `set-enabled <1|0>`, `check-at-launch`, `check-now`, `install`, `confirm`, `cancel`. Hilfsprogramm → Agent: `update-restart` und `update-status` mit immer 8 Feldern (Prüfung: Art und zwei Argumente, Installation: Art und zwei Argumente, Blocker, Debian-Flag).

**Regeln:**
- Unbekannte Zeilen und falsche Feldzahlen werden auf beiden Seiten verworfen, nie geraten.
- Eine bestehende Art behält Feldzahl, Reihenfolge und Bedeutung.
- Neue Information kommt als neue Art. Alternativ akzeptiert der Decoder die alte und die neue Feldzahl (Beispiel `ready`: das alte `ready\t1` mit einem Feld gilt als `trail: 0`; es stammt aus der Zeit vor dem ersten Release, der Decoder liest es weiter).
- Beim Selbst-Update können Daemon und Agent kurz in verschiedenen Versionen laufen; deshalb gilt die Verträglichkeit in beide Richtungen.
- Neue Art oder neuer Enum-Wert: MINOR, mit neuer Zeile in `WireContractTests`. Eine bestehende Zeile ändern: MAJOR.

## 5. Release-Dateien und Update-Format

Gelockt durch `ReleaseContractTests.swift` (mit der echten Antwort von 0.7.0 als Fixture `release-feed/github-release-v0.7.0.json`), `LinuxUpdateContractTests.swift` und `scripts/tests/test-release-file-names.sh`.

**Dateinamen je Release** (Version ohne `v`; der Tag heißt `vX.Y.Z`):

| Datei | Zweck |
|---|---|
| `Gesto-X.Y.Z.dmg`, `Gesto-X.Y.Z.dmg.sha256` | macOS-Installation, Cask des Homebrew-Taps |
| `Gesto-X.Y.Z.zip`, `Gesto-X.Y.Z.zip.sha256` | macOS-Selbst-Update |
| `gesto_X.Y.Z_amd64.deb`, `.sha256` | Linux-Paket (Updates über `apt`) |
| `gesto-X.Y.Z-linux-amd64.tar.gz`, `.sha256`, `.sig` | Linux-Selbst-Update mit abgetrennter Signatur |

`.sha256` hat das Format von `shasum -a 256`: `<64 Hex>  <Dateiname>`.

**GitHub-Felder, die ältere Versionen lesen:** `tag_name` (mit `v`), `draft`, `prerelease`, je Asset `name`, `id`, `size`, `state` (muss `uploaded` sein). Die Download-URL wird aus der Asset-ID gebaut, `html_url` wird nie benutzt. Weitere Felder werden ignoriert.

**Grenzen:** Antwort 1 MiB, Verschachtelung 64 Ebenen, ZIP 50 MiB (52 428 800), Linux-Archiv 128 MiB (134 217 728, 0.7.0: 90 346 586 Byte), Signatur 8 KiB. Antworten von `api.github.com`, genau eine Weiterleitung auf `release-assets.githubusercontent.com` oder `objects.githubusercontent.com`.

**macOS-ZIP:** enthält genau `Gesto.app`, keine symbolischen Links, gleiches Zertifikat und gleiche Bundle-ID wie die laufende App, Version der App = Tag.

**Linux-Archiv:** ein Ordner `gesto-X.Y.Z` mit den Dateien aus `LinuxUpdateLayout.requiredFiles` (4 Programme, `share/gesto/version`, `update-key.gpg`, `update-key.fingerprint`, `setup-permissions.sh`, `install-user.sh`), höchstens 4096 Einträge, Datei 256 MiB, gesamt 512 MiB. Schlüsseldatei und Fingerabdruck sind unveränderlich; die Signatur wird mit `gpgv` gegen den Schlüssel der laufenden Installation geprüft. `scripts/release/verify-linux-archive-content.sh` lehnt Archive über der Grenze ab.

**Cask:** `https://github.com/paulp143/Gesto/releases/download/v#{version}/Gesto-#{version}.dmg`.

**Kommandozeile:** `gesto --print-active-app` ist stabil. Weitere Optionen von `gesto` sind es nicht.

**Regeln:**
- Namen und Grenzen ändern = MAJOR, weil ältere Versionen das Update sonst nicht finden oder ablehnen.
- Eine Grenze darf nur steigen, wenn das Archiv trotzdem unter der alten Grenze bleibt (ältere Versionen kennen die neue nicht).
- Eine neue Datei neben den bestehenden = MINOR.

## 6. Änderungsregeln

Ab 1.0 gilt SemVer für alle Flächen dieses Dokuments. Die höchste passende Zeile gewinnt. Die Entscheidung für MAJOR trifft der Nutzer ([releasing.md](releasing.md)).

| Fläche | Änderung | Stelle |
|---|---|---|
| Profilformat (§ 1) | Schlüssel, Aktion oder optionales Feld hinzufügen; ältere Versionen überspringen es | MINOR |
| | `formatVersion` 2 einführen; Schlüssel oder Aktion umbenennen oder entfernen; Bedeutung ändern | MAJOR |
| Einstellungen (§ 2) | neuer Schlüssel, der in älteren Versionen auf den Standard zurückfällt | MINOR |
| | Schlüssel umbenennen, Typ oder Bedeutung ändern, gespeicherte Werte anders deuten | MAJOR |
| | Wertform ändern, die ältere Versionen zum Verwerfen der Datei bringt | MAJOR |
| Standardbelegung (§ 3) | Standardgeste, Quit-Geste, Standard-Auslöser, Geste oder Titel eines mitgelieferten Profils ändern oder entfernen | MAJOR |
| | neue Standardgeste auf freier Geste; neues mitgeliefertes App-Profil | MINOR |
| | Tasten eines Profil-Kürzels für denselben Befehl korrigieren | PATCH |
| Linux-Socket (§ 4) | neue Nachrichtenart oder neuer Wert, den ältere Seiten verwerfen können | MINOR |
| | bestehende Art ändern (Feldzahl, Reihenfolge, Bedeutung) oder entfernen | MAJOR |
| Release-Dateien (§ 5) | neue Datei neben den bestehenden | MINOR |
| | Dateinamen, Grenzen, Archivaufbau, Schlüsseldateien oder gelesene GitHub-Felder ändern | MAJOR |
| nichts davon | Fehlerbehebung, Oberfläche, Texte, interne APIs, Build-Skripte | PATCH oder MINOR nach [releasing.md](releasing.md) |

## Fixtures und Snapshots

Die eingefrorenen Dateien liegen in `GestoCore/Tests/GestoCoreTests/CompatibilityFixtures/` (Erläuterung in dessen `README.md`). Sie werden nie geändert, nur ergänzt. Snapshots ändern sich nur bewusst, mit der SemVer-Einstufung im Pull Request.
