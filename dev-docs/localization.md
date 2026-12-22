# Zweisprachige Oberfläche (Phase 16, #261)

Gesto zeigt die Oberfläche auf Deutsch oder Englisch. Diese Datei beschreibt den Mechanismus, die Regeln für neue Texte und die Prüfskripte. Die Entscheidungen stehen in `gesto_features.md` (Phase 16).

## Mechanismus

- `Language` (`.german`, `.english`) und `Localization` liegen in `GestoCore`. `Localization.text(de:en:)` liefert den Text der Sprache des Prozesses.
- Jeder nutzersichtbare Text steht als Paar an der Stelle, an der er heute steht. Gemeinsame Texte (Aktionsnamen in `ActionTitles`, Überschriften des Neuerungen-Fensters in `ReleaseNotesTexts`, Texte der Spracheinstellung in `LanguageSettingsTexts`) liegen als Tabellen in `GestoCore`, damit macOS und Linux denselben Wortlaut haben.
- Die Sprache wird **einmal beim Prozessstart** mit `Localization.configure(_:)` gesetzt. Es gibt keine Timer, kein Beobachten und keine Laufzeitkosten.
- **Jeder Einstiegspunkt mit Texten ruft `configure` als Erstes auf:** macOS `GestoLaunch`, Linux Daemon, Agent und Einstellungen. Ein neues Programm mit Texten wird in `scripts/tests/language-entry-points.txt` eingetragen.
- **Startwert vor `configure` ist Deutsch.** Das gilt nur für Tests, damit sie nicht vom System abhängen. Kein Produktivcode darf sich darauf verlassen.
- Rückfallsprache ist **Englisch**: jede andere Sprache, eine leere Umgebung und `LANG=C`.

## Spracheinstellung

- `LanguagePreference` (`system`, `de`, `en`) steht in `GestoSettings` unter dem Schlüssel `"language"`. Ein fehlender oder ungültiger Wert ergibt `system`.
- Sie liegt im Tab Allgemein, ganz oben. Die Wahl wird sofort gespeichert und **wirkt nach einem Neustart**. Weicht sie vom Start ab, erscheinen Hinweis und Knopf „Jetzt neu starten“.
- Neustart macOS: `AppRelaunch` startet ein kleines Skript, das wartet, bis Gesto beendet ist, und die App öffnet.
- Neustart Linux: `LanguageRestart` beendet den Daemon per SIGTERM, nur wenn `/proc/<pid>/exe` auf das erwartete `gesto` zeigt, ein abgekoppeltes Skript startet ihn neu (`LanguageRestartScript`), und das Einstellungsfenster startet sich per `execv` selbst neu.
- Gesto schreibt auf macOS `AppleLanguages` **nicht**. Den Schlüssel setzen die Systemeinstellungen für die Sprache pro App.

## Auflösung bei „Systemsprache“

- **macOS:** `Bundle.main.preferredLocalizations` (de, en aus `CFBundleLocalizations`). Das berücksichtigt auch die Sprache pro App aus den Systemeinstellungen.
- **Linux:** `LANGUAGE`, `LC_ALL`, `LC_MESSAGES`, `LANG` in der Reihenfolge von gettext (`LinuxLanguage`). Daemon, Agent und Einstellungen lesen zusätzlich `settings.json` einmal beim Start.
- **Release-Notes** folgen der aufgelösten Sprache. **Wrapped bleibt immer englisch.**

## Muster für neue Texte

1. **Konstante:** `static var title: String { Localization.text(de: "…", en: "…") }`. Immer `static var`, nie `static let`: ein `let` wird einmal ausgewertet und folgt dem Test-Override nicht.
2. **Funktion mit Interpolation:** den ganzen Satz in ein Paar legen, nicht Teile verketten. Der Satzbau ist je Sprache verschieden.
3. **Literal in SwiftUI:** `Text("…")`, `Button("…")`, `Toggle("…")` und ähnliche nehmen ein Literal als `LocalizedStringKey` und übersetzen es nicht. Das Literal wird zu einer `static var` im Presentation- oder Pane-Enum, die View bekommt einen `String` (bei `Text` mit `Text(verbatim:)`).
4. **Englischer Test:** `Localization.$override.withValue(.english) { … }`, Name `englishTexts`. Nie `Localization.configure(.english)` in Tests aufrufen, weil Tests parallel laufen.

Die deutschen Tests bleiben unverändert und laufen mit dem Startwert Deutsch.

## Glossar

Schreibregeln:

- **Title Case** für Buttons, Menüeinträge, Tab-, Fenster- und Abschnittstitel und Aktionsnamen.
- **Sentence case** für Beschreibungen, Hinweise, Toggle-Beschriftungen und Fehlermeldungen.
- Amerikanisches Englisch, typografische Anführungszeichen („…“ im Deutschen, “…” im Englischen). `…`, Pfeile, Tastensymbole (⌘⌥⌃⇧) und Platzhalter bleiben unverändert.
- Zitierte Aktionsnamen stehen so, wie `ActionTitles` sie englisch nennt (zum Beispiel “Quit App”).

| Deutsch | Englisch |
|---|---|
| Geste / Gesten | gesture / gestures |
| Auslöser | trigger |
| Aktion | action |
| Kürzel / Tastenkürzel | shortcut / keyboard shortcut |
| Eigenes Kürzel | custom shortcut |
| Profil / App-Profil | profile / app profile |
| Einstellungen | Settings |
| Allgemein | General |
| Darstellung | Appearance |
| Gesperrt | Blocked |
| Berechtigungen | Permissions |
| Über Gesto | About Gesto |
| Hilfeleiste | help bar |
| App-Menü | app menu |
| Such-Menü | search menu |
| App-Funktionsmenü | app function menu |
| Neuerungen | What's New |
| Bedienungshilfen | Accessibility |
| GNOME-Erweiterung | GNOME Extension (Abschnittstitel), GNOME extension (im Satz) |
| Website-Sperre | website blocking |
| Websites (Tab) | Websites |
| Tutorial | tutorial |
| Statistik | statistics |
| Aufnehmen | Record |
| pausieren / fortsetzen | pause / resume |
| Gesto beenden | Quit Gesto |
| Jetzt installieren | Install Now |
| Nach Updates suchen | Check for Updates |
| Zusatztaste (Maus) | side button |
| Zusatztaste (Tastatur, ⌘⌥⌃⇧) | modifier key |
| Rechtsklick ziehen | right-click and drag |
| (aus) | (off) |
| Dateien (Nautilus) | Files |
| Fertig | Done |
| Abbrechen | Cancel |
| Zurücksetzen | Reset |
| Löschen | Delete |

Wo Linux und macOS denselben Satz zeigen, ist der englische Wortlaut **wörtlich gleich**. Das gilt besonders für die Darstellung: `OverlaySettingsText` (macOS) und `AppearancePaneModel` (Linux) müssen übereinstimmen, und beide Seiten prüfen dieselben Texte.

## Prüfskripte

- `scripts/tests/test-ui-strings-bilingual.sh` findet deutsche Literale ohne englisches Paar. Die geprüften Dateien stehen in `scripts/tests/ui-strings-files.txt` (Glob je Zeile, `!` schließt aus). **Ein neuer Quellordner mit UI-Text kommt dort hinein.** Ausnahmen stehen in `scripts/tests/ui-strings-allowlist.txt`, jeweils mit einem Kommentar, warum die Zeile kein UI-Text ist (Tastaturbuchstaben, Debug-Menüs). Die Liste bleibt so kurz wie möglich.
- `scripts/tests/test-language-entry-points.sh` prüft mit `language-entry-points.txt`, dass jeder Einstiegspunkt `configure` aufruft.
- `scripts/l10n/export-string-pairs.sh <Ausgabedatei> <Ordner>…` schreibt alle Paare als Tabelle zum Gegenlesen neuer Texte. Die Tabelle gehört nicht ins Repo.
- `scripts/release/check-release-notes.sh` prüft die Parität der Release-Notes (siehe unten).

## Release-Notes

`ReleaseNotes.md` (deutsch) und `ReleaseNotes.en.md` (englisch, `# What's New in Gesto`, Gruppen `New`, `Improved`, `Fixed`) haben **dieselben Versionen, Gruppen und dieselbe Anzahl Punkte**. Fehlt die Datei der gewünschten Sprache oder hat sie keinen gültigen Abschnitt, zeigt Gesto die andere. Vor jedem Tag schreibt der Agent beide Abschnitte, der Nutzer liest beide gegen (Ablauf in `releasing.md`). Ohne gültigen Abschnitt in beiden Dateien bricht der Release-Workflow ab.

## Bewusst nicht Teil der Phase

Weitere Sprachen, englische Standard-Sucheinträge (die Einträge zeigen auf de.wikipedia und idealo.de, das sind Einstellungsdaten) und die Meldungen von `ReleaseNotesIssue` (bleiben englisch, gehen nur ins Log und in die CI).
