# Todo: Gesto – Issue #76 Sondertasten, Issue #77 Bestätigungsgeste „App beenden“

Branches: `feat/76-special-keys` von `feat/75-record-shortcuts`, danach `feat/77-quit-confirmation` von `feat/76-special-keys`. Zwei PRs (`Closes #76`, `Closes #77`). `tasks/*`, `Signing.xcconfig`, `*.xcscheme` nie committen, `CLAUDE.md` nicht ändern. Details in `tasks/plan.md`.

## #76 Sondertasten
- [x] Task 0: Branch `feat/76-special-keys` anlegen
- [x] Task 1: Core – Sondertasten im Tastenmodell (`SpecialKey`, `ShortcutKey`)
- [x] Task 2: Core – Sondertasten in Profil-JSON dekodieren
- [x] Task 3: Core – Aufnahmeregel `evaluate(special:modifiers:)`
- [x] Task 4: Mac – feste Key-Codes (`SpecialKeyCode`)
- [x] Task 5: Mac – Sondertasten senden und anzeigen (`ActionShortcut`)
- [x] Task 6: Mac – Sondertasten im Tastendruck-Feld aufnehmen
- [x] Task 7: Dokumentation #76 (manuelle Prüfung M1–M5 und PR: Nutzer)

## #77 Bestätigungsgeste
- [x] Task 8: Branch `feat/77-quit-confirmation` anlegen
- [x] Task 9: Eingebaute Aktion `quitApp` mit Standardgeste ↑↓↑←
- [x] Task 10: Core – Einstellung `quitConfirmation`
- [x] Task 11: Core – Zustandsautomat im `GestureActionDispatcher`
- [x] Task 12: Mac – dauerhafter HUD-Text ohne Timer
- [x] Task 13: Mac – Abbruchsignale aus Event-Tap und App-Wechsel
- [x] Task 14: Mac – Verdrahtung im `AppDelegate`
- [x] Task 15: Mac – Einstellungsmodell für die Bestätigungsgeste
- [x] Task 16: Mac – Zeile „Bestätigungsgeste“ im Tab „Gesten“
- [x] Task 17: Dokumentation #77 (manuelle Prüfung M6–M12 und PR: Nutzer)
