# Todo: Gesto – Issue #54 Einstellungsfenster aus dem Menüleisten-Menü öffnen

Vorab: `git fetch origin && git checkout -b feat/54-settings-window origin/feat/4-macos-layer`
Vor dem ersten Commit: `git config user.email` = noreply-Adresse (siehe CLAUDE.md).

- [x] Task 1: Tab-Modell `SettingsTab` und `SettingsTabSelection` (+ Tests, project.yml)
- [x] Task 2: Lebenszyklus-Controller `SettingsWindowController` (+ Tests mit Fakes)
- [ ] Task 3: AppKit-Fenster und SwiftUI-Ansicht mit Platzhalter-Tabs (+ Tests)
- [ ] Task 4: Menüeintrag „Einstellungen …“ verdrahten (StatusMenu, GestoApp, AppDelegate)
- [ ] Task 5: Abschlussprüfung und manueller Test auf einem echten Mac (plan.md, Task 5)
