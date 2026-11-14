# Todo: Gesto – Issue #27 Mögliche nächste Gesten in der Anzeige am unteren Rand

Branch `feat/27-gesture-hints` (neu von `origin/feat/21-app-menu`), PR nach `feat/21-app-menu` mit `Closes #27`. Vor dem ersten Commit: `git config user.email` = noreply-Adresse. Dateien einzeln adden, `Signing.xcconfig`, `Gesto.xcscheme` und unversionierte Notizdateien nie committen, `CLAUDE.md` nicht ändern. Details: `tasks/plan.md`.

- [x] Task 1: Fortsetzungen im Core (`ActionResolver.continuations`, `GestureBinding`)
- [x] Task 2: Controller reicht Hinweise an die Surface weiter (`setHUDText(_:hints:)`, `maximumHints`)
- [x] Task 3: HUD-Layout mit Hinweiszeilen (`OverlayGeometry.hudLayout`, AppKit-Labels)
- [x] Task 4: Hinweistext und Verdrahtung im AppDelegate (`hintText`, `feedbackHints`)
- [x] Task 5: Dokumentation (`gesto_features.md`, `README.md`)
- [ ] Task 6: Manuelle Prüfung am signierten Build (Nutzer)
