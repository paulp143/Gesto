# Todo: Gesto – Phase 4 App-Menü (Issues #23, #24, #25)

Branch `feat/23-25-app-menu` von `origin/feat/21-app-menu`, PR nach `feat/21-app-menu`. Vor dem ersten Commit: `git config user.email` = noreply-Adresse. Dateien einzeln adden, `Signing.xcconfig` und `Gesto.xcscheme` nie committen, `CLAUDE.md` nicht ändern.

- [x] Task 1: Globale Aktion `openAppMenu` auf ↓ (atomar Core + Mac)
- [x] Task 2: Gemeinsame JSON-Helfer aus `ProfileDecoder` herauslösen (Refactor)
- [x] Task 3: Menü-Datentypen (`SystemFunction`, `MenuAction`, `MenuLayout`)
- [x] Task 4: `MenuLoadError`
- [x] Task 5: `MenuDecoder` mit Fixtures (#23)
- [x] Task 6: `MenuLoader` (Nutzerdatei ersetzt Standard)
- [x] Task 7: `MenuTracker`-Zustandsmaschine (#24)
- [x] Task 8: Performance-Budget `MenuTracker`
- [x] Task 9: Standardbelegung im Bundle und `MenuFileStorage`
- [x] Task 10: Panel-Präsentation und -Geometrie
- [x] Task 11: Panel-Controller und AppKit-Oberfläche
- [x] Task 12: Systemfunktionen und Menü-Performer (#25)
- [x] Task 13: Menü im Event-Tap (Escape, Klicks, Hilfs-Tap)
- [x] Task 14: Verdrahtung in `AppDelegate`
- [x] Task 15: Dokumentation (README, gesto_features.md)
- [x] Task 16: Abschlussprüfung und manueller Test


- [x] Automatische Prüfungen grün (Core 425 Tests, Mac 341 Tests, Debug-Build ohne Warnungen)
- [ ] Manuell am signierten Build: Checkliste 1–12 in Task 16 des Plans (Nutzer)
