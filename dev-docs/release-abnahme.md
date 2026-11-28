# Abnahme vor dem Öffentlichschalten

Checkliste für Issue #137: Die veröffentlichte `.dmg` wird so getestet, wie ein Fremder sie erlebt. Sie gilt für jedes Release, das öffentlich wird. Testbuilds (`v0.0.x`) bleiben Entwürfe, siehe [releasing.md](releasing.md).

Ergebnisse kommen als Kommentar in das Abnahme-Issue, **ohne Geräte- oder Benutzernamen**. Jeder Fund wird ein eigenes Issue, Blocker werden vor dem Öffentlichschalten behoben.

## 1. Installation wie ein Fremder

Am besten in einem **neuen Benutzerkonto** ohne Vorkonfiguration.

- [ ] Die `.dmg` im **Browser** laden. Nur so wird das Quarantäne-Flag gesetzt, `curl` setzt es nicht.
- [ ] `shasum -a 256 -c Gesto-X.Y.Z.dmg.sha256` im Download-Ordner ist `OK`.
- [ ] Gesto nach Programme ziehen, starten, unter Datenschutz & Sicherheit „Trotzdem öffnen“ wählen.
- [ ] Die Bedienungshilfen-Berechtigung erteilen. Das Tutorial startet und lässt sich durchlaufen.

## 2. Anmeldestart

- [ ] Anmeldestart einschalten, ab- und wieder anmelden. Gesto läuft.

## 3. Einstellungen

- [ ] Seitenleiste, Gesten-Karten, Auswahl-Popover und Apps-Tab funktionieren.
- [ ] Fensterposition bleibt nach Schließen und Öffnen erhalten.
- [ ] Aufnahme einer Geste beim Tab-Wechsel bricht sauber ab.
- [ ] VoiceOver liest die Bedienelemente sinnvoll vor.
- [ ] Alles ist per Tastatur bedienbar.

## 4. Gesten

- [ ] Safari: zurück, vor, Tab schließen (←→), Tab wieder öffnen (→←), App ausblenden (↓→), App-Menü.
- [ ] Finder: dieselben Gesten plus die Finder-Aktionen.
- [ ] VS Code: dieselben Gesten plus die Editor-Aktionen.

## 5. Speicher

Jeweils mit geöffnetem und mit geschlossenem Einstellungsfenster, Werte notieren:

```bash
ps -o rss= -p "$(pgrep -x Gesto)"
footprint Gesto
```

- [ ] Werte sind notiert und im Verhältnis zu früheren Läufen unauffällig.

## 6. Update A → B

- [ ] `v0.0.1` installieren, Einstellungen ändern, die Update-Prüfung einschalten.
- [ ] Durch `v0.0.2` ersetzen (Programme-Ordner überschreiben). Die Bedienungshilfen-Berechtigung und die geänderten Einstellungen bleiben erhalten.

## 7. Update-Hinweis (erst nach Veröffentlichung des Releases)

- [ ] Auf einem installierten `0.0.x` mit eingeschalteter Prüfung erscheint „Update verfügbar“ in den Einstellungen und im Statusmenü.
- [ ] Der Link öffnet die Release-Seite.

## 8. Betriebssysteme

| macOS | getestet | nicht getestet | Bemerkung |
| --- | --- | --- | --- |
| 14 | | | |
| 15 | | | CI deckt die Tests automatisch ab |
| 26 | | | |
| 27 | | | |
