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

Folgt mit #271.

## 3. Standardbelegung

Folgt mit #272.

## 4. Linux-Socket-Vertrag

Folgt mit #273.

## 5. Release-Dateien und Update-Format

Folgt mit #273.

## 6. Änderungsregeln

Folgt mit #274.

## Fixtures und Snapshots

Die eingefrorenen Dateien liegen in `GestoCore/Tests/GestoCoreTests/CompatibilityFixtures/` (Erläuterung in dessen `README.md`). Sie werden nie geändert, nur ergänzt. Snapshots ändern sich nur bewusst, mit der SemVer-Einstufung im Pull Request.
