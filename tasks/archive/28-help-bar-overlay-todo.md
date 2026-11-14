# Todo: Gesto – Issue #28 Overlay am unteren Bildschirmrand (Hilfeleiste)

Branch `feat/28-help-bar-overlay` (neu von `origin/feat/26-help-bar` nach `git fetch`), PR nach `feat/26-help-bar` mit `Closes #28`. Vor dem ersten Commit: `git config user.email` = noreply-Adresse. Dateien einzeln adden, `Signing.xcconfig`, `Gesto.xcscheme`, `tasks/*` und unversionierte Notizdateien nie committen, `CLAUDE.md` nicht ändern. Neue getestete Mac-Quellen in `project.yml` (Test-Target) eintragen + `xcodegen generate`. Details: `tasks/plan.md`.

- [x] Task 1: Einstellung `helpBarDurationSeconds` in `GestoSettings` (4 s, 1–15, geklemmt)
- [x] Task 2: Auswahl der Einträge im Core (`ProfileCatalog.helpBarBindings`)
- [x] Task 3: Reines Layout (`HelpBarLayout`) und Ereignismaske (`helpBarDismissEventMask`)
- [x] Task 4: `HelpBarController` mit `HelpBarSurface`, `MouseDownMonitor` und Testdoubles
- [x] Task 5: `SystemMouseDownMonitor` (zweiter Event-Tap nur bei sichtbarer Leiste)
- [x] Task 6: Haupt-Tap meldet Trigger-Druck (`onTriggerPress`)
- [x] Task 7: AppKit-Oberfläche (`AppKitHelpBarSurface`, `OverlayPanel.roundedMaskImage`)
- [x] Task 8: Stepper im Tab „Allgemein“ (`SettingsModel`, `GeneralSettingsPane`)
- [x] Task 9: Verdrahtung im AppDelegate und Debug-Menüpunkt „Hilfeleiste zeigen“
- [x] Task 10: Dokumentation (`gesto_features.md`, `README.md`)
- [ ] Task 11: Manuelle Prüfung am signierten Build (Nutzer)
