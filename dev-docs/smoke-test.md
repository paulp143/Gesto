# Smoke-Test vor jedem Release

Unit-Tests erreichen den Event-Tap, die Bedienungshilfen-Berechtigung und echte Mausereignisse nicht. Dieser Test prüft genau das, mit der `.dmg` aus dem Release-Entwurf. Er gilt für jedes Release, siehe [releasing.md](releasing.md).

- **Standardlauf:** Abschnitte 1–11, höchstens 20 Minuten auf der aktuellen macOS-Version. Auf der niedrigsten unterstützten Version (macOS 14) nur die Abschnitte mit „(Kern)“, höchstens 11 Minuten.
- **Erweiterte Prüfung:** Pflicht vor jedem öffentlichen Release und bei Änderungen an Onboarding, Berechtigung, Anmeldestart oder Einstellungen. Etwa 15 Minuten.
- **Ergebnis:** Abhaken im Release-Issue (Vorlage „Release“), **ohne Geräte-, Benutzer- oder Hostnamen**. Jede Abweichung wird ein eigenes Issue, Blocker werden vor dem Veröffentlichen behoben.
- **Wer macht was:** Jeder nummerierte Schritt trägt eine Markierung. **[Agent]** führt der Agent aus (Shell, Dateien, Prozesse, Prüfsummen). **[Nutzer]** macht der Nutzer (Gesten, Klicks, Systemeinstellungen, Gatekeeper, zweites Benutzerkonto, Linux-Rechner). **[sudo]** ist ein Befehl mit `sudo`: nur der Nutzer führt ihn aus, der Agent nennt ihn nur.
- **Vorbereitung:** Safari, TextEdit und Finder sind vorhanden, VS Code und Brave möglichst auch. Gesten werden mit gedrückter rechter Maustaste gezeichnet.

## 1. Installation des Entwurfs (Kern) (2 min)

1. [Nutzer] Die `.dmg` des Release-Entwurfs auf der Release-Seite im Browser laden. — **Erwartet:** `xattr -p com.apple.quarantine ~/Downloads/Gesto-X.Y.Z.dmg` gibt einen Wert aus. Nur ein Browser-Download setzt das Flag, `curl` nicht. Die Datei lädt der Nutzer im Browser; danach prüft der Agent die Prüfsumme im Download-Ordner.
2. [Agent] Im Download-Ordner `shasum -a 256 -c Gesto-X.Y.Z.dmg.sha256` ausführen. — **Erwartet:** `Gesto-X.Y.Z.dmg: OK`.
3. [Nutzer] Eine laufende Gesto beenden, Gesto nach Programme ziehen (vorhandene ersetzen), starten und bei Nachfrage unter Datenschutz & Sicherheit „Trotzdem öffnen“ wählen. — **Erwartet:** Das Statussymbol erscheint, das Statusmenü zeigt die Version X.Y.Z.

## 2. Berechtigung und Tutorial (Kern) (2 min)

4. [Nutzer] Das Statusmenü öffnen. — **Erwartet:** „Gesten aktiv“. Steht dort „Berechtigung fehlt“, über „Bedienungshilfen öffnen …“ erteilen; danach zeigt es ohne Neustart „Gesten aktiv“.
5. [Nutzer] Einstellungen → Allgemein → „Tutorial erneut starten“ → „Starten“ und die Grundgesten ausführen. — **Erwartet:** Das Tutorial erkennt die Gesten und löst dabei keine Aktionen aus, auch nicht außerhalb des Fensters.
6. [Nutzer] Das Tutorial-Fenster schließen und in Safari ← zeichnen. — **Erwartet:** Das Tutorial endet, Safari geht zurück.

## 3. Bedienungshilfen entziehen und wieder erteilen (Kern) (1 min)

7. [Nutzer] Bei laufendem Gesto die Berechtigung in den Systemeinstellungen ausschalten. — **Erwartet:** Das Statusmenü zeigt „Berechtigung fehlt“ und „Bedienungshilfen öffnen …“. Ein Rechtsklick öffnet das normale Kontextmenü, Gesten lösen nichts aus.
8. [Nutzer] Die Berechtigung wieder einschalten. — **Erwartet:** Ohne Neustart zeigt das Statusmenü „Gesten aktiv“, und ← in Safari geht zurück.

## 4. Gestenmodus und Rückmeldung (Kern) (2 min)

9. [Nutzer] In Safari mit gedrückter rechter Taste nach links ziehen. — **Erwartet:** Eine Spur folgt der Maus, unten erscheint die Anzeige mit dem Pfeil und Hinweiszeilen, danach geht Safari zurück.
10. [Nutzer] Einen einfachen Klick mit dem Auslöser (Standard: Rechtsklick) ohne Ziehen machen. — **Erwartet:** Das Kontextmenü öffnet sich beim Loslassen, keine Spur und keine Anzeige.
11. [Nutzer] Auf dem Trackpad mit zwei Fingern klicken und ziehen. — **Erwartet:** Gleiches Verhalten wie mit der Maus.
12. [Nutzer] Im Statusmenü „Gesten erkennen“ ausschalten, eine Geste mit dem Auslöser zeichnen und wieder einschalten. — **Erwartet:** Ausgeschaltet zeigt der Status „Gesten pausiert“, und der Auslöser verhält sich wie ohne Gesto. Eingeschaltet funktionieren Gesten wieder.

## 5. Globale Kernaktionen (Kern) (3 min)

13. [Nutzer] In Safari mit Verlauf ← und → zeichnen. — **Erwartet:** zurück und vor.
14. [Nutzer] In Safari ←→ und danach →← zeichnen. — **Erwartet:** Der Tab schließt sich (⌘W) und öffnet sich wieder (⇧⌘T).
15. [Nutzer] In TextEdit mit getipptem Text ↑← und ↑→ zeichnen. — **Erwartet:** rückgängig (⌘Z) und wiederholen (⌘⇧Z).
16. [Nutzer] In TextEdit einen Satz markieren und ↓→ zeichnen, dann „Google“ wählen. — **Erwartet:** Das Such-Menü erscheint am Mauszeiger. Nach dem Klick öffnet sich der Browser mit der Google-Suche nach dem Satz.
17. [Nutzer] In Safari ↑↓ zeichnen. — **Erwartet:** Die Einstellungen von Safari öffnen sich (⌘,).
18. [Nutzer] Auf die deutsche Tastaturbelegung umschalten und Schritt 13 in Safari und im Finder wiederholen. — **Erwartet:** Zurück und Vor funktionieren auch hier.
- Zusatz zu Schritt 16: In TextEdit einen Satz markieren, ↓→ zeichnen und „Spotlight“ wählen. — **Erwartet:** Spotlight öffnet sich und zeigt den Satz im Suchfeld. TextEdit bleibt unverändert.
- Zusatz zu Schritt 16: Im Finder einen Dateinamen im Umbenennen-Modus markieren, ↓→ zeichnen und „Finder“ wählen. — **Erwartet:** Das Finder-Suchfenster zeigt den Text. Der Dateiname bleibt unverändert.
- Zusatz zu Schritt 16: Unter „Gesten“ ⌘H (App ausblenden) einer anderen Geste zuweisen und ausprobieren. — **Erwartet:** Die Zuweisung wirkt.
- Zusatz zu Schritt 16 (#307): Brave, Obsidian, Claude und VS Code mit ⌘Q beenden und neu starten, etwa 3 s warten, Text im Web-Inhalt markieren (in Brave auch mit ⌘A) und ↓→ zeichnen. — **Erwartet:** Das Such-Menü erscheint mit dem Text schon bei der ersten Geste. Klappt erst die zweite, ist das eine Abweichung (eigenes Issue).
- Zusatz zu Schritt 16 (#307): VS Code nach vorne holen, wenn das Such-Menü eingeschaltet ist. — **Erwartet:** Ergebnis im Release-Issue notieren, ob unten rechts „Screen Reader Optimized“ erscheint oder ein Hinweis zum Bildschirmleser kommt. Ausweg für Nutzer: `"editor.accessibilitySupport": "off"`.
- Zusatz zu Schritt 16 (#307): Brave nach vorne holen und das Fenster verschieben und in der Größe ändern (auch mit einem Fenster-Manager, falls installiert). — **Erwartet:** Ergebnis im Release-Issue notieren; Gesto setzt bei Brave `AXEnhancedUserInterface`, das kann Fenster-Animationen verlangsamen.
- Zusatz zu Schritt 16 (#307): In Brave und Safari auf einer Anmeldeseite das Passwortfeld fokussieren, Inhalt markieren und ↓→ zeichnen. — **Erwartet:** Kein Such-Menü, und im Log keine Zeile „Selection read failed“ (Passwortfelder werden nicht einmal gemeldet).
- Zusatz zu Schritt 16 (#307): Das Such-Menü in den Einstellungen ausschalten, Brave neu starten und nach vorne holen. — **Erwartet:** Im Log keine Zeile „Accessibility wake-up on activation“; Gesto setzt dann nichts auf anderen Apps.
- Zusatz zu Schritt 16 (#307), Diagnose: Klappt das Such-Menü nicht, in einem Terminal `log stream --level debug --predicate 'subsystem == "com.gesto.app" AND category == "searchMenu"'` starten und die Geste wiederholen. — **Erwartet:** Eine Zeile „Selection read failed: app=… steps=…“ oder „Accessibility wake-up on activation: app=…“, ohne markierten Text. `-25211` weist auf die Berechtigung, `-25212` oder `-25205` auf den Accessibility-Baum der App.

## 6. Beenden mit Bestätigung (Kern) (1 min)

19. [Nutzer] In TextEdit ↑↓↑← zeichnen. — **Erwartet:** Die Anzeige bittet um Bestätigung mit ↑↓↑→, TextEdit läuft weiter.
20. [Nutzer] ↑↓↑→ zeichnen. — **Erwartet:** TextEdit wird beendet.
21. [Nutzer] TextEdit neu starten, ↑↓↑← und danach ← zeichnen. — **Erwartet:** Die Bestätigung ist abgebrochen, TextEdit läuft weiter, und ← löst nichts aus.

## 7. App-Menü und Hilfeleiste (1 min)

22. [Nutzer] ↓ zeichnen und mit der Maus über die Felder fahren. — **Erwartet:** Der App-Ring erscheint, das Feld unter dem Zeiger wird vergrößert, ein Klick startet die App, Esc schließt den Ring.
23. [Nutzer] Zum Finder wechseln. — **Erwartet:** Die Hilfeleiste erscheint mit den Gesten des Finder-Profils, ein Klick schließt sie.
24. [Nutzer] In Mail ↓→↓ zeichnen und „Reply“ wählen, danach im Rechner ↓→↓ zeichnen. — **Erwartet:** In Mail erscheint am Zeiger das Funktionsmenü mit Symbolen, „Reply“ öffnet ein Antwortfenster. Im Rechner öffnet sich nichts.

## 8. App-Profile (1 min)

25. [Nutzer] Im Finder eine Datei auswählen und ↓↑ zeichnen. — **Erwartet:** Das Info-Fenster öffnet sich (⌘I aus dem Finder-Profil).
26. [Nutzer] In VS Code ↓↑ zeichnen, danach in Safari. — **Erwartet:** VS Code lädt das Fenster neu (VS-Code-Profil). In Safari startet die globale Aktion „Bildschirmfoto“; mit Esc abbrechen.
27. [Nutzer] In Einstellungen → Apps das Finder-Profil ausschalten, ↓↑ im Finder zeichnen und das Profil wieder einschalten. — **Erwartet:** Ausgeschaltet startet „Bildschirmfoto“ statt des Info-Fensters; eingeschaltet öffnet ↓↑ wieder das Info-Fenster.

## 9. Gesperrte Apps und Websites (3 min)

28. [Nutzer] In Einstellungen → Gesperrt TextEdit als App sperren und in TextEdit mit dem Auslöser ziehen (Standard: rechts). — **Erwartet:** TextEdit erhält den Rechtsklick, Gesto zeichnet keine Spur, und die Hilfeleiste erscheint beim Wechsel zu TextEdit nicht.
29. [Nutzer] In Safari eine Website öffnen und im Statusmenü „Gesten auf dieser Seite deaktivieren“ wählen. — **Erwartet:** Die Anzeige bestätigt es. Auf dieser Seite lösen Gesten nichts aus, auf einer anderen Website schon. Die Domain steht unter Gesperrt.
30. [Nutzer] In Einstellungen → Gesperrt über + → „Website eingeben …“ `example.com` sperren und die Seite in Brave öffnen. — **Erwartet:** Auf example.com lösen Gesten in Brave nichts aus, auf einer anderen Website schon. Ohne Brave: mit „nicht geprüft“ vermerken.
31. [Nutzer] Alle drei Sperren mit − entfernen. — **Erwartet:** Gesten funktionieren in TextEdit und auf beiden Websites wieder.

## 10. Statusmenü und Update-Prüfung (2 min)

32. [Nutzer] Das Statusmenü öffnen. — **Erwartet:** Version, Status „Gesten aktiv“, „Gesten erkennen“, „Gesten auf dieser Seite deaktivieren“, „Einstellungen …“ und „Beenden“ sind sichtbar.
33. [Agent] Mit ausgeschalteter Update-Prüfung `lsof -i -a -p "$(pgrep -x Gesto)"` ausführen. — **Erwartet:** keine Ausgabe, also keine Netzwerkverbindung.
34. [Nutzer] In Einstellungen → Allgemein „Nach Updates suchen“ einschalten und die Prüfung auslösen, danach wieder ausschalten. — **Erwartet:** Ein Ergebnis erscheint: „aktuell“, „Update verfügbar“ oder vor dem ersten veröffentlichten Release „Noch keine veröffentlichte Version gefunden.“

## 11. Einstellungen und Speicher (2 min)

35. [Nutzer] Seitenleiste, Gesten-Karten, Auswahl-Popover und den Apps-Tab durchklicken, das Fenster schließen und wieder öffnen. — **Erwartet:** Alles reagiert, die Fensterposition bleibt erhalten.
36. [Nutzer] Ein eigenes Tastenkürzel aufnehmen und eine Geste neu aufnehmen, dabei einmal mit Esc abbrechen und einmal den Tab wechseln. — **Erwartet:** Die Aufnahme bricht sauber ab, nichts wird halb gespeichert.
37. [Agent] Den Speicher mit geöffnetem und geschlossenem Einstellungsfenster messen: `ps -o rss= -p "$(pgrep -x Gesto)"` und `footprint Gesto`. — **Erwartet:** Die Werte sind im Release-Issue notiert und im Verhältnis zu früheren Läufen unauffällig.

- [ ] **[Nutzer]** Neue Geste: Gesten › „+ Neue Geste“ öffnen und mit linker, rechter und mittlerer Maustaste, Control-Klick und am Trackpad zeichnen, auch außerhalb des Felds loslassen. — **Erwartet:** Die Pfeile erscheinen, nichts löst aus.
- [ ] **[Nutzer]** Im Dialog mit dem eingestellten Auslöser zeichnen (Maustaste, Taste, Zusatztasten), auch während eine andere App vorn ist und der Dialog daneben sichtbar bleibt. Danach Sichern, Abbrechen und Tabwechsel. — **Erwartet:** Im Feld keine Aktion und kein HUD; außerhalb und nach dem Schließen wirken Gesten sofort wieder.
- [ ] **[Nutzer]** Im Dialog ein Kürzel aufnehmen, Escape einmal während der Aufnahme, im Aktions-Popover und in der App-Auswahl drücken. — **Erwartet:** Nur das jeweils Innerste endet, der Dialog bleibt.
- [ ] **[Nutzer]** Den Dialog auf Deutsch und Englisch nur mit Tastatur und mit VoiceOver bedienen, im Tab „Gesten“ und in einem App-Profil. — **Erwartet:** Alles erreichbar und beschriftet.
- [ ] **[Nutzer]** Einstellungen → Über Gesto öffnen (#235). — **Erwartet:** Version und Build stimmen mit dem Statusmenü überein. „Star on GitHub“ öffnet das Repo im Browser. „Sicherheitsproblem melden“ öffnet die private Meldung (nichts absenden). „Fehler melden“ öffnet das Bug-Formular auf GitHub, **nach dem Merge prüfen**: Solange `bug.yml` nicht auf `main` liegt, zeigt GitHub ein leeres Formular oder eine 404-Seite. Ebenfalls nach dem Merge: Unter Issues → New issue steht neben den Vorlagen der Eintrag „Report a security vulnerability“, und das Bug-Formular nennt den privaten Link. Gesto selbst stellt beim Klick keine Anfrage (`lsof -i -a -p "$(pgrep -x Gesto)"` ohne Ausgabe).
- [ ] **[Nutzer]** Neuerungen (#240): Die `.dmg` aus Schritt 1 über eine ältere installierte Version installieren und Gesto starten, danach beenden und erneut starten; anschließend Einstellungen → Über Gesto → „Neuerungen“ klicken. — **Erwartet:** Beim ersten Start erscheint einmal das Fenster „Neuerungen in Gesto“ mit allen Abschnitten seit der älteren Version, beim zweiten Start nicht mehr. Der Knopf zeigt alle Versionen bis zurück zu 0.0.5. Die Prüfung gilt in beiden Sprachen: Deutsch zeigt `ReleaseNotes.md`, Englisch `ReleaseNotes.en.md` („What's New in Gesto“), siehe den Abschnitt „Sprache (Phase 16)“. Gesten funktionieren, während das Fenster offen ist. Gesto stellt dabei keine Anfrage (`lsof -i -a -p "$(pgrep -x Gesto)"` ohne Ausgabe).

## Erweiterte Prüfung

Pflicht vor jedem öffentlichen Release und bei Änderungen an Onboarding, Berechtigung, Anmeldestart oder Einstellungen. Etwa 15 Minuten.

38. [Nutzer] In einem neuen Benutzerkonto ohne Vorkonfiguration die Schritte 1–3 ausführen. — **Erwartet:** wie dort; „Trotzdem öffnen“ ist nötig und reicht.
39. [Nutzer] Im neuen Konto die Abfrage der Bedienungshilfen bestätigen und Gesto erlauben. — **Erwartet:** Das Tutorial startet von selbst, zeigt drei Schritte (Grundgesten, App-Menü, Einstellungen) und lässt sich abschließen.
40. [Nutzer] Einstellungen → Allgemein → „Bei Anmeldung starten“ einschalten, ab- und wieder anmelden. — **Erwartet:** Gesto läuft nach der Anmeldung.
41. [Nutzer] VoiceOver einschalten und das Einstellungsfenster nur mit der Tastatur bedienen. — **Erwartet:** Alle Bedienelemente sind erreichbar und sinnvoll beschriftet.
42. [Nutzer] Die vorherige Version installieren, Einstellungen ändern, die Update-Prüfung einschalten und danach durch die neue Version ersetzen (Programme-Ordner überschreiben). — **Erwartet:** Die Bedienungshilfen-Berechtigung und die geänderten Einstellungen bleiben erhalten.
43. [Nutzer] Drei Gesten ziehen, eine davon mit einer Auswahl im App-Menü, dann Gesto über das Statusmenü beenden. — **Erwartet:** Im Ordner `~/Library/Application Support/com.gesto.app/Statistics/` liegt `usage-<Jahr>.json` mit Einträgen. `ls -l` zeigt `-rw-------`. Der Agent prüft danach die Datei.
44. [Nutzer] Den Schalter „Statistik erfassen“ ausschalten, drei Gesten ziehen, Gesto beenden. — **Erwartet:** Die Datei wird nicht größer. Der Agent prüft danach die Dateigröße.
45. [Nutzer] „Statistik löschen …“ und mit „Löschen“ bestätigen. — **Erwartet:** Im Ordner liegt keine `usage-*.json` mehr, der Ordner bleibt. Die Meldung „Statistik gelöscht.“ erscheint. Der Agent prüft danach den Ordner.

## Agent-Prüfungen zum Release (nicht nummeriert)

Diese Prüfungen führt der Agent direkt auf dem Release-Entwurf aus, ohne dass der Nutzer etwas tut. Ergebnis steht im Release-Issue.

- [ ] **[Agent]** `.dmg` und `.zip` laden und mit den `.sha256`-Dateien prüfen (`shasum -a 256 -c`).
- [ ] **[Agent]** `.dmg` schreibgeschützt mounten, `CFBundleIdentifier` (`com.gesto.app`) und `CFBundleShortVersionString` (`X.Y.Z`) prüfen, `codesign --verify --deep --strict` ausführen. Architekturen mit `lipo -archs` prüfen (x86_64 und arm64).
- [ ] **[Agent]** `spctl -a -vvv -t exec` auf der App ausführen. Erwartet ist die Ablehnung mit dem Ursprung „Gesto Release Signing“, weil das Zertifikat selbst signiert und nicht notarisiert ist. Deshalb braucht der Nutzer in Schritt 3 „Trotzdem öffnen“.
- [ ] **[Agent]** Linux-Archiv und `.deb` mit den `.sha256`-Dateien prüfen. Die `.sig` des Archivs mit `gpgv` gegen den Schlüssel aus dem Tag prüfen, wo `gpgv` vorhanden ist.
- [ ] **[Agent]** Nach dem Veröffentlichen: Homebrew-Tap auf die neue Version und die neue Prüfsumme umstellen (Ablauf in `releasing.md`).

## Befehle mit sudo (nur der Nutzer)

Diese Befehle führt der Agent nicht aus. Er nennt sie nur, wenn der Schritt sie verlangt.

- Schritt 50: `sudo apt install ./gesto_X.Y.Z_amd64.deb` (Linux, `.deb`-Installation).

## Nach dem Veröffentlichen

- [ ] Auf einer installierten älteren Version mit eingeschalteter Prüfung erscheint „Update verfügbar“ in den Einstellungen und im Statusmenü.
- [ ] Der Link öffnet die Release-Seite.

In-App-Update (#190), auf einer installierten Vorversion, die den Installer schon hat (ab 0.0.5), aus /Applications gestartet:

- [ ] Einstellungen → Allgemein → „Jetzt prüfen“ zeigt „Jetzt installieren“ neben „Download-Seite öffnen“.
- [ ] „Jetzt installieren“ zeigt Fortschritt und „Abbrechen“; während des Ladens in eine andere App wechseln: Der Dialog „Gesto X installieren?“ erscheint trotzdem im Vordergrund. „Abbrechen“ lässt die alte Version weiterlaufen.
- [ ] Statusmenü → „Update installieren: Gesto X …“ → „Installieren und neu starten“: Gesto beendet sich und startet als neue Version, ohne erneute Freigabe der Bedienungshilfen. `xattr -p com.apple.quarantine /Applications/Gesto.app` gibt nichts aus.
- [ ] Schlägt etwas fehl: das Asset `Gesto-X.Y.Z.zip` löschen (Sofortbremse in [signing.md](../docs/signing.md)), Fehler als Issue anlegen.

## Linux: Update-Prüfung (Phase 11a, X11)

Eigener Lauf für Zorin OS unter X11, vor dem Merge von 11a (#207, #208). Die Nummern setzen die Liste fort (42–50). Das Ergebnis hängt von der neuesten veröffentlichten Version auf GitHub ab, also von `gh release view --repo paulp143/Gesto --json tagName`. Keine Geräte-, Benutzer- oder Hostnamen im Ergebnis.

46. [Nutzer] Die Installation aus dem Branch nach [INSTALLING.md](../INSTALLING.md) lokal einrichten (`GestoLinux/scripts/install-local.sh`) und `ls ~/.local/opt/gesto/bin/` ausführen. — **Erwartet:** `gesto`, `gesto-agent`, `gesto-settings` und `gesto-update` sind vorhanden. Fehlt `gesto-update`, ist das ein Fehler.
47. [Nutzer] `gesto` starten. — **Erwartet:** Das Tray-Symbol erscheint. In Gesto Einstellungen → Allgemein → Updates ist „Nach Updates suchen“ aus, „Jetzt prüfen“ ist inaktiv und es steht keine Statuszeile darunter.
48. [Nutzer] Bei ausgeschalteter Prüfung `ss -tnp | grep gesto` ausführen. — **Erwartet:** keine Ausgabe, also keine Verbindung.
49. [Nutzer] „Nach Updates suchen“ einschalten. — **Erwartet:** „Jetzt prüfen“ wird aktiv. Die Statuszeile zeigt „Suche nach Updates …“ und danach „Gesto ist aktuell (X.Y.Z).“, „Gesto X.Y.Z ist verfügbar.“ oder „Noch keine veröffentlichte Version gefunden.“, passend zur neuesten Version auf GitHub.
50. [Nutzer] Ist eine neuere Version veröffentlicht: Der Knopf „Release-Seite öffnen“ erscheint über dem Befehl und öffnet im Browser die Release-Seite. Im Tray-Menü steht ganz oben ein Eintrag mit der neuen Version, und ein Klick darauf öffnet die Einstellungen. — **Erwartet:** Beides passt. Ohne neuere Version fehlt beides.
51. [Nutzer] Nur bei einer `.deb`-Installation: Die Zeile „Gesto ist als Paket installiert. Neue Version von der Release-Seite laden und installieren mit:“ steht mit dem `apt`-Befehl darunter. Den Befehl nicht ausführen, `sudo` führt der Nutzer selbst aus. — **Erwartet:** Bei einer lokalen Installation erscheint keine dieser Zeilen, nur der Release-Seiten-Knopf. **[sudo]** Den `apt`-Befehl führt nur der Nutzer aus.
52. [Nutzer] `ls -l "$XDG_RUNTIME_DIR/gesto-update.sock"` ausführen. — **Erwartet:** Ein Socket mit `srw-------`, nur der Besitzer hat Zugriff.
53. [Nutzer] „Nach Updates suchen“ wieder ausschalten, danach `ss -tnp | grep gesto-update` und `pgrep -x gesto-update` ausführen. — **Erwartet:** keine Ausgabe, die Statuszeile verschwindet und kein Helfer läuft.
54. [Nutzer] Gesto beenden (`pkill -x gesto; pkill -x gesto-agent; pkill -x gesto-settings`) und neu starten. — **Erwartet:** Der Schalter bleibt in dem Zustand, den er zuletzt hatte. Ist er an, wird die Prüfung genau einmal beim Start ausgeführt.

- [ ] Alle Schritte 45–53 wie erwartet. Abweichungen als eigenes Issue mit Verweis auf #207 oder #208.
- [ ] **[Nutzer]** In `gesto-settings` den letzten Tab „Über Gesto“ öffnen (#235). — **Erwartet:** Die Version steht ohne Build, alle Texte brechen im Fenster um, die drei Knöpfe passen nebeneinander ins Fenster (sonst ist das ein Fehler), „Sicherheitsproblem melden“ öffnet die private Meldung, „Star on GitHub“ öffnet das Repo im Browser. „Fehler melden“ öffnet das Bug-Formular, **nach dem Merge prüfen** (vorher leeres Formular oder 404). `ss -tnp | grep gesto` zeigt dabei keine Verbindung von Gesto. Am Ende von „Allgemein“ steht keine Versionszeile mehr.

## Linux: Selbst-Update der Home-Ordner-Installation (manuell)

Nicht nummeriert, weil die Abnahme für Linux nicht Teil des macOS-Standardlaufs ist. Nur vor einem Release, das ein Linux-Archiv enthält. Testlauf auf einem Zorin- oder Ubuntu-Rechner mit X11, mit einer älteren Version im Home-Ordner und dem Release-Entwurf als Ziel.

- [ ] Archiv prüfen: `sha256sum -c` meldet OK, `gpgv` mit dem Schlüssel aus dem Tag gibt `VALIDSIG` mit dem Fingerabdruck aus `scripts/release/linux-signing-key.fingerprint`.
- [ ] `./install-user.sh` aus dem Archiv installiert die ältere Version; Gesto läuft.
- [ ] Einstellungen → Allgemein → Updates: „Nach Updates suchen“ einschalten, „Jetzt prüfen“ zeigt die neue Version.
- [ ] „Jetzt installieren“ zeigt den Fortschritt; „Abbrechen“ entfernt den Download und ändert nichts.
- [ ] Erneut „Jetzt installieren“, dann im Dialog „Installieren und neu starten“: Gesto startet als neue Version, der Menüeintrag und die Autostart-Zeile zeigen auf `~/.local/opt/gesto`.
- [ ] Im Dialog „Abbrechen“ und das Fenster schließen, je einmal: beides ändert die Installation nicht.
- [ ] Ein `.deb`-Test: nur der Hinweis mit `sudo apt install ./gesto_X.Y.Z_amd64.deb`, kein „Jetzt installieren“.

## Linux: Start ohne Terminal (#252)

Auf einem Zorin- oder Ubuntu-Rechner mit X11, nach der Installation des `.deb` aus dem Entwurf.

- [ ] **[Nutzer]** Im Anwendungsmenü „Gesto“ anklicken. — **Erwartet:** Das Tray-Symbol erscheint ohne Warte-Cursor; ein zweiter Klick legt kein zweites Symbol an.
- [ ] **[Nutzer]** „Gesto Einstellungen“ › Allgemein: Unter „Start“ steht „Gesto läuft“, der Knopf „Starten“ ist aus. — **Erwartet:** Nach dem Beenden von Gesto über das Tray-Menü steht dort „Gesto läuft nicht“ und „Starten“ wird sichtbar, sobald das Fenster aktiv wird.
- [ ] **[Nutzer]** „Starten“ klicken. — **Erwartet:** „Gesto läuft“, das Tray-Symbol erscheint, Gesten funktionieren.
- [ ] **[Agent]** `pgrep -c -x gesto` nach dem zweiten Start. — **Erwartet:** `1`.

## Gesto Wrapped (#216–#222)

Vor dem Release mit Wrapped. Ergänzt die Schritte aus der Erweiterten Prüfung. Etwa 10 Minuten; Schritt 54 gilt bis zum 1. November 2027.

55. [Nutzer] Vor dem 1. November 2027 das Statusmenü öffnen. — **Erwartet:** Kein Eintrag „Your … Wrapped“ und keine Erlaubnisabfrage für Mitteilungen, auch wenn Statistik vorhanden ist.
56. [Nutzer] Bei geöffnetem Wrapped-Fenster `lsof -i -a -c Gesto` im Terminal ausführen. — **Erwartet:** Keine Netzwerkverbindung von Gesto.
57. [Nutzer] Debug-Build starten, Statusmenü → „Wrapped Preview (Sample)“. Alle neun Karten mit den Pfeiltasten durchblättern, auf Karte 9 „Save as PNG“ nach `~/Desktop` speichern und `sips -g pixelWidth -g pixelHeight ~/Desktop/Gesto-Wrapped-2027.png` ausführen. — **Erwartet:** Karten entsprechen den Vorlagen aus `tasks/design/`, keine abgeschnittenen Namen. PNG hat 1080 × 1920 Pixel.
58. [Nutzer] Debug-Build starten, Statusmenü → „Wrapped Preview (My Data So Far)“. — **Erwartet:** Gesamtzahl, Top-Gesten, Apps und Titel passen zu den eigenen Zählungen. Bei offensichtlich falschen Zahlen stoppen und melden.
59. [Nutzer] Debug-Build mit Signierung starten, Statusmenü → „Send Test Wrapped Notification“. — **Erwartet:** Beim ersten Mal die Erlaubnisabfrage; danach der Banner „Your Gesto Wrapped is ready“. Ein Klick darauf öffnet die Vorschau. Bleibt der Banner aus, ist das ein Befund für den Plan, kein Grund weiterzubauen. Die echte Mitteilung ist erst am 1. Dezember 2027 prüfbar.

**Ergebnisse (13.12.2026, Debug-Build aus dem Feature-Branch):**

- 54 bestanden: Im Statusmenü steht vor dem Stichtag kein „Your … Wrapped“. Eine Erlaubnisabfrage war nicht zu sehen.
- 55 bestanden: `lsof` zeigt bei offenem Wrapped-Fenster keine Netzwerkverbindung der App.
- 56 bestanden: Zusammenfassung mit den erwarteten Werten. Export als PNG mit 1080 × 1920 Pixeln. Kartenabgleich mit den Figma-Vorlagen durch den Nutzer.
- 57 bestanden: Vorschau mit eigenen Daten vom Nutzer geprüft.
- 58 offen: Die Test-Mitteilung ist nur in einem signierten Build prüfbar. Bis dahin ist die Mitteilung nicht praktisch getestet.

## macOS: Auslöser (#280, #281)

Zeile 1 ist der Standard und steht oben (Schritte 7 bis 12). Die Schritte nutzen eine Maus mit Zusatztasten, das Trackpad und TextEdit.

60. [Nutzer] Einstellungen → Allgemein → Gesten → Auslöser → Mittelklick ziehen, dann ⌥⌘ halten und Mitteltaste klicken. — **Erwartet:** Anzeige „⌥⌘ + Mittelklick ziehen“. Die Geste wirkt nur mit ⌥⌘, ein Mittelklick ohne Modifier passiert unverändert.
61. [Nutzer] Eigener Auslöser → Aufnehmen → Zusatztaste „Zurück“ drücken. — **Erwartet:** Anzeige „Maustaste 4 ziehen“. Die Geste wirkt. Ein Klick ohne Strich führt „Zurück“ im Browser aus.
62. [Nutzer] Aufnehmen → F13 (oder eine freie Taste) → halten, bewegen, loslassen. — **Erwartet:** Geste. Kurz tippen: die Taste kommt in der App an. Halten ohne Bewegung: keine Wiederholung. Klick während des Haltens: der Strich bricht ab, der Klick kommt an.
63. [Nutzer] Aufnehmen → ⌃⌥ halten und loslassen, dann ⌃⌥ halten und bewegen. — **Erwartet:** Anzeige „⌃⌥ halten“. Geste beim Loslassen. ⌃⌥ + Pfeil in einer App ohne Bewegung wirkt normal, ohne Geste.
64. [Nutzer] Aufnehmen → einfacher Linksklick. — **Erwartet:** Hinweis „Linksklick ohne Zusatztaste geht nicht …“. Die Einstellung bleibt unverändert.
65. [Nutzer] Aufnehmen → ⌃ + Linksklick. — **Erwartet:** Aufgenommen, orange Warnung „⌃ + Linksklick ist unter macOS ein Rechtsklick …“.
66. [Nutzer] Mit dem Auslöser aus Schritt 63 auf dem Trackpad zeichnen (einen Finger bewegen bei gehaltenem ⌃⌥). — **Erwartet:** Eine Geste wird gezeichnet und ausgeführt.
67. [Nutzer] Auslöser aus Schritt 62: TextEdit in Einstellungen → Gesperrt eintragen, in TextEdit F13 tippen. — **Erwartet:** F13 kommt normal an, keine Geste.
68. [Nutzer] Auslöser aus Schritt 62, Statusmenü → „Gesten erkennen“ aus. Taste tippen. — **Erwartet:** Die Taste kommt normal an.
69. [Nutzer] Systemeinstellungen → Datenschutz & Sicherheit → Eingabeüberwachung ansehen, dann Auslöser aus Schritt 62 eine Minute nutzen, dabei normal tippen. — **Erwartet:** Gesto steht nicht in der Liste, und es erschien keine Abfrage. Die CPU in der Aktivitätsanzeige bleibt nahe 0 %.

## macOS: Zweiter Auslöser (Phase 22, #374)

Mit Maus und Trackpad. Auslöser: „Rechtsklick ziehen“.

- [ ] **[Nutzer]** Einstellungen › Allgemein › Zweiter Auslöser öffnen. — **Erwartet:** „Aus“ ist gewählt, „Rechtsklick ziehen“ ist ausgegraut.
- [ ] **[Nutzer]** „⌃⌥ halten“ wählen, das Menü „Auslöser“ öffnen. — **Erwartet:** Dort ist „⌃⌥ halten“ ausgegraut.
- [ ] **[Nutzer]** Abwechselnd mit der Maus (Rechtsklick ziehen) und dem Trackpad (⌃⌥ halten, ein Finger) ←, ↓ (App-Menü), das Such-Menü und das Funktionsmenü zeichnen. — **Erwartet:** Beides wirkt gleich, ohne Umstellen.
- [ ] **[Nutzer]** Rechtsklick ohne Bewegung. — **Erwartet:** Das Kontextmenü erscheint.
- [ ] **[Nutzer]** ⌃⌥ mit einer Pfeiltaste drücken und dabei die Maus bewegen. — **Erwartet:** Das Kürzel erreicht die App, keine Geste.
- [ ] **[Nutzer]** ⌃⌥ halten, zeichnen und dabei rechts klicken und ziehen. — **Erwartet:** Die erste Linie verschwindet, der Rechtsklick zeichnet eine neue Geste. Nach dem Loslassen startet nichts von selbst.
- [ ] **[Nutzer]** „Eigener Auslöser …“ beim zweiten Auslöser, dann rechts klicken. — **Erwartet:** „Wird schon als Auslöser verwendet“, die Einstellung bleibt.
- [ ] **[Nutzer]** Auslöser „⌃⌥ halten“, zweiter „Rechtsklick ziehen“, dann den ersten zurücksetzen. — **Erwartet:** Erster „Rechtsklick ziehen“, zweiter „Aus“.
- [ ] **[Nutzer]** Tutorial erneut starten, zweiter Auslöser an. — **Erwartet:** Der Kopftext nennt beide und ist nicht abgeschnitten.
- [ ] **[Nutzer]** Eine App sperren und dort beide Auslöser nutzen. — **Erwartet:** Keine Geste, Klick und Tasten kommen normal an.

## Linux: Auslöser (#282)

Auf dem Laptop unter X11, mit einer Maus mit Seitentaste. Vorher `echo $XDG_SESSION_TYPE` (muss `x11` ausgeben).

70. [Nutzer] Einstellungen → Allgemein → Auslöser → Eigener Auslöser → Aufnehmen, dann die Seitentaste drücken. — **Erwartet:** Anzeige „Maustaste 4 ziehen“. Die Geste mit der Seitentaste wirkt.
71. [Nutzer] Aufnehmen → Strg und Alt halten, Mittelklick drücken. — **Erwartet:** Anzeige „Strg+Alt + Mittelklick ziehen“.
72. [Nutzer] Aufnehmen → F9. Halten, bewegen, loslassen. — **Erwartet:** Geste. Kurz tippen: F9 kommt in der App an. Klick während des Haltens bricht den Strich ab.
73. [Nutzer] Aufnehmen → Strg und Alt halten und loslassen, dann Strg+Alt halten und bewegen. — **Erwartet:** Geste beim Loslassen, Pfeile kommen in der App nicht an.
74. [Nutzer] Alt + Linksklick ziehen wählen. — **Erwartet:** Orange Warnung zum Fensterverschieben. Die Geste wirkt trotzdem.
75. [Nutzer] Super allein aufnehmen. — **Erwartet:** Warnung zur GNOME-Übersicht.
76. [Nutzer] Den Auslöser F9 aktiv lassen, in einer Textanwendung F9 drücken. — **Erwartet:** Die App bekommt F9 nicht, solange Gesto den Auslöser hält. Nach dem Pausieren über das Tray-Menü kommt F9 an.
77. [Nutzer] Eine USB-Tastatur einstecken, während Gesto läuft, dann F9 halten und bewegen. — **Erwartet:** Der Grab sitzt auch auf der neuen Tastatur, die Geste wirkt.
78. [Nutzer] Unter Wayland mit GNOME 46 anmelden, die GNOME-Erweiterung ausgeschaltet lassen, Auslöser Alt + Linksklick wählen. — **Erwartet:** Hinweis „Tasten und Zusatztasten gehen unter Wayland nur, wenn die GNOME-Erweiterung aktiv ist …“. Der Daemon fällt auf den Rechtsklick zurück, und „Der Auslöser funktioniert nicht“ erscheint. (Mit aktiver Erweiterung siehe den Abschnitt „Linux: Wayland mit GNOME 46“.)
79. [Nutzer] Latenz messen: `GestoLinux/scripts/measure-daemon.sh --help` ausführen und danach mit Alt + Linksklick ziehen. — **Erwartet:** p99 unter 1 ms. Den Wert im Issue #282 eintragen.

## Linux: Wayland mit GNOME 46 und Website-Sperre (Phase 20, #330)

Auf dem Laptop (Zorin OS 18, GNOME 46.0, Brave), mit der `.deb` aus dem Release-Entwurf. Nicht nummeriert; die Gesamtabnahme steht im Plan der Phase. Ubuntu 24.04 und andere Browser sind nicht getestet und kommen nicht in die Release Notes.

- [ ] **[Nutzer]** Am Anmeldebildschirm über das Zahnrad die Wayland-Sitzung wählen und anmelden. `echo $XDG_SESSION_TYPE`. — **Erwartet:** `wayland`.
- [ ] **[Nutzer]** Einstellungen › Allgemein › „GNOME-Erweiterung verwenden“ einschalten, ab- und wieder anmelden. `gnome-extensions info gesto@paulp143.github.io`. — **Erwartet:** Zustand „aktiv“, in den Einstellungen „Aktiv“.
- [ ] **[Nutzer]** Gesten in Brave, VS Code und Dateien. — **Erwartet:** Das Profil passt zur App; Linie, HUD und Hilfeleiste sind flüssig, auch mit mehreren Monitoren.
- [ ] **[Nutzer]** Auslöser nacheinander: Rechtsklick, Alt + Linksklick, Taste allein, Strg + Alt; dazwischen normal tippen, kopieren, Strg+Klick und Strg+Mausrad; Gesto einmal pausieren und fortsetzen, danach Alt + Linksklick erneut. — **Erwartet:** Gesten wirken; alles andere funktioniert normal.
- [ ] **[Nutzer]** ↓→↓ und ↓→ mit markiertem Text; „Dateien“ und eine Websuche. — **Erwartet:** Funktionsmenü und Such-Menü erscheinen und wirken wie unter X11.
- [ ] **[Nutzer]** Bildschirm sperren und entsperren. — **Erwartet:** Alles geht weiter, keine Meldung „Der Auslöser funktioniert nicht“.
- [ ] **[Nutzer]** Website-Sperre einschalten (Tab „Websites“), Bestätigung lesen, Brave neu starten, eine Seite sperren. — **Erwartet:** Rechtsklick und „Taste allein“ gehen dort normal durch, auch nach Pause und Fortsetzen; nach einem Tab-Wechsel wirken Gesten wieder. Danach ausschalten: die Bedienungshilfen sind wieder aus, wenn Gesto sie eingeschaltet hatte.
- [ ] **[Nutzer]** Erweiterung in der GNOME-App „Erweiterungen“ ausschalten, dann in Gesto wieder einschalten, neu anmelden. — **Erwartet:** „Aktiv“.
- [ ] **[Nutzer]** Abmelden und unter X11 anmelden; die Gesten- und Website-Sperre-Schritte wiederholen. — **Erwartet:** Gesto läuft, im Log steht kein „already running“, alles wie vor dem Update, dazu die Website-Sperre.
- [ ] **[Nutzer]** Zurück unter Wayland die Erweiterung ausschalten, neu anmelden. — **Erwartet:** Rechtsklick-Gesten ohne Profile, mit Hinweis.
- [ ] **[Agent]** `GestoLinux/scripts/measure-daemon.sh` nach Freigabe. — **Erwartet:** Daemon höchstens 25 MB.

## Linux: Einstellungen bearbeiten, Pfeil und Leuchten (Phase 21, #341)

Auf dem Laptop (Zorin OS 18), unter X11 und unter Wayland. Nicht nummeriert.

- [ ] **[Nutzer]** Einstellungen öffnen. — **Erwartet:** Tabs Allgemein, Darstellung, Gesten, Apps, Such-Menü, Gesperrt, Über Gesto; das Fenster passt auf den Bildschirm, lange Seiten rollen.
- [ ] **[Nutzer]** Gesten › „Geste hinzufügen“: mit linker und rechter Maustaste zeichnen, eine Aktion wählen, dann eine Tastenkombination aufnehmen. — **Erwartet:** Im Dialog löst nichts aus; die neue Geste wirkt sofort; eine belegte Geste wird gemeldet.
- [ ] **[Nutzer]** Apps: ein Profil ändern, zurücksetzen, löschen, Gesto neu starten, wieder anlegen. — **Erwartet:** „Angepasst“ erscheint und verschwindet; ein gelöschtes Profil bleibt weg.
- [ ] **[Nutzer]** Gesten zeichnen mit Pfeil und mit Leuchten, auch mit Kreuzung und Kehrtwende. — **Erwartet:** Pfeil an der Spitze, keine Reste nach der Geste.

## Sprache (Phase 16, #261)

Prüft die zweisprachige Oberfläche und die Spracheinstellung. macOS auf dem Mac, Linux auf dem Laptop unter X11 (`echo $XDG_SESSION_TYPE` muss `x11` ausgeben).

**macOS**

- [ ] **[Nutzer]** Deutsch prüfen: Statusmenü, alle Tabs der Einstellungen, HUD bei einer Geste, Hilfeleiste, Tutorial (Allgemein › „Tutorial erneut starten“), Über Gesto › „Neuerungen“. — **Erwartet:** alles deutsch, kein englischer Rest außer Wrapped.
- [ ] **[Nutzer]** Englisch über die Sprache pro App: Systemeinstellungen › Apps › Gesto › Sprache › English, Gesto neu starten, dieselben Stellen prüfen. — **Erwartet:** alles englisch, kein abgeschnittener Text, kein deutscher Rest außer Profiltiteln. „What's New“ zeigt die englischen Notes.
- [ ] **[Nutzer]** Rückfall: dieselbe Einstellung auf Français. — **Erwartet:** Englisch.
- [ ] **[Nutzer]** Spracheinstellung in Gesto: Allgemein › Sprache › „English“. — **Erwartet:** Hinweis „Wird nach dem Neustart von Gesto übernommen.“ und der Knopf „Jetzt neu starten“. Der Knopf startet Gesto neu, danach ist die Oberfläche englisch. Zurück über „System Language“ und „Restart Now“ ergibt wieder die Systemsprache.
- [ ] **[Nutzer]** Die Sprache pro App wieder auf die Standardeinstellung stellen. — **Erwartet:** Ausgangszustand.

**Linux (Laptop, Daemon im Terminal gestartet)**

- [ ] **[Nutzer]** `pkill -x gesto; LANG=de_DE.UTF-8 LANGUAGE= gesto`, dann Tray-Menü und Tooltip, HUD, Hilfeleiste, alle Tabs der Einstellungen, Such-Menü („Dateien“) und Über › Neuerungen prüfen; beenden mit `Ctrl+C`. — **Erwartet:** alles deutsch.
- [ ] **[Nutzer]** `pkill -x gesto; LANG=en_US.UTF-8 LANGUAGE= gesto`, dieselben Stellen. — **Erwartet:** alles englisch, Such-Menü „Files“, „What's New“ englisch, kein abgeschnittener Text.
- [ ] **[Nutzer]** `pkill -x gesto; LANG=C LANGUAGE= gesto`, danach `pkill -x gesto; LANG=de_DE.UTF-8 LANGUAGE=en gesto`. — **Erwartet:** beide Male Englisch (Rückfall, und `LANGUAGE` hat Vorrang).
- [ ] **[Nutzer]** Daemon im Hintergrund (`pkill -x gesto; LANG=de_DE.UTF-8 LANGUAGE= setsid gesto </dev/null >/dev/null 2>&1 &`), Einstellungen › Allgemein › Sprache › „English“, „Jetzt neu starten“. — **Erwartet:** Das Fenster öffnet nach 1–2 Sekunden englisch, Tray, HUD und Hilfeleiste sind englisch. **[Agent]** `pgrep -x gesto | wc -l` — **Erwartet:** `1`.
- [ ] **[Nutzer]** `pkill -x gesto; LANG=de_DE.UTF-8 gesto-settings`, Sprache „English“, „Jetzt neu starten“. — **Erwartet:** Nur das Fenster startet englisch neu. **[Agent]** `pgrep -x gesto || echo "läuft nicht"` — **Erwartet:** `läuft nicht`.
- [ ] **[Nutzer]** Zurück auf „System Language“ stellen und `pkill -x gesto`; Gesto danach normal über das Menü starten.

## Browser-Profile (1.7.0)

Handtest von Task 10 des Plans `plan-browser-profil.md`: nur installierte Browser. README und Neuerungen nennen die nicht getesteten Browser.

- [Nutzer] Tab Apps: Die Gruppe „Browser“ ist zu; auf dem Mac erscheint VS Code nur, wenn die App installiert ist. — **Erwartet:** So wie beschrieben.
- [Nutzer] Gruppe öffnen, Brave aus- und wieder einschalten. — **Erwartet:** Die Gruppe bleibt offen.
- [Nutzer] Eine beliebige App hinzufügen und als Browser behandeln. — **Erwartet:** Sie steht in der Gruppe, ↑→ wechselt den Tab. Danach wieder ausschalten: Die eigenen Gesten bleiben.
- [Nutzer] Brave und Safari: alle vier Browser-Gesten und das Funktionsmenü. — **Erwartet:** Wie bisher.
- [Nutzer] Chrome und Firefox, jeweils installiert: alle vier Gesten, jeder Menüeintrag, in Chrome ⌘R. — **Erwartet:** Jede Aktion tut, was der Eintrag nennt.
- [Nutzer, Linux] Bei Chrome vorher `gesto --print-active-app` ausführen, dann das Firefox-Menü prüfen. — **Erwartet:** `google-chrome` wird gemeldet; das Menü von Firefox hat die Tasten Strg+Umschalt+P und Strg+Umschalt+Y.

## Betriebssysteme

| macOS | getestet | nicht getestet | Bemerkung |
| --- | --- | --- | --- |
| 14 | | | niedrigste unterstützte Version, nur Kern-Abschnitte |
| 15 | | | CI deckt die Tests automatisch ab |
| 26 | | | |
| 27 | | | |

## Abdeckung

Funktionen aus [gesto_features.md](../gesto_features.md), die Event-Tap oder Berechtigungen berühren:

| Funktion | Schritte |
| --- | --- |
| Bedienungshilfen-Berechtigung erteilen, entziehen, Statusanzeige | 4, 7, 8, 38 |
| Gestenmodus per Auslöser (Standard Rechts-Ziehen), Kontextmenü beim Loslassen (#5, #9) | 9, 10, 12 |
| Trackpad: Zwei-Finger-Klick und ziehen | 11 |
| Zweiter Auslöser (#374) | Abschnitt „macOS: Zweiter Auslöser“ |
| Gesto Wrapped: Menüeintrag, Mitteilung, Erlaubnis, Fenster, PNG (#217, #219) | 54–58 |
| Spur und Anzeige mit Hinweiszeilen (#27) | 9, 19 |
| Globale Kernaktionen (#7), deutsche Tastatur (#43) | 13–18 |
| Beenden mit Bestätigung (#76, #77) | 19–21 |
| App-Menü (Phase 4) | 22 |
| Hilfeleiste beim App-Wechsel (#29) | 23, 27 |
| App-Profile, Profil abschalten (#73, #74) | 24–26 |
| Gesperrte Apps und Websites, Safari und Chromium (#106–#115) | 27–30 |
| Tutorial (#96–#103) | 5, 6, 38 |
| Update-Prüfung aus und an (#132, #133) | 32, 33 |
| Anmeldestart (#50) | 39 |
| Speicher | 36 |
| Installation, Gatekeeper, Update der Vorversion | 1–3, 37, 41 |
