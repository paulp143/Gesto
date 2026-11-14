# Todo: Gesto – Issue #29 Hilfeleiste bei App-Aktivierung einblenden

Aktiv seit #28-Abschluss (Tasks 1–10 erledigt). Branch `feat/29-help-bar-on-activation` lokal von `feat/28-help-bar-overlay`; #28 ist noch nicht gepusht. PR mit `Closes #29`. Vor dem ersten Commit: `git config user.email` = noreply-Adresse. Dateien einzeln adden, `Signing.xcconfig`, `Gesto.xcscheme`, `tasks/*` nie committen, `CLAUDE.md` nicht ändern.

- [x] Task 0: Plan aktivieren und Branch anlegen (nach Abschluss von #28)
- [x] Task 1: Einstellung `showsHelpBarOnActivation` in `GestoSettings` (Standard an)
- [x] Task 2: `HelpBarActivationPolicy` in GestoCore (`.show` / `.hide` / `.ignore`)
- [x] Task 3: `GestureFeedbackController.endLinger()`
- [x] Task 4: Toggle „Hilfeleiste beim App-Wechsel zeigen“ im Tab „Allgemein“
- [x] Task 5: Verdrahtung im AppDelegate (`handleAppActivation`)
- [x] Task 6: Dokumentation (`gesto_features.md`, `README.md`)
- [ ] Task 7: Manuelle Prüfung am signierten Build (Nutzer)
