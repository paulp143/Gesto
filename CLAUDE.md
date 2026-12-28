# CLAUDE.md – Gesto

Systemweite Mausgesten-App für macOS und Linux (X11, ab 1.4.0 auch Wayland mit GNOME 46). Eine Geste mit der Maus zeichnen, in jeder App eine Aktion auslösen, ohne Tastatur.

**Status:** Veröffentlicht. Aktuelles Release ist `v1.8.0` (28.12.2026) für macOS und Linux (X11 und Wayland mit GNOME 46). Nicht notarisiert (kein bezahlter Apple-Developer-Account). Die Gestenerkennung im Kern, die Oberflächen und die Veröffentlichung sind umgesetzt; der Umfang steht in `gesto_features.md`.

Vollständiger Umfang und Reihenfolge stehen in [gesto_features.md](gesto_features.md). Diese Datei ist die Quelle für Gesten, Profile und offene Entscheidungen.

## Priorität

1. **Performance vor Features.** Die App muss mit sehr wenig RAM und CPU auskommen. Der Hintergrundprozess darf bei Mausbewegungen und Klicks keine spürbare Verzögerung verursachen.
2. Bei jeder Entscheidung zuerst prüfen, ob sie Performance kostet. Keine aufwendigen Animationen, keine unnötigen Timer, keine Polling-Schleifen, wenn Events reichen.

## Repo-Struktur

```
GestoCore/     Swift-Package: Gestenerkennung, Profile, Aktionsmodell (plattformunabhängig)
GestoMac/      macOS-App: Event-Tap, Tastenkürzel, Berechtigungen, Oberfläche
  project.yml  XcodeGen-Spezifikation (Quelle der Wahrheit für das Xcode-Projekt)
  Gesto.xcodeproj/  generiert aus project.yml
GestoLinux/    Linux-Schicht (X11, amd64): Daemon (evdev/uinput), Profile, GTK-4-Agent und Einstellungen
  Desktop/     Separates Swift-Package für GTK-4-Prozesse (gesto-agent, gesto-settings)
  GnomeExtension/  GNOME-Shell-Erweiterung für Wayland mit GNOME 46 (JavaScript): zeichnet, meldet Fenster, Tasten und Auswahl über den Shell-Socket an den Daemon; Logik in lib/logic, Tests mit gjs in tests/, Test der unsichtbaren Shell in tests/headless/run.sh
  Sources/GestoTestbed/  Testprogramm (nie ausgeliefert): der echte Daemon-Code mit gescripteten Eingaben, für tests/headless/run.sh
.vscode/       Tasks für Build und Tests
scripts/          Build-, Test-, Release- und CI-Skripte (scripts/ci/test-linux.sh, scripts/release/, scripts/tests/)
dev-docs/         Interne Doku: Release-Ablauf (releasing.md), Smoke-Test, Coverage
docs/             Website (statisches HTML, englisch, GitHub Pages ist an: https://paulp143.github.io/Gesto/)
gesto_features.md  Produktumfang, Gesten-Liste, Reihenfolge
INSTALLING.md      Installation und Update unter Linux (englisch)
ReleaseNotes.md    Neuerungen je Version (deutsch, Nutzertext), wird in App, Archiv und .deb gebündelt
ReleaseNotes.en.md Dieselben Neuerungen auf Englisch (#266), gleiche Versionen, Gruppen und Anzahl Punkte, ebenfalls gebündelt
```

`Profiles/` enthält die macOS-App-Profile als JSON (werden ins App-Bundle kopiert); Linux-Profile liegen in `GestoLinux/Resources/profiles/` (Zuordnung über `WM_CLASS`). Testfixtures (aufgezeichnete Mausbahnen, Profil-Dateien) liegen in `GestoCore/Tests/`.

## Architekturregeln

- **`GestoCore` darf keine Apple-UI-Frameworks importieren** (kein AppKit, kein SwiftUI, kein UIKit). Der Kern muss mit `swift test` auf der Kommandozeile laufen.
- **Plattformschnittstellen hinter Protokollen** (Event-Quelle, Aktionsausführung, Berechtigungen). `GestoMac` (macOS) und `GestoLinux` (Linux X11) implementieren sie. Eine spätere Windows-Version tauscht nur diese Schicht aus.
- **Profile sind reine Daten.** Eine JSON-Datei pro App mit Bundle-ID und Zuordnung Geste → Aktion. Neue Apps brauchen keine Code-Änderung.
- **Aktionen bevorzugt über Tastenkürzel** an die aktive App senden. Eigener Code nur, wenn ein Kürzel nicht reicht.
- **Gestenerkennung ist mit aufgezeichneten Mausbahnen testbar.** Neue Erkennungslogik bekommt Tests mit solchen Fixtures.
- **Öffentliche Schnittstelle stabil ab 1.0** (`dev-docs/public-interface.md`): Fixtures in `GestoCore/Tests/GestoCoreTests/CompatibilityFixtures/` nie ändern, nur ergänzen; Snapshots (`default-bindings.snapshot`, `linux-global-defaults.snapshot`, `profiles/expected.snapshot`) und goldene Tabellen (`WireContractTests`) nur bewusst ändern, mit SemVer-Einstufung im PR.
- **Keine komplexen Befehlsketten** in der ersten Version. Keine Aktionen, die Dateien löschen oder Daten ändern, ohne Bestätigung.

## Swift und Code-Stil

- Swift 6, `SWIFT_STRICT_CONCURRENCY: complete`. Keine Warnungen stehen lassen; Concurrency-Fehler werden sauber gelöst, nicht mit `@unchecked Sendable` oder `nonisolated(unsafe)` umgangen, ohne dass ein Grund dokumentiert ist.
- Tests mit dem Swift-Testing-Framework (`import Testing`, `@Suite`, `@Test`, `#expect`), wie in `GestoCoreTests.swift`.
- Einrückung: 4 Leerzeichen (siehe `.vscode/settings.json`).
- **Alle Quelldateien, Tests, Skripte, Konfigurationsdateien (z. B. Workflows, JSON-Profile und -Fixtures) sowie alle Kommentare, Docstrings und Bezeichner sind auf Englisch.**
- **Ausnahme: `ReleaseNotes.md` und `ReleaseNotes.en.md`** sind Nutzertext: die erste deutsch, die zweite derselbe Text auf Englisch (#266). Die Gruppenüberschriften `Neu`/`Verbessert`/`Behoben` bzw. `New`/`Improved`/`Fixed` und die Titel `# Neuerungen in Gesto` bzw. `# What's New in Gesto` sind Teil des Formats und dürfen auch in Fixtures stehen.
- **UI-Texte sind zweisprachig (Phase 16):** jeder nutzersichtbare Text als `Localization.text(de:en:)`, gemeinsame Texte in GestoCore (`ActionTitles`, `ReleaseNotesTexts`). Englisch nach dem Glossar in `dev-docs/localization.md`. Wrapped bleibt englisch. Neue Quellordner mit UI-Text kommen in `scripts/tests/ui-strings-files.txt`, neue Programme mit Texten in `scripts/tests/language-entry-points.txt`.
- Interne Doku wie diese `CLAUDE.md`, `gesto_features.md` und `dev-docs/` bleibt auf Deutsch. Die öffentliche Nutzer-Doku `README.md`, `INSTALLING.md` und `docs/` ist englisch.
- Keine Abkürzungen durch Unterdrücken: keine Tests überspringen, keine Warnungen oder Fehler per Compiler-Direktive ausblenden. Ursachen beheben.
- Bestehende Kommentare, Docstrings und Tests nicht ohne Grund löschen oder kürzen.

## Befehle

Core (ohne Xcode):

```bash
cd GestoCore
swift build
swift test
```

Xcode-Projekt neu erzeugen (nach Änderungen an `GestoMac/project.yml` oder bei neuen Dateien im Target):

```bash
cd GestoMac
xcodegen generate
```

macOS-App bauen ohne Signierung:

```bash
cd GestoMac
xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

Signierung und Debugging laufen über Xcode. Die Build- und Test-Befehle oben sind auch als VS-Code-Tasks hinterlegt.

Linux (Build und Tests im Ubuntu-22.04-Container mit GTK 4.6 und xcb):

```bash
scripts/ci/test-linux.sh
```

Nur die Tests der GNOME-Erweiterung (gjs im Container) bzw. alles:

```bash
scripts/ci/test-linux.sh gnome
scripts/ci/test-linux.sh all
```

Die unsichtbare GNOME-Shell (Wayland, mit echtem Brave, Daemon-Testbed und Agent) läuft nur auf einem Linux-Rechner mit GNOME 46, nicht im Container: `GestoLinux/GnomeExtension/tests/headless/run.sh` (Umgebungsvariablen und Ablauf stehen im Kopf der Datei).

## Verifikation

- Ergebnisse erst melden, wenn `swift build` und `swift test` (bzw. der `xcodebuild`-Lauf) im Terminal grün durchgelaufen sind. Fehlschläge mit Ausgabe nennen.
- Wenn etwas nicht gebaut oder ausgeführt werden kann, das klar sagen und nur die Teile als geprüft melden, die gelesen oder getestet wurden.
- Die App braucht **Accessibility-Berechtigung** (Event-Tap, Tastatureingaben an andere Apps). Änderungen an Event-Tap oder Berechtigungslogik immer auf einem echten Mac testen, nicht nur per Unit-Test.

## Datenschutz

- Gesto erhebt und überträgt **keine Daten**. Gestendaten bleiben auf dem Gerät. Keine Netzwerkzugriffe, keine Telemetrie, keine Analytics-Bibliotheken ohne ausdrückliche Freigabe.
- **Einzige Ausnahme: die optionale Update-Prüfung und -Installation (#132/#133, #190).** Standardmäßig aus. Eingeschaltet sendet Gesto beim Start und auf Knopfdruck eine HTTPS-Anfrage an `api.github.com`, ohne Cookies, Cache, Konto- oder Gerätekennung und ohne Weiterleitungen zu folgen; gesendet werden nur die üblichen HTTP-Kopfzeilen und `User-Agent: Gesto/<Version>`. Nur wenn der Nutzer „Jetzt installieren“ drückt, lädt Gesto das ZIP des Releases über `api.github.com/repos/paulp143/Gesto/releases/assets/<id>` und folgt dabei genau einer HTTPS-Weiterleitung auf `release-assets.githubusercontent.com` oder `objects.githubusercontent.com` (nur diese beiden Hosts, Port 443, ohne Zugangsdaten), mit denselben Kopfzeilen. Die Datei bleibt lokal und wird nach Erfolg, Fehler oder Abbruch gelöscht. Es wird nichts automatisch geladen. Mit ausgeschalteter Einstellung findet kein Netzwerkzugriff statt, und eine laufende Anfrage oder ein laufender Download wird beim Ausschalten abgebrochen; Tests belegen das.
- **Linux (#202, #207, #208, #211).** Dieselben Regeln gelten für den Helfer `gesto-update`, der als einziges Programm libcurl einbindet. Der Daemon `gesto` enthält keinen Netzwerkcode. Eine Installation im Home-Ordner lädt das Linux-Archiv nur nach „Jetzt installieren“ über dieselben Hosts und prüft es mit `gpgv` gegen den Schlüssel der laufenden Installation; die Datei bleibt lokal. Die `.deb`-Installation bekommt nur den Hinweis mit dem `apt`-Befehl und keine eigene Installation. Ohne Einschalten gibt es auch unter Linux keinen Netzwerkzugriff.
- **Start ohne Terminal unter Linux (#252).** Der Menüeintrag „Gesto“ startet nur den Daemon. Die Statuszeile in den Einstellungen liest `/proc/locks` und öffnet die Sperrdatei nie zum Sperren; gestartet wird `gesto` nur auf Knopfdruck. Kein Netzwerkzugriff, kein Polling. Spracheinstellung (Phase 16): Nur auf Knopfdruck „Jetzt neu starten“ beendet das Einstellungsfenster den Daemon per SIGTERM, nachdem es über `/proc/<pid>/exe` geprüft hat, dass die PID aus `/proc/locks` zu `gesto` gehört, und startet ihn über ein abgekoppeltes Skript neu. Kein Netzwerkzugriff, kein Polling.
- **Lokale Statistik für Gesto Wrapped (#213, #214, #215).** Tageszähler pro Geste, Aktion, App (auch gestartete Apps). Keine Domains, weil private Fenster nicht verlässlich erkennbar sind; die bis 1.5.0 gezählten entfernt Gesto beim Start aus den Jahresdateien (eine unlesbare Datei bleibt unangetastet). Titel von Profil-Kürzeln werden auf 64 Zeichen gekürzt; keine Uhrzeiten, keine URLs. Standard an, abschaltbar und löschbar in Allgemein › Statistik, eine Datei je Jahr (nur für den Nutzer lesbar, aus Backups ausgenommen) in `Application Support/<Bundle-ID>/Statistics`. Verlässt den Mac nie. Wrapped (#217, #219): Die Mitteilung am 1. Dezember enthält keine Daten, die Erlaubnisabfrage kommt ab 1. November einmal; das PNG wird nur an einen vom Nutzer gewählten Ort geschrieben; kein Netzwerk.
- **Such-Menü (#229).** Gesto liest markierten Text nur nach der Geste des Such-Menüs über die Bedienungshilfen und hält ihn nur, solange das Menü offen ist oder bis er eingetippt ist. Er wird nie in die Zwischenablage gelegt, gespeichert oder protokolliert. Erst ein Klick auf einen Web-Eintrag übergibt die Such-URL mit dem Text an den Standardbrowser; Gesto selbst stellt dabei keine Anfrage. Spotlight und Finder bekommen den Text nur per Tastenereignis und nur in ein fokussiertes Suchfeld. Gespeichert werden nur die Einträge des Nutzers, für Wrapped gezählt wird nur das Öffnen des Menüs, nie der Text oder die gewählte Suche.
- **Diagnose und Bedienungshilfen anderer Apps (#307).** Schlägt das Lesen der Auswahl fehl, schreibt Gesto eine Debug-Zeile ins Unified Log (Subsystem `com.gesto.app`, Kategorie `searchMenu`, nicht dauerhaft gespeichert): nur die Bundle-ID der vordersten App, Schrittnamen und numerische AX-Fehlercodes, nie Text, URL, Fenstertitel oder einen Hinweis auf ein Passwortfeld. Passwortfelder werden gar nicht gemeldet; ein nicht lesbarer Subrole gilt als Passwortfeld und wird nicht gelesen. Solange das Such-Menü benutzbar ist (eingeschaltet, mindestens ein Eintrag), setzt Gesto beim Aktivieren einer Chromium- oder Electron-App einmal je Prozess `AXManualAccessibility` und, wenn die App das ablehnt (Brave, Chrome), zusätzlich `AXEnhancedUserInterface`, damit die App ihren Bedienungshilfen-Baum aufbaut; antwortet die App direkt nach dem Start noch nicht, gibt es einen einzigen verzögerten Wiederholversuch nach 1 Sekunde (einmaliger Timer, kein Polling). Das gilt nur bis zum Beenden dieser App und wird nicht gespeichert. Ob eine App Chromium ist, entscheidet Gesto nur an den Ordnernamen in `Contents/Frameworks` des App-Pakets, ohne Dateiinhalte zu lesen. Kein Netzwerkzugriff.
- **Such-Menü unter Linux (#230).** Gesto liest markierten Text nur nach der Geste des Such-Menüs, und zwar ausschließlich aus der primären X11-Auswahl (PRIMARY); die Zwischenablage (CLIPBOARD) wird unter Linux weder gelesen noch beschrieben. Den Text liest nur der Agent `gesto-agent` (höchstens 8 KiB, höchstens 300 ms) und hält ihn nur, solange das Menü offen ist. Nur für „Dateien“ geht er einmal über den lokalen Socket an den Daemon, der ihn ausschließlich in ein neu aktiviertes Fenster der Dateiverwaltung (Nautilus, geprüft per `_NET_ACTIVE_WINDOW` und `WM_CLASS`, nie in das Quellfenster) eintippt und ihn danach, nach 3 Sekunden oder bei Abbruch verwirft. Der Text wird nie gespeichert, protokolliert oder gezählt. Erst ein Klick auf einen Web-Eintrag übergibt die Such-URL (nur http/https) an den Standardbrowser; Gesto selbst stellt keine Anfrage, und der Daemon enthält weiterhin keinen Netzwerkcode. Unter Linux gibt es keine Statistik.
- **GNOME-Erweiterung unter Wayland (Phase 20, #330–#338).** Eine kleine Erweiterung läuft in GNOME Shell 46 (nur diese Version; der Daemon lehnt andere im Handshake ab) und spricht nur mit dem Daemon, über `$XDG_RUNTIME_DIR/gesto-shell.sock`: nur in GNOME-Wayland-Sitzungen, Rechte 0600, Gegenstelle per `SO_PEERCRED` geprüft, kein Ersatzpfad. **Grenze: Der Socket trennt Nutzer, nicht Programme desselben Nutzers**; jedes Programm des Nutzers kann sich dort melden. Die Erweiterung meldet Fenster (Fensterklasse, Instanz, App-Kennungen, kein Titel), Tastaturlayout und Auslöser-Ereignisse, zeichnet und zeigt die Menüs. Sie liest markierten Text ausschließlich aus PRIMARY (nie CLIPBOARD) ganz und sendet höchstens 4 KiB davon, und nur nach der Geste des Such-Menüs; die Zeigerposition liest sie selbst, sie geht nicht über den Socket. Sie öffnet keine Netzwerkverbindung. Der Schalter in den Einstellungen kopiert sie in `~/.local/share/gnome-shell/extensions/gesto@paulp143.github.io` und ändert in `enabled-extensions`/`disabled-extensions` nur den eigenen Eintrag; der globale Schalter für Erweiterungen wird nie angefasst. Beim Ausschalten werden Eintrag und Kopie entfernt. Sie ist beim Sperren des Bildschirms nicht aktiv.
- **Such-Menü unter Wayland (#230, Phase 20).** Abweichend von X11 geht der markierte Text hier bei jedem Eintrag, auch bei Websuchen, über den Socket an den Daemon, der ihn für `SearchMenuSession` prüft und nur im Speicher hält, solange das Menü offen ist bzw. bis er eingetippt ist. Er wird nie gespeichert, protokolliert oder gezählt. Die Such-URL geht als Argument an den Standardbrowser (nur http/https); Gesto selbst stellt keine Anfrage. „Dateien“ tippt den Text weiter wie unter X11 ein.
- **Website-Sperre unter Linux (#336).** Standard aus (`linuxSiteBlockingEnabled`, nur geschrieben, wenn `true`). Eingeschaltet liest der Agent `gesto-agent` über AT-SPI (GDBus, keine neue Abhängigkeit) nur Host und Pfad der Seite im vordersten Chromium-Browser (getestet: Brave): Abfrage und Anker werden beim Lesen verworfen, die Text-Schnittstelle wird nie benutzt, nichts unterhalb eines Dokuments, von Eingabefeldern oder Leisten wird gelesen. Der Agent liest nur, solange der Daemon `page-watch 1` schickt (Schalter an, nicht leere aktive Liste, Chromium-Browser vorn); ohne Schalter gibt es keinen AT-SPI-Aufruf und keine Verbindung zum Bus. Adresse, Host und Pfad werden nie gespeichert, protokolliert oder gezählt; ein Testschalter (`GESTO_PAGE_DIAGNOSTICS`) lässt den Agent höchstens Gründe, Anlässe, Zahlen und eine monotone Zeit schreiben, den Daemon eine Zeile mit dem Urteil (gesperrt ja/nein). Gelesen wird von der Seite nichts außer Host und Pfad: kein Titel, kein Text, keine Abfrage, kein Anker. **Solange die Sperre beobachtet** (die Ereignis-Abonnements des Agents bestehen), kommen Änderungsmeldungen anderer Elemente und Apps über AT-SPI beim Agent an (Tab- oder Listenauswahl geändert, Titel geändert, Dokument geladen und, als fünftes Ereignis, ein Fenster wurde aktiv; davon wird nur gehört, dass ein Fenster aktiv wurde); er verwirft sie ungelesen (die Parameter werden nie ausgewertet), sobald der Browser der letzten Seite bekannt ist, nur dessen Meldungen lösen ein erneutes Lesen aus. Meldet ein Ereignis nur einen neuen Titel (`accessible-name`; erkannt allein am Namen des Signals), prüft der Agent nur noch, ob das zuletzt gelesene Fenster aktiv, das Dokument sichtbar und seine Adresse (Host und Pfad) unverändert ist: drei Aufrufe statt einer ganzen Leserunde, und nur bestätigend. Jedes andere Ereignis und jede Nachfrage des Daemons prüft bei einer gemerkten, bestätigten Seite zuerst, ob ihr Fenster noch aktiv ist und der Weg zum Dokument stimmt; bestätigt das nicht, sucht er neu das aktive Fenster (unter einem Menü der App endet das wieder beim Weg zum Dokument, ohne ein Fenster ganz zu lesen); jede Frage des Daemons nach einem Fensterwechsel liest voll. Sind mehrere Fenster aktiv, werden alle gelesen, und nur genau eine Webseite zusammen gilt. Enthält kein aktives Fenster ein Dokument und gehört eines davon zur App der zuletzt gelesenen Seite (zum Beispiel das Kontextmenü), oder ist keines aktiv, prüft der Agent zuerst den gemerkten Weg zum Dokument (jeder Knoten vom Fenster abwärts hält noch den nächsten, der letzte das Dokument, dazu Zustand und Adresse, etwa zehn Aufrufe). Bestätigt er nicht, liest er das Fenster dieser Seite ganz (wie das aktive, mit denselben Grenzen) und meldet die eine dort gezeigte Webseite; keine oder mehrere gelten als „keine Seite“. Ebenso beantwortet er eine erneute Nachfrage (`page-recheck`). Das gilt nur, solange der Daemon nicht neu fragt (bei einem Fensterwechsel vergisst der Agent die Seite) und erst, nachdem das Nachlesen nach der Antwort sie bestätigt hat; die Objektverweise dafür hält er nur, solange er beobachtet. Unbekannt gilt als erlaubt. Die Bedienungshilfen des Desktops (`org.a11y.Status IsEnabled`) schaltet Gesto nur nach eigener Bestätigung und erst nach Anlegen der Zustandsdatei `~/.config/gesto/accessibility-enabled-by-gesto` (0600, folgt keinem Symlink) ein, setzt sie nur zurück, wenn die Datei besteht und kein Screenreader läuft (`ScreenReaderEnabled` wird dafür nur gelesen, nie gesetzt; läuft einer, bleiben die Dienste an und die Datei wird gelöscht), und löscht die Datei erst, wenn `IsEnabled` danach gelesen wirklich aus ist. Waren sie schon an, fragt und ändert Gesto nichts. `apt remove` setzt sie nicht zurück; die Doku nennt: Sperre vorher ausschalten.
- **Einstellungen unter Linux (Phase 21, #341).** Tastenaufnahme (#345): nur im fokussierten Dialog; gespeichert werden nur die fertige Kombination (Position der Taste und Zusatztasten) und ihr Name, nie die Tasten davor. Das Tastaturlayout wird einmal je Aufnahmestart gelesen (X11 `_XKB_RULES_NAMES`, GNOME `org.gnome.desktop.input-sources`). Der gezeichnete Strich bleibt im Dialog und wird nicht gespeichert; der Daemon gibt den Auslöser frei, solange ein Dialog der Einstellungen vorn ist. App-Auswahl (#347, #348): Die installierten Programme (Name, Desktop-ID, `StartupWMClass`, Programm und Befehlszeile der Einträge) werden nur beim Öffnen der Auswahl gelesen, unter X11 zusätzlich `WM_CLASS` der offenen Fenster, nie Fenstertitel. Gespeichert wird nur das angelegte Profil (Kennung und Name). Kein Netzwerkzugriff, kein Polling.
- **Neue Geste auf dem Mac.** Der im Dialog gezeichnete Strich bleibt im Dialog und wird weder gespeichert noch protokolliert; gespeichert werden nur Geste und Aktion bzw. die fertige Tastenkombination mit ihrem Namen. Die Tastenaufnahme läuft nur auf Knopfdruck (lokaler Monitor, nur Gestos eigene Fenster) und endet mit der Aufnahme, dem Schließen des Dialogs, einem Tabwechsel oder wenn Gesto nicht mehr die aktive App ist. Kein Netzwerkzugriff, kein Polling, keine Timer.
- **Neuerungen (#240).** Gesto zeigt nur die mitgelieferte `ReleaseNotes.md` bzw. `ReleaseNotes.en.md`, je nach Sprache der Oberfläche; gespeichert wird lokal nur die zuletzt gesehene Version (macOS: UserDefaults `releaseNotesLastSeenVersion`, Linux: `~/.config/gesto/release-notes-seen`). Kein Netzwerkzugriff.
- **Tasten als Auslöser (#281, #282).** Tastaturereignisse sieht Gesto nur, wenn der Auslöser eine Taste oder eine Kombination aus Zusatztasten ist. macOS: Der Event-Tap hört dann zusätzlich auf Tastendrücke (Taste) bzw. Änderungen der Zusatztasten (nur Zusatztasten); jedes Ereignis wird nur mit dem eingestellten Tastencode und den Zusatztasten verglichen und sofort verworfen. Das gilt ebenso, wenn nur der zweite Auslöser (#376) eine Taste oder Kombination ist. Während eines Zusatztasten-Strichs erfährt Gesto außerdem, dass eine andere Taste gedrückt wurde, aber nicht welche, und bricht den Strich ab. Mausbewegungen sieht Gesto nur, solange der Auslöser gehalten wird. Linux: Der Daemon öffnet weiterhin keine Tastatur-Geräte (udev-Regel #171). Eine einzelne Taste wird über X11 (XInput2) passiv gegriffen, sodass nur diese Taste bei Gesto ankommt; bei reinen Zusatztasten empfängt der Daemon rohe XInput2-Tastenereignisse und wertet nur die Codes der Zusatztasten aus, alle anderen werden ohne Auswertung verworfen. Für Zusatztaste plus Maustaste fragt der Daemon beim Drücken der Auslöser-Maustaste einmal den Zustand der Zusatztasten beim X-Server ab; nach einer Geste mit einem solchen Auslöser wartet er über rohe Tastenereignisse, bis die Zusatztasten losgelassen sind, und beendet das Mithören danach. Tastencodes, getippter Text und Tastenfolgen werden nie gespeichert, protokolliert, gezählt oder übertragen; die Statistik zählt nur die Geste. Gespeichert wird nur der gewählte Auslöser (Tastencode und Beschriftung) in den Einstellungen. Ohne Tastenauslöser bleibt alles wie bisher (Escape nur bei offenem App-Menü). **Wayland mit GNOME 46 (Phase 20):** Der Daemon öffnet weiterhin keine Tastatur-Geräte. Ist ein Tastenauslöser eingestellt, meldet ihm die Erweiterung nur das Drücken und Loslassen genau dieser Taste bzw. der eingestellten Zusatztasten (`trigger-watch`, `trigger-down`, `trigger-up`); alle anderen Tasten werden in der Shell ohne Weitergabe verworfen. Bei Zusatztaste plus Maustaste fragt der Daemon beim Klick einmal den Zustand der Zusatztasten ab (`modifiers-query`, Frist 25 ms) und wartet danach per `modifiers-wait`, bis sie losgelassen sind. Tastencodes und getippter Text werden auch hier nie gespeichert, protokolliert, gezählt oder übertragen. Super als Auslöser gibt es unter GNOME-Wayland nicht.
- Keine Dritt-Abhängigkeiten hinzufügen, ohne Nutzen und Performance-Kosten zu nennen und Freigabe einzuholen.

## Workflow

Entwicklungsaufgaben laufen über die Skills `/plan` → `/build auto` → `/review` → `/ship`.

- **Plan:** Vor dem ersten Codezeichen einen Plan mit Dateipfaden, Signaturen, Tests und Verifikationsbefehlen erstellen. Auf Freigabe warten.
- **Build:** Inkrementell im Red-Green-Refactor-Loop. Nach jedem Schritt Build und Tests laufen lassen. Saubere, atomare Commits.
- **Review:** Vor jedem Merge. Befunde nach Critical, Required, Optional und Nit einordnen.
- **Ship:** GO/NO-GO mit Rollback-Plan. **Bei Änderungen an UI, UX, Styling oder Abläufen zuerst eine Zusammenfassung vorlegen und auf Freigabe warten.**
- **Release:** Vor jedem Tag schreibt der Agent den Abschnitt `## X.Y.Z` in `ReleaseNotes.md` und `ReleaseNotes.en.md` (gleiche Gruppen, gleiche Anzahl Punkte), der Nutzer liest beide gegen (Ablauf in `dev-docs/releasing.md`). Ohne gültigen Abschnitt in beiden Dateien bricht der Release-Workflow ab. Die Versionsnummer folgt SemVer mit `0.x`-Regeln aus `dev-docs/releasing.md`: neues Verhalten für Nutzer erhöht `MINOR`, reine Fehlerbehebungen `PATCH`.

## Git

- Hauptbranch: `main`. Arbeit in Feature-Branches (`feat/…`, `fix/…`), nicht direkt auf `main`.
- Commit-Nachrichten kurz und im Imperativ, Englisch: `Add GestoCore version check`.
- Nur committen oder pushen, wenn darum gebeten wird.
- Commit-Autor ist immer die GitHub-noreply-Adresse des Nutzers (`<ID>+<Login>@users.noreply.github.com`), nie die private E-Mail-Adresse. GitHub blockiert sonst Pushes (Option „Block command line pushes that expose my email“). Vor dem ersten Commit in einer Sitzung prüfen, dass `git config user.email` diese Adresse enthält.

## Offene Entscheidungen

Diese Punkte sind noch nicht entschieden. Vor der Umsetzung nachfragen, nicht selbst festlegen:

- **Auslöser (entschieden, Issues #260, #279–#284):** Standard Rechtsklick ziehen (Trackpad: Zwei-Finger-Klick und ziehen). Auf macOS umgesetzt: Mittelklick, Zusatztasten, ⌥/⌃/⇧ mit Linksklick, eigene Kombination aus Zusatztaste und Maustaste, Taste allein und reine Zusatztasten-Kombinationen. Linux (X11) seit v0.6.0, Wayland mit GNOME 46 mit der Erweiterung ab 1.4.0 (ohne Super). Linksklick ohne Zusatztaste ist ausgeschlossen. Ab 1.8.0 auf macOS ein optionaler zweiter Auslöser (#374), standardmäßig aus.
- **„App schließen“ (⌘Q)** als globale Aktion: ob und wie. Entschieden sind die Kernaktionen (⌘[, ⌘Z, ⌘⇧Z, ⌘W, ⌘,); Neuladen ist nicht global, sondern kommt über App-Profile.
- **KI-App-Profile**: ob und wann sie kommen. Liquid Glass ist entschieden (Issues #38, #39).

## Repo-Sichtbarkeit

Das Repo ist **öffentlich** (seit 30.11.2026), ursprünglich damit CI kostenlos läuft. Seit 01.12.2026 gibt es veröffentlichte Releases (erstes: `v0.0.4`, aktuell: `v1.8.0`, Liste im Second Brain unter „Gesto – Veröffentlichung und Repo“). Alles im Repo, in Issues, PRs, Kommentaren und Commit-Nachrichten ist öffentlich: keine Geheimnisse und keine persönlichen Daten (private E-Mail-Adresse, absolute Pfade wie `/Users/…`, Hostnamen, Geräte-IDs). Persönliche Abläufe stehen in `CLAUDE.local.md`, nicht in dieser Datei. Releases laufen nach `dev-docs/releasing.md`; der Homebrew-Tap `paulp143/homebrew-gesto` wird mit jedem veröffentlichten Release direkt danach aktualisiert, ohne weitere Rückfrage (Ablauf dort). Die Website (GitHub Pages, Quelle `main` im Ordner `docs/`) ist an unter https://paulp143.github.io/Gesto/ und wird mit jedem Merge nach `main` ausgeliefert, der `docs/` ändert.
