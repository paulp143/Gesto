# KI-App-Profile über Tastenkürzel erstellen

Referenz für Phase 6 (KI-Apps, Issue #31) und Issue #62. Sie richtet sich an Entwicklerinnen, Entwickler und künftige Maintainer, die ein Profil für eine KI-App wie Claude Desktop anlegen oder prüfen.

**Stand:** beschreibt die Implementierung auf dem Branch `feat/70-phase-5b` (Profilformat `formatVersion` 1). Ändert sich der Profil-Decoder, die Einstellungen oder das Verhalten der Aktionen, muss diese Seite im selben Pull Request angepasst werden.

## Auf einen Blick

- Ein KI-App-Profil ist ein **normales App-Profil**: reine Daten, die einer App (Bundle-ID) Gesten und Aktionen zuordnen.
- Gesto steuert die KI-App ausschließlich über **Tastenkürzel**, die es an die aktive App sendet. Gesto nutzt weder die Kurzbefehle-App von macOS noch eine API der KI-App.
- **Es ist kein API-Key, kein Login und keine Authentifizierung in Gesto nötig.** Ob und wie die KI-App angemeldet ist, regelt die KI-App selbst.
- Entscheidung aus Issue #32: KI-App-Profile werden zunächst **nicht mitgeliefert**. Du legst sie lokal im Tab „Apps“ der Einstellungen an (Weg A). Ein mitgeliefertes JSON-Profil (Weg B) ist für Entwicklerinnen und Entwickler beschrieben, falls diese Entscheidung einmal geändert wird.
- Es gibt **keine Parameter, Rückgabewerte, Exit-Codes und Timeouts**. Gesto sendet ein Kürzel genau einmal und erhält keine Antwort. Abschnitt 4.5 erklärt das genau.

## Begriffe

| Begriff | Bedeutung in Gesto |
|---|---|
| Geste | Eine Folge von 1 bis 8 Richtungen (`up`, `down`, `left`, `right`), die mit gedrückter rechter Maustaste gezeichnet wird. Benachbarte Richtungen müssen verschieden sein. |
| Tastenkürzel („Shortcut“) | Eine Taste mit Modifiern, z. B. ⌘N. Gesto sendet sie als Tastendruck an die aktive App. |
| Aktion | Was eine Geste auslöst: eine eingebaute Aktion (z. B. `undo`), ein eigenes Tastenkürzel mit Titel oder „App aktivieren“. |
| Profil | Zuordnung Geste → Aktion für eine App, erkannt an der Bundle-ID. |
| Vorlage | Ein Profileintrag mit `"enabled": false`: Er steht im Tab „Apps“, wirkt aber erst, wenn du ihn aktivierst. |

---

## 1. Zweck und Konzept

### Was ist ein KI-App-Profil und was leistet es?

Ein Profil sagt Gesto: „Wenn diese App im Vordergrund ist, löst diese Geste dieses Kürzel aus.“ Beispiel: In Claude Desktop startet →↑ eine neue Unterhaltung, indem Gesto ⌘N sendet.

Ein Profil wirkt nur, solange seine App im Vordergrund ist. Gesto wechselt das Profil bei jedem App-Wechsel (ereignisgesteuert, ohne Polling). In allen anderen Apps gelten die globalen Gesten.

### Unterschied zu allgemeinen App-Profilen

Technisch gibt es **keinen Unterschied**: dasselbe Format, derselbe Decoder, dieselbe Oberfläche. „KI-App-Profil“ ist eine Kategorie, keine eigene Funktion. Praktisch unterscheiden sie sich:

| Thema | Allgemeines App-Profil (VS Code, Finder, Brave) | KI-App-Profil (Claude Desktop) |
|---|---|---|
| Auslieferung | JSON-Datei in `Profiles/`, im App-Bundle mitgeliefert | zunächst lokal angelegt, nicht mitgeliefert (Issue #32) |
| Wo gespeichert | im Bundle, Änderungen als Diff in den Einstellungen | nur in den lokalen Einstellungen (UserDefaults) |
| Kürzel ändern sich | selten | oft: KI-Apps sind Electron-Apps und ändern Kürzel und Menünamen mit Updates |
| Modus-abhängig | nein | ja: Claude Desktop benennt ⌘N je nach Modus „New Chat“, „New Task“ oder „New Session“ |

### Welche Rolle spielen Tastenkürzel?

Sie sind der einzige Steuerungsweg. Gesto stellt dafür fest, welche Taste des aktuellen Tastaturlayouts das Zeichen des Kürzels tippt (auf US und Deutsch getestet, Issue #43), und sendet diese Taste mit den Modifiern an die aktive App.

Gesto kann nur auslösen, was die App als Tastenkürzel anbietet. Was kein Kürzel hat, ist nicht steuerbar. Bei Claude Desktop fehlen z. B. Kürzel für „Neues Projekt“ und „Gesprächsmodus“; sie sind deshalb nicht im Profil (Issues #34, #35).

### Welche Aktionen sind möglich?

- **Eigenes Tastenkürzel mit Titel:** eine Taste plus Modifier, siehe Abschnitt 4.2. Das ist der Normalfall für KI-Apps.
- **Eingebaute Aktion:** eine der Aktionen aus Abschnitt 4.3, z. B. `undo` oder `find`. Sie sendet das jeweilige macOS-Kürzel.
- **App aktivieren:** bringt eine andere App in den Vordergrund (nur über die Einstellungen wählbar, nicht in Profil-JSON).

Aktionen wie „Text senden“, „Datei analysieren“ oder „Ergebnis öffnen“ gibt es nicht: Gesto übergibt keinen Text, keine Dateien und keinen Kontext an die App (siehe 4.5).

### Pflicht und optional

| Bestandteil | Pflicht? |
|---|---|
| Bundle-ID der App | Pflicht |
| mindestens ein Eintrag mit Geste und Aktion | praktisch Pflicht (`"bindings": []` ist gültig, tut aber nichts) |
| Titel eines eigenen Kürzels | Pflicht (nicht leer) |
| `enabled` | optional, Standard `true` |
| Kommentar (`comment`) | optional, wird ignoriert |

---

## 2. Voraussetzungen

### Für alle

- **macOS 14 oder neuer.** KI-App-Profile gibt es bisher nur für macOS (Windows ist später optional, siehe `gesto_features.md`).
- **Accessibility-Berechtigung für Gesto:** Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen. Ohne sie liest Gesto keine Mausereignisse und sendet keine Tastendrücke an andere Apps. Gesto fragt beim ersten Start.
- **Die KI-App ist installiert** und du kennst ihre Tastenkürzel.

Zusätzliche Berechtigungen für Gesto sind nicht nötig. Gesto braucht kein Netzwerk. Einzige Ausnahme ist die optionale Update-Prüfung (#132/#133), die standardmäßig aus ist.

### Voraussetzungen an die KI-App

- Das Kürzel funktioniert in der App, wenn du es **selbst auf der Tastatur** drückst. Probiere das zuerst.
- Die App muss im Vordergrund sein, wenn du die Geste zeichnest.
- Sie muss angemeldet sein, falls sie das für die Aktion braucht. Das prüft und verwaltet Gesto nicht.

### Zusätzlich für Weg B (mitgeliefertes JSON-Profil)

- Xcode 16 oder neuer, Swift-6-Toolchain.
- XcodeGen, nur wenn sich `GestoMac/project.yml` ändert: `cd GestoMac && xcodegen generate`.
- Verzeichnisstruktur des Repos:

```
Profiles/                          JSON-Profile, werden ins App-Bundle kopiert
GestoCore/Sources/GestoCore/       Decoder und Aktionsmodell (ProfileDecoder.swift)
GestoCore/Tests/GestoCoreTests/    Tests des Kerns, ProfileFixtures/ für Profil-Dateien
GestoMac/Tests/GestoMacTests/      Tests der macOS-Schicht (ShippedProfilesTests.swift)
docs/                              diese Dokumentation
```

---

## 3. Schritt-für-Schritt-Anleitung

Die Schritte folgen der Reihenfolge aus Issue #62. Wo der Schritt in Gesto nicht existiert, steht das dabei.

### Weg A: lokales Profil in den Einstellungen (Standard für KI-Apps)

Beispiel: Claude Desktop mit →↑ „New Chat“ und →↓ „New Code Session“.

**1. KI-App und Zweck festlegen.** Welche Aktionen willst du per Geste auslösen? Prüfe in der App unter ⌘/ (Claude Desktop: „Keyboard Shortcuts“) oder in der Menüleiste, welche Kürzel es gibt. Nur diese sind verwendbar.

**2. Profilname und stabile ID bestimmen.** Die stabile ID ist die **Bundle-ID** der App. Der Name ist frei und dient nur der Anzeige (leer: dann gilt die Bundle-ID). Bundle-ID auslesen (eine der Zeilen):

```bash
osascript -e 'id of app "Claude"'
/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" /Applications/Claude.app/Contents/Info.plist
```

Ausgabe für Claude Desktop (Version 5.11492.5): `com.anthropic.claudefordesktop`. Die Bundle-ID darf höchstens 255 Zeichen lang sein und weder Leerzeichen noch Steuerzeichen enthalten. Gesto wählt die App über einen Dateidialog und liest die Bundle-ID selbst aus.

**3. Unterstützte Aktionen definieren.** Notiere je Aktion Name, Kürzel und Geste:

| Aktion | Kürzel | Geste |
|---|---|---|
| New Chat | ⌘N | →↑ |
| New Code Session | ⌘N | →↓ |

Hinweis zu Claude Desktop: ⌘N ist ein Menüeintrag, dessen Name vom Modus der App abhängt. Beide Gesten senden dasselbe Kürzel. Welche Wirkung eintritt, bestimmt der Modus der App.

**4. Für jede Aktion Kürzel und Namen festlegen.** Die Kürzel entstehen erst beim Anlegen der Geste (Schritt 8): Tasten **drücken** (wie in den macOS-Tastatureinstellungen aufgenommen), Namen vergeben (höchstens 40 Zeichen, erscheint in HUD und Hilfeleiste). Zwei Kürzel mit denselben Tasten und verschiedenen Namen sind erlaubt: `New Chat` und `New Code Session`, beide mit ⌘N.

Abgelehnt werden Kombinationen ohne ⌘ oder ⌃ (außer bei Pfeilen, Esc, Bild auf/ab, Pos1, Ende), nicht unterstützte Tasten und die festen macOS-Systemkürzel (z. B. ⌘Q).

**5. und 6. Eingabe- und Ausgabeformat, Übergabe von Text, Dateien, Kontext.** Entfällt. Ein Kürzel hat keine Parameter und liefert nichts zurück. Den „Kontext“ bestimmt allein der Zustand der App (Fokus, Auswahl, Modus) zum Zeitpunkt des Tastendrucks.

**7. Profilverzeichnis und Dateien anlegen.** Entfällt bei Weg A. Das Profil liegt in den Einstellungen, es gibt keine Datei und keinen Import oder Export.

**8. Profil-Metadaten und Zuordnungen konfigurieren.** Tab **Apps** → **App hinzufügen …** → `Claude.app` wählen. Das Profil beginnt leer. Dann je Aktion: **Geste hinzufügen**, im Dialog die Geste zeichnen, **Kürzel aufnehmen**, Tasten drücken, Namen eintragen und **Sichern**.

Die Profilgeste ersetzt die globale Geste nur in dieser App. Alle anderen globalen Gesten bleiben aktiv. Ist die Geste im Profil schon belegt, zeigt der Dialog die Aktion und bietet **Ersetzen** an.

**9. In die Auswahl aufnehmen.** Entfällt. Ein Profil wird mit der Bundle-ID automatisch zugeordnet. Es gibt keine separate Registrierung.

**10. Aufrufe lokal testen.** Claude Desktop in den Vordergrund holen, →↑ zeichnen. Erwartet: neue Unterhaltung, HUD zeigt „New Chat“. Dasselbe mit →↓ im Code-Modus. Prüfe auch, dass in einer anderen App (z. B. Finder) dieselbe Geste nichts von Claude auslöst.

**11. Fehler- und Abbruchverhalten prüfen.** Siehe Abschnitt 6: Claude beenden und Geste zeichnen (nichts passiert), Kürzel in der App ändern, Layout wechseln.

**12. Für Review und Veröffentlichung vorbereiten.** Bei Weg A gibt es nichts zu veröffentlichen, weil das Profil lokal bleibt. Soll die Einrichtung für andere dokumentiert werden, ergänzt du den README-Abschnitt „Claude (local profile)“ (Kürzel, Gesten, Hinweise).

### Weg B: mitgeliefertes JSON-Profil (nur für Entwicklerinnen und Entwickler)

Nur nach ausdrücklicher Entscheidung, weil KI-App-Profile derzeit lokal bleiben (Issue #32). Das Vorgehen entspricht dem der Profile für VS Code, Finder und Brave.

1. **Bundle-ID bestimmen** wie in Weg A, Schritt 2, und die Kürzel der App prüfen.
2. **Datei anlegen:** `Profiles/<bundleIdentifier>.json`, z. B. `Profiles/com.anthropic.claudefordesktop.json`. Der Dateiname bestimmt die Ladereihenfolge (alphabetisch).
3. **Inhalt schreiben** nach Abschnitt 4 und den Beispielen aus Abschnitt 5. Titel auf Englisch.
4. **Kürzel nur über `shortcut`** angeben, niemals Tasten, die Text tippen oder Nachrichten senden (siehe Abschnitt 7).
5. **Jede Geste nur einmal** in der Datei. Titel von Kürzeln innerhalb eines Profils eindeutig halten: Titel sind Kennungen für die Änderungen der Nutzer (Abschnitt 8).
6. **Tests ausführen:**

```bash
cd GestoCore && swift test
cd ../GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

`ShippedProfilesTests` lädt jede Datei in `Profiles/` wie die App beim Start und schlägt bei jedem Fehler fehl. Neue Dateien werden automatisch erfasst. Die Dateien aus `Profiles/` landen über `GestoMac/project.yml` im Bundle; ein Build-Schritt bricht ab, wenn der Ordner fehlt.

7. **README ergänzen:** Abschnitt `### <Name>` unter „App profiles“ mit Tabelle (Geste, Titel, Kürzel, Menüeintrag). `ShippedProfileConsistencyTests` vergleicht diese Tabellen mit den Profildateien. Für ein neues Profil gehört ein entsprechender Test in diese Datei, nach dem Muster der vorhandenen Profile.
8. **Manuell prüfen** wie Weg A, Schritt 10.
9. **Pull Request vorbereiten** nach Abschnitt 9.

---

## 4. Struktur und Schema

### 4.1 Datei (Weg B)

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.example.chatassistant",
  "comment": "optional, wird ignoriert",
  "bindings": []
}
```

| Feld | Typ | Pflicht | Zulässige Werte und Verhalten |
|---|---|---|---|
| `formatVersion` | Zahl | ja | genau `1`, sonst wird die ganze Datei abgelehnt |
| `bundleIdentifier` | String | ja | nicht leer (vorn und hinten bereinigt), Groß-/Kleinschreibung egal beim Abgleich |
| `bindings` | Array | ja | Liste der Einträge, Reihenfolge ohne Bedeutung |
| `menu` | Array | nein | Funktionsmenü für ↓→↓ (ab 1.3.0): Einträge mit `title`, `shortcut` und optional `icon` (SF-Symbol-Name), höchstens 20; `[]` schaltet das Menü ab. Regeln in [public-interface.md](public-interface.md), Abschnitt `menu` |
| weitere Felder (z. B. `comment`) | beliebig | nein | werden ignoriert |

Beim Abgleich zählt die Bundle-ID ohne Beachtung der Groß-/Kleinschreibung. Sind zwei Dateien mit derselben Bundle-ID vorhanden, gewinnt die erste in Dateinamen-Reihenfolge, die andere wird ignoriert und im Log gemeldet.

### 4.2 Eintrag in `bindings`

Ein Eintrag hat entweder `action` **oder** `shortcut` mit `title`, nie beides.

| Feld | Typ | Pflicht | Regeln |
|---|---|---|---|
| `gesture` | Array von Strings | ja | 1 bis 8 Werte aus `up`, `down`, `left`, `right`, klein geschrieben; benachbarte Werte verschieden; die Geste darf in der Datei nur einmal vorkommen |
| `action` | String | eines von `action` oder `shortcut` | Name aus Abschnitt 4.3; darf nicht zusammen mit `shortcut` oder `title` stehen |
| `shortcut` | Objekt | eines von `action` oder `shortcut` | siehe unten |
| `title` | String | ja bei `shortcut` | nicht leer (bereinigt); erscheint in HUD und Hilfeleiste; nicht erlaubt bei `action` |
| `enabled` | Boolean | nein | Standard `true`; `false` macht den Eintrag zur Vorlage |

Objekt `shortcut`:

| Feld | Typ | Pflicht | Regeln |
|---|---|---|---|
| `key` | String | ja | genau ein Zeichen aus `a`–`z` (klein), `0`–`9`, `- = [ ] \ ; ' , . /` oder `` ` ``, oder eine Sondertaste: `leftArrow`, `rightArrow`, `upArrow`, `downArrow`, `tab`, `space`, `escape`, `pageUp`, `pageDown`, `home`, `end` |
| `modifiers` | Array von Strings | ja | Werte `command`, `shift`, `option`, `control`, klein geschrieben; darf leer sein, aber siehe Regel unten |

Regel für Modifier: Zeichentasten, `tab` und `space` brauchen `command` oder `control`. Pfeile, `escape`, `pageUp`, `pageDown`, `home` und `end` gehen mit jedem Modifier, auch mit einem leeren Array. Return und F-Tasten werden nicht unterstützt. So kann ein Profil nie Text in eine App tippen oder eine Nachricht mit Return abschicken.

### 4.3 Eingebaute Aktionen (`action`)

`back`, `forward`, `undo`, `redo`, `closeTab`, `reopenTab`, `closeWindow`, `hideApp`, `openSettings`, `openAppMenu`, `searchMenu`, `appFunctionMenu`, `quitApp`, `newWindow`, `save`, `saveAs`, `newFolder`, `rename`, `selectAll`, `copy`, `paste`, `cut`, `italic`, `toggleSidebar`, `openHelp`, `spotlight`, `find`, `switchApp`, `screenshot`, `openGestoSettings`.

Groß-/Kleinschreibung ist wichtig (`closeTab`, nicht `closetab`). Die Aktionen senden das übliche macOS-Kürzel (`undo` = ⌘Z usw.). `openAppMenu` und `openGestoSettings` öffnen Gesto selbst. `quitApp` verlangt eine Bestätigungsgeste, `rename` wirkt nur im Finder. Für KI-Apps brauchst du fast immer ein eigenes Kürzel mit `shortcut`.

### 4.4 Standardwerte und fehlende Felder

- Ohne `enabled` ist ein Eintrag aktiv.
- Ohne `comment` passiert nichts.
- Pflichtfelder, die fehlen oder den falschen Typ haben, lehnen den Eintrag (oder bei Dateifeldern die ganze Datei) ab, siehe Abschnitt 6.
- Nur Gesten im Profil überschreiben die globale Belegung. Alles andere bleibt global.

### 4.5 Eingabeparameter, Rückgabewerte, Exit-Codes, Fehlermeldungen

Diese Konzepte gibt es in Gesto für Kürzel **nicht**:

| Thema | Verhalten |
|---|---|
| Parameter, variable Eingabe | keine. Ein Kürzel ist eine feste Taste mit festen Modifiern. |
| Text, Dateien, Kontext übergeben | nicht möglich. Gesto sendet nur den Tastendruck. |
| Rückgabewert, Exit-Code | keiner. Gesto erfährt nicht, ob die App das Kürzel angenommen hat. |
| Timeout, Wiederholung | keiner. Das Kürzel wird einmal kurz nach dem Loslassen der Geste gesendet. |
| Fehlermeldung zur Laufzeit | keine zum Senden. Nur „App aktivieren“ zeigt ein HUD („App nicht verfügbar: Name“), wenn die App fehlt. |
| Fehler beim Laden | werden protokolliert, siehe Abschnitt 6 |

### 4.6 Lokales Profil (Weg A): gespeicherte Form

Gespeichert wird in den Einstellungen (UserDefaults), nicht als Datei:

| Feld | Bedeutung |
|---|---|
| `bundleIdentifier` | Bundle-ID, bereinigt; höchstens 255 Zeichen, ohne Leer- und Steuerzeichen; einzigartig ohne Beachtung der Groß-/Kleinschreibung |
| `name` | Anzeigename; leer oder mit Steuerzeichen wird zur Bundle-ID; höchstens 255 Zeichen |
| `bindingOverrides` | die Gesten des Profils und ihre Aktionen |

Beschädigte Einträge werden beim Laden verworfen, ohne die übrigen zu beeinträchtigen. Du bearbeitest diese Daten nicht von Hand.

### 4.7 Versions- und Kompatibilitätsregeln

- Profil-JSON kennt nur `formatVersion` **1**. Jeder andere Wert lehnt die ganze Datei ab.
- Unbekannte Felder werden ignoriert. Neue optionale Felder können also ohne neue Version ergänzt werden. Änderungen, die vorhandene Felder umdeuten, brauchen eine neue Version und eine Migration.
- Weitere Regeln in Abschnitt 8.

---

## 5. Konfigurationsbeispiele

Alle Beispiele sind direkt kopierbar, enthalten keine Zugangsdaten und sind mit dem echten Decoder geprüft. `com.example.chatassistant` ist eine erfundene Bundle-ID; ersetze sie durch die der App.

### 5.1 Minimal gültiges Profil

Ein Eintrag mit eingebauter Aktion, kürzeste Form:

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.example.chatassistant",
  "bindings": [
    { "gesture": ["left", "right"], "action": "find" }
  ]
}
```

(`"bindings": []` ist ebenfalls gültig, hat aber keine Wirkung.)

### 5.2 Eine einzelne Kürzel-Aktion

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.example.chatassistant",
  "bindings": [
    { "gesture": ["right", "up"], "title": "New Chat", "shortcut": { "key": "n", "modifiers": ["command"] } }
  ]
}
```

### 5.3 Mehrere Aktionen

Neuer Chat, Seitenleiste und Befehlspalette. „Text senden“, „Datei analysieren“ und „Ergebnis öffnen“ sind nicht möglich (siehe 4.5):

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.example.chatassistant",
  "bindings": [
    { "gesture": ["right", "up"], "title": "New Chat", "shortcut": { "key": "n", "modifiers": ["command"] } },
    { "gesture": ["right", "down"], "title": "Toggle Sidebar", "shortcut": { "key": "b", "modifiers": ["command"] } },
    { "gesture": ["left", "down"], "title": "Command Palette", "shortcut": { "key": "k", "modifiers": ["command"] } },
    { "gesture": ["left", "right"], "action": "find" }
  ]
}
```

### 5.4 Variable Eingabe: es gibt sie nicht, Vorlagen schon

Es gibt keine Parameter. Wer mehrere Varianten eines Kürzels anbieten will, legt sie als Vorlagen an. Sie bleiben aus, bis du sie im Tab „Apps“ mit **Aktivieren** einschaltest:

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.example.chatassistant",
  "bindings": [
    { "gesture": ["right", "up"], "title": "New Chat", "shortcut": { "key": "n", "modifiers": ["command"] } },
    { "gesture": ["left", "down"], "title": "Command Palette", "shortcut": { "key": "k", "modifiers": ["command"] }, "enabled": false },
    { "gesture": ["up", "left", "down"], "title": "Close Pane", "shortcut": { "key": "\\", "modifiers": ["command"] }, "enabled": false }
  ]
}
```

(Das Zeichen Backslash muss in JSON als `"\\"` geschrieben werden.)

### 5.5 Fehlerbehandlung: ein kaputter Eintrag blockiert nichts

Timeouts gibt es nicht. Beim Laden wird ein fehlerhafter Eintrag übersprungen, der Rest bleibt gültig. Hier ist der zweite Eintrag kaputt (⌘ fehlt), der erste wirkt trotzdem:

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.example.chatassistant",
  "bindings": [
    { "gesture": ["right", "up"], "title": "New Chat", "shortcut": { "key": "n", "modifiers": ["command"] } },
    { "gesture": ["right", "down"], "title": "Bad Shortcut", "shortcut": { "key": "n", "modifiers": [] } }
  ]
}
```

Das Log meldet für den zweiten Eintrag: `com.example.chatassistant.json: bindings[1]: shortcut needs command or control`.

### 5.6 Vollständiges Beispiel: Claude Desktop

Entspricht der lokalen Einrichtung aus README und Issue #32–#35 (Bundle-ID und Kürzel am 2026-11-16 in Claude Desktop 5.11492.5 geprüft). In Gesto legst du sie über die Oberfläche an (Weg A). Die JSON-Form dient als Referenz und für Weg B. Beide Gesten senden ⌘N; der Modus der App entscheidet, ob eine Unterhaltung oder eine Code-Sitzung entsteht:

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.anthropic.claudefordesktop",
  "comment": "Claude Desktop. Cmd+N is New Chat, New Task or New Session depending on the app mode. No shortcut exists for New Project or voice mode.",
  "bindings": [
    { "gesture": ["right", "up"], "title": "New Chat", "shortcut": { "key": "n", "modifiers": ["command"] } },
    { "gesture": ["right", "down"], "title": "New Code Session", "shortcut": { "key": "n", "modifiers": ["command"] } },
    { "gesture": ["left", "down"], "title": "Command Palette", "shortcut": { "key": "k", "modifiers": ["command"] }, "enabled": false },
    { "gesture": ["up", "left", "down"], "title": "Toggle Sidebar", "shortcut": { "key": "b", "modifiers": ["command"] }, "enabled": false }
  ]
}
```

### 5.7 Ungültige Konfiguration

Jeder der vier Einträge ist fehlerhaft. Gesto überspringt sie einzeln und protokolliert den Grund:

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.example.chatassistant",
  "bindings": [
    { "gesture": ["up", "up"], "action": "find" },
    { "gesture": ["right", "up"], "action": "find", "shortcut": { "key": "n", "modifiers": ["command"] } },
    { "gesture": ["right", "down"], "title": "New Chat", "shortcut": { "key": "F5", "modifiers": ["command"] } },
    { "gesture": ["left", "down"], "action": "newChat" }
  ]
}
```

| Eintrag | Fehler | Log-Text |
|---|---|---|
| `bindings[0]` | gleiche Richtung zweimal hintereinander | `direction "up" repeats; neighboring directions must differ` |
| `bindings[1]` | `action` und `shortcut` zusammen | `entry has both action and shortcut; use one` |
| `bindings[2]` | `F5` ist keine unterstützte Taste | `key "F5" is not supported; …` |
| `bindings[3]` | `newChat` ist keine bekannte Aktion | `unknown action "newChat" (known: …)` |

---

## 6. Validierung und Fehlerbehebung

### Wie wird ein Profil geprüft?

**Syntax und Semantik (Weg B):** `ShippedProfilesTests` lädt jedes JSON aus `Profiles/` mit dem echten Decoder und erwartet null Fehler, eindeutige Titel und eine passende Zahl an Einträgen. Ein schneller Syntaxcheck vorab:

```bash
python3 -m json.tool Profiles/com.anthropic.claudefordesktop.json > /dev/null
```

Das prüft nur das JSON, nicht die Regeln von Gesto. Die Regeln prüfen die Tests.

**Lokales Profil (Weg A):** Die Oberfläche lässt ungültige Eingaben gar nicht zu (belegte Gesten und abgelehnte Kürzel werden mit einem Hinweis abgewiesen).

### Existiert das Kürzel in der App und funktioniert es?

1. **Selbst drücken.** Das Kürzel muss in der App wirken, wenn du es auf der Tastatur drückst, im selben Zustand wie später bei der Geste.
2. **Menüleiste ansehen.** Das Kürzel steht rechts neben dem Menüeintrag. Gesperrte Einträge sind ausgegraut. In Claude Desktop zeigt ⌘/ alle Kürzel.
3. **Optional auslesen.** Alle Kürzel eines Menüs lässt du dir so anzeigen (Terminal braucht Accessibility-Zugriff; `PROZESS` durch den Prozessnamen ersetzen, z. B. `Finder`, und `Bearbeiten` durch den Menünamen der App-Sprache):

```bash
osascript -e 'tell application "System Events" to tell process "PROZESS"
set out to ""
repeat with mi in menu items of menu 1 of menu bar item "Bearbeiten" of menu bar 1
  try
    set c to value of attribute "AXMenuItemCmdChar" of mi
    if c is not missing value and c is not "" then set out to out & (name of mi) & " = " & c & linefeed
  end try
end repeat
return out
end tell'
```

Modifier und Sonderzeichen liefert dieser Auszug nicht vollständig; sie stehen im Menü selbst.

### Wo steht, was Gesto beim Laden gefunden hat?

Fehler beim Laden eines mitgelieferten Profils stehen im System-Log unter dem Subsystem `com.gesto.app`, Kategorie `profile`. Gesto lädt sie einmal beim Start. Zum Nachlesen:

```bash
/usr/bin/log show --last 10m --info --predicate 'subsystem == "com.gesto.app" AND category == "profile"'
```

(`/usr/bin/log` mit vollem Pfad aufrufen: In zsh überdeckt ein Builtin den Befehl `log`.) Alternativ in Console.app nach `com.gesto.app` filtern. Gesto meldet „Loaded N profiles“ und jeden Fehler im Format `datei.json: bindings[i]: Grund`.

### Typische Meldungen

| Meldung | Bedeutung | Abhilfe |
|---|---|---|
| `formatVersion must be 1` | falsche oder fehlende Version, Datei abgelehnt | `"formatVersion": 1` setzen |
| `not valid JSON or the top level is not an object` | Syntaxfehler | JSON mit `python3 -m json.tool` prüfen |
| `bundleIdentifier is missing, not a string or empty` | Datei abgelehnt | Bundle-ID eintragen |
| `bindings is missing or not an array` | Datei abgelehnt | `"bindings": [ … ]` ergänzen |
| `bundle identifier is already defined in …; file ignored` | zweite Datei zur selben App | eine Datei entfernen oder zusammenführen |
| `unknown direction "…"` | Richtungsname falsch | nur `up`, `down`, `left`, `right`, klein |
| `direction "…" repeats; neighboring directions must differ` | zwei gleiche Richtungen hintereinander | Geste ändern |
| `gesture has N directions; at most 8 can be recognized` | zu lange Geste | höchstens 8 Richtungen |
| `gesture … is already bound by bindings[i]` | Geste doppelt in der Datei | einen Eintrag ändern |
| `entry needs either action or shortcut` | Aktion fehlt | `action` oder `shortcut` ergänzen |
| `entry has both action and shortcut; use one` | beides gesetzt | eines entfernen |
| `unknown action "…"` | falscher Aktionsname | Namen aus 4.3 verwenden (Groß-/Kleinschreibung) |
| `title is only allowed together with shortcut` | `title` bei `action` | `title` entfernen |
| `a shortcut needs a non-empty title` | Titel fehlt oder leer | Titel ergänzen |
| `key "…" is not supported; …` | Taste unbekannt | Taste aus 4.2 wählen (klein) |
| `unknown modifier "…"` | falscher Modifier-Name | `command`, `shift`, `option`, `control` |
| `shortcut needs command or control` | Zeichentaste, Tab oder Leertaste ohne ⌘/⌃ | `command` oder `control` ergänzen |

### Verhalten im Betrieb

| Situation | Verhalten |
|---|---|
| Ziel-App ist nicht im Vordergrund | Das Profil gilt nicht; die Geste löst die globale Aktion aus. |
| Kürzel in der App geändert oder entfernt | Die App ignoriert die Taste, Gesto bemerkt es nicht. Kürzel im Profil anpassen. |
| Kürzel hängt vom Modus der App ab | Wirkung hängt vom Modus ab (z. B. ⌘N in Claude Desktop). |
| Fremdes Tastaturlayout | Bekannte Zeichen werden gefunden. Findet das Layout kein Zeichen des Kürzels, sendet Gesto die Taste an der US-Position. Ein Layoutwechsel wirkt ohne Neustart. |
| Accessibility-Berechtigung fehlt | Keine Gesten, keine Tastendrücke. Gesto zeigt den Pfad in seinem Menü. |
| „App aktivieren“, App fehlt | HUD „App nicht verfügbar: Name“. |
| Ungültige Eingabe in der Oberfläche | Hinweis im Dialog, nichts wird gespeichert. |

### Checkliste für die Fehlersuche

1. Läuft Gesto, und ist Accessibility erteilt? (Menüleistensymbol)
2. Ist die richtige App im Vordergrund? Stimmt die Bundle-ID (Groß-/Kleinschreibung egal)?
3. Funktioniert das Kürzel in der App, wenn du es selbst drückst?
4. Zeigt der Tab „Apps“ das Profil, und ist die Geste dort eingetragen?
5. Bei mitgelieferten Profilen: Ist „Profil aktiv“ eingeschaltet, ist die Vorlage aktiviert?
6. Bei mitgelieferten Profilen: Steht ein Fehler im Log (Kategorie `profile`)?
7. Hat die Geste die richtigen Richtungen? Die Hilfeleiste zeigt die Gesten der aktiven App.
8. Hat die App ihre Kürzel nach einem Update geändert?
9. Passt das Tastaturlayout? Wechsle testweise auf US oder Deutsch.

---

## 7. Sicherheit und Authentifizierung

- **Gesto speichert und verarbeitet keine API-Keys** für KI-Apps und führt dafür **keinen Login** und keine eigene Authentifizierung durch. Ein Profil enthält nur Gesten, Tasten und Titel.
- **Zugangsdaten bleiben in der KI-App.** Weder Profile noch Kürzel noch Einstellungen von Gesto enthalten Passwörter, Tokens, private Schlüssel oder Sitzungsdaten. Schreibe nie solche Werte in ein Profil, ein Beispiel, einen Titel, einen Kommentar oder einen Pull Request.
- **Gesto sendet keine Daten.** Es gibt keine Netzwerkzugriffe außer der optionalen Update-Prüfung (#132/#133, standardmäßig aus), keine Telemetrie und keine Analytics. Gestendaten bleiben auf dem Gerät.
- **Ein Profil kann keinen Text tippen und keine Nachricht abschicken.** Zeichentasten, Tab und Leertaste brauchen ⌘ oder ⌃; Return und F-Tasten sind nicht unterstützt. Aus diesem Grund kann ein Profil in einer KI-App keinen Prompt senden.
- **Prüfe, was ein Kürzel in der App wirklich auslöst.** Ein Kürzel kann in der KI-App mehr bewirken, als der Name vermuten lässt: etwa Aufnahme starten, Daten senden oder Dateien öffnen. Lies die Kürzelübersicht der App (Claude Desktop: ⌘/) und beschreibe im Pull Request, was jedes Kürzel tut. Nimm keine Kürzel auf, die Daten löschen, ohne dass die App vorher nachfragt.
- **Berechtigungen minimal halten.** Gesto braucht nur Accessibility. Im Profil gibt es keinen Dateizugriff. Die Aktion „App aktivieren“ startet nur eine App und gibt ihr nichts mit.
- **Prüfe Kürzel in Profil-JSON selbst auf Gefahr.** Der Decoder lässt z. B. ⌘Q als Profilkürzel zu. In der Oberfläche sind die macOS-Systemkürzel (⌘Q, ⇧⌘Q, ⌥⇧⌘Q, ⌃⌘Q, ⇧⌘3, ⇧⌘4, ⇧⌘5, ⌃⇧⌘3, ⌃⇧⌘4, ⌥⌘D) gesperrt. Verwende sie nicht in einem mitgelieferten Profil. App beenden läuft über die eingebaute Aktion mit Bestätigungsgeste.
- **Das Profil-Log ist unkritisch:** Es enthält nur Dateinamen, Eintragsnummern und Fehlertexte, keine Nutzerdaten.

---

## 8. Wartung und Weiterentwicklung

### Änderungen am Profil- oder Kürzelschema

- Neue **optionale** Felder können ohne neue `formatVersion` kommen, weil unbekannte Felder ignoriert werden. Das ist heute so beim Feld `enabled` (Vorlagen).
- Ändert sich die Bedeutung eines vorhandenen Feldes oder wird ein Pflichtfeld neu, braucht es `formatVersion` 2, einen Decoder, der beide Versionen liest, eine Migration der mitgelieferten Dateien und Tests mit Fixtures in `GestoCore/Tests/GestoCoreTests/ProfileFixtures/`.
- Jede solche Änderung gehört in einen Pull Request: Decoder (`ProfileDecoder.swift`), Fehlertexte (`ProfileLoadError.swift`), Tests, README und diese Seite.

### Änderungen an Kürzeln der KI-App

- Prüfe nach jedem größeren Update der KI-App, ob die Kürzel unverändert sind (⌘/ oder Menüleiste).
- **Lokales Profil:** Passe die Aktion im Tab „Apps“ an. Gesto erkennt Änderungen nicht von selbst.
- **Mitgeliefertes Profil:** Ändere die Taste im JSON und lasse den **Titel gleich**. Titel sind die Kennungen: Nutzer, die eine Geste dieses Profils geändert haben, behalten ihre Gesten, und geänderte Tasten eines Titels gelten auch für verschobene Gesten. Wer den Titel umbenennt, löst die Änderungen der Nutzer vom Profil ab.
- Fällt ein Kürzel in der App weg, entferne den Eintrag oder mache ihn zur Vorlage (`"enabled": false`), statt ein falsches Kürzel zu senden.

### Abwärtskompatibilität und Migration

- Mitgelieferte Profile: Updates der App erhalten die Änderungen der Nutzer. Neue Standardgesten erscheinen automatisch neben den eigenen. Im Tab „Apps“ stellt „Auf Werkseinstellung zurücksetzen …“ das Profil wieder her.
- Gab es für eine App schon ein lokales Profil und kommt später ein mitgeliefertes dazu, werden die lokalen Gesten zu Änderungen über dem mitgelieferten Profil.
- Lokale Profile haben keine Versionsnummer. Beim Lesen werden beschädigte Einträge verworfen, der Rest bleibt erhalten.

### Versionierung und Changelog

- Das Profilformat ist über `formatVersion` versioniert. Eine Änderung an der Version steht im Commit und im PR-Text.
- Es gibt keine eigene Changelog-Datei. Kürzeländerungen eines Profils stehen im PR-Text und im README-Abschnitt des Profils.
- Die Datenschutzlinie (keine Daten, kein Netzwerk außer der optionalen Update-Prüfung) gilt unverändert.

### Umgang mit Änderungen an externen KI-Apps

Gesto hat keine Schnittstelle zur KI-App. Es reagiert nur auf deren Kürzel und Bundle-ID. Deshalb:
- Ändert sich die Bundle-ID, braucht die App ein neues Profil.
- Benennt die App Menüs um, ändert sich die README-Spalte „Menüeintrag“ (mitgelieferte Profile).
- Vermerke die geprüfte App-Version im README-Abschnitt des Profils.

### Kriterien für Entfernung oder Ablösung

Entferne ein Profil oder löse es durch ein anderes ab, wenn
- die App nicht mehr verfügbar ist oder ihre Bundle-ID dauerhaft geändert hat,
- die App ihre Kürzel entfernt hat und kein Eintrag mehr funktioniert,
- die Kürzel ein Sicherheitsrisiko darstellen (siehe Abschnitt 7).

Weg A: Tab „Apps“ → „Profil löschen …“. Weg B: Datei aus `Profiles/` entfernen, README-Abschnitt und Tests anpassen.

---

## 9. Review- und Veröffentlichungsprozess

### Was gehört in den Pull Request?

**Weg A (lokal):** Nichts außer Dokumentation (README-Abschnitt).

**Weg B (mitgeliefert):**
- `Profiles/<bundleIdentifier>.json`
- README-Abschnitt `### <Name>` mit Tabelle der Gesten, Titel, Kürzel und Menüeinträge
- Test in `ShippedProfileConsistencyTests` für die README-Tabelle (nach dem Muster der vorhandenen Profile)
- falls sich das Schema ändert: Decoder, Fehlertexte, Fixtures und Tests in `GestoCore`, plus diese Seite
- `gesto_features.md`, wenn sich die Gesten- oder Entscheidungsliste ändert

Nicht in den Pull Request: `tasks/`, `Signing.xcconfig`, `*.xcscheme`, lokale Profile oder persönliche Daten.

### Welche Tests und Checks müssen grün sein?

- `cd GestoCore && swift build && swift test`
- `cd GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test`
- CI-Jobs im Pull Request: „GestoCore (Linux)“, „GestoCore (macOS)“, „GestoMac app (macOS)“
- Manuell: Geste in der echten App zeichnen (Accessibility-Berechtigung ist nötig, ein Unit-Test reicht nicht)

### Was gehört in die Pull-Request-Beschreibung?

- Welche App, welche Bundle-ID, welche App-Version geprüft wurde
- Tabelle: Geste, Titel, Kürzel, Menüeintrag in der App, was das Kürzel in der App bewirkt
- Welche Aktionen fehlen und warum (z. B. kein Kürzel vorhanden)
- Hinweis, dass kein API-Key, kein Login und keine Zugangsdaten beteiligt sind
- Testergebnisse und das Ergebnis der manuellen Prüfung
- `Closes #<Issue>`

Commit-Nachrichten kurz, im Imperativ und auf Englisch, z. B. `Add Claude Desktop profile`. Der Commit-Autor ist die GitHub-noreply-Adresse. Arbeite in einem Feature-Branch und öffne den Pull Request gegen den Basis-Branch der laufenden Phase.

### Review-Kriterien

| Kriterium | Prüffrage |
|---|---|
| Vollständigkeit | Sind alle Aktionen mit Kürzel abgedeckt, Lücken begründet? Stimmen README und JSON überein? |
| Korrektheit | Funktioniert jedes Kürzel in der echten App, auch im anderen Modus? Gibt es keine doppelten Gesten oder Titel? |
| Sicherheit | Keine Zugangsdaten, kein Kürzel, das Daten löscht oder sendet, ohne dass die App nachfragt? Keine Systemkürzel? |
| Plattform | Kürzel mit US- und deutschem Layout geprüft? Nichts, was nur auf einer Tastatur geht? |
| Datenschutz | Kein Netzwerk (außer der optionalen Update-Prüfung), keine Telemetrie, keine neue Abhängigkeit? |
| Dokumentation | Diese Seite und die README sind angepasst? Beispiele stimmen mit dem Decoder überein? |

---

## Verwandte Dateien

- [README.md](../README.md): Abschnitte „App profiles“ und „Claude (local profile)“
- [gesto_features.md](../gesto_features.md): Entscheidungen zu KI-App-Profilen (#32–#35), Tastaturlayouts (#43), Profilen (#11, #12, #73, #74)
- `GestoCore/Sources/GestoCore/ProfileDecoder.swift`, `ProfileLoadError.swift`, `KeyCombination.swift`: Schema und Fehler
- `GestoMac/Sources/GestoMac/BundleProfileStorage.swift`: Laden der mitgelieferten Profile
- `GestoMac/Tests/GestoMacTests/ShippedProfilesTests.swift`, `ShippedProfileConsistencyTests.swift`: Prüfung der mitgelieferten Profile
- `Profiles/`: mitgelieferte Profile als Vorlage (VS Code, Finder, Brave)
- Phase 6: Issue #31
