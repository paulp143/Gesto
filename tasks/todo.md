# Todo: Gesto – Issues #49–#51 Einstellungsmodell, Allgemein, Berechtigungen

Vorab: `git fetch origin && git checkout -b feat/49-51-settings origin/feat/4-macos-layer && git branch --unset-upstream`
Vor dem ersten Commit: `git config user.email` = noreply-Adresse (siehe CLAUDE.md). `GestoMac/Signing.xcconfig` nicht committen.

- [x] Task 1: Kern-Datentyp `GestoSettings` (#49)
- [x] Task 2: Kern-Speicher `SettingsStorage` und `SettingsStore` (#49)
- [x] Task 3: Mac-Speicher `UserDefaultsSettingsStorage` und `SettingsModel` (#49)
- [x] Task 4: Pausieren im Kern (`.paused`, `isEnabled`) (#50)
- [x] Task 5: Status-Darstellung und Pause-Schalter im Menü (#50)
- [x] Task 6: Anmeldestart-Modell `LoginItemService` und `LaunchAtLoginModel` (#50)
- [x] Task 7: Allgemein-Tab und Abhängigkeiten des Fensters (#50)
- [x] Task 8: Pause und Anmeldestart verdrahten (#50)
- [x] Task 9: Berechtigungszustand im Kern veröffentlichen (#51)
- [x] Task 10: Tab „Berechtigungen“ (#51)
- [x] Task 11: Erststart-Onboarding und Verdrahtung (#51)
- [ ] Task 12: Abschlussprüfung und manueller Test auf echtem Mac (plan.md, Task 12)
