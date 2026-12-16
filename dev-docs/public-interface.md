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

Unbekannte oberste Schlüssel werden ignoriert. Die mitgelieferten Profile nutzen `comment` für Hinweise.

**Eintrag in `bindings`**

- `gesture`: Liste aus `up`, `down`, `left`, `right`. Zwei gleiche Richtungen nebeneinander sind nicht erlaubt, höchstens 8 Richtungen.
- Entweder `action` (Name aus der Aktionsliste unten) oder `shortcut` (`{ "key": …, "modifiers": [...] }`) mit `title`.
- `enabled` (optional, `true` oder `false`): `false` macht den Eintrag zur inaktiven Vorlage.
- `title` zusammen mit `action` ist ein Fehler. Unbekannte Schlüssel im Eintrag werden ignoriert.

**Fehlerverhalten:** Ein fehlerhafter Eintrag wird einzeln übersprungen, eine fehlerhafte Datei ganz. Bei doppelter Geste innerhalb einer Datei gewinnt der erste Eintrag. Bei zwei Dateien mit derselben Bundle-ID gewinnt die Datei, die zuerst sortiert wird.

**Tasten**

- Modifier: `command`, `shift`, `option`, `control`.
- Druckbare Tasten: `a–z`, `0–9`, `- = [ ] \ ; ' , . /` und Backtick.
- Sondertasten: `leftArrow`, `rightArrow`, `upArrow`, `downArrow`, `tab`, `space`, `escape`, `pageUp`, `pageDown`, `home`, `end`, `backspace`.
- `command` oder `control` ist Pflicht für druckbare Tasten, `tab`, `space` und `backspace`. Pfeile, `escape`, `pageUp`, `pageDown`, `home` und `end` gehen auch ohne Modifier.

**Aktionsnamen** (29, Rohwerte in `GestureAction.swift`):

| Gruppe | Namen |
| --- | --- |
| Navigation | `back`, `forward`, `undo`, `redo`, `closeTab`, `reopenTab`, `closeWindow`, `hideApp`, `quitApp` |
| Fenster und Apps | `openSettings`, `openAppMenu`, `newWindow`, `openGestoSettings`, `switchApp`, `spotlight`, `searchMenu` |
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
- Statistik (nur macOS): `usage-JJJJ.json` je Jahr im Ordner `Statistics` unter Application Support der Bundle-ID. Feld `format` mit Wert `1` (`UsageFileFormat.currentFormat`). Linux hat keine Statistik.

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
| `appProfiles` | Liste `{"bundleIdentifier", "name", "isEnabled"?, "bindingOverrides"}` | `[]` | 0.0.4 |
| `quitConfirmation` | `{"enabled", "gesture"}` | an, `["up","down","up","right"]` | 0.0.4 |
| `hudPosition` | `{"mode":"pointer"}` oder `{"mode":"screen","x","y"}` (Tausendstel) | Bildschirmmitte unten, `500/1000` | 0.0.4 |
| `helpBarPosition` | wie `hudPosition` | `500/1000` | 0.0.4 |
| `trailStyle` | `{"color": "accent" oder "#RRGGBB", "width"}` | `accent`, `4` | 0.0.4 |
| `directionTolerance` | Ganzzahl, begrenzt auf den zulässigen Bereich | `20` | 0.0.4 |
| `gestureTrigger` | 0.5.0: Vorgabename als Text (z. B. `"middleButtonDrag"`); ab 0.6.0: Objekt, für eine Taste `{"key", "label", "modifiers"}` (Beispiel in `settings-v0.6.0.json`) | Rechtsklick ziehen | 0.5.0 |
| `searchMenuEntries` | Liste `{"id", "kind": "web"/"spotlight"/"finder", "name", "url"?, "enabled"}`, nur geschrieben, wenn abweichend | Standardliste | 0.0.9 |
| `language` | `"system"`, `"de"` oder `"en"`, nur geschrieben, wenn nicht `system` | `system` | 0.7.0 |

Beispiele der verschachtelten Formen stehen in den Fixtures `settings-v0.7.0.json` und `settings-v0.0.4.json` (Ordner `CompatibilityFixtures/settings`).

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

| Änderung | SemVer |
|---|---|
| Standardgeste ändern oder entfernen, Quit-Geste, Standard-Auslöser | MAJOR |
| Geste oder **Titel** eines mitgelieferten Profils ändern oder entfernen | MAJOR |
| Neue Standardgeste auf einer bisher freien Geste | MINOR |
| Neues mitgeliefertes App-Profil (in den Release-Notes nennen) | MINOR |
| Tasten eines Profil-Kürzels für denselben Befehl korrigieren | PATCH |

Die Standard-Einträge des Such-Menüs sind Inhalt und kein Teil der Schnittstelle. Ein Snapshot ändert sich nur bewusst, mit der SemVer-Einstufung im Pull Request.

## 4. Linux-Socket-Vertrag

Folgt mit #273.

## 5. Release-Dateien und Update-Format

Folgt mit #273.

## 6. Änderungsregeln

Folgt mit #274.

## Fixtures und Snapshots

Die eingefrorenen Dateien liegen in `GestoCore/Tests/GestoCoreTests/CompatibilityFixtures/` (Erläuterung in dessen `README.md`). Sie werden nie geändert, nur ergänzt. Snapshots ändern sich nur bewusst, mit der SemVer-Einstufung im Pull Request.
