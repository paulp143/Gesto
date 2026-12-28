# Gesto – Intent

Projektname: **Gesto**

Systemweite Mausgesten-App für macOS und Linux (X11). Zeichne eine Geste mit der Maus und führe in jeder App eine Aktion aus, ohne Tastatur.

## Priorität

- **Performance vor Features.** Die App muss sehr wenig RAM und CPU verbrauchen. Das gilt für alle Entscheidungen und hat Vorrang vor jedem Feature.
- Der Hintergrundprozess muss so schlank sein, dass man keine Verzögerung bei Mausbewegungen oder Klicks bemerkt.

## Technik

- **Sprache:** Swift (macOS: SwiftUI/AppKit; Linux: GTK 4 / C-Wrapper).
- **Plattform:** macOS 14+ und Linux (X11, amd64, Ubuntu 22.04+ / Zorin OS 17+). Windows ist später optional.
- **Lizenz:** Apache-2.0
- **Verteilung:** Download über GitHub Releases als `.dmg` (macOS, kein Mac App Store) und `.deb` (Linux, amd64). Quellcode liegt im selben Repo.
- **Repo-Sichtbarkeit:** Öffentlich (seit 30.11.2026), ursprünglich damit CI kostenlos läuft. Erstes veröffentlichtes Release `v0.0.4` am 01.12.2026, Homebrew-Tap `paulp143/homebrew-gesto` seitdem gepflegt. Die Website (GitHub Pages, Ordner `docs/`) ist an.
- **Aufbau:** Plattformunabhängiger Kern (Gestenerkennung, Profile, Aktionsmodell) als eigenes Swift-Package ohne Apple-spezifische Imports. Plattformschichten (`GestoMac` für macOS, `GestoLinux` für Linux) darüber.
- **Plattformschnittstellen hinter Protokollen**, damit eine spätere Windows-Version nur eine Schicht austauscht.
- **Linux-Einschränkungen:** Nur amd64; erfordert eine X11-Sitzung oder, ab 1.4.0, eine Wayland-Sitzung mit GNOME 46 (Phase 20, mit der mitgelieferten GNOME-Erweiterung; anderes Wayland bleibt bei Rechtsklick ziehen ohne Profile und Overlay); nur Maus (keine Touchpad-Gesten); keine Medientasten (Lautstärke/Helligkeit); einmalige explizite Rechtevergabe über `setup-permissions.sh` (udev-Regel für Mäuse und `/dev/uinput`, Tastaturen bleiben gesperrt).
- **Profile als reine Daten (JSON):** Eine Datei pro App mit Bundle-ID und Zuordnung Geste → Aktion. Neue Apps sollen ohne Code-Änderung hinzukommen.
- **Aktionen bevorzugt über Tastenkürzel**, die an die aktive App gesendet werden. Code nur dort, wo Kürzel nicht reichen.
- **Gestenerkennung testbar** mit aufgezeichneten Mausbahnen als Eingabe.
  - Aufzeichnung echter Mausbahnen nur in Debug-Builds: per Menü gestartet, lokal als JSON exportiert, ohne absolute Bildschirmkoordinaten (Issue #8).
- **Entwicklungsumgebung:** Xcode für Projekt, Signierung und Debugging. VS Code mit Claude-Code-Erweiterung als Haupt-Editor. Build und Tests über `swift build` und `swift test`.

## Gesten

### Globale Gesten
- App beenden (⌘Q, ↑↓↑←) mit Bestätigungsgeste ↑↓↑→, abschaltbar (Issue #77)
- App-Menü öffnen (↓)
- App neu laden: nicht global, kommt über App-Profile (z. B. VS Code)
- Einstellungen öffnen (⌘,)
- Zurück (⌘[) und Vorwärts (⌘])
- Rückgängig (⌘Z)
- Wiederholen (⌘⇧Z)
- Tab schließen (⌘W, ←→; Apps ohne Tabs schließen das Fenster), Tab wieder öffnen (⇧⌘T, →←) und App ausblenden (⌘H, ohne Standardgeste; ↓→ öffnet das Such-Menü), getrennt von „App beenden“ (⌘Q). Fenster schließen (⌘W) hat keine Standardgeste, ist aber in den Einstellungen belegbar
- Neues Fenster (⌘N)
- Speichern (⌘S)
- Alles auswählen (⌘A)
- Kopieren, Einfügen, Ausschneiden (⌘C, ⌘V, ⌘X)
- Suchen (⌘F)
- Vollbild umschalten (⌃⌘F)
- Bildschirm sperren (⌃⌘Q)
- Medien: Play/Pause und nächster Titel
- Systemfunktionen: Lautstärke lauter/leiser/stumm, Helligkeit heller/dunkler, Mission Control (Issue #25, #72). Stehen in der einheitlichen globalen Gestenliste und können beliebigen Gesten zugeordnet werden.
- Frei konfigurierbare Gestenbelegung (Issue #72): Jede globale Geste kann im Tab „Gesten“ frei einer beliebigen Aktion zugewiesen werden (integrierte Aktionen, App-Menü, Systemfunktionen oder eigene Kürzel). Mehrere Gesten können dieselbe Aktion auslösen (mit Rückfrage bei Mehrfachbelegung beim Ändern, beim Anlegen nur mit Hinweis). Neue Gesten legt auf dem Mac ein Dialog an, global und in App-Profilen: Geste mit jeder Maustaste zeichnen oder per Pfeilknöpfen, Aktion wählen oder Tastenkürzel aufnehmen, eine belegte Geste lässt sich ersetzen (nicht die Bestätigungsgeste für „App beenden“). Gesten können entfernt, wiederhergestellt, einzeln oder komplett auf den Standard zurückgesetzt werden.
- Geste per Aufnehmen neu zeichnen (Issue #71): Jede aktive Zeile der globalen Gestenliste hat einen Button „Aufnehmen“. Beim Neu-Zeichnen mit rechter Maustaste wird die Geste der Zeile durch die gezeichnete Geste ersetzt; die Aktion bleibt unverändert erhalten. Belegte Gesten werden mit Konflikthinweis abgelehnt (auch wenn sie bereits dieselbe Aktion auslösen); es erfolgt keine Rückfrage. Entfernte Zeilen müssen zuerst wiederhergestellt werden. Die Aufnahme kann per Button oder Escape abgebrochen werden. Neu aufgenommene Gesten wirken nach dem Speichern sofort.

### Erkennung
- 4 Richtungen im normalen Modus.
- 8 Richtungen im Menü.
  - Menü: 8 Sektoren à 45°, Toleranzband ±5° (proportional zu ±10° bei 4 Richtungen), Mindestlänge 20 pt, Gleichstand an der Grenze geht an die Hauptrichtung. Umsetzung: `MenuDirectionClassifier` im Core (Issue #22).
- Feste Winkelsektoren und eine Mindestlänge der Bewegung, damit Fehlerkennungen selten sind.
- Toleranz einstellbar (Issue #177): Die Mindestlänge, bevor eine Richtung zählt, ist im Bereich „Darstellung“ unter „Erkennung“ wählbar, 5–80 px, Standard 20 px. Ein Regler mit den Stufen niedrig (10), mittel (20) und hoch (40) und ein Feld für genaue Pixel. Dieselbe Strecke entscheidet, ob eine Bewegung noch als Klick zählt. Auf Linux entsprechen 1 px 4 Maus-Counts; `gesto --segment-length` überschreibt die Einstellung. Eine Änderung gilt ab der nächsten Geste.

## App-spezifische Gesten

### VS Code
- Fenster neu laden
- Zurück und Vorwärts im Cursorverlauf (⌃-, ⌃⇧-)
- Workspace duplizieren
- Tab schließen
- Neue Datei (Dateityp über `languageId` im keybindings.json-Eintrag wählbar, Standard Text)
- Im Terminal ausführen

### KI-Apps
- Neue Unterhaltung (Claude: ⌘N, lokales Profil)
- Neue Code-Sitzung (Claude: ⌘N im Code-Modus, lokales Profil)
- Gesprächsmodus (entfällt vorerst, Claude Desktop hat kein Kürzel)
- Neues Projekt (entfällt vorerst, Claude Desktop hat kein Kürzel)
- Skills-Ordner öffnen

### Finder
- Vorheriger Ordner (globale Geste ←, kein Profileintrag)
- Nächster Ordner (globale Geste →, kein Profileintrag)
- Info zur fokussierten Datei (⌘I)
- Fokussierte Datei ausschneiden (zwei Gesten: Kopieren ⌘C, dann Objekt hierher bewegen ⌥⌘V)

### Xcode
- Bauen (⌘B), Ausführen (⌘R), Stoppen (⌘.)

### Terminal
- Neuer Tab (⌘T)
- Bildschirm leeren (⌘K)

### Browser (Safari, Chrome, Brave)
- Neuer Tab, Tab schließen, Tab wechseln
- Adressleiste fokussieren (⌘L)
- Gesten pro Website abschalten (Issues #106–#115): Erkennung über die Bedienungshilfen, nur beim Drücken der Rechtstaste und nur, wenn mindestens eine Website gesperrt ist. Gesperrt wird nach Domain inklusive Subdomains oder, von Hand eingetragen, nach Link (Host plus Pfad). Unbekannte Seiten bleiben erlaubt (fail-open). Gespeichert wird nur, was der Nutzer einträgt, nie eine besuchte Seite. Gemessene Latenz: Safari Median 8,4 ms, höchstens 42,6 ms; Brave Median 0,5 ms, höchstens 8,5 ms (Chrome nicht gemessen). Brave funktioniert ohne `AXManualAccessibility`.

### Notizen / Obsidian
- Neue Notiz
- Suche
- Seitenleiste ein- und ausblenden

### Vorschau
- Zoom, Drehen, Seite wechseln

### Mail
- Apple Mail (macOS, Issue #260): acht Gesten als Profil `Profiles/com.apple.mail.json`, nur Tastenkürzel. ←↑ ersetzt global „Umbenennen“, ↓← ersetzt global „Neuer Ordner“, alle anderen Gesten sind frei. „In den Papierkorb“ (↓→↑, ⌘⌫) löst ohne Rückfrage aus und leert den Papierkorb nicht.

### Slack, Kalender
- Nur, wenn sie täglich genutzt werden (später ergänzen)

## Mac-Gesten
- Gesten, die auf macOS-Standardfunktionen aufbauen und in jeder App funktionieren sollen.
- Zurück (←, ⌘[) und Vorwärts (→, ⌘]) wie in Finder und Safari.

## Design

- Hilfeleiste, sobald die App aktiviert wird, mit häufigen Kürzeln (Standard: unten mittig, Position einstellbar, siehe #177).
- Position und Aussehen (Issue #177), im Bereich „Darstellung“ auf macOS und Linux gleich:
  - HUD und Hilfeleiste haben je eine Position: Voreinstellungen (Unten Mitte als Standard, Mitte, Oben Mitte, die vier Ecken), „Am Zeiger“ oder eine eigene Stelle, die man in einer verkleinerten Bildschirmvorschau zieht. Gespeichert wird sie relativ zum sichtbaren Bereich des Bildschirms (Promille), mit 24 pt Abstand zum Rand.
  - „Am Zeiger“: Das HUD erscheint am Startpunkt der Geste und bleibt dort; die Hilfeleiste erscheint dort, wo der Zeiger beim Einblenden steht. Beides wird an den Bildschirmrand geklemmt.
  - Linie während der Geste: Breite 1–12 px (Standard 4), Akzentfarbe (macOS-Akzent, auf Linux #3584E4) oder eine eigene Farbe; Deckkraft fest 0,85. Die Farbe ist direkt wählbar, ohne Schalter für die Akzentfarbe; ↺ an der Farbe stellt die Akzentfarbe wieder her, unabhängig von der Breite.
  - Farbrad und Toleranzregler schreiben erst, wenn der Wert zur Ruhe kommt, nicht bei jedem Schritt.
  - Linux: Die Linie zeichnet ein eigenes, klickdurchlässiges X11-Fenster, gedrosselt auf höchstens einen Punkt pro 16 ms, ohne Timer. Ohne Compositor bleibt sie aus. Unter Wayland sind HUD, Linie und Hilfeleiste ausgegraut, mit Hinweis; die Toleranz bleibt einstellbar.
- Suche in der Gestenliste (Issue #177): Ein Suchfeld filtert nach Richtung (Pfeile wie „↓→“ oder Wörter wie „runter, rechts“) und nach dem Namen der Aktion, ohne Groß-/Kleinschreibung und Akzente. Auf macOS und Linux gleich.
- Liquid Glass (Issues #38, #39): Auf macOS 26 und neuer nutzen Hilfeleiste und App-Menü Liquid Glass. Schalter „Liquid Glass verwenden“ im Tab „Allgemein“, standardmäßig an; auf älteren Systemen ist er ausgegraut mit dem Hinweis „Erfordert macOS 26 oder neuer“. Das Layout bleibt gleich, nur das Material ändert sich. Die Richtungsanzeige beim Zeichnen behält ihr bisheriges Material. Eine Änderung wirkt beim nächsten Einblenden.
- Einfache, schnelle Darstellung. Keine aufwendigen Animationen, die Ressourcen kosten.
- Live-Rückmeldung beim Zeichnen: Eine Spur folgt dem Zeiger, eine kleine Anzeige (Standard: unten mittig, siehe #177) zeigt die erkannten Richtungen als Pfeile und bleibt nach dem Loslassen kurz (0,6 s) stehen. Ein reiner Rechtsklick zeigt nichts.
- Mögliche nächste Gesten (Issue #27): Während des Zeichnens stehen unter den Pfeilen bis zu drei Gesten, die die bisherige Richtungsfolge fortsetzen, jeweils mit ihrer Aktion. Quelle ist die wirksame Belegung (aktives App-Profil über den globalen Gesten samt Systemfunktionen, ohne Profil nur die globalen). Kürzeste Fortsetzung zuerst, bei gleicher Länge in der Reihenfolge ↑, ↓, ←, →. Abgeschaltete Aktionen erscheinen nicht. Nach dem Loslassen, bei zu vielen Richtungen und während einer Aufnahme in den Einstellungen gibt es keine Vorschläge. Berechnet wird nur, wenn eine Richtung hinzukommt.
- Hilfeleiste (Issue #28): Ein rahmenloses Fenster am unteren Rand des Bildschirms mit dem Mauszeiger zeigt bis zu 12 Gesten der wirksamen Belegung, Gesten des App-Profils zuerst, danach die globalen, jeweils in der Reihenfolge aus #27. Abgeschaltete Aktionen erscheinen nicht. Das Fenster wird nie aktiv und lässt Klicks durch. Es schließt sich nach der eingestellten Zeit (Standard 4 s, 1–15 s im Tab „Allgemein“), bei jedem Links- oder Mittelklick, bei einem Rechtsklick oder Gestenbeginn und wenn Gesten pausieren. Klicks sieht Gesto nur, solange die Leiste sichtbar ist, Mausbewegungen nie. Automatisch erscheint sie beim App-Wechsel (#29).
- Automatisches Einblenden (Issue #29): Bei jeder Aktivierung einer App (⌘Tab, Dock, Klick, App-Menü) zeigt Gesto die Hilfeleiste mit den Gesten dieser App. Auslöser ist die Aktivierungsmeldung von macOS, ohne Timer und ohne Abfrageschleife. Das gilt nur, solange Gesten erkannt werden; pausiert oder ohne Bedienungshilfen-Berechtigung erscheint keine Leiste. Eine sichtbare Leiste zeigt dann die neue App, und ihre Zeit beginnt neu. Wird Gesto selbst aktiv (Einstellungsfenster), blendet sie sich aus. Folgt die Aktivierung auf eine Geste, endet deren 0,6-s-Nachanzeige sofort, damit sich Anzeige und Leiste am unteren Rand nicht überlappen. Abschaltbar im Tab „Allgemein“ („Hilfeleiste beim App-Wechsel zeigen“, Standard an).

### App-Menü

- Starter für bis zu 8 Apps: Das Menü zeigt App-Icons im Kreis am Zeiger. Ein Klick auf ein Icon startet die App oder holt sie nach vorn, wenn sie schon läuft.
- Bedienung: ↓ öffnet das Menü am Zeiger (abschaltbar). Linksklick auf ein Icon startet die App. Klick auf einen leeren Slot, die Mitte oder außerhalb, Klick mit anderer Taste, Escape oder ein App-Wechsel schließt. Das Icon unter dem Zeiger wird 1,3× größer (Hover). Mausbewegungen sieht Gesto nur, solange das Menü offen ist (ein O(1)-Treffertest pro Bewegung, Neuzeichnen nur bei Wechsel des Icons, kein Timer, keine Animation). Am Bildschirmrand wird der Ring verschoben, damit er ganz sichtbar bleibt.
- Einstellung: Tab „App-Menü“ mit einer Zeile pro Richtung. „Auswählen…“ öffnet einen Dateidialog für `.app`, „Entfernen“ leert den Slot. Gespeichert werden Bundle-ID und Name in den Einstellungen (UserDefaults), die App wird beim Klick über die Bundle-ID gefunden. Ohne App öffnet ↓ kein Menü.
- Nicht mehr installierte Apps erscheinen abgedunkelt („nicht gefunden“); ein Klick darauf loggt eine Warnung und gibt den Systemton aus.

## Bewusst nicht in der ersten Version

- Komplexe Befehlsketten. Sie sind schwer zu erkennen und zu testen.
- Aktionen, die Dateien löschen oder Daten verändern, ohne Bestätigung.

## Umfang der ersten Version (Reihenfolge)

1. Gestenerkennung (4 Richtungen) und globale Kernaktionen
2. Ein App-Profil (VS Code)
3. Finder
4. App-Menü als App-Starter mit 8 Slots
5. Hilfeleiste
6. KI-Apps (werden täglich genutzt, daher vor der Optik)
7. Optik: Liquid Glass (nachrangig)

## Phase 12: Gesto Wrapped (#213, #214–#222)

Lokaler Jahresrückblick auf die Gestennutzung, nur macOS, englische Oberfläche (bleibt auch bei deutscher Systemsprache englisch, Phase 16). Alle Daten bleiben auf dem Mac.

- **12a Tracking (umgesetzt):** Zählung je Tag, Geste, Aktion und App. Keine Domains (bis 1.5.0 gezählt, solange etwas in „Gesperrt“ stand; beim Start aus dem Altbestand entfernt). Eine Datei pro Jahr. Schalter „Statistik erfassen“ (Standard an) und „Statistik löschen …“ im Tab „Allgemein“.
- **12b Wrapped (umgesetzt, Ausslieferung mit dem nächsten regulären Release):** Auswertung, Fenster, PNG 1080×1920, Benachrichtigung am 1. Dezember, Titel und Tipps. Nur ein Jahres-Wrapped (1. Januar bis 30. November), Monatsansichten darin. Die echte Mitteilung ist erst am 1. Dezember 2027 prüfbar.

## Such-Menü (Issue #229)

- **Auslöser (entschieden):** Text markieren, dann ↓→ zeichnen. Ohne Markierung passiert nichts. Die Einträge erscheinen als normales macOS-Menü am Mauszeiger (mit Liquid Glass unter macOS 26); Auswahl und Schließen übernimmt macOS.
- **Einträge:** Google, DuckDuckGo, Wikipedia (deutsche Seite), YouTube, Idealo (Preisvergleich), Brave Search, Spotlight, Finder. Eigene Suchmaschinen haben Name und Adresse mit `%s` als Platzhalter; insgesamt höchstens 16 Einträge. Spotlight und Finder lassen sich nur ein- und ausschalten und verschieben.
- **Markierung und Eintippen:** Die Markierung kommt nur über die Bedienungshilfen, nie über die Zwischenablage. Spotlight und Finder bekommen den Text als Tastenanschläge, aber nur in ein fokussiertes Suchfeld. Liegt der Fokus anderswo, passiert nichts außer einem Piepton.
- **⌘H:** App ausblenden hat keine Standardgeste mehr und bleibt unter „Gesten“ belegbar. Wer ↓→ für ⌘H genutzt hat, bekommt das Such-Menü.
- **Wrapped:** Das Öffnen des Such-Menüs zählt wie der App-Ring. Gezählt werden nie die gewählte Suche oder der Text.
- **Linux (#230):** Die Markierung kommt aus der primären X11-Auswahl, nie aus der Zwischenablage; ist nichts mehr markiert, kann noch der zuletzt markierte Text erscheinen. Das Menü erscheint am Zeiger, Klick wählt, Klick daneben oder Esc schließt. Statt Finder gibt es „Dateien“ (Nautilus): Gesto öffnet ein neues Fenster und tippt den Text erst, wenn dieses Fenster aktiv ist; nur US- und deutsche Belegung, sonst ein Hinweis. Spotlight gibt es unter Linux nicht. ↓→ ist Standard; unter Wayland bleibt die Geste ohne Wirkung, weil Gesto dort kein Menü zeigen kann. Unter Linux gibt es keine Statistik.

## Über Gesto (Issue #235)

- **Tab:** „Über Gesto“ ist der letzte Tab der Einstellungen, auf macOS (Symbol `info.circle`) und unter Linux (nach „Allgemein“). Die Versionszeile am Ende von „Allgemein“ unter Linux ist dorthin gewandert.
- **Inhalt:** Name, Version und Build (macOS). Unter Linux nur die Version, weil das Linux-Paket nur `X.Y.Z` enthält und das Format an mehreren Stellen geprüft wird.
- **Knöpfe:** Drei Knöpfe nebeneinander. „Fehler melden“ öffnet im Standardbrowser die Fehlervorlage `.github/ISSUE_TEMPLATE/bug.yml` auf GitHub (greift erst, wenn die Datei auf `main` liegt). „Sicherheitsproblem melden“ öffnet die private Meldung von GitHub (`…/security/advisories/new`), die nur der Maintainer lesen kann, damit eine Sicherheitslücke nie in einem öffentlichen Issue landet. Derselbe Link steht im Bug-Formular und in der Auswahl der Issue-Vorlagen (`.github/ISSUE_TEMPLATE/config.yml`). „Star on GitHub“ öffnet das Repo. Gesto selbst stellt dabei keine Anfrage.
- **Aufbau:** Auf macOS App-Icon, Name und Version in einer Zeile, darunter die Knöpfe und der Datenschutz-Satz; die Ausnahmen sind eingeklappt („Ausnahmen und Details“). Unter Linux dieselbe Anordnung ohne Icon, die Ausnahmen als ein Absatz.
- **Datenschutztext:** Auf macOS „Gesto sendet keine Daten an einen Online-Dienst. Die Statistik bleibt auf dem Mac.“ (nicht „erhebt keine Daten“, weil Gesto dort lokal zählt), unter Linux „Gesto erhebt keine Daten und sendet keine an einen Online-Dienst.“ (keine Statistik). Genannt werden die Ausnahme (optionale Update-Prüfung, nur `api.github.com`), das Such-Menü (Text geht erst nach dem Klick auf einen Web-Eintrag an den Browser) und die lokale Wrapped-Statistik (macOS; unter Linux gibt es keine).
- **Nicht dabei:** Update-Bedienelemente (Verweis auf „Allgemein › Updates“), ein eigenes Feedback-Formular, Telemetrie oder Klickzählung, Credits, Lizenztext.

## Neuerungen (Phase 14, Issues #240–#247)

Nach einem Update zeigt Gesto beim ersten Start der neuen Version einmal ein Fenster mit allen Neuerungen seit der zuletzt gesehenen Version (macOS und Linux). Quellen sind die kumulative `ReleaseNotes.md` (deutsch) und `ReleaseNotes.en.md` (englisch, Phase 16, #266), die der Agent pro Release schreibt und die im Build landen. Gezeigt wird die Datei, die zur Sprache der Oberfläche passt. Im Tab „Über Gesto“ öffnet „Neuerungen“ dasselbe Fenster mit dem gesamten Verlauf.

- Inhalt nutzerorientiert, gegliedert in Neu, Verbessert, Behoben (englisch New, Improved, Fixed); deutsch und englisch (#266).
- Zwei Dateien (je Sprache) mit denselben Versionen, Gruppen und derselben Anzahl Punkte, ein Abschnitt pro Version, neueste oben. Fehlt die Datei der Sprache oder hat sie keinen gültigen Abschnitt, zeigt Gesto die andere. Bei Sprung über mehrere Versionen werden alle neueren Abschnitte gezeigt.
- Erstinstallation: kein Fenster, die Version wird still gemerkt. Ein Update von einer Version ohne Notes zeigt nur den Abschnitt der aktuellen Version.
- Einmal, ohne Einstellung zum Abschalten. Keine Netzwerkzugriffe, keine Timer, kein Polling.
- Der Release-Workflow prüft vor dem Tag, dass beide Dateien einen gültigen Abschnitt für die Version haben und dieselbe Struktur. Die CI prüft die Übereinstimmung bei jedem Pull Request.

## Linux: Start ohne Terminal (Issue #252)

- **Menüeintrag „Gesto“:** Im Anwendungsmenü startet „Gesto“ den Daemon ohne Terminal. Das gilt für das .deb, die Installation im Home-Ordner und die lokale Installation. Ein zweiter Start beendet sich leise, weil der Daemon schon läuft.
- **Home-Ordner-Installationen nach einem Update:** Das Update über die App ergänzt den Menüeintrag nicht. Ein einmaliges `install-user.sh` aus dem neuen Archiv bei beendetem Gesto holt ihn nach.
- **Statuszeile in Allgemein:** Unter „Start“ zeigt die Zeile „Gesto läuft“ oder „Gesto läuft nicht“. Bei „Gesto läuft nicht“ startet der Knopf „Starten“ den Daemon. Der Stand wird über `/proc/locks` gelesen, ohne die Sperrdatei zu berühren, und beim Aktivieren des Fensters sowie nach einem Start aktualisiert. Es gibt kein Polling. Wird Gesto beendet, während das Fenster aktiv ist, zeigt die Zeile den neuen Stand erst beim nächsten Aktivieren des Fensters.

## Phase 16: Englische Oberfläche (#261, #262–#268)

Gesto zeigt die Oberfläche auf Deutsch oder Englisch, auf macOS und Linux. Mechanismus, Muster und Glossar stehen in [dev-docs/localization.md](dev-docs/localization.md).

- **Mechanismus (#262, #263):** Jeder UI-Text ist ein Paar `Localization.text(de:en:)` an seiner Stelle; gemeinsame Texte (Aktionsnamen, Neuerungen-Fenster, Spracheinstellung) liegen als Tabellen in GestoCore. Die Sprache wird einmal beim Prozessstart gesetzt, ohne Timer und ohne Beobachten. Keine String Catalogs, kein gettext.
- **Auflösung:** macOS über das Bundle (berücksichtigt die Sprache pro App), Linux über `LANGUAGE`, `LC_ALL`, `LC_MESSAGES`, `LANG`. Rückfall Englisch.
- **Spracheinstellung:** Abschnitt „Sprache“ ganz oben im Tab Allgemein (macOS und Linux): Systemsprache (Standard), Deutsch, English. Wirkt nach einem Neustart, mit Hinweis und Knopf „Jetzt neu starten“. Gespeichert in `GestoSettings` unter `"language"`.
- **Wrapped** bleibt englisch.
- **Release-Notes (#266):** `ReleaseNotes.en.md` neben `ReleaseNotes.md`, gleiche Versionen, Gruppen und Anzahl Punkte (Prüfung in CI und Release-Workflow).
- **macOS (#264), Linux (#265):** alle Tabs, Statusmenü beziehungsweise Tray, HUD, Hilfeleiste, Tutorial, Berechtigungen, Updates und Dialoge.
- **Tests und Doku (#267):** englische Tests je Textquelle, zwei Prüfskripte (UI-Texte, Einstiegspunkte), Smoke-Test in beiden Sprachen.
- **Nicht im Umfang:** weitere Sprachen, englische Standard-Sucheinträge.

## Phase 17: Stabile Schnittstelle (#269, #270–#276)

Ab 1.0 sind Dateiformate, Einstellungen, Standardbelegung, Linux-Socket und Release-Dateien eine stabile Schnittstelle. Die Regeln stehen in [dev-docs/public-interface.md](dev-docs/public-interface.md).

### Endgültige Standardbelegung (ab 1.0)

Die ältere Liste unter „Globale Gesten“ ist der Planungsstand. Verbindlich sind diese Tabellen und `GestoCore/Tests/GestoCoreTests/CompatibilityFixtures/default-bindings.snapshot` (Linux zusätzlich `GestoLinux/Tests/GestoLinuxKitTests/Fixtures/linux-global-defaults.snapshot`). Ab 1.0 ist jede Änderung an diesen Zeilen MAJOR.

#### Globale Gesten

| Geste | Aktion | macOS | Linux |
|---|---|---|---|
| ↓ | App-Menü öffnen | ✓ | – |
| ← | Zurück | ✓ | ✓ |
| → | Vorwärts | ✓ | ✓ |
| ↑↓ | Einstellungen öffnen | ✓ | – |
| ↑← | Rückgängig | ✓ | ✓ |
| ↑→ | Wiederholen | ✓ | ✓ |
| ↓↑ | Screenshot | ✓ | – |
| ↓← | Neuer Ordner | ✓ | ✓ |
| ↓→ | Such-Menü öffnen | ✓ | ✓ |
| ↓→↓ | App-Funktionsmenü öffnen | ✓ | ✓ |
| ←↑ | Umbenennen | ✓ | – |
| ←→ | Tab schließen | ✓ | ✓ |
| →← | Tab wieder öffnen | ✓ | ✓ |
| ↑↓→ | Neues Fenster | ✓ | ✓ |
| ↑→↑ | Einfügen | ✓ | ✓ |
| ↑→↓ | Speichern unter | ✓ | ✓ |
| ↑→← | App wechseln | ✓ | – |
| ↓↑↓ | Suche in der App | ✓ | ✓ |
| ↓←↑ | Speichern | ✓ | ✓ |
| ↓←→ | Alles auswählen | ✓ | ✓ |
| ←↑↓ | Kopieren | ✓ | ✓ |
| ←↑→ | Kursiv | ✓ | ✓ |
| ←↓↑ | Play/Pause | ✓ | ✓ |
| ←→↑ | App öffnen: Finder | ✓ | – |
| ←→↓ | Seitenleiste ein/aus | ✓ | – |
| →↑← | Ausschneiden | ✓ | ✓ |
| →←↑ | Hilfe-Fenster | ✓ | – |
| →←↓ | Spotlight | ✓ | – |
| ↑↓↑← | App beenden | ✓ | – |
| ↑→↓← | Lautstärke erhöhen | ✓ | ✓ |
| ↓←↑→ | Lautstärke verringern | ✓ | ✓ |
| ↓→←↑ | Helligkeit verringern | ✓ | ✓ |
| ←↑→↓ | Helligkeit erhöhen | ✓ | ✓ |
| →↓←↑ | Gesto-Einstellungen öffnen | ✓ | ✓ |
| →←↑↓ | Ton aus/ein | ✓ | ✓ |

#### Quit-Bestätigung und Auslöser

- Geste, die „App beenden“ (↑↓↑←) bestätigt: ↑↓↑→
- Standard-Auslöser: Rechtsklick ziehen (Trackpad: Zwei-Finger-Klick und ziehen)

#### Mitgelieferte App-Profile

Gesten wie oben; „Vorlage“ heißt: nur über die Einstellungen aktivierbar, nicht aktiv.

**macOS: com.apple.Safari.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↑← | Previous Tab | shift + control + tab | aktiv |
| ↑→ | Next Tab | control + tab | aktiv |
| ←↑ | Reload | command + r | aktiv |
| →↑ | New Tab | command + t | aktiv |

**macOS: com.apple.finder.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↓↑ | Get Info | command + i | aktiv |
| ←↓ | Copy | command + c | aktiv |
| →↓ | Move Item Here | command + option + v | aktiv |

**macOS: com.apple.mail.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↓← | Forward | command + shift + f | aktiv |
| ←↑ | Get New Mail | command + shift + n | aktiv |
| ←↓ | Reply | command + r | aktiv |
| →↑ | New Message | command + n | aktiv |
| →↓ | Reply All | command + shift + r | aktiv |
| ↑←↓ | Archive | command + control + a | aktiv |
| ↓←↓ | Mark as Read or Unread | command + shift + u | aktiv |
| ↓→↑ | Move to Trash | command + backspace | aktiv |

**macOS: com.brave.Browser.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↑← | Previous Tab | command + option + leftArrow | aktiv |
| ↑→ | Next Tab | command + option + rightArrow | aktiv |
| ←↑ | Reload | command + r | aktiv |
| →↑ | New Tab | command + t | aktiv |
| →← | Reopen Closed Tab | command + shift + t | aktiv |
| ↓← | Stop Loading | escape | Vorlage |
| ←↓ | Close All Tabs | command + option + w | Vorlage |
| →↓←↑ | Brave Settings | command + , | Vorlage |

**macOS: com.microsoft.VSCode.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ← | Go Back | control + - | aktiv |
| → | Go Forward | shift + control + - | aktiv |
| ↓↑ | Reload Window | command + option + control + r | aktiv |
| ←↓ | New File | command + option + control + n | aktiv |
| →↑ | Duplicate Workspace | command + option + control + d | aktiv |
| →↓ | Run in Terminal | command + option + control + t | aktiv |

**Linux: brave-browser.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↑← | Previous Tab | control + pageUp | aktiv |
| ↑→ | Next Tab | control + pageDown | aktiv |
| ←↑ | Reload | control + r | aktiv |
| →↑ | New Tab | control + t | aktiv |
| ↓← | Stop Loading | escape | Vorlage |

**Linux: chromium-browser.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↑← | Previous Tab | control + pageUp | aktiv |
| ↑→ | Next Tab | control + pageDown | aktiv |
| ←↑ | Reload | control + r | aktiv |
| →↑ | New Tab | control + t | aktiv |
| ↓← | Stop Loading | escape | Vorlage |

**Linux: chromium.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↑← | Previous Tab | control + pageUp | aktiv |
| ↑→ | Next Tab | control + pageDown | aktiv |
| ←↑ | Reload | control + r | aktiv |
| →↑ | New Tab | control + t | aktiv |
| ↓← | Stop Loading | escape | Vorlage |

**macOS: com.google.Chrome.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↑← | Previous Tab | option + command + ← | aktiv |
| ↑→ | Next Tab | option + command + → | aktiv |
| ←↑ | Reload | command + r | aktiv |
| →↑ | New Tab | command + t | aktiv |
| ↓← | Stop Loading | escape | Vorlage |

Funktionsmenü (↓→↓): zehn Einträge wie bei Brave, mit Chrome-Tasten (z. B. Downloads ⇧⌘J).

**macOS: org.mozilla.firefox.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↑← | Previous Tab | option + command + ← | aktiv |
| ↑→ | Next Tab | option + command + → | aktiv |
| ←↑ | Reload | command + r | aktiv |
| →↑ | New Tab | command + t | aktiv |
| ↓← | Stop Loading | escape | Vorlage |

Funktionsmenü (↓→↓): zehn Einträge wie bei Brave, mit Firefox-Tasten (privates Fenster ⇧⌘P, Lesezeichen verwalten ⇧⌘O, Downloads ⌘J). Nicht auf dem Mac getestet.

**Linux: google-chrome.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↑← | Previous Tab | control + pageUp | aktiv |
| ↑→ | Next Tab | control + pageDown | aktiv |
| ←↑ | Reload | control + r | aktiv |
| →↑ | New Tab | control + t | aktiv |
| ↓← | Stop Loading | escape | Vorlage |

Funktionsmenü: wie das Chromium-Profil. Nicht unter Linux getestet.

**Linux: code.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ← | Go Back | option + control + - | aktiv |
| → | Go Forward | shift + control + - | aktiv |
| ↓↑ | Command Palette | shift + control + p | aktiv |
| ←↓ | New File | control + n | aktiv |

**Linux: com.microsoft.VSCode.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ← | Go Back | option + control + - | aktiv |
| → | Go Forward | shift + control + - | aktiv |
| ↓↑ | Command Palette | shift + control + p | aktiv |
| ←↓ | New File | control + n | aktiv |

**Linux: firefox.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↑← | Previous Tab | control + pageUp | aktiv |
| ↑→ | Next Tab | control + pageDown | aktiv |
| ←↑ | Reload | control + r | aktiv |
| →↑ | New Tab | control + t | aktiv |
| ↓← | Stop Loading | escape | Vorlage |

Funktionsmenü (ab 1.7.0): wie das Chromium-Profil, mit Strg+Umschalt+P für das private Fenster und Strg+Umschalt+Y für Downloads.

**Linux: org.gnome.nautilus.json**

| Geste | Titel / Aktion | Tasten | Status |
|---|---|---|---|
| ↓↑ | Properties | control + i | aktiv |
| ←↓ | Copy | control + c | aktiv |
| →↓ | Paste | control + v | aktiv |

## Phase 18: Pfeil, Leuchten und Symbol der macOS-Spur (#302, #303–#306)

Die Spur zeigt während des Zeichnens an ihrer Spitze die Richtung (Pfeil) und kann leuchten. Diese Phase betraf nur macOS; unter Linux kamen Pfeil und Leuchten mit 1.5.0 (Phase 21).

- **Daten (#302, Entscheidung 1):** Neuer Schlüssel `trailEffects` mit `glow`, `arrow` und `arrowSize` (Pfeilgröße in Prozent, 50–200, ganzzahlig). Geschrieben wird nur, was vom Standard abweicht; `trailStyle` und die Linux-Nachricht `overlay-style` bleiben unverändert. Fixture `settings-v1.1.0.json`.
- **Pfeil (#303, Entscheidung 2, geändert in 1.6.0):** Der Pfeil liegt auf der Linie und verändert sie nie; die Linie läuft durch alle Punkte bis in den Pfeil. Spitze eine Linienbreite vor dem Zeiger, Richtung aus den letzten 12 pt entlang der Linie. Ohne neue Richtung (sehr enge Drehung, Kehre) behält er die letzte. Gefüllt in Linienfarbe; auf macOS verblassen Linie und Pfeil gemeinsam, damit die Überlappung nicht dunkler wird. Geometrie in GestoCore (`TrailArrow`), mit aufgezeichneten Bahnen getestet.
- **Leuchten (#304, Entscheidung 3):** Echter Weichzeichner über den Schatten einer eigenen Ebene unter der Linie, mit `shadowPath` als Kontur der ganzen Spur. Ein einziger Durchgang über die Spur, keine bildschirmgroße Ebene. Der Preis ist eine Konturberechnung je angenommenem Spurpunkt (höchstens 2048, seit 1.6.0; die Kontur allein braucht bei einem glatten Kreis mit 2048 Punkten etwa 0,08 ms, Debug-Test auf dem MacBook Pro M4) auf dem Hauptthread.
- **Symbol im HUD (#305, Entscheidung 4):** Für 1–2 Richtungen ein gezeichnetes Symbol, weil die Unicode-Eckpfeile in der HUD-Schrift fehlen. Ab 3 Richtungen bleibt der Pfeiltext. Der Aktionsname steht rechts daneben.
- **Pfeilgröße (#306, Entscheidung 5 und 6):** Darstellung › Linie › Erweitert mit Schaltern für Leuchten und Pfeil und einem Schieberegler für die Pfeilgröße (50–200 %, Standard 100 %). Der Regler schreibt erst, wenn er ruht. Zurücksetzen mit ↺.
- **Standard (Entscheidungen 8 und 9):** Der Pfeil ist standardmäßig an, das Leuchten nach der Messung aus. Leuchten wäre nur an gewesen, wenn die Messung unten innerhalb der Schwelle bleibt: Gesto-CPU höchstens +1,0 Prozentpunkte, WindowServer-CPU höchstens +3,0 Prozentpunkte, Speicher (`footprint`) höchstens +1 MB, Leerlauf weiter 0,0 %. Sonst gilt `defaultShowsGlow = false`.
- **Performance (Regel „Performance vor Features"):** keine Timer, keine Animationen, kein Polling. Pro Spurpunkt höchstens ein Pfadaufbau und eine Zuweisung. Symbole im HUD entstehen höchstens einmal je Geste und Prozess.
- **Spurpuffer (1.6.0):** macOS und X11 halten bis zu 2048 Punkte, GNOME 512 (dort ist jeder Punkt ein eigener Balken). Ist der Puffer voll, fallen die flachsten Punkte zuerst weg, Kehren und Ecken bleiben (`StrokeTrail`). **Offen:** CPU-Last auf macOS (Gesto und WindowServer, gegen 1.5.0) und unter X11 sowie die Bildzeiten der GNOME-Erweiterung sind nicht gemessen; die Schwellen und die Tabelle aus Phase 21 gelten für den Stand davor. Beobachtung am Mac ohne Pfeil und Leuchten (23.12.2026, keine Messung gegen den alten Stand): RAM meist 24 MB, CPU bei normalen Gesten 2–5 %, bei sehr langem Kritzeln bis 12 %.
- **Messung (#304, 18.12.2026):** Debug-Build auf dem MacBook Pro M4, Linienbreite 4, je 20 s Kreise mit Rechtsklick, `top` je Sekunde, Mittel aus 20 Stichproben.

  | Variante | Gesto CPU | WindowServer CPU | Speicher Gesto |
  |---|---|---|---|
  | Leuchten aus, Pfeil aus | 2,10 % | 22,80 % | 24 MB |
  | Leuchten an, Pfeil an | 4,54 % | 29,00 % | 25 MB |
  | Unterschied | +2,4 Prozentpunkte | +6,2 Prozentpunkte | +1 MB |

  Beide CPU-Werte liegen etwa beim Doppelten der Schwelle, deshalb ist `defaultShowsGlow = false`. Je Variante gab es nur einen auswertbaren Lauf; die Läufe „nur Leuchten“, „nur Pfeil“ und der Leerlauf fehlen. Der Pfeil kostet pro Ereignis höchstens 32 Rechenschritte, die Last kommt also fast sicher vom Leuchten (Konturberechnung in Gesto, Blur im WindowServer). Der Abstand zur Schwelle ist groß genug, dass die unbekannte Streuung das Ergebnis nicht ändert.

## Offene Entscheidungen

- **Auslöser (entschieden und umgesetzt, Issues #260, #279–#284):** Standard Rechtsklick ziehen (Trackpad: Zwei-Finger-Klick und ziehen). Wählbar in Allgemein auf macOS und Linux (X11): Mittelklick ziehen, ⌥, ⌃ oder ⇧ mit Linksklick ziehen, eigene Kombinationen aus Zusatztaste und Maustaste (auch Seitentasten), eine Taste allein wie F13 und reine Zusatztasten-Kombinationen. Linksklick ohne Zusatztaste ist ausgeschlossen. Unter Wayland oder ohne XInput 2.2 gilt Rechtsklick ziehen, und Gesto sagt das. Ein reiner Klick ohne Geste wird mit dem gewählten Auslöser nachgespielt, damit Kontextmenü, ⌥-Klick, ⌃-Klick und ⇧-Klick wie ohne Gesto funktionieren. Ein Modifier zählt nur beim Drücken; loslassen während des Strichs bricht ihn nicht ab. Unter Linux sind Mitteltaste, Modifier-Auslöser und Tastenauslöser umgesetzt (PR #287). Nicht umgesetzt: Maus-Zusatztasten als Nachspiel (Treiber belegen sie oft mit Zurück/Vorwärts; das Nachspielen bräuchte die Tastennummer im Kern, Folge-Issue). Mehrfingergesten nur als optionales späteres Feature.
- **Bekannte Lücken Auslöser (Stand 0.6.0, offen):** (1) Linux: Ein Tastenauslöser mit Zusatztasten (z. B. ⌃ + F13) sieht nur seine eigene Taste. Drückt man während des Strichs eine andere Taste, bricht der Strich nicht ab. Ein Fix wäre, die Tastatur für die Dauer des Strichs roh mitzulesen, oder der Hinweis in den Release-Notes. (2) Speicher: Der Agent `gesto-agent` lag bei der Messung auf dem ThinkPad bei rund 113 MB RSS, das Ziel in `measure-daemon.sh` nennt 35 MB. Nicht geklärt, ob das vor diesem Feature schon so war. (3) Die Messung der CPU unter simulierter Mausbewegung (5,22 %) ist ungültig, weil der Daemon das virtuelle Gerät nicht gelesen hat. Die echten Striche liegen unter 1 ms Latenz (p99 ≤ 960 µs).
  - **Bekannte Eigenschaften:** Das Kontextmenü erscheint erst beim Loslassen, nicht beim Drücken. Ein reiner Klick wird am Druckpunkt nachgespielt, dabei kann der Cursor bis zu 19,9 pt springen. Apps, die Rechts-Ziehen selbst nutzen, verlieren diese Funktion. Deaktiviert macOS den Event-Tap mitten in einem Strich (Zeitüberschreitung, sichere Eingabe) oder geht ein Loslassen verloren, wird der Strich verworfen und löst keine Aktion aus; das nächste Drücken beginnt einen neuen Strich (Issue #9).
- **Update-Prüfung (entschieden, Issues #132, #133):** Optional und standardmäßig aus (Einstellung „Nach Updates suchen“ im Tab „Allgemein“). Eine HTTPS-Anfrage an die GitHub-API (`releases/latest`) beim Start, wenn eingeschaltet, und auf Knopfdruck; kein Polling, kein Timer. Ein neueres Release erscheint als Hinweis in den Einstellungen und im Statusmenü mit Link zur Release-Seite. Mit „Jetzt installieren“ (Phase 10, #190) lädt Gesto das ZIP des Releases, prüft die Signatur gegen die laufende App, fragt einmal nach und ersetzt sich selbst; wo das nicht geht (Disk-Image, nicht beschreibbarer Ordner, Debug-Build), öffnet sich die Release-Seite. Es gibt keinen automatischen Download. Fehler (offline, Ratenlimit) blockieren nichts. Mit ausgeschalteter Einstellung kein Netzwerkzugriff.
- **Update-Prüfung auf Linux (Phase 11, Issue #202, Etappe 11a „Prüfen und benachrichtigen“ umgesetzt):** Gleiche Einstellung „Nach Updates suchen“ (aus, im Abschnitt „Updates“ des Tabs „Allgemein“) und gleiche Anfrage an `api.github.com`. Die Anfrage stellt nur das kurzlebige Hilfsprogramm `gesto-update` (libcurl); der Agent startet es bei Bedarf und beendet es, sobald nichts mehr läuft, und reicht den Status über einen privaten Unix-Socket (`$XDG_RUNTIME_DIR/gesto-update.sock`, 0600) an das Einstellungsfenster weiter. Der Daemon `gesto` gibt nur die Einstellung weiter und enthält keinen Netzwerkcode (ein Test belegt das). Ein neues Release erscheint als Eintrag oben im Tray-Menü und im Abschnitt „Updates“; für das `.deb` mit dem Befehl `sudo apt install ./gesto_X.Y.Z_amd64.deb` und einem Link zur Release-Seite. Gesto installiert in 11a nichts selbst. Etappe 11b „Selbst installieren“ (Archiv im Home-Ordner, eigener Signaturschlüssel, Neustart) ist umgesetzt, aber noch nicht freigegeben: die Oberfläche (Knöpfe, Fortschritt, Bestätigungsdialog) braucht die Freigabe, und der Signaturschlüssel (#210) wird vom Nutzer erzeugt. Ohne Schlüssel im Repo entsteht kein Linux-Archiv auf der Release-Seite. Die Prüfung ist nur in der Home-Ordner-Installation aktiv, das `.deb` bekommt weiterhin nur den Hinweis.
- **Globale Kernaktionen (entschieden, Issue #7):** Zurück ⌘[, Vorwärts ⌘], Rückgängig ⌘Z, Wiederholen ⌘⇧Z, Tab schließen ⌘W (←→), Tab wieder öffnen ⇧⌘T (→←, Rückgängig zu ←→), App ausblenden ⌘H (ohne Standardgeste), Einstellungen ⌘,. Fenster schließen (⌘W) bleibt als Aktion bestehen, hat aber keine Standardgeste mehr (entschieden 2026-11-27); gespeicherte Einstellungen bleiben lesbar, eigene Belegungen von ↓→ bleiben unverändert. Wer „Fenster schließen“ abgeschaltet hatte, bekommt „Tab schließen“ einmalig ebenfalls abgeschaltet (Marker `closeTabSwitchMigrated`, danach unabhängig). VS-Code- und Brave-Profil haben keinen eigenen Eintrag für ←→ mehr, damit der Schalter „Tab schließen“ dort wirkt. Kein zusätzlicher Schutz gegen versehentliches ←→ (Rückstrich ab etwa 20–40 px, abgebrochenes ←→↑/←→↓): bewusst so entschieden, Rückgängig über →←. Neuladen ist app-spezifisch und kommt über Profile. „App beenden“ (⌘Q) ist entschieden (Issue #77, siehe unten). Auf deutscher Tastatur erwarten Finder und Safari für „Zurück“ ⌘Ö statt ⌘[ und für „Vorwärts“ ⌘Ä statt ⌘]; Gesto probiert „[“, dann „ö“ bzw. „]“, dann „ä“. Ein einzelnes → löst seitdem Vorwärts aus, auch ein abgebrochenes →↓ oder →↑ mit zu kurzem zweitem Strich. ⌘W (Tab schließen) verlässt sich vorerst auf die Rückfrage der Ziel-App (z. B. Speichern-Dialog). Jede Aktion ist im Tab „Gesten“ der Einstellungen einzeln abschaltbar, Standard an (Issue #53).
- **App-Profile (entschieden, Issues #11, #12):** Ein Profil ergänzt oder überschreibt einzelne globale Gesten. Einträge nennen entweder einen bekannten Aktionsnamen oder ein eigenes Kürzel mit Titel (mit ⌘ oder ⌃, nur einfache Tasten und die Sondertasten aus #76). Profile liegen als JSON im App-Bundle. Zuordnung über die Bundle-ID der aktiven App. Mitgelieferte Profile sind in den Einstellungen änderbar (#74).
- **Mitgelieferte Profile ändern (entschieden, Issue #74):** Jede Geste von VS Code und Finder lässt sich ändern, entfernen, ergänzen und neu zeichnen wie in der Liste „Global“; Schalter „Profil aktiv“ (aus: in der App nur globale Gesten); „Auf Werkseinstellung zurücksetzen“ mit Rückfrage, schaltet wieder ein; Name fest; gespeichert werden nur Änderungen, Kürzel des Profils über ihren Titel; Updates: angefasste Gesten behält der Nutzer, neue Gesten erscheinen, geänderte Tasten eines Titels gelten auch für verschobene Gesten.
- **VS-Code-Profil (entschieden, Issues #13–#15):** ↓↑ Fenster neu laden (⌃⌥⌘R), →↓ Im Terminal ausführen (⌃⌥⌘T, ohne Rückfrage: bewusste Ausnahme, der Nutzer markiert den Text selbst; greift nur bei markiertem Text im Editor), →↑ Workspace duplizieren (⌃⌥⌘D), ←↓ Neue Datei (⌃⌥⌘N, Dateityp über `languageId`), ← Zurück (⌃-, überschreibt die globale Geste ⌘[, weil das in VS Code „Zeile ausrücken“ ist), → Vorwärts (⌃⇧-, überschreibt die globale Geste ⌘], weil das in VS Code „Zeile einrücken“ ist). Befehle ohne Standardkürzel bekommen dokumentierte Einträge für VS Codes keybindings.json, keine Befehlsketten. Titel im Profil auf Englisch.
- **Finder-Profil (entschieden, Issues #16–#20):** ↓↑ Informationen (⌘I), ←↓ Kopieren (⌘C), →↓ Objekt hierher bewegen (⌥⌘V). Vorheriger Ordner braucht keinen Profileintrag: Die globale Geste ← (⌘[, auf deutscher Tastatur ⌘Ö) ist im Finder „Zurück“. Nächster Ordner ebenso: globale Geste → (⌘], auf deutscher Tastatur ⌘Ä). ⌘I ohne Prüfung der Auswahl; ohne Auswahl zeigt der Finder die Informationen des aktuellen Ordners (Abweichung vom Issue-Kriterium „ohne Auswahl passiert nichts“). Ausschneiden in zwei Gesten statt einer Befehlskette: erst Kopieren, dann im Zielordner „Objekt hierher bewegen“. Gesto speichert keinen Zustand; schlägt das Einfügen fehl, bleibt die Quelle erhalten, nichts wird gelöscht. Gesto fragt hier nicht selbst nach: Der Finder fragt bei Namenskonflikten vor dem Ersetzen, ⌘Z macht das Verschieben rückgängig, und Gesto hält keinen Zustand. Titel im Profil auf Englisch.
- **App-Menü (entschieden, Issues #23–#25):** Öffnen mit ↓ (abschaltbar). Das Menü startet bis zu 8 Apps per Klick auf ein Icon im Kreis, die Apps werden im Tab „App-Menü“ der Einstellungen gewählt. Das ursprünglich geplante Aktionsmenü (Kürzel, Untermenüs, `menu.json`) wurde durch den App-Starter ersetzt.
- **Systemfunktionen (entschieden, Issue #25):** Lautstärke lauter/leiser/stumm, Helligkeit heller/dunkler und Mission Control sind globale Aktionen ohne Standardgeste. Lautstärke und Helligkeit über simulierte Medientasten (Helligkeit nur eingebautes Display und Apple-Displays), Mission Control durch Öffnen der App. Mit Issue #72 in die einheitliche globale Gestenliste integriert.
- **Aktion je Geste wählen (entschieden, Issue #72):** Jede globale Geste in den Einstellungen (Tab „Gesten“) hat ein Aktions-Menü, über das ihr eine integrierte Aktion, das App-Menü, eine Systemfunktion oder ein eigenes Tastenkürzel zugewiesen werden kann. Mehrere Gesten können dieselbe Aktion auslösen; wählt der Nutzer eine bereits belegte Aktion, fragt ein Dialog nach („Zusätzlich belegen“ vs. „Abbrechen“). Standardgesten können entfernt („Entfernen“), wiederhergestellt („Wiederherstellen“) oder auf die Standardaktion zurückgesetzt werden. Ein Button „Alle Gesten auf Standard zurücksetzen…“ setzt mit Bestätigungsdialog alle globalen Gesten auf den Auslieferungszustand zurück. Der separate Abschnitt „Systemfunktionen“ (#25) entfällt; beim Update vorhandene Systemfunktions-Gesten werden automatisch in globale Belegungs-Overrides überführt. Eigene Kürzel erscheinen im Menü, sobald sie angelegt wurden (#75).
- **Eigene Tastenkürzel über Tastendruck (entschieden, Issue #75):** Kürzel werden durch Drücken der Tasten angelegt, wie in den macOS-Tastatureinstellungen, und über das aktive Tastaturlayout gelesen. Angelegt werden sie beim Anlegen oder Ändern einer Geste; der Abschnitt „Eigene Tastenkürzel“ im Tab „Gesten“ dient nur dem Umbenennen, neu Aufnehmen und Löschen und erscheint nur mit Kürzeln. Kürzel ohne Geste bleiben erhalten. Name frei wählbar, höchstens 40 Zeichen, erscheint in der Hilfeleiste. Abgelehnt werden Kombinationen ohne ⌘ oder ⌃, nicht unterstützte Tasten und die festen macOS-Systemkürzel. Doppelte Tasten und Namen sind erlaubt. Beim Löschen eines belegten Kürzels gibt es eine Rückfrage mit Anzahl der Gesten; danach werden alle Belegungen entfernt. Gespeichert wird ohne Datei.
- **Sondertasten (entschieden, Issue #76):** Kürzel dürfen Pfeiltasten, Tab, Leertaste, Esc, Bild auf/ab, Pos1 und Ende enthalten (kein Return). Pfeile, Esc, Bild auf/ab, Pos1 und Ende brauchen kein ⌘ oder ⌃; Tab und Leertaste brauchen ⌘ oder ⌃, weil sie Text schreiben. Gesendet werden sie über feste Tastencodes, unabhängig vom Layout. Einfaches Esc bricht die Aufnahme ab, Esc mit Modifier ist aufnehmbar. ⌘Tab und ⌘Leertaste werden angenommen, macOS fängt sie aber meist vor Gesto ab. Spotlight und App wechseln folgen als eigene Aktionen in einem eigenen Issue.
- **App beenden mit Bestätigung (entschieden, Issue #77):** „App beenden“ (⌘Q) ist eine eingebaute Aktion, global standardmäßig auf ↑↓↑←. Danach erscheint im Gesten-HUD am unteren Bildschirmrand „Zum Beenden bestätigen: ↑↓↑→“, ohne Zeitlimit und ohne Timer. Erst diese Geste sendet ⌘Q. Jeder andere erkannte Strich bricht ab und führt nichts aus, auch nicht sein eigener Befehl. Ein einfacher Rechtsklick (das Kontextmenü öffnet sich trotzdem), ein verworfener Strich, ein App-Wechsel oder ein angehaltenes Gesten-Erkennen brechen ebenfalls ab. Im Tab „Gesten“ steht unter „App beenden“ die Zeile „Bestätigungsgeste“ mit Schalter und „Neu aufnehmen“. Die Bestätigungsgeste darf nicht gleich einer globalen Beenden-Geste sein. Eigene Kürzel mit ⌘Q bleiben gesperrt.
- **Geste per Aufnehmen neu zeichnen (entschieden, Issue #71):** Jede aufnehmbare Zeile in der globalen Gestenliste (Standard, geändert, hinzugefügt) bietet „Aufnehmen“. Neu-Zeichnen verschiebt die Aktion atomar von der bisherigen auf die neu gezeichnete Geste. Bereits belegte Gesten werden abgelehnt (auch bei gleicher Aktion, um Zeilen nicht versehentlich zu verschmelzen). Keine Rückfrage bei Mehrfachbelegung, da sich die Gesamtzahl der Gesten für die Aktion nicht ändert. Entfernte Zeilen und Zeilen mit fehlendem Kürzel können nicht direkt neu gezeichnet werden (erst wiederherstellen). Escape bricht die Aufnahme ab. Wirkt sofort und bleibt nach Neustart erhalten.
- **KI-App-Profile (entschieden, Issues #32–#35):** KI-Apps kommen in die erste Version, weil sie nur ein App-Profil sind. Zunächst nur Claude Desktop (Bundle-ID `com.anthropic.claudefordesktop`). Das Profil ist lokal: Es wird nicht mitgeliefert (keine Datei in `Profiles/`), der Nutzer legt es im Tab „Apps“ mit eigenen Kürzeln an. Gesten: →↑ „New Chat“ (⌘N), →↓ „New Code Session“ (⌘N; Claude Desktop legt im Code-Modus eine neue Sitzung an, im Chat-Modus eine neue Unterhaltung). Neues Projekt und Gesprächsmodus entfallen vorerst, weil Claude Desktop dafür kein Kürzel hat; keine Befehlsketten. Weitere KI-Apps (z. B. Gemini) in eigenen Issues. Anleitung für neue KI-App-Profile: `dev-docs/ki-app-profile.md` (Issue #62).
- **Tastaturlayouts (entschieden, Issue #43):** Unterstützt und mit Tests abgedeckt sind US und Deutsch. Die Zeichen der Kürzel stehen fest im Code; Gesto liest keine Menüs der Ziel-App aus. Auf deutscher Tastatur erwarten Finder und Safari Zurück ⌘Ö, Vorwärts ⌘Ä und Hilfe ⇧⌘? (Taste ß), ausgelesen über `AXMenuItemCmdChar`; alle anderen Kernaktionen (⌘Z, ⇧⌘Z, ⌘W, ⌘, usw.) liegen auf der Taste mit demselben Zeichen. Das Layout wird bei jeder Geste neu gelesen, ein Wechsel wirkt ohne Neustart. Kann ein Layout keines der Zeichen tippen (z. B. Zurück und Vorwärts auf Französisch), sendet Gesto die Taste an der US-Position. Weitere Layouts nur in eigenen Issues.
- **Einführungs-Tutorial (entschieden, Issues #96–#103):** Startet beim ersten Start mit Accessibility-Berechtigung oder sofort, wenn sie in der laufenden Sitzung erteilt wird, und danach nie wieder, auch nicht nach Updates (lokales Flag `tutorialFinished` in UserDefaults). Abschließen, „Überspringen“ und Schließen des Fensters beenden es. Schritte: Grundgesten (beliebige Geste, → ← ↑ ↓, Zurück und Rückgängig mit den aktuellen Gesten des Nutzers; abgeschaltete oder entfernte Aktionen entfallen), App-Menü (3×3-Raster wie das echte Menü; Feld anklicken wählt eine App, × leert es; gespeichert wie im Tab „App-Menü“; „Weiter“ auch ohne App) und Einstellungen (je eine Zeile zu den Tabs Gesten, App-Menü und Allgemein; „Einstellungen öffnen“ öffnet nur das Fenster im Tab „Gesten“). Solange das Tutorial-Fenster aktiv ist, zählt jede Geste, auch außerhalb des Fensters, und löst keine Aktion aus. Fehlversuche zeigen einen Hinweis und brechen den Schritt nicht ab. Im Tab „Allgemein“ startet „Tutorial erneut starten“ es jederzeit bei Schritt 1; das Einmal-Flag bleibt unverändert.
- **Gesperrte Apps und Websites (entschieden und umgesetzt, Issues #106–#115):** In gesperrten Apps und auf gesperrten Websites erkennt Gesto keine Gesten; der gewählte Auslöser geht direkt an die App oder Seite. Apps und Websites stehen im Tab „Gesperrt“ in zwei Listen im Stil der Systemeinstellungen: Jeder Eintrag hat einen Schalter (aus = pausiert, der Eintrag bleibt in der Liste), unter der Liste stehen + und −, und − entfernt die markierte Zeile. Das + bei Apps öffnet den Auswahldialog; Gesto selbst lässt sich nicht sperren. Das + bei Websites öffnet ein Menü mit „Website eingeben …“ (Fenster mit Textfeld) und „Aktuelle Seite“. Die Eingabe erkennt Domain und Link am Pfad: Eine Domain (`example.com`, auch eine Adresse ohne Pfad) sperrt die Website mit allen Subdomains. Ein Link mit Pfad (`youtube.com/watch`) sperrt genau diesen Host (ohne Subdomains) und die Seiten unter diesem Pfad auf Segmentgrenzen (`/watch/x`, nicht `/watchlist`); Schema, Port, `www.`, Query und Fragment zählen nicht, Groß- und Kleinschreibung im Pfad schon. Erkannt werden Safari, Chrome und Brave über die Bedienungshilfen. Der Pfad wird nur gelesen, solange ein aktiver Link existiert; gespeichert wird nur, was der Nutzer einträgt (bei „Aktuelle Seite“ nur die Domain), nie eine besuchte Seite. Ist die Seite nicht lesbar, bleiben Gesten erlaubt (fail-open). „Aktuelle Seite“ liest die zuletzt aktive Nicht-Gesto-App; zusätzlich gibt es den Statusmenü-Eintrag „Gesten auf dieser Seite deaktivieren“ mit HUD-Rückmeldung. In gesperrten Apps erscheint die Hilfeleiste nicht. Änderungen wirken beim nächsten Rechts-Druck, ohne Neustart. Ergebnis des Manuelltests (#114): Die Latenz liegt in Safari und Brave unter den Grenzen (Median höchstens 10 ms, Maximum höchstens 60 ms); Safari lieferte aber nur in 14 von 17 Lesevorgängen eine Adresse, Chrome wurde nicht gemessen.
- **Liquid Glass (entschieden, Issues #38, #39):** Kommt für Hilfeleiste und App-Menü, standardmäßig an, abschaltbar im Tab „Allgemein“; vor macOS 26 ausgegraut mit Hinweis.

## Phase 19: App-Funktionsmenü (#318, Release 1.3.0)

- **Geste:** ↓→↓ öffnet ein Textmenü am Mauszeiger mit den Funktionen der vordersten App. Standard auf macOS und Linux, abschaltbar im Tab „Gesten“ wie jede Aktion. Nutzer- und Profilbelegungen auf ↓→↓ haben Vorrang.
- **Profilformat:** optionaler Abschnitt `menu` (Titel, optionales SF-Symbol als `icon`, Tastenkürzel), höchstens 20 Einträge. `formatVersion` bleibt 1; ältere Versionen ignorieren `menu`.
- **Fallback (#324):** Fehlt `menu`, zeigt das Menü die eigenen Tastenkürzel-Bindings des Profils, ohne Symbole. `"menu": []` schaltet das Menü bewusst ab, ohne Ersatz.
- **Icons:** macOS zeigt SF Symbols. Linux bildet die Namen auf GTK-Symbolic-Icons ab; nicht zugeordnete Namen zeigen kein Symbol.
- **Nur Tastenkürzel:** Das Menü sendet Kürzel an die vorderste App. Es drückt keine Menüleisteneinträge über die Bedienungshilfen.
- **Mitgeliefert:** Mail, Finder, VS Code, Brave, Safari, Chrome und Firefox (macOS), VS Code, Brave, Chromium, Chrome, Firefox und Nautilus (Linux). Chrome und Firefox haben das Menü von Brave (macOS) bzw. Chromium (Linux) mit den Tasten des jeweiligen Browsers (1.7.0).
- **Browser-Gruppe (1.7.0):** Im Tab Apps stehen Browser in einer eingeklappten Gruppe „Browser“ (macOS und Linux). Auf dem Mac erscheinen mitgelieferte Profile nur, wenn die App installiert ist oder das Profil geändert wurde. Eigene Profile lassen sich mit „Als Browser behandeln“ markieren; sie wirken dann über die Browser-Vorlage, eigene Gesten haben Vorrang.
- **Statistik:** macOS zählt nur das Öffnen des Menüs, nie den gewählten Eintrag. Linux hat keine Statistik.
- **Hilfeleiste:** ↓→↓ erscheint nur, wenn für die App ein Menü entsteht.
- **Wrapped:** ↓→↓ wird nie als Tipp vorgeschlagen.

## Phase 20: Wayland mit GNOME 46 und Website-Sperre unter Linux (#330, Release 1.4.0)

- **Unterstützt:** Wayland-Sitzungen mit GNOME Shell 46. Getestet nur auf Zorin OS 18 (GNOME 46.0) mit Brave; Ubuntu 24.04 ist nicht getestet. Ältere GNOME-Versionen und andere Wayland-Desktops bekommen einen Hinweis und bleiben bei Rechtsklick ziehen ohne Profile und Overlay. X11 bleibt unverändert.
- **Erweiterung:** Die mitgelieferte GNOME-Shell-Erweiterung (`gesto@paulp143.github.io`) meldet das aktive Fenster, zeichnet Linie, HUD und Hilfeleiste, zeigt Funktions- und Such-Menü und meldet Auslöser-Tasten und markierten Text (nur PRIMARY). Sie ist dünn: Regeln, Prüfungen und Texte bleiben in Swift im Daemon. Verbindung über `$XDG_RUNTIME_DIR/gesto-shell.sock` (siehe `dev-docs/public-interface.md` § 4).
- **Einschalten:** Einstellungen › Allgemein › GNOME-Erweiterung › „GNOME-Erweiterung verwenden“ kopiert die Erweiterung in den Home-Ordner und trägt nur die eigene Kennung ein; danach einmal ab- und anmelden. Ohne Erweiterung gelten unter Wayland nur Maustasten ohne Zusatztasten, in allen Apps gleich.
- **Auslöser:** Mit Erweiterung gehen unter Wayland auch Zusatztaste + Maustaste, eine einzelne Taste und Zusatztasten allein. **Super gibt es nicht** (GNOME beansprucht die Taste, das Loslassen ist nicht zuverlässig). Grenzen: eine einzelne Zusatztaste kostet ihre anderen Verwendungen, solange sie gehalten wird (Warnung in den Einstellungen); bei Taste und reinen Zusatztasten erreichen andere Tasten und Klicks die App nicht, bis die Taste losgelassen ist; bei Zusatztaste + Maustaste erst nach dem Loslassen der Zusatztaste; Apps, die Kürzel selbst abfangen (virtuelle Maschinen, Remote-Desktop), reichen eine einzelne Taste nicht durch.
- **Such-Menü:** Der markierte Text geht unter Wayland bei jedem Eintrag, auch bei Websuchen, kurz an den Daemon, der ihn prüft (`SearchMenuSession`); gespeichert, protokolliert oder gezählt wird er nie.
- **Website-Sperre (Linux):** Neuer Tab „Websites“ (Domain mit allen Subdomains oder Link mit den Seiten darunter, einzeln abschaltbar), Standard aus (`linuxSiteBlockingEnabled`). Gesten, Maustasten- und Tastenauslöser, sind auf gesperrten Seiten aus; der Auslöser geht an die Seite. Unter X11 und unter GNOME-Wayland. Die Seite liest der Agent über AT-SPI: nur Host und Pfad, nur mit Chromium-Browser vorn (Brave, Chrome, Chromium, Edge, Vivaldi, Opera; getestet nur Brave, die anderen „nicht getestet“). Unbekannt gilt als erlaubt. Die Bedienungshilfen des Desktops schaltet Gesto nur nach Bestätigung ein, merkt es sich in `~/.config/gesto/accessibility-enabled-by-gesto` und setzt sie nur dann zurück. Nach dem Einschalten ist ein Neustart des Browsers nötig.
- **Deinstallation:** Website-Sperre und GNOME-Erweiterung vorher in den Einstellungen ausschalten; `apt remove` setzt weder die Bedienungshilfen zurück noch löscht es die Kopie der Erweiterung im Home-Ordner.
- **Tests:** `scripts/ci/test-linux.sh gnome` (gjs), `GestoLinux/GnomeExtension/tests/headless/run.sh` (unsichtbare Shell mit Testbed, Agent und Brave, nur auf einem Linux-Rechner).

## Phase 21: Gesten und App-Profile in den Linux-Einstellungen, Pfeil und Leuchten (#341, Release 1.5.0)

- **Tabs (#342):** Allgemein, Darstellung, Gesten, Apps, Such-Menü, Gesperrt, Über Gesto, wie auf macOS. App-Menü und Berechtigungen gibt es unter Linux nicht.
- **Geste zeichnen (#343):** Im Gestendialog zeichnet jede Maustaste, mit demselben Erkenner wie im Betrieb. Solange ein Dialog der Einstellungen vorn ist, gibt der Daemon den Auslöser frei.
- **Geste hinzufügen (#344) und Tastenkombination (#345):** Global und in jedem Profil. Eine im selben Bereich belegte Geste wird nicht überschrieben. Entfernte Standardgesten bleiben in der Liste. Gespeichert wird die Position der gedrückten Taste; Buchstaben, Tab, Leertaste und Rücktaste brauchen Strg; Super, AltGr, F-Tasten, Entf, Return und Ziffernblock werden abgelehnt. Kombinationen, die der Desktop selbst nutzt, kommen nicht an.
- **App-Profile (#346–#348):** Bearbeiten, zurücksetzen, löschen; gelöschte mitgelieferte Profile bleiben weg (`deleted`). Neue Profile aus den installierten Programmen, unter X11 auch aus den offenen Fenstern (nur `WM_CLASS`). Eine aus dem Programmeintrag abgeleitete Kennung ist als solche markiert und änderbar.
- **Pfeil und Leuchten (#350):** Wie auf macOS, unter X11 und in der GNOME-Erweiterung. Neue Nachricht `trail-effects`. Pfeil standardmäßig an, Leuchten aus.
- **Messung (23.12.2026):** ThinkPad T460s (alte Hardware, kein stärkeres Linux-Gerät zum Vergleich), automatisch bewegte Maus auf gleicher Bahn, je 3 × 20 s. Werte in Prozentpunkten eines Kerns gegenüber „ohne Effekte“:

  | Sitzung | Pfeil | Pfeil und Leuchten | Schwelle |
  |---|---|---|---|
  | Wayland, `gnome-shell` | +1,4 | +27,2 | +3 / +8 |
  | X11, Xorg und `gnome-shell` | +5,8 | +15,7 | +3 / +8 |
  | X11, `gesto-agent` | +1,5 | +3,4 | +1 / +3 |

  Latenz p99 überall unter 1 ms. Ohne Effekte braucht `gnome-shell` unter Wayland beim Zeichnen schon rund 80 % eines Kerns. **Entscheidung:** Beide Effekte werden ausgeliefert, obwohl sie Schwellen überschreiten; das Leuchten bleibt aus, und die Release Notes nennen seine Kosten.
- **Nicht geprüft:** Snap-Programme, zweiter Monitor, Neustart nach dem Löschen eines Profils unter Wayland, Update von 1.4.0 bei laufender Erweiterung.

## Phase 22: Zweiter Auslöser unter macOS (#374, Release 1.8.0)

- **Zweiter Auslöser (#376, #377):** Optional, standardmäßig aus, in Allgemein › Gesten. Beide Auslöser sind gleichzeitig aktiv, gelten mit jedem Gerät und lösen dieselben Gesten aus. Derselbe Auslöser lässt sich nicht zweimal wählen; Überschneidungen zeigen nur eine Warnung.
- **Vorgabe „⌃⌥ halten“ (#375):** Für das Trackpad: Tasten halten, einen Finger bewegen, loslassen. Nur in der Auswahl auf dem Mac.
- **Immer nur ein Strich:** Ein Auslöser-Klick ersetzt einen laufenden Tasten-Strich, jeder andere Klick bricht ihn ab. Tasten und Zusatztasten ändern nichts an einem laufenden Maus-Strich.
- **Behoben:** Eine andere Taste (z. B. ⌃⌥←) bricht einen Zusatztasten-Strich jetzt auch auf dem Mac ab.
- **Hinweise (#378):** Einführung und Aufnahme nennen den zweiten Auslöser nur, wenn er an ist.
- **Nicht enthalten:** Geräte-Erkennung, eigene Belegungen pro Auslöser, mehr als zwei Auslöser, Linux.
