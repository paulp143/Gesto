# Plan: Issue #71 – Geste per Aufnehmen neu zeichnen (global)

> **Status:** Bereit, **wartet auf den Abschluss von #72** (`tasks/plan.md`, Branch `feat/72-action-per-gesture`). Separat gespeichert, solange ein anderer Agent an #72 arbeitet. Wenn #72 fertig ist: diese Datei nach `tasks/plan.md` und `tasks/todo-71.md` nach `tasks/todo.md` übernehmen (vorher den #72-Plan nach `tasks/archive/` verschieben).
> Alle #72-Symbole unten sind aus `tasks/plan.md` übernommen, nicht aus Code. Weichen die finalen #72-Namen ab, nur die Namen anpassen, die Semantik bleibt.

## Ziel

Standardgesten und eigene globale Gesten lassen sich im Einstellungsfenster neu zeichnen. Jede Zeile der Liste „Global“ bekommt „Aufnehmen“; die gezeichnete Geste ersetzt die Geste der Zeile, die Aktion bleibt.

Akzeptanzkriterien (Issue #71):
- Button „Aufnehmen“ je Geste, Geste mit rechter Maustaste zeichnen, Übernahme der erkannten Richtungen
- Konflikte werden mit Hinweis „bereits belegt mit …“ abgelehnt, nichts wird still überschrieben
- Abbrechen per Button oder Escape bei aktivem Fenster
- Neu aufgenommene Gesten wirken nach dem Speichern sofort

## Architekturentscheidungen

| Punkt | Entscheidung | Begründung |
|---|---|---|
| Semantik | Neu zeichnen = **Verschieben** der Aktion (`ActionReference`) von der alten auf die neue Geste | Die Aktion bleibt, nur die Geste ändert sich |
| Core | Eine atomare Mutation `GestoSettings.moveGlobalBinding(from:to:defaults:) -> Bool`, gebaut aus #72s `setGlobalBinding` | Ein `store.update` = ein Speichern, ein `onChange`; alle Prüfungen vor der ersten Änderung, kein halber Zustand |
| Normalisierung | Standardgeste als Quelle → `.removed`; hinzugefügte Quelle → Eintrag weg; Ziel ist Standardgeste mit derselben Aktion → Override weg | Kommt aus `setGlobalBinding` (#72) |
| Ziel = Quelle | Kein Schreiben, Hinweis „Gespeichert …“ | Idempotent wie #72 |
| Ziel hat schon **dieselbe** Aktion | Abgelehnt: „X löst „Y“ schon aus. Nichts wurde geändert.“ | Annehmen würde die Zeile still löschen; Entfernen bleibt explizit über „…“ → „Entfernen“ |
| Ziel hat eine **andere** Aktion | Abgelehnt mit `conflictHint` („… ist bereits belegt mit „…“. Nichts wurde geändert.“) | Akzeptanzkriterium |
| Ziel hat unbekanntes eigenes Kürzel | Als belegt behandelt (Konflikt „Unbekanntes Kürzel“) | `globalBindings` lässt tote IDs weg, `evaluate` sähe sonst eine freie Geste |
| Rückfrage aus #72 (zweite Geste) | Gilt **nicht** beim Verschieben | Anzahl der Gesten der Aktion bleibt gleich |
| Entfernte Zeilen, `.missingShortcut`-Zeilen | Kein „Aufnehmen“-Button | Erst „Wiederherstellen“; tote Referenz hat keine Aktion |
| Modell | `GlobalBindingsSettingsModel.recordingTarget: Hint.Target?` ersetzt gespeichertes `isRecording`; `isRecording` bleibt berechnet | #72-Code und -Tests kompilieren unverändert; genau eine Aufnahme gleichzeitig |
| Hot Path | Unverändert; Wirkung über #72s `applyGlobalBindings` → `ProfileSwitcher.replaceGlobalBindings` | Keine Performancekosten |
| Unverändert | `GestureAssignment.swift`, `AppDelegate.swift`, `AppMenuSettingsPane.swift` (liest Gesten des App-Menüs schon dynamisch, #72 Task 12), `GestoMac/project.yml` (keine neue Quelldatei; Testverzeichnis ist komplett eingebunden, `project.yml:63`) | |

Belege im bestehenden Code: Aufnahmemuster mit Sitzungszähler und Escape `GestoMac/Sources/GestoMac/SystemFunctionsSettingsSection.swift:26-28, 87-113, 121-122, 191-196` (wird in #72 nach `GlobalBindingsSettingsModel` portiert); `beginCapture` liefert `false` ohne Tap `GestureCaptureController.swift:42-48`, Ergebnis eine Main-Actor-Runde später `:45`; Aufnahme hat im Tap Vorrang vor dem App-Menü `MacGestureEventTap.swift:205-213`; Fenster schließen bricht ab `AppDelegate.swift:186-190`; `SettingsStore.update` feuert nur bei echter Änderung genau einmal `SettingsStore.swift:19-31`; Testhilfen `FakeGestureCaptureSource` `SettingsTestDoubles.swift:85-111`, `InMemorySettingsStorage` `:7`, `settle()` `SystemFunctionSettingsModelTests.swift:27-29`.

## Feste Konventionen

- Branch `feat/71-rerecord-global-gesture` von der fertigen `feat/72-action-per-gesture`. Commits Englisch, Imperativ, Trailer `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Dateien einzeln adden. **Nie committen:** `tasks/*`, `GestoMac/Signing.xcconfig`, `*.xcscheme`, `CLAUDE.md`.
- Code/Bezeichner Englisch, UI-Texte Deutsch. Swift Testing. Kein `@unchecked Sendable`/`nonisolated(unsafe)`, keine unterdrückten Warnungen.
- **Core-Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Mac-Verifikation:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test 2>&1 | tail -30` (erwartet `** TEST SUCCEEDED **`)
- Notation in Tests: `←` = `Gesture(.left)`, `←↓` = `Gesture(.left, .down)` usw.; `let defaults = ActionMap.globalDefaults` (← back, → forward, ↑← undo, ↑→ redo, ↓→ closeWindow, ↑↓ openSettings, ↓ openAppMenu).

---

### Task 0: Voraussetzungen prüfen und Branch anlegen

- **Schritte:**
  1. `tasks/todo.md` (#72) ist vollständig abgehakt bis auf die manuelle Prüfung; sonst stoppen und nachfragen.
  2. `git status --short` zeigt nur Änderungen in `tasks/`; `git config user.email` = `283554802+paulp143@users.noreply.github.com`.
  3. Pläne umhängen: `tasks/plan.md` → `tasks/archive/72-action-per-gesture-plan.md`, `tasks/todo.md` → `tasks/archive/72-action-per-gesture-todo.md`; `tasks/plan-71.md` → `tasks/plan.md`, `tasks/todo-71.md` → `tasks/todo.md`.
  4. `git switch feat/72-action-per-gesture && git switch -c feat/71-rerecord-global-gesture`.
  5. Prüfen, dass es diese #72-Symbole gibt (`grep -rn` in `GestoCore/Sources` und `GestoMac/Sources`): `setGlobalBinding`, `globalReference(for:`, `boundAction(for:`, `globalGestures(for:`, `GlobalBindingsSettingsModel`, `recordingHint`, `conflictHint`, `savedHint(gesture:actionTitle:)`, `GlobalBindingsSection`, `evaluate(_ capture: GestureCapture, for action: BoundAction`. Fehlt eins: stoppen und nachfragen.
  6. Beide Verifikationen grün (Baseline).
- **Akzeptanzkriterien:**
  - [ ] Branch existiert, Baseline grün

---

### Task 1: Core – `moveGlobalBinding(from:to:defaults:)`

- **Zweck & Ziel:** Atomares Verschieben einer globalen Bindung auf eine andere Geste.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/GlobalBindings.swift` (Extension `GestoSettings`, nach `resetAllGlobalBindings`)
  - Erstellen (Test): `GestoCore/Tests/GestoCoreTests/GlobalBindingMoveTests.swift`
- **Imports (Test):** `import Testing`, `@testable import GestoCore`; für Test 14 zusätzlich `import Foundation`.
- **Schnittstelle:**

```swift
/// Moves the binding of `source` to `target` (issue #71): the row of `source` is re-drawn as
/// `target`. Normalizes like `setGlobalBinding`: a default `source` becomes a `.removed`
/// tombstone, an added `source` disappears, and a `target` whose default is the same action is
/// restored to its default (no override). Never overwrites or merges: returns `false` and changes
/// nothing if `target` is empty or equal to `source`, if `source` has no effective binding or only
/// an unknown user shortcut, or if `target` already has any effective binding (same action
/// included). Settings changes only, never per gesture.
@discardableResult
public mutating func moveGlobalBinding(from source: Gesture, to target: Gesture, defaults: ActionMap) -> Bool
```

- **Logik (alle Prüfungen vor der ersten Änderung):**

```swift
guard !target.isEmpty, source != target,
      let reference = globalReference(for: source, defaults: defaults),
      boundAction(for: reference) != nil,
      globalReference(for: target, defaults: defaults) == nil else { return false }
setGlobalBinding(nil, for: source, defaults: defaults)
setGlobalBinding(reference, for: target, defaults: defaults)
return true
```

- **Randfälle:** ohne die Prüfung `boundAction != nil` würde eine tote Quelle entfernt, während das Schreiben des Ziels nichts tut (Datenverlust) – deshalb die Prüfung.
- **Tests (`@Suite("Global binding move")`, `var s = GestoSettings()`):**
  1. ← → ←↓ (frei): `true`; `s.globalBindingOverrides == [←: .removed, ←↓: .bound(.builtIn(.back))]`; `s.globalBindings(defaults:).action(for: ←↓) == .builtIn(.back)`, `action(for: ←) == nil`
  2. Hinzugefügte Quelle (Override ↓← = `.bound(.system(.volumeUp))`) → ↑↓↑: Eintrag ↓← weg, ↑↓↑ = `.bound(.system(.volumeUp))`
  3. Geänderte Standardgeste (↑← = redo per `setGlobalBinding`) → ↓←: ↑← `.removed`, ↓← `.bound(.builtIn(.redo))`
  4. ← entfernt und ←↓ = back hinzugefügt; Verschieben ←↓ → ←: `true`, `globalBindingOverrides == [:]`
  5. Ziel = Quelle → `false`, unverändert
  6. Leeres Ziel (`Gesture([])`) → `false`, unverändert
  7. Ziel mit anderer Aktion (← → →) → `false`, unverändert
  8. Ziel mit derselben Aktion (←↓ = back hinzugefügt, ←↓ → ←) → `false`, unverändert
  9. Quelle entfernt (← `.removed`) bzw. Quelle ungebunden (↑↓↑) → `false`
  10. Quelle mit unbekannter Shortcut-ID → `false`, unverändert
  11. Ziel mit Override auf unbekannte Shortcut-ID → `false`, unverändert
  12. ↓ (openAppMenu) → ←↓: `globalGestures(for: .builtIn(.openAppMenu), defaults:) == [←↓]`; `ActionResolver(bindings: s.globalBindings(defaults:)).resolve(←↓).opensMenu == true`, `resolve(↓).opensMenu == false`
  13. `disabledActions` (vorher `[.undo]`) und `userShortcuts` (ein Eintrag) nach dem Verschieben unverändert
  14. Round-Trip: `GestoSettings.decoded(from: try s.encodedData()) == s` nach Verschieben (überlebt Neustart)
  - Für „unverändert“: `let before = s` vor dem Aufruf, danach `#expect(s == before)`.
- **Verifikation:** Core-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Signatur wie oben, 14 Tests grün
- **Commit:** `Add move of a global binding to another gesture`

---

### Task 2: `SettingsModel.moveGlobalBinding`

- **Zweck & Ziel:** Verschieben in einem einzigen Schreibvorgang aus dem UI-Modell.
- **Betroffene Dateien:** `GestoMac/Sources/GestoMac/SettingsModel.swift`, Test `GestoMac/Tests/GestoMacTests/SettingsModelTests.swift`
- **Schnittstelle (nach `resetAllGlobalBindings`):**

```swift
/// Moves the binding of `source` to `target` (issue #71) in one write. Writing persists and
/// reaches the profile switcher through `onChange`; nothing changes if the core refuses the move.
func moveGlobalBinding(from source: GestoGesture, to target: GestoGesture, defaults: ActionMap) {
    store.update { $0.moveGlobalBinding(from: source, to: target, defaults: defaults) }
}
```

- **Tests:**
  1. ← → ←↓: `onChange` genau einmal, Spiegel geändert; neuer `SettingsStore` + `SettingsModel` auf demselben `InMemorySettingsStorage` liest den Zustand
  2. Abgelehntes Verschieben (← → →): kein `onChange`, Spiegel unverändert
- **Verifikation:** Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Tests grün
- **Commit:** `Expose global binding move in the settings model`

---

### Task 3: Modell – Aufnahmeziel und Neu-Zeichnen

- **Zweck & Ziel:** `GlobalBindingsSettingsModel` nimmt für eine Zeile oder für „Neue Geste für“ auf und verschiebt bei Erfolg.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/GlobalBindingsSettingsModel.swift`
  - Erstellen (Test): `GestoMac/Tests/GestoMacTests/GlobalBindingsReRecordingTests.swift`
  - Ändern (Test): `GestoMac/Tests/GestoMacTests/GlobalBindingsSettingsModelTests.swift` – **nur** im bestehenden Test „Aufnahme akzeptiert und gespeichert“ vor dem `settle()` `#expect(model.recordingTarget == .newBinding)` ergänzen. Nichts löschen.
- **Schnittstellen:**

```swift
/// What the running recording assigns its result to: a row's gesture (issue #71) or the
/// "Neue Geste für" row (issue #72). `nil` if no recording runs.
private(set) var recordingTarget: Hint.Target?
/// `true` while a recording runs. Every edit control is disabled meanwhile.
var isRecording: Bool { recordingTarget != nil }   // ersetzt die gespeicherte Eigenschaft

/// Records a new gesture for `newBindingAction`, or cancels that recording (issue #72).
func toggleRecording() { toggleRecording(for: .newBinding) }
/// Starts recording for `target`, or cancels if `target` is the one recording. A row whose
/// gesture cannot be re-drawn (removed, unknown shortcut, no binding) starts nothing.
func toggleRecording(for target: Hint.Target)
/// `true` if the row of `gesture` can be re-drawn: it has an effective reference with a bound action.
func canRecord(_ gesture: GestoGesture) -> Bool

// in struct Row (berechnet, Init unverändert):
/// Rows the user can re-draw (issue #71). Removed rows are restored first.
var isRecordable: Bool { state == .standard || state == .changed || state == .added }

// German texts
static func sameActionHint(gesture: String, actionTitle: String) -> String
    // "\(gesture) löst „\(actionTitle)“ schon aus. Nichts wurde geändert."
static func recordAccessibilityLabel(gesture: GestoGesture) -> String
    // "Geste \(GesturePresentation.accessibilityLabel(for: gesture)) neu aufnehmen"
static let cancelRecordingAccessibilityLabel = "Aufnahme abbrechen"
static let footer = "Wähle für jede Geste eine Aktion oder zeichne sie mit „Aufnehmen“ neu. Eine bereits belegte Geste wird abgelehnt. In Apps mit eigenem Profil (z. B. VS Code, Finder) gilt dort die Geste des Profils."
    // ersetzt den #72-Footer

private func finish(_ result: GestureCapture, target: Hint.Target, session current: Int)
private func finishNewBinding(_ result: GestureCapture)          // bisheriger #72-Rumpf von finish, unverändert
private func finishReRecording(_ result: GestureCapture, source: GestoGesture)
```

- **Logik:**
  1. `canRecord(g)`: `guard let ref = settings.settings.globalReference(for: g, defaults: defaults) else { return false }; return settings.settings.boundAction(for: ref) != nil`.
  2. `toggleRecording(for target:)`:
     1. `if recordingTarget == target { cancelRecording(); return }`
     2. `if case .row(let g) = target, !canRecord(g) { return }`
     3. `session += 1; let current = session; hint = nil; pendingDuplicate = nil`
     4. `let started = capture.beginCapture { [weak self] result in self?.finish(result, target: target, session: current) }`
     5. `guard started else { recordingTarget = nil; hint = Hint(target: target, text: Self.unavailableHint, isError: true); return }`
     6. `recordingTarget = target`
  3. `cancelRecording()`: `session += 1; guard recordingTarget != nil else { return }; capture.cancelCapture(); recordingTarget = nil; hint = nil`.
  4. `finish`: `guard current == session, recordingTarget == target else { return }`; `recordingTarget = nil`; `switch target { case .newBinding: finishNewBinding(result); case .row(let source): finishReRecording(result, source: source) }`.
  5. Alle bisherigen Stellen, die `isRecording = …` setzen, auf `recordingTarget` umstellen; Lesestellen (`guard !isRecording`) bleiben.
  6. `finishReRecording(result, source)`:
     1. `guard let reference = settings.settings.globalReference(for: source, defaults: defaults), let action = settings.settings.boundAction(for: reference) else { hint = Hint(target: .row(source), text: Self.interruptedHint, isError: true); return }` (defensiv)
     2. `let title = ActionPresentation.title(for: reference, userShortcuts: settings.userShortcuts)`
     3. `switch GestureAssignment.evaluate(result, for: action, replacing: source, globalBindings: settings.globalBindings(defaults: defaults))`:
        - `.accepted(let g) where g == source` → kein Schreiben; `hint = Hint(target: .row(source), text: Self.savedHint(gesture: g.description, actionTitle: title), isError: false)`
        - `.accepted(let g)`: `if let occupied = settings.settings.globalReference(for: g, defaults: defaults)` → kein Schreiben; `occupied == reference` → `sameActionHint(gesture: g.description, actionTitle: title)`, sonst `conflictHint(gesture: g.description, actionTitle: ActionPresentation.title(for: occupied, userShortcuts: settings.userShortcuts))`; beide `isError: true`, Target `.row(source)`. Sonst: `settings.moveGlobalBinding(from: source, to: g, defaults: defaults)`; `hint = Hint(target: .row(g), text: Self.savedHint(gesture: g.description, actionTitle: title), isError: false)`; `Self.logger.info("Re-recorded \(source.description, privacy: .private) as \(g.description, privacy: .private)")`. **Keine** Rückfrage.
        - `.conflict(let g, let existing)` → `conflictHint(gesture: g.description, actionTitle: ActionPresentation.title(for: existing))`, Fehler, `.row(source)`
        - `.noGesture` / `.tooManyDirections` / `.interrupted` → `noGestureHint` / `tooManyHint` / `interruptedHint`, Fehler, `.row(source)`
- **Randfälle:** später Callback nach Abbrechen/Neustart/Fenster schließen → durch `session` und `recordingTarget == target` verworfen. Während einer Aufnahme bleiben `setAction`, `removeBinding`, `resetBinding`, `resetAll` gesperrt (#72-Guards).
- **Tests (`@Suite("Global bindings re-recording")`; Fixture aus #72s `GlobalBindingsSettingsModelTests` kopieren: `FakeGestureCaptureSource`, `settle()`, `SettingsModel` mit `InMemorySettingsStorage`, `onChange`-Zähler):**
  1. `toggleRecording(for: .row(←))` → `recordingTarget == .row(←)`, `isRecording`, `beginCount == 1`; liefere ←↓, `settle()` → Overrides wie Core-Test 1; Zeilen enthalten ← `.removed` und ←↓ `.added`; `hint == Hint(target: .row(←↓), text: "Gespeichert: ←↓ für „Zurück“.", isError: false)`; `pendingDuplicate == nil`; `recordingTarget == nil`
  2. Gleiche Geste ← gezeichnet → `onChange`-Zähler 0, Hinweis „Gespeichert …“ an `.row(←)`
  3. Konflikt: ← neu zeichnen, → liefern → `Hint(target: .row(←), text: "→ ist bereits belegt mit „Vorwärts“. Nichts wurde geändert.", isError: true)`, nichts gespeichert
  4. Dieselbe Aktion: ←↓ = back vorab per `settings.setGlobalBinding`; ←↓ neu zeichnen, ← liefern → `"← löst „Zurück“ schon aus. Nichts wurde geändert."`, Fehler, unverändert
  5. Totes Ziel: Override mit unbekannter Shortcut-ID auf ↓← vorab (direkt über `GestoSettings` im Storage); ← neu zeichnen, ↓← liefern → Konflikthinweis mit „Unbekanntes Kürzel“, unverändert
  6. Klick / Überlauf / unterbrochen → `noGestureHint` / `tooManyHint` / `interruptedHint` an `.row(←)`, unverändert
  7. `canCapture = false` → `unavailableHint` an `.row(←)`, `recordingTarget == nil`
  8. Gleiche Zeile zweimal → abgebrochen, `cancelCount == 1`; Ergebnis geliefert, dann `cancelRecording()` vor `settle()` → nichts gespeichert, `hint == nil`
  9. Ältere Sitzung ignoriert: Zeile ← gestartet, Ergebnis geliefert, abbrechen, `toggleRecording()` → nach `settle()` nichts gespeichert, `recordingTarget == .newBinding`
  10. Entfernte Zeile (↓ `.removed`) und `.missingShortcut`-Zeile: `toggleRecording(for: .row(↓))` → `beginCount` unverändert, `canRecord(↓) == false`; `canRecord(row.gesture) == row.isRecordable` für alle Zeilen einer Fixture mit allen fünf Zuständen
  11. Während Zeile ← aufnimmt: `setAction`, `removeBinding`, `resetBinding`, `resetAll` ändern nichts
  12. Start einer Zeilenaufnahme löscht `pendingDuplicate` (vorher per `setAction(.builtIn(.redo), for: ↑←)` erzeugt)
  13. ↓ neu als ←↓ → `globalGestures(for: .builtIn(.openAppMenu), defaults:) == [←↓]` und `AppMenuSettingsPane.intro(gestures: [←↓])` enthält „←↓“
  14. Neuer `SettingsModel` auf demselben Storage zeigt die verschobenen Zeilen
- **Verifikation:** Mac-Verifikation; alle #72-Modelltests bleiben unverändert grün.
- **Akzeptanzkriterien:**
  - [ ] Signaturen und Texte wie oben, 14 neue Tests grün, #72-Tests grün
- **Commit:** `Re-record a global gesture from its row`

---

### Task 4: View – „Aufnehmen“ in jeder Zeile

- **Zweck & Ziel:** Button pro Zeile, Escape bricht ab, Hinweise unter der Zeile.
- **Betroffene Dateien:** `GestoMac/Sources/GestoMac/GlobalBindingsSection.swift`, Test `GestoMac/Tests/GestoMacTests/GesturesSettingsPaneTests.swift`
- **Layout `GlobalBindingRowView` (nicht entfernte Zeilen):**
  1. `private var isRecordingThisRow: Bool { model.recordingTarget == .row(row.gesture) }`
  2. Reihenfolge im `HStack`: Badge, Picker, Caption, `Spacer()`, Kürzeltext, **Aufnahme-Button**, Schalter, „…“-Menü.
  3. Aufnahme-Button nur `if row.isRecordable`:
     - `isRecordingThisRow`: `Button(GlobalBindingsSettingsModel.cancelButton) { model.toggleRecording(for: .row(row.gesture)) }.keyboardShortcut(.cancelAction).accessibilityLabel(GlobalBindingsSettingsModel.cancelRecordingAccessibilityLabel)`
     - sonst: `Button(GlobalBindingsSettingsModel.recordButton) { model.toggleRecording(for: .row(row.gesture)) }.disabled(model.isRecording).accessibilityLabel(GlobalBindingsSettingsModel.recordAccessibilityLabel(gesture: row.gesture))`
     - beide `.controlSize(.small)`
  4. `HStack` in `VStack(alignment: .leading, spacing: 4)` (wie `SystemFunctionsSettingsSection.swift:181-213`); darunter `if isRecordingThisRow { Text(GlobalBindingsSettingsModel.recordingHint).font(.callout).foregroundStyle(.secondary) }`, dann der bestehende Zeilenhinweis. `.accessibilityElement(children: .contain)` und Label aus #72 bleiben.
- **Entfernte und `.missingShortcut`-Zeilen:** kein Aufnahme-Button.
- **`NewBindingRowView`:** Beschriftung und `.keyboardShortcut(.cancelAction)` hängen an `model.recordingTarget == .newBinding` (nicht an `isRecording`); Button `.disabled(model.isRecording && model.recordingTarget != .newBinding)`; `recordingHint` nur bei `.newBinding`. Damit gibt es immer höchstens eine `.cancelAction`.
- **Footer:** neuer Text aus Task 3.
- **Tests (wie bestehende Pane-Layout-Tests, `NSHostingController`, Größe > 0):**
  1. „lays out while a row is being recorded“ (Fake-Capture, `toggleRecording(for: .row(←))` vor dem Layout)
  2. „lays out after a re-recorded default“ (← `.removed`, ←↓ = back)
- **Verifikation:** Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Jede aufnehmbare Zeile hat „Aufnehmen“, Escape bricht ab, Tests grün, keine Warnungen
- **Commit:** `Add a record button to every global gesture row`

---

### Task 5: Dokumentation

- **Dateien:** `gesto_features.md`, `README.md` (Deutsch, Stil der Dateien übernehmen)
- **Inhalt:** „Aufnehmen“ je Zeile zeichnet die Geste neu, die Aktion bleibt; belegte Gesten werden abgelehnt (auch wenn sie schon dieselbe Aktion auslösen); entfernte Zeilen erst wiederherstellen; keine Rückfrage beim Neu-Zeichnen; wirkt sofort; Escape bricht ab. #71 als umgesetzt markieren.
- **Verifikation:** beide Verifikationen grün.
- **Commit:** `Document re-recording of global gestures`

---

### Manuelle Prüfung (Nutzer, signierter Build)

1. ← als ←↓ neu zeichnen → ←↓ geht zurück, ← tut nichts, Zeile ← zeigt „entfernt“.
2. Für Zeile ← die Geste → zeichnen → Konflikthinweis, nichts ändert sich.
3. Escape während einer Aufnahme bricht ab.
4. ↓ als ←↓ neu zeichnen → App-Menü öffnet mit ←↓, Tab „App-Menü“ nennt ←↓.
5. Neustart → Änderung bleibt.
