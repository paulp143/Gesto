# Todo: Gesto – Issue #73 App-Profile anlegen, bearbeiten und löschen

Wartet auf #71 (`tasks/plan.md`). Danach nach `tasks/todo.md` übernehmen (siehe Task 0 in `tasks/plan-73.md`). Branch `feat/73-app-profiles` von `feat/71-rerecord-global-gesture`. PR mit `Closes #73`. `tasks/*`, `Signing.xcconfig`, `*.xcscheme` nie committen, `CLAUDE.md` nicht ändern.

- [x] Task 0: Voraussetzungen prüfen, Pläne umhängen, Branch anlegen
- [x] Task 1: Core – Typ `StoredAppProfile` und Feld `appProfiles`
- [x] Task 2: Core – Profil-Mutationen und Abfragen
- [x] Task 3: Core – Katalog, ProfileSwitcher, Zuordnung freier Gesten
- [x] Task 4: Mac – `SettingsModel`-Weiterleitungen und Verdrahtung im AppDelegate
- [x] Task 5: Mac – Gemeinsame Zeilen-UI herauslösen
- [x] Task 6: Mac – Dateidialog-Text und installierte App per Bundle-ID
- [x] Task 7: Mac – `AppProfilesSettingsModel`
- [ ] Task 8: Mac – Tab „Apps“, Pane und Abhängigkeiten
- [ ] Task 9: Dokumentation und manuelle Prüfung (Nutzer)

> Offen zu Task 8: Die Zeile „Geste … Aktion …“ ist im Detailbereich (170 pt Liste + Rest) ideal ~926 pt breit (gemessen, `AppsSettingsPaneTests`). Layout-Entscheidung des Nutzers nötig (Liste oben statt links, oder schmalere Liste). Der Test prüft bis zur Entscheidung nur die Höhe.
