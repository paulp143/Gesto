# Todo: Gesto – Issues #52, #53, #56 Gestenübersicht mit Schalter pro Aktion

Vorab: `git fetch origin && git checkout -b feat/52-53-56-gesture-overview origin/feat/4-macos-layer && git branch --unset-upstream`
Vor dem ersten Commit: `git config user.email` = noreply-Adresse (siehe CLAUDE.md). `GestoMac/Signing.xcconfig` nicht committen.

- [x] Task 1: Abgeschaltete Aktionen in `GestoSettings` speichern (#53)
- [x] Task 2: `ActionResolver` und `ActionResolution` (#53)
- [x] Task 3: `GestureActionDispatcher` (#53)
- [x] Task 4: Kürzeltext aus `ActionShortcut` ableiten (#52)
- [x] Task 5: Deutsche Namen und VoiceOver-Texte (#52)
- [x] Task 6: Katalog geplanter Aktionen (#56)
- [x] Task 7: Übersichtsmodell `GestureOverview` (#52, #56)
- [ ] Task 8: Schalter-API in `SettingsModel` (#53)
- [ ] Task 9: Gesten-Tab `GesturesSettingsPane` (#52, #53, #56)
- [ ] Task 10: Gesten-Tab einhängen, Fenster vergrößern (#52, #56)
- [ ] Task 11: Abgeschaltete Aktionen im Hot Path überspringen (#53)
- [ ] Task 12: Doku nachziehen (#53)
- [ ] Task 13: Abschlussprüfung und manueller Test auf echtem Mac (plan.md, Task 13)
