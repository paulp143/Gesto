# Plan: Issue #76 – Sondertasten für Tastenkürzel, Issue #77 – Bestätigungsgeste für „App beenden“

> **Status:** Bereit. #75 ist umgesetzt (Branch `feat/75-record-shortcuts`, noch nicht gemergt). Der fertige #75-Plan liegt in `tasks/archive/75-record-shortcuts-plan.md`.
> Reihenfolge: erst #76 (Tasks 0–7), dann #77 (Tasks 8–17). Zwei Branches, zwei PRs.

## Ziel

**#76:** Gesto sendet Pfeiltasten, Tab, Leertaste, Escape, Bild auf/ab und Pos1/Ende als Teil eines Tastenkürzels. Sie sind im Tastendruck-Feld (#75) aufnehmbar und in Profil-JSON nutzbar.
Akzeptanzkriterien: Sondertasten im Tastendruck-Feld wählbar · Tasten-Codes über das aktuelle Layout aufgelöst (#43) · Tests für jede Sondertaste mit mehreren Layouts.

**#77:** „App beenden“ (⌘Q) bekommt eine Bestätigungsgeste.
Akzeptanzkriterien: HUD zeigt „Zum Beenden bestätigen: …“ · nur die Bestätigungsgeste beendet, jeder andere Strich bricht ab · kein Zeitlimit, kein Timer · Bestätigungsgeste in den Einstellungen änderbar und abschaltbar.

## Entscheidungen des Nutzers (2026-11-15, fest)

1. Sondertasten: ←→↑↓, Tab, Leertaste, Esc, Bild auf/ab, Pos1/Ende. **Kein** Return.
2. Pfeile, Esc, Bild auf/ab, Pos1/Ende gehen **ohne** ⌘/⌃. Leertaste und Tab brauchen ⌘ oder ⌃. Druckbare Tasten unverändert (⌘/⌃ nötig).
3. ⌘Leertaste und ⌘Tab werden angenommen (nicht reserviert). `SystemShortcuts.reserved` bleibt unverändert (⌘Q bleibt für eigene Kürzel gesperrt).
4. Einfaches Esc bricht die Aufnahme weiter ab. Esc mit Modifier (⇧⎋, ⌥⎋, ⌃⎋, ⌘⎋) ist aufnehmbar. Ein einfaches ⎋ bleibt in Profil-JSON gültig.
5. ⌘Tab/⌘Leertaste erreichen die Aufnahme wahrscheinlich nicht (Systemkürzel). Akzeptiert und dokumentiert. Die Aktionen „Spotlight“ und „App wechseln“ kommen in ein **Folge-Issue** (nicht Teil dieses Plans).
6. „App beenden“ ist eine neue **eingebaute Aktion** `quitApp`, global standardmäßig auf **↑↓↑←**. Bestätigung standardmäßig **an** mit **↑↓↑→**.
7. Eine offene Bestätigung bricht ab bei: jedem anderen Strich, einem einfachen Rechtsklick, einem Wechsel der aktiven App. Der HUD-Hinweis bleibt bis Bestätigung/Abbruch, **kein Timer**.
8. Einstellungen: Zeile „Bestätigungsgeste“ im Tab „Gesten“ mit Schalter und „Neu aufnehmen“ (wie #71). Darf nicht gleich einer globalen Beenden-Geste sein.

## Bestand (geprüft)

- `KeyCombination.key: Character`, `supportedKeys`, ⌘/⌃ Pflicht ([KeyCombination.swift:32-51](../GestoCore/Sources/GestoCore/KeyCombination.swift)).
- Profil- und gespeicherte Kürzel laufen durch `ShortcutFieldDecoder.decode` ([JSONValue.swift:37-68](../GestoCore/Sources/GestoCore/JSONValue.swift)); Fehlertext `unsupportedKey` in [ProfileLoadError.swift:69-70](../GestoCore/Sources/GestoCore/ProfileLoadError.swift), festgenagelt in `ProfileLoadErrorTests.swift:25`; `unknownAction` listet `GestureAction.allCases` (`ProfileLoadErrorTests.swift:22`).
- `UserShortcut` codiert `String(shortcut.keys.key)` ([UserShortcut.swift:58-62](../GestoCore/Sources/GestoCore/UserShortcut.swift)), dekodiert über den Profil-Decoder (`:31-45`).
- `ShortcutRecorder.evaluate(character:modifiers:)` und `SystemShortcuts` ([ShortcutRecorder.swift](../GestoCore/Sources/GestoCore/ShortcutRecorder.swift)).
- Stellen, die `.key` als `Character` lesen: `UserShortcut.swift:61`, `ActionShortcut.swift:91,93`, `UserShortcutsSettingsModel.swift:262`, Tests `KeyCombinationTests.swift:22`, `ShortcutRecorderTests.swift:57,80`.
- `KeyboardLayoutResolver.keyCode(for: ActionShortcut, …)` gibt bei leerem `characters` direkt `fallbackKeyCode` zurück ([KeyboardLayoutResolver.swift:23-32](../GestoMac/Sources/GestoMac/KeyboardLayoutResolver.swift)) → Haken für feste Codes.
- `CGEventBridge.postKeystroke` setzt exakt die übergebenen Flags, keine Modifier-Events ([CGEventBridge.swift:114-130](../GestoMac/Sources/GestoMac/CGEventBridge.swift)).
- `ShortcutKeyMonitor.keyEvent`: einfaches Esc → `.escape`; `.numericPad` → Zeichen `nil` (Pfeile tragen `.numericPad`!) ([ShortcutKeyMonitor.swift:64-77](../GestoMac/Sources/GestoMac/ShortcutKeyMonitor.swift)).
- `GestureAction` hat 7 Fälle; `ActionMap.globalDefaults` 7 Einträge ([ActionMap.swift:18-26](../GestoCore/Sources/GestoCore/ActionMap.swift)). Globale Belegungen sind Diffs gegen die Defaults ([GlobalBindings.swift:34-45,119-139](../GestoCore/Sources/GestoCore/GlobalBindings.swift)) → **ein neuer Default erreicht bestehende Nutzer automatisch**, gespeicherte Overrides gewinnen.
- `GestureActionDispatcher.apply` kopiert nur `disabledActions`, `dispatch` löst auf und führt aus ([GestureActionDispatcher.swift:18-33](../GestoCore/Sources/GestoCore/GestureActionDispatcher.swift)). Viele Tests vergleichen den Rückgabewert mit `ActionResolution` → **Rückgabetyp bleibt `ActionResolution`**, nur neue Fälle.
- `MacGestureEventTap.process`: Feedback **vor** `onGesture` (`:195-196` vs. `:221`), Capture-Zweig `:205-211`, Menü-Zweig `:212-222`, `replayClick` ohne Callback ([MacGestureEventTap.swift:181-225](../GestoMac/Sources/GestoMac/MacGestureEventTap.swift)).
- `GestureFeedbackController`: 600-ms-Linger über `OneShotTimer` (`:112-130`), `endLinger` `:105-110`, `isStrokeVisible` `:40`. Testdoubles `RecordingFeedbackSurface`, `ManualOneShotTimer` ([FeedbackTestDoubles.swift:14-56](../GestoMac/Tests/GestoMacTests/FeedbackTestDoubles.swift)).
- `AppActivationCoordinator.handleAppActivation` ([AppActivationCoordinator.swift:40-54](../GestoMac/Sources/GestoMac/AppActivationCoordinator.swift)); Test-Harness mit benannten Argumenten (`AppActivationCoordinatorTests.swift:16-31`).
- `AppDelegate` (nicht im Testtarget): `feedbackLabel` `:83-95`, `feedbackHints` `:100-105`, `opensMenu` `:156`, `onGesture` `:166-171`, `onStatusChange` `:180-184`, `onChange → dispatcher.apply` `:197-202`, `activationCoordinator` `:108-118`.
- `GlobalBindingsSettingsModel`: `isRecording` `:55`, Aufnahme `:351-372`, `cancelRecording` `:374-380`, Hinweise `:78-92`, `choiceGroups` listet alle `GestureAction` außer `openAppMenu` (`:253-260`) → `quitApp` erscheint automatisch im Aktions-Menü. `Hint.Target` wird mit `AppProfilesSettingsModel` und `BindingListModel` geteilt → **keinen Fall hinzufügen**.
- `GestureCaptureController.beginCapture` ersetzt eine laufende Aufnahme ohne Abschluss (`:10-12,42-48`) → nie zwei Aufnahmen gleichzeitig.
- `typealias GestoGesture = Gesture` ([SettingsModel.swift:6](../GestoMac/Sources/GestoMac/SettingsModel.swift)); `Gesture.description` = Pfeile (`Gesture.swift:32`); `globalGestures(for:defaults:)` (`GlobalBindings.swift:111`); `LossyGesture.gesture(fromNames:)` (`BindingOverride.swift:28`); `RecognizerConfiguration.defaultMaximumDirections = 8`.
- **Mac-Testtarget ohne Host-App:** getestete Quelldateien stehen einzeln in [GestoMac/project.yml:62-120](../GestoMac/project.yml). Neue Mac-Quelldatei dort eintragen und `xcodegen generate`. Testdateien unter `Tests/GestoMacTests` werden automatisch aufgenommen.
- `README.md` ist **englisch**; `gesto_features.md`, `gesten-standard-vorschlag.md` deutsch. `Profiles/` enthält nur Finder und VS Code (kein Brave).

## Architekturentscheidungen

### #76

| Punkt | Entscheidung | Begründung / verworfen |
|---|---|---|
| Kernmodell | `KeyCombination.key: ShortcutKey` mit `.character(Character)` / `.special(SpecialKey)`. `init?(key: Character, modifiers:)` behält exakt seine Bedeutung | Wenige Aufrufstellen ändern sich. Verworfen: Private-Use-Zeichen (unlesbar), separates optionales Feld (zwei Wahrheiten), `ExpressibleByStringLiteral` (mehrdeutige Inits) |
| JSON | Gleiches Schema `{"key": …, "modifiers": […]}`. `key` = ein unterstütztes Zeichen **oder** `SpecialKey`-Rohwert (`leftArrow`, `rightArrow`, `upArrow`, `downArrow`, `tab`, `space`, `escape`, `pageUp`, `pageDown`, `home`, `end`) | Kein Name hat Länge 1 → eindeutig. Alte Daten laden unverändert |
| Layout (#43) | Feste Carbon-Codes (`kVK_LeftArrow`=123, `kVK_RightArrow`=124, `kVK_DownArrow`=125, `kVK_UpArrow`=126, `kVK_Tab`=48, `kVK_Space`=49, `kVK_Escape`=53, `kVK_PageUp`=116, `kVK_PageDown`=121, `kVK_Home`=115, `kVK_End`=119). `ActionShortcut` mit `characters: []`, `fallbackKeyCode` = fester Code → `KeyboardLayoutResolver` liefert ihn auf jedem Layout | Carbon führt diese Codes als layoutunabhängig. Verworfen: `UCKeyTranslate` (liefert nur Steuerzeichen) |
| Implizite Flags | Pfeile: `.maskNumericPad` + `.maskSecondaryFn`; Bild auf/ab, Pos1, Ende: `.maskSecondaryFn`; Tab, Leertaste, Esc: keine | Wie echte Tastaturen, sonst greifen Menü-Kürzel teils nicht |
| Anzeige | ← → ↑ ↓ ⇥ ␣ ⎋ ⇞ ⇟ ↖ ↘ (z. B. „⌘⇥“, „⌘␣“, „⌥⌘←“, „⎋“) | Wie macOS-Menüs |
| Aufnahme | In `ShortcutKeyMonitor.keyEvent`: einfaches Esc → `.escape` (Abbruch), danach Key-Code → `.special` **vor** dem `.numericPad`- und Zeichenpfad | Entscheidung 4 |
| Mitgelieferte Profile | Keine neuen Gesten in #76 | Kein Brave-Profil vorhanden, eigenes Issue |

### #77

| Punkt | Entscheidung | Begründung / verworfen |
|---|---|---|
| Aktion | `GestureAction.quitApp` (Rohwert `"quitApp"`, Titel „App beenden“, sendet ⌘Q). Default `Gesture(.up, .down, .up, .left)` in `ActionMap.globalDefaults` | Keine Migration nötig (Diff-Modell). Legacy-Fold #25 überspringt Default-Gesten |
| Einstellung | `GestoSettings.quitConfirmation: QuitConfirmation(isEnabled: true, gesture: ↑↓↑→)`, feldweise tolerant dekodiert | Abwärtskompatibel |
| Zustand | Zustandsautomat in `GestureActionDispatcher` (GestoCore): `preview(_:)` (ohne Seiteneffekt), `dispatch(_:)`, `cancelPendingConfirmation()`, `pendingConfirmation`, `onPendingConfirmationChange` | Mit `swift test` testbar. Verworfen: Zustand im Mac-Layer (Schichtregel), neuer Rückgabetyp (bricht ~20 Tests) |
| Neue Auflösungen | `ActionResolution.awaitingConfirmation(Gesture)`, `.confirmationCancelled` – beide ohne `actionToPerform` | Additiv |
| Abbrechender Strich | **Bricht nur ab**, führt seine eigene Aktion nicht aus, öffnet kein Menü (`opensMenu` nutzt `preview`) | Reaktion auf modale Frage, Absicht unklar; einfacher testbar |
| Abbruchsignale (Mac) | (a) neuer Tap-Callback `onStrokeWithoutGesture` (einfacher Rechtsklick, verworfener Strich, Capture, Menü-öffnende Geste); (b) jeder App-Wechsel (`AppActivationCoordinator`, als erste Zeile); (c) Eingabestatus ≠ `.running`; (d) `apply(settings)` mit geänderter `quitConfirmation` | Verworfen: Abbruch bei `onTriggerPress` (feuert beim Down des Bestätigungsstrichs selbst) |
| Rechtsklick | Wird weiter durchgereicht (Kontextmenü öffnet sich) und bricht ab | Hot-Path-Entscheidung bleibt unverändert |
| Modalität | Während offen gewinnt die Bestätigungsgeste gegen jede Profil-/Globalbelegung | Konflikte mit anderen Gesten egal |
| Validierung | Nur beim Setzen: nicht leer, ≤ 8 Richtungen, nicht gleich einer **globalen** Geste mit `quitApp` | Profil-`quitApp` nicht geprüft; zur Laufzeit trotzdem eindeutig (zwei gleiche Striche beenden) |
| HUD | Dauerhafter Text in `GestureFeedbackController` (`showPersistentText`/`hidePersistentText`), bricht Linger ab, plant **nichts** | Kein Timer. Verworfen: Timer-Ausblendung |
| HUD-Label | Aus `preview`: „App beenden“ für die Bestätigungsgeste, „Beenden abgebrochen“ sonst. Keine Fortsetzungs-Hinweise während offen | |
| Einstellungs-UI | Zeile „Bestätigungsgeste“ in `GlobalBindingsSection` direkt unter der ersten Zeile mit „App beenden“ (sonst am Listenende). Zustand in `GlobalBindingsSettingsModel`; `isRecording` umfasst beide Aufnahmen | Ein Capture-Besitzer. Verworfen: eigenes Modell (zwei Aufnahmen ersetzen sich), neuer `Hint.Target`-Fall |
| Reset | „Alle Gesten auf Standard zurücksetzen“ lässt `quitConfirmation` unverändert (wie `disabledActions`) | |

## Datenfluss

**#76 Senden:** Geste → `dispatch` → `.custom(CustomAction(keys: KeyCombination(special: .rightArrow, modifiers: [.command, .option])))` → `MacShortcutActionPerformer` → `ActionShortcut(keys:)` (Sonderzweig: `characters = []`, `fallbackKeyCode = 124`, Flags ⌘⌥ + NumericPad + SecondaryFn) → `KeyboardLayoutResolver` liefert 124 → `CGEventBridge.postKeystroke`.

**#76 Aufnahme:** Klick „Kürzel aufnehmen“ → lokaler Monitor → `keyEvent`: einfaches Esc → `.escape`; Sondercode → `.special(k, m)`; Keypad → `.key(nil, m)`; sonst `.key(c, m)` → `handle` → `evaluate(special:)` bzw. `evaluate(character:)` → `apply(result, target:)`.

**#77:**
1. ↑↓↑← → Label via `preview` = „App beenden“. Up → Linger startet → `onGesture` → `dispatch` → `pendingConfirmation = ↑↓↑→` → Callback → `showPersistentText("Zum Beenden bestätigen: ↑↓↑→")` (Linger-Timer abgebrochen, kein neuer).
2. Nächster Strich: ↑↓↑→ → `dispatch` → pending `nil` → `hidePersistentText` (Linger läuft, blendet selbst aus) → ⌘Q. Andere Geste → `.confirmationCancelled`, nichts ausgeführt. Rechtsklick/verworfener Strich → `onStrokeWithoutGesture` → Abbruch, HUD weg.
3. App-Wechsel → Abbruch zuerst, dann Menü/Profil/Hilfeleiste. Status ≠ running → Abbruch. Einstellung geändert → `apply` → Abbruch.
4. Bestätigung aus → `.enabled(.builtIn(.quitApp))` → ⌘Q sofort. `quitApp` abgeschaltet → `.disabled`, kein Hinweis.

## Befehle

- **CORE:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **CORE-FILTER:** `cd /Users/paul/projects/Gesto/GestoCore && swift test --filter <SuiteStructName>`
- **MAC-ONE:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test -only-testing:GestoMacTests/<SuiteStructName>`
- **MAC-ALL:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build`

Jeder Task endet mit CORE grün und MAC-ALL grün (keine neuen Warnungen). Tests zuerst schreiben (rot), dann umsetzen (grün).

## Konventionen (gelten für jeden Task)

- Swift 6, strikte Concurrency, 4 Leerzeichen, Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`, `#require`). Bezeichner/Kommentare englisch, UI-Texte deutsch.
- GestoCore importiert nur Foundation; `PlatformPurityTests` bleibt grün.
- Bestehende Kommentare, Docstrings und Tests nicht löschen. Geänderte Erwartungen anpassen, keine Assertions entfernen.
- Commits: englisch, Imperativ, Dateien einzeln `git add`, Abschlusszeile `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. **Nie** committen: `tasks/*`, `GestoMac/Signing.xcconfig`, `*.xcscheme`, `CLAUDE.md`.
- Vor dem ersten Commit: `git config user.email` muss die GitHub-noreply-Adresse (`…@users.noreply.github.com`) sein.

---

# Issue #76 – Sondertasten

### Task 0: Branch für #76 anlegen

- **Zweck & Ziel:** Arbeit für #76 auf eigenem Branch, gestapelt auf #75.
- **Betroffene Dateien:** keine.
- **Schritte:**
  1. `cd /Users/paul/projects/Gesto && git status --short` – nur `tasks/*` darf geändert/unversioniert sein.
  2. `git checkout feat/75-record-shortcuts && git checkout -b feat/76-special-keys`
  3. `git config user.email` prüfen (noreply-Adresse). Falls nicht: stoppen und Nutzer fragen.
- **Verifikationsbefehl:** `git branch --show-current` → `feat/76-special-keys`; CORE grün.
- **Akzeptanzkriterien:**
  - [ ] Branch existiert, basiert auf `feat/75-record-shortcuts`
  - [ ] CORE grün vor der ersten Änderung

### Task 1: Core – Sondertasten im Tastenmodell

- **Zweck & Ziel:** `KeyCombination` kann eine Sondertaste tragen; Modifier-Regel nach Entscheidung 2.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/KeyCombination.swift` (Zeilen 32-51 ersetzen; `ShortcutModifiers` unverändert)
  - Ändern: `GestoCore/Sources/GestoCore/UserShortcut.swift:61`
  - Ändern (Kompilier-Shim): `GestoMac/Sources/GestoMac/ActionShortcut.swift:90-97`, `GestoMac/Sources/GestoMac/UserShortcutsSettingsModel.swift:262`
  - Testdateien: `GestoCore/Tests/GestoCoreTests/KeyCombinationTests.swift`, `ShortcutRecorderTests.swift`, `UserShortcutTests.swift`
- **Imports & Abhängigkeiten:** keine neuen.
- **Exakte Schnittstellen:**

```swift
/// Non-printable keys a shortcut may use (issue #76). Raw values are the stable JSON names in
/// profiles and stored settings. The platform layer maps each to a layout-independent key code.
public enum SpecialKey: String, CaseIterable, Hashable, Sendable {
    case leftArrow
    case rightArrow
    case upArrow
    case downArrow
    case tab
    case space
    case escape
    case pageUp
    case pageDown
    case home
    case end

    /// Space and Tab type text or move focus, so like printable keys they need ⌘ or ⌃.
    /// Arrows, Escape, Page Up/Down, Home and End are valid with any modifiers, including none.
    public var requiresCommandOrControl: Bool {
        switch self {
        case .space, .tab: true
        default: false
        }
    }
}

/// The key of a shortcut: one printable key of `KeyCombination.supportedKeys` or a special key.
public enum ShortcutKey: Hashable, Sendable {
    case character(Character)
    case special(SpecialKey)

    /// JSON name: the character itself ("r", "[") or the special key's raw value ("leftArrow").
    public var jsonName: String {
        switch self {
        case .character(let character): String(character)
        case .special(let key): key.rawValue
        }
    }

    /// Inverse of `jsonName`. Case-sensitive; `nil` for anything else ("F5", "Return", "R", "").
    public init?(jsonName: String) {
        if jsonName.count == 1, let character = jsonName.first, KeyCombination.isSupportedKey(character) {
            self = .character(character)
        } else if let key = SpecialKey(rawValue: jsonName) {
            self = .special(key)
        } else {
            return nil
        }
    }
}

/// One key plus modifiers, e.g. ⌃⌥⌘R or ⌘←. Printable keys of the US ANSI main block, Space and
/// Tab require command or control, so a profile can never type plain text into an app. Arrows,
/// Escape, Page Up/Down, Home and End need no modifier (issue #76).
public struct KeyCombination: Hashable, Sendable {
    /// Printable keys a profile may use, as typed without shift on a US layout.
    public static let supportedKeys = "abcdefghijklmnopqrstuvwxyz0123456789-=[]\\;',./`"

    public let key: ShortcutKey
    public let modifiers: ShortcutModifiers

    /// Printable key. `nil` unless `key` is in `supportedKeys` and `modifiers` contains `.command` or `.control`.
    public init?(key: Character, modifiers: ShortcutModifiers) {
        guard Self.isSupportedKey(key), !modifiers.isDisjoint(with: [.command, .control]) else { return nil }
        self.key = .character(key)
        self.modifiers = modifiers
    }

    /// Special key. `nil` only for Space or Tab without `.command` or `.control`.
    public init?(special: SpecialKey, modifiers: ShortcutModifiers) {
        if special.requiresCommandOrControl, modifiers.isDisjoint(with: [.command, .control]) { return nil }
        self.key = .special(special)
        self.modifiers = modifiers
    }

    /// Either kind; same rules as the two initializers above.
    public init?(key: ShortcutKey, modifiers: ShortcutModifiers) {
        switch key {
        case .character(let character): self.init(key: character, modifiers: modifiers)
        case .special(let special): self.init(special: special, modifiers: modifiers)
        }
    }

    /// The printable key, `nil` for a special key.
    public var character: Character? {
        if case .character(let character) = key { character } else { nil }
    }

    public static func isSupportedKey(_ key: Character) -> Bool {
        supportedKeys.contains(key)
    }
}
```

- **Schritt-für-Schritt:**
  1. Tests schreiben (unten), CORE-FILTER → rot (kompiliert nicht).
  2. `KeyCombination.swift` Zeilen 32-51 durch obigen Block ersetzen. Den bisherigen Doc-Kommentar der Struktur durch den neuen ersetzen (er beschreibt die neue Regel; Inhalt erweitert, nicht gekürzt).
  3. `UserShortcut.swift:61`: `String(shortcut.keys.key)` → `shortcut.keys.key.jsonName`.
  4. `ActionShortcut.swift` `init?(keys:)`: als erste Zeile `guard case .character(let character) = keys.key else { return nil }` und im Rest `keys.key` durch `character` ersetzen. Kommentar `// Special keys follow in a later step (issue #76).` (Task 5 ersetzt den Shim.)
  5. `UserShortcutsSettingsModel.swift:262` (`keysText`): Fallback `String(keys.key).uppercased()` → `keys.key.jsonName.uppercased()`.
  6. `KeyCombinationTests.swift:22`: `keys.key == "r"` → `keys.key == .character("r")`. `ShortcutRecorderTests.swift:57,80`: Zeichen über `try #require(keys.character)` lesen (reine Typanpassung).
- **Randfälle:** `ShortcutKey(jsonName:)` ist case-sensitiv; Großbuchstaben „R“ → `nil`; leerer String → `nil`; mehrzeichiger String, der kein Rohwert ist → `nil`.
- **Test-Spezifikation:**
  - `KeyCombinationTests.swift`:
    - `specialKeyRawValuesAreStable` – `SpecialKey.allCases.map(\.rawValue) == ["leftArrow","rightArrow","upArrow","downArrow","tab","space","escape","pageUp","pageDown","home","end"]`
    - `acceptsUnmodifiedNavigationKeys` – `@Test(arguments:)` über `[.leftArrow, .rightArrow, .upArrow, .downArrow, .escape, .pageUp, .pageDown, .home, .end]`; je `[]`, `[.shift]`, `[.option]` → `KeyCombination(special:modifiers:) != nil`
    - `spaceAndTabNeedCommandOrControl` – `[]`, `[.shift]`, `[.option]` → `nil`; `[.command]`, `[.control]` → nicht `nil`
    - `characterAccessor` – `KeyCombination(key: "r", modifiers: [.command])!.character == "r"`; Sondertaste → `nil`
    - `jsonNameRoundTripsEveryKey` – jedes Zeichen aus `supportedKeys` und jedes `SpecialKey.allCases`: `ShortcutKey(jsonName: k.jsonName) == k`
    - `unknownJSONNamesAreRejected` – `["F5","Return","return","LeftArrow","","ab","R"," "]` → `nil`
  - `UserShortcutTests.swift`:
    - `specialKeyShortcutRoundTripsThroughSettings` – Settings mit `UserShortcut(id: "s1", title: "Tab rechts", keys: KeyCombination(special: .rightArrow, modifiers: [.command, .option])!)` → `encodedData` → decoded → gleich
    - `storedCharacterShortcutFromIssue75StillLoads` – Roh-JSON `{"userShortcuts":[{"id":"s1","title":"A","shortcut":{"key":"r","modifiers":["command","shift"]}}]}` → ein Kürzel mit `.character("r")`
    - `storedUnknownKeyNameIsDropped` – `"key":"F5"` → `userShortcuts` leer
- **Verifikationsbefehl:** CORE-FILTER `KeyCombinationTests`, `UserShortcutTests`; dann CORE; MAC-ALL.
- **Commit:** `Add special keys to the shortcut key model`
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] Alle Testfälle existieren und sind grün, alle übrigen Tests grün
  - [ ] Keine Warnungen

### Task 2: Core – Sondertasten in Profil-JSON dekodieren

- **Zweck & Ziel:** Profile und gespeicherte Kürzel akzeptieren Sondertasten-Namen.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/JSONValue.swift:38-51`, `GestoCore/Sources/GestoCore/ProfileLoadError.swift:70`
  - Testdateien: `GestoCore/Tests/GestoCoreTests/ProfileDecoderTests.swift`, `ProfileLoadErrorTests.swift`
- **Schritt-für-Schritt:**
  1. Tests schreiben → rot.
  2. In `ShortcutFieldDecoder.decode` die Prüfung „ein unterstütztes Zeichen“ ersetzen durch:
     ```swift
     guard let key = ShortcutKey(jsonName: keyString) else { return .failure(.unsupportedKey(keyString)) }
     ```
     Die spätere Zeile `KeyCombination(key: key, modifiers:)` bleibt und nutzt jetzt die `ShortcutKey`-Überladung (`nil` → wie bisher `.missingCommandModifier`). Doc-Kommentar `:38-39` ergänzen: „key: one supported character or a `SpecialKey` raw value“.
  3. `ProfileLoadError.swift:70`:
     ```swift
     "key \"\(key)\" is not supported; use one lowercase character of a-z, 0-9 or \(KeyCombination.supportedKeys.dropFirst(36)), or one of \(SpecialKey.allCases.map(\.rawValue).joined(separator: ", "))"
     ```
- **Randfälle:** `"space"`/`"tab"` ohne ⌘/⌃ → `.missingCommandModifier`; `"escape"` mit `[]` → gültig; unbekannter Name → `.unsupportedKey(name)`, nur dieser Eintrag fällt weg.
- **Test-Spezifikation:**
  - `ProfileDecoderTests.swift`: `decodesSpecialKeyShortcut` (`"leftArrow"`, `["command","option"]`), `decodesUnmodifiedEscape` (`[]`), `unmodifiedSpaceIsMissingCommandModifier`, `unknownKeyNameIsUnsupportedKey` (`"Return"`). Aufbau wie die bestehenden Shortcut-Tests der Datei.
  - `ProfileLoadErrorTests.swift:25`: erwarteten Text auf den neuen String anpassen (endet mit `", or one of leftArrow, rightArrow, upArrow, downArrow, tab, space, escape, pageUp, pageDown, home, end"`).
- **Verifikationsbefehl:** CORE-FILTER `ProfileDecoderTests`, `ProfileLoadErrorTests`; CORE.
- **Commit:** `Decode special keys in profile shortcuts`
- **Akzeptanzkriterien:**
  - [ ] Alte Profile laden unverändert (`ShippedProfilesTests` im Mac-Target bleibt grün)
  - [ ] Alle Testfälle grün

### Task 3: Core – Aufnahmeregel für Sondertasten

- **Zweck & Ziel:** `ShortcutRecorder` prüft Sondertasten nach Entscheidung 2/3.
- **Betroffene Dateien:** Ändern `GestoCore/Sources/GestoCore/ShortcutRecorder.swift`; Test `GestoCore/Tests/GestoCoreTests/ShortcutRecorderTests.swift`.
- **Exakte Schnittstelle (in `enum ShortcutRecorder` ergänzen):**
  ```swift
  /// A special key (issue #76). Checks in this order:
  /// 1. Space/Tab need ⌘ or ⌃, else `.missingCommandOrControl`
  /// 2. not reserved by `SystemShortcuts`, else `.reservedBySystem`
  public static func evaluate(special: SpecialKey, modifiers: ShortcutModifiers) -> ShortcutRecordingResult {
      guard let keys = KeyCombination(special: special, modifiers: modifiers) else {
          return .rejected(.missingCommandOrControl)
      }
      if SystemShortcuts.isReserved(keys) { return .rejected(.reservedBySystem(keys)) }
      return .accepted(keys)
  }
  ```
- **Schritt-für-Schritt:**
  1. Tests → rot. 2. Funktion ergänzen. 3. Doc von `ShortcutRejection.unsupportedKey` ersetzen durch: „No supported key: keypad, F-keys, Return, Delete, umlauts. Special keys of issue #76 arrive through `evaluate(special:modifiers:)`.“ 4. Doc von `SystemShortcuts` ersetzen durch: „macOS system shortcuts the recorder refuses. ⌘Tab and ⌘Space are allowed (issue #76).“ 5. `reserved` **unverändert**.
- **Test-Spezifikation:** `acceptsSpecialKeyWithoutModifiers` (9 Navigationstasten mit `[]`), `acceptsCommandTabAndCommandSpace`, `acceptsControlSpaceAndControlTab`, `rejectsUnmodifiedSpaceAndTab` (`[]`, `[.shift]`, `[.option]` → `.missingCommandOrControl`), `acceptsShiftArrowAndOptionEscape`, `reservedListUnchanged` (`SystemShortcuts.reserved.count == 10`, kein Eintrag mit `.special`).
- **Verifikationsbefehl:** CORE-FILTER `ShortcutRecorderTests`; CORE.
- **Commit:** `Accept special keys in the shortcut recorder`
- **Akzeptanzkriterien:**
  - [ ] Signatur exakt
  - [ ] Testfälle grün, Reserviert-Liste unverändert

### Task 4: Mac – feste Key-Codes für Sondertasten

- **Zweck & Ziel:** Eine Stelle für Key-Code, Rückabbildung, Glyph und implizite Flags je Sondertaste.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/SpecialKeyCode.swift`
  - Ändern: `GestoMac/project.yml` – im Testtarget-Quellenblock nach der Zeile mit `Sources/GestoMac/USANSIKeyCode.swift` einfügen: `- path: Sources/GestoMac/SpecialKeyCode.swift` (gleiche Einrückung)
  - Testdatei: `GestoMac/Tests/GestoMacTests/SpecialKeyCodeTests.swift` (neu)
- **Imports:** `import Carbon.HIToolbox`, `import CoreGraphics`, `import GestoCore`
- **Exakte Schnittstelle:**
  ```swift
  /// Layout-independent virtual key codes, glyphs and event flags of `SpecialKey` (issue #76).
  /// Carbon groups these codes as independent of the keyboard layout, so they are posted as they
  /// are and never resolved through `UCKeyTranslate`.
  enum SpecialKeyCode {
      /// kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Tab, kVK_Space,
      /// kVK_Escape, kVK_PageUp, kVK_PageDown, kVK_Home, kVK_End.
      static func keyCode(for key: SpecialKey) -> CGKeyCode
      /// Inverse of `keyCode(for:)`; `nil` for every other code (letters, Return, Delete, keypad, F-keys).
      static func specialKey(forKeyCode keyCode: UInt16) -> SpecialKey?
      /// "←" "→" "↑" "↓" "⇥" "␣" "⎋" "⇞" "⇟" "↖" "↘"
      static func glyph(for key: SpecialKey) -> String
      /// Flags real keyboards set on these keys: arrows `[.maskNumericPad, .maskSecondaryFn]`,
      /// Page Up/Down, Home and End `[.maskSecondaryFn]`, Tab, Space and Escape `[]`.
      static func implicitFlags(for key: SpecialKey) -> CGEventFlags
  }
  ```
- **Schritt-für-Schritt:**
  1. Tests → rot.
  2. `keyCode(for:)`: erschöpfender `switch`, `CGKeyCode(kVK_LeftArrow)` usw. (Zuordnung siehe Architekturtabelle).
  3. `specialKey(forKeyCode:)`: `SpecialKey.allCases.first { keyCode(for: $0) == CGKeyCode(keyCode) }` (läuft nur bei Aufnahme, 11 Fälle).
  4. `glyph(for:)`: erschöpfender `switch` mit obigen Glyphen in Fall-Reihenfolge (leftArrow „←“, rightArrow „→“, upArrow „↑“, downArrow „↓“, tab „⇥“, space „␣“, escape „⎋“, pageUp „⇞“, pageDown „⇟“, home „↖“, end „↘“).
  5. `implicitFlags(for:)`: erschöpfender `switch` wie im Doc.
  6. `project.yml` ergänzen, `xcodegen generate`.
- **Test-Spezifikation (`@MainActor @Suite("Special key codes") struct SpecialKeyCodeTests`):** `keyCodesMatchCarbonConstants` (Argumente: Paare `(SpecialKey, Int)` mit 123,124,126,125,48,49,53,116,121,115,119), `reverseMappingRoundTrips` (alle Fälle), `otherCodesAreNotSpecial` (0, 36, 51, 76, 83, 122 → `nil`), `glyphsAreFixed` (exakte Tabelle), `implicitFlagsPerGroup`.
- **Verifikationsbefehl:** MAC-ONE `SpecialKeyCodeTests`; MAC-ALL.
- **Commit:** `Add layout-independent key codes for special keys`
- **Akzeptanzkriterien:**
  - [ ] Datei im Testtarget eingetragen, Projekt neu generiert
  - [ ] Testfälle grün

### Task 5: Mac – Sondertasten senden und anzeigen

- **Zweck & Ziel:** `ActionShortcut(keys:)` erzeugt für Sondertasten feste Codes und Glyph-Anzeige; Shim aus Task 1 entfällt.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/ActionShortcut.swift`, `GestoMac/Sources/GestoMac/KeyboardLayoutResolver.swift` (nur Doc-Zeile)
  - Testdateien: `GestoMac/Tests/GestoMacTests/CustomActionShortcutTests.swift`, `KeyboardLayoutResolverTests.swift`
- **Exakte Änderungen:**
  1. Neue Eigenschaft nach `modifiers` (Default, damit der bestehende 3-Argument-Memberwise-Init weiter kompiliert):
     ```swift
     /// Glyph of a special key (issue #76), e.g. "→". `nil` for character shortcuts, whose
     /// `characters` are shown instead. Never posted.
     var keyGlyph: String? = nil
     ```
  2. `displayText`: nach dem Berechnen der Modifier-Glyphen `if let keyGlyph { return glyphs + keyGlyph }`, sonst bisherige Logik. Bestehenden Doc behalten, Satz ergänzen: „Special keys show their glyph, e.g. "⌘⇥".“ (Falls die Modifier-Glyphen bisher inline berechnet werden, zuerst `let glyphs = Self.modifierGlyphs(modifiers)` herausziehen.)
  3. `init?(keys:)` (ersetzt den Shim):
     ```swift
     init?(keys: KeyCombination) {
         switch keys.key {
         case .character(let character):
             guard let fallback = USANSIKeyCode.keyCode(for: character) else { return nil }
             self.init(characters: Array(String(character).utf16), fallbackKeyCode: fallback, modifiers: Self.eventFlags(keys.modifiers))
         case .special(let special):
             // No characters: `KeyboardLayoutResolver` returns the fixed code on every layout.
             self.init(
                 characters: [],
                 fallbackKeyCode: SpecialKeyCode.keyCode(for: special),
                 modifiers: Self.eventFlags(keys.modifiers).union(SpecialKeyCode.implicitFlags(for: special)),
                 keyGlyph: SpecialKeyCode.glyph(for: special)
             )
         }
     }
     ```
     Die Hilfsfunktion, die heute `ShortcutModifiers` → `CGEventFlags` abbildet, heißt im Code evtl. anders; dann diesen bestehenden Namen verwenden statt `eventFlags`. Doc `:88-89` um Sondertasten ergänzen.
  4. `KeyboardLayoutResolver.keyCode(for: ActionShortcut, …)` Doc: Zeile „Empty `characters` (special keys, issue #76) returns `fallbackKeyCode`.“ ergänzen. **Kein** Code-Change in `MacShortcutActionPerformer`, `CGEventBridge`, `USANSIKeyCode`.
- **Test-Spezifikation:**
  - `CustomActionShortcutTests.swift`: `specialKeyShortcutHasNoCharactersAndFixedCode`, `displayTextForSpecialKeys` (Argumente: ⌘Tab→„⌘⇥“, ⌘Space→„⌘␣“, ⌃Space→„⌃␣“, → ohne Mod→„→“, Esc→„⎋“, PageUp→„⇞“, PageDown→„⇟“, Home→„↖“, End→„↘“, ⌥⌘←→„⌥⌘←“, ⇧↓→„⇧↓“), `arrowCarriesNumericPadAndFunctionFlags`, `characterShortcutUnchanged` (⌃⌥⌘R → „⌃⌥⇧⌘“-Reihenfolge wie bisher).
  - `KeyboardLayoutResolverTests.swift`: `specialKeysResolveToFixedCodeOnEveryLayout` (`SpecialKey.allCases` × `["com.apple.keylayout.US","com.apple.keylayout.German","com.apple.keylayout.French","com.apple.keylayout.Russian"]`, Layout-Lade-Helfer der Datei verwenden; Ergebnis == `SpecialKeyCode.keyCode(for:)`), `specialKeyCodesYieldNoSupportedCharacter` (gleiche Matrix, `character(forKeyCode:in:keyboardType:) == nil` oder kein Zeichen aus `supportedKeys`).
- **Verifikationsbefehl:** MAC-ONE `CustomActionShortcutTests`, `KeyboardLayoutResolverTests`; MAC-ALL.
- **Commit:** `Send special keys with fixed key codes`
- **Akzeptanzkriterien:**
  - [ ] Shim aus Task 1 entfernt
  - [ ] Tests für jede Sondertaste auf 4 Layouts grün (Akzeptanzkriterium 3 von #76)

### Task 6: Mac – Sondertasten im Tastendruck-Feld aufnehmen

- **Zweck & Ziel:** Aufnahme erkennt Sondertasten und zeigt passende Hinweise.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/ShortcutKeyMonitor.swift`, `GestoMac/Sources/GestoMac/UserShortcutsSettingsModel.swift`
  - Testdateien: `GestoMac/Tests/GestoMacTests/ShortcutKeyMonitorTests.swift`, `UserShortcutsSettingsModelTests.swift`
- **Exakte Änderungen:**
  1. `ShortcutKeyEvent`:
     ```swift
     enum ShortcutKeyEvent: Equatable, Sendable {
         /// Escape without modifiers: cancels the recording.
         case escape
         /// Any other key. `character` is `nil` for keys without a supported character (keypad, F-keys).
         case key(character: Character?, modifiers: ShortcutModifiers)
         /// A layout-independent special key (issue #76), detected from the key code before the
         /// character and keypad paths.
         case special(SpecialKey, modifiers: ShortcutModifiers)
     }
     ```
     (Bestehende Doc-Kommentare der Fälle behalten, nur ergänzen.)
  2. `keyEvent(keyCode:modifierFlags:character:)`:
     ```swift
     let modifiers = ShortcutModifiers(modifierFlags)
     if keyCode == UInt16(kVK_Escape) && modifiers.isEmpty { return .escape }
     if let special = SpecialKeyCode.specialKey(forKeyCode: keyCode) { return .special(special, modifiers: modifiers) }
     if modifierFlags.contains(.numericPad) { return .key(character: nil, modifiers: modifiers) }
     return .key(character: character, modifiers: modifiers)
     ```
     Doc der Funktion ergänzen: „Special key codes (`SpecialKeyCode`) → `.special`, checked before the keypad flag because arrows carry `.numericPad`.“ Sicherstellen, dass `ShortcutModifiers(modifierFlags)` `.numericPad`/`.function` ignoriert (nur ⌘⇧⌥⌃); falls nicht, dort korrigieren.
  3. `UserShortcutsSettingsModel.handle`: `.escape`-Zweig unverändert. Die heutige innere `switch`-Verarbeitung des Ergebnisses (`:233-256`) unverändert in `private func apply(_ result: ShortcutRecordingResult, target: Target)` verschieben (Typname `Target` = der bestehende Ziel-Typ des Modells). Dann: `.key(c, m)` → `apply(ShortcutRecorder.evaluate(character: c, modifiers: m), target: …)`; `.special(k, m)` → `apply(ShortcutRecorder.evaluate(special: k, modifiers: m), target: …)`.
  4. Texte:
     - `unsupportedKeyHint = "Diese Taste geht nicht. Erlaubt sind Buchstaben, Ziffern, Satzzeichen, Pfeiltasten, Tab, Leertaste, Esc, Bild auf/ab, Pos1 und Ende."`
     - `missingModifierHint = "Ein Kürzel braucht ⌘ oder ⌃ (bei Buchstaben, Ziffern, Satzzeichen, Leertaste und Tab). Halte eine davon gedrückt."`
- **Randfälle:** Pfeil mit `.numericPad`+`.function` ohne Modifier → `.special(.rightArrow, modifiers: [])`; ⌘Esc → `.special(.escape, modifiers: [.command])`; einfache Leertaste → Hinweis, Aufnahme läuft weiter.
- **Test-Spezifikation:**
  - `ShortcutKeyMonitorTests.swift`: `specialKeyCodesMapToSpecialEvents` (11 Codes mit `[.command]`), `arrowWithNumericPadFlagIsSpecial` (123, `[.numericPad, .function, .command]` → `.special(.leftArrow, modifiers: [.command])`), `unmodifiedArrowIsSpecial` (124, `[.numericPad, .function]` → `.special(.rightArrow, modifiers: [])`). `plainEscapeCancels` bleibt. Bestehenden Test `escapeWithCommandIsAKey` (`:26-32`) umbenennen in `escapeWithCommandIsTheEscapeKey` und Erwartung auf `.special(.escape, modifiers: [.command])` ändern (Verhaltensänderung durch #76, Test **nicht** löschen). `numericPadDropsCharacter` unverändert.
  - `UserShortcutsSettingsModelTests.swift` (über `FakeShortcutKeyDriver`): `unmodifiedArrowFillsDraft` (`.special(.rightArrow, modifiers: [])` → `draftKeysText == "→"`), `commandTabIsAccepted` („⌘⇥“), `commandSpaceIsAccepted` („⌘␣“), `unmodifiedSpaceShowsMissingModifierHint` (Aufnahme läuft weiter), `rerecordRowWithSpecialKey` (gespeichert == `KeyCombination(special: .pageDown, modifiers: [.command])`), `unsupportedKeyHintMentionsSpecialKeys` (Textgleichheit mit Konstante).
- **Verifikationsbefehl:** MAC-ONE `ShortcutKeyMonitorTests`, `UserShortcutsSettingsModelTests`; MAC-ALL; CORE.
- **Commit:** `Record special keys in the shortcut field`
- **Akzeptanzkriterien:**
  - [ ] Akzeptanzkriterium 1 von #76 per Test belegt
  - [ ] Esc-Abbruch unverändert

### Task 7: Dokumentation #76

- **Zweck & Ziel:** Doku zu Sondertasten und zur ⌘Tab/⌘Leertaste-Einschränkung.
- **Betroffene Dateien:** `README.md` (englisch), `gesto_features.md` (deutsch), `gesten-standard-vorschlag.md` (deutsch).
- **Schritte:**
  1. `README.md`: Abschnitt zum Profil-Kürzelformat (um Zeile 133) um die Sondertasten-Namen, die Modifier-Regel (Navigationstasten ohne Modifier; Space/Tab brauchen ⌘ oder ⌃) und ein JSON-Beispiel `{"key": "leftArrow", "modifiers": ["command", "option"]}` ergänzen. Abschnitt zu eigenen Kürzeln (um Zeile 250-254): Sondertasten aufnehmbar; plain Esc bricht ab, Esc mit Modifier aufnehmbar; ⌘Tab/⌘Space werden angenommen, macOS fängt sie aber meist vor Gesto ab – zum Aufnehmen das macOS-Kürzel kurz abschalten oder in JSON eintragen.
  2. `gesto_features.md`: Zeile ~142 („nur einfache Tasten“) um Sondertasten ergänzen; neuen Punkt „**Sondertasten (entschieden, Issue #76):** …“ mit Tastenliste, Modifier-Regel, Esc-Verhalten, ⌘Tab/⌘Leertaste-Hinweis und „Spotlight/App wechseln als eigene Aktionen folgen in einem eigenen Issue“.
  3. `gesten-standard-vorschlag.md` Zeile ~100 („Leertaste und Tab-Taste“): Status „Sondertasten umgesetzt (#76); Spotlight/App wechseln folgen als eigene Aktionen“.
- **Verifikationsbefehl:** CORE; MAC-ALL.
- **Commit:** `Document special keys for shortcuts`
- **Manuelle Prüfung auf dem Mac (Nutzer, nach Task 7):**
  - M1: Eigenes Kürzel ⌥⌘→/⌥⌘← wechselt Tabs in Brave/Chrome; ⌘↑/⌘↓ in Finder; Bild auf/ab, Pos1, Ende scrollen in Safari.
  - M2: Profil-Kürzel einfaches ⎋ stoppt das Laden im Browser.
  - M3: Gesendetes ⌘Tab wechselt zur vorigen App, ⌘Leertaste öffnet Spotlight. **Risiko:** ohne gehaltenes ⌘ kann der App-Umschalter ausbleiben → dann Folge-Issue, kein Fix in #76.
  - M4: ⌘Tab/⌘Leertaste im Aufnahmefeld kommen nicht an (erwartet), ⌃Tab/⌃Leertaste schon.
  - M5: Deutsches Layout: Pfeile werden als Pfeile aufgenommen, „Z“ weiter als ⌘Z.
- **Nach Task 7 (Nutzer):** PR `feat/76-special-keys` → `feat/75-record-shortcuts` (bzw. `main` nach #75-Merge) mit `Closes #76`. Folge-Issue „Aktionen Spotlight und App wechseln“ anlegen (`/create-issues`).
- **Akzeptanzkriterien:**
  - [ ] Doku nennt Tasten, Regeln, Einschränkung
  - [ ] CORE und MAC-ALL grün

---

# Issue #77 – Bestätigungsgeste für „App beenden“

### Task 8: Branch für #77 anlegen

- **Schritte:** `git status --short` (nur `tasks/*`), `git checkout feat/76-special-keys && git checkout -b feat/77-quit-confirmation`.
- **Verifikationsbefehl:** `git branch --show-current` → `feat/77-quit-confirmation`; CORE grün.
- **Akzeptanzkriterien:**
  - [ ] Branch basiert auf `feat/76-special-keys`

### Task 9: Eingebaute Aktion `quitApp` mit Standardgeste ↑↓↑←

- **Zweck & Ziel:** Neue Aktion „App beenden“ (⌘Q), global auf ↑↓↑←, im Aktions-Menü wählbar.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/GestureAction.swift`, `GestoCore/Sources/GestoCore/ActionMap.swift`
  - Ändern (erschöpfende Switches): `GestoMac/Sources/GestoMac/ActionShortcut.swift`, `GestoMac/Sources/GestoMac/ActionPresentation.swift`; Kommentar in `GestoMac/Sources/GestoMac/PlannedAction.swift:11-13`
  - Tests: `ActionMapTests.swift`, `ActionBindingsTests.swift`, `GlobalBindingsTests.swift`, `ProfileLoadErrorTests.swift`, `GestoSettingsTests.swift` (Core); `GlobalBindingsSettingsModelTests.swift`, `ActionShortcutTests.swift`, `ActionPresentationTests.swift`, `PlannedActionTests.swift` (nur Kommentar) (Mac)
- **Exakte Änderungen:**
  1. `GestureAction` am Ende:
     ```swift
     /// Quits the frontmost app with ⌘Q (issue #77). With `GestoSettings.quitConfirmation` on,
     /// `GestureActionDispatcher` waits for the confirmation gesture first.
     case quitApp
     ```
  2. `ActionMap.globalDefaults`: letzter Eintrag `Gesture(.up, .down, .up, .left): .quitApp,`
  3. `ActionShortcut.shortcut(for:)`:
     ```swift
     case .quitApp:
         ActionShortcut(characters: Array("q".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_Q), modifiers: [.maskCommand])
     ```
  4. `ActionPresentation.title(for: GestureAction)`: `case .quitApp: "App beenden"`
  5. `PlannedAction.swift:11-13` Kommentar: „'Quit app' (⌘Q) is the built-in action `quitApp` (issue #77) and therefore not planned here; …“ (Rest des Kommentars behalten). Gleiche Anpassung im Kommentar `PlannedActionTests.swift:24`; der Test bleibt.
- **Test-Spezifikation:**
  - `ActionMapTests.swift:47`: `"quitApp"` in der Rohwert-Liste ergänzen; neu `quitAppDefaultsToUpDownUpLeft`.
  - Anzahl-Anpassungen: `ActionBindingsTests.swift:33` (7→8), `:39` (8→9), `:52` (7→8); `GlobalBindingsTests.swift:116-120` (Titel und 8); `GlobalBindingsSettingsModelTests.swift:168` (7→8).
  - `ProfileLoadErrorTests.swift:22`: `, quitApp` anhängen.
  - `GestoSettingsTests.swift`: `storedSettingsWithoutQuitGetTheNewDefault` (Settings-JSON ohne quitApp → `globalBindings(defaults: .globalDefaults)` liefert für ↑↓↑← `.builtIn(.quitApp)`), `storedOverrideOnQuitGestureWins` (`{"gesture":["up","down","up","left"],"action":"undo"}` → undo; `{"gesture":[…],"removed":true}` → keine Belegung). Exaktes Override-JSON-Format aus bestehenden Tests der Datei übernehmen.
  - `ActionShortcutTests.swift`: `quitAppSendsCommandQ` (Zeichen „q“, Fallback `kVK_ANSI_Q`, `.maskCommand`, `displayText == "⌘Q"`).
  - `ActionPresentationTests.swift`: `quitAppTitle`.
  - Danach CORE und MAC-ALL laufen lassen; weitere Tests, die die Defaults aufzählen (Fortsetzungen nach ↑/↑↓, Hilfeleiste, Übersicht), **Erwartungen ergänzen**, keine Assertions entfernen.
- **Verifikationsbefehl:** CORE; MAC-ALL.
- **Commit:** `Add quit app action with default gesture`
- **Akzeptanzkriterien:**
  - [ ] ↑↓↑← → `quitApp` für neue und bestehende Nutzer, Overrides gewinnen
  - [ ] „App beenden“ im Aktions-Menü (automatisch über `choiceGroups`)
  - [ ] Alle Tests grün

### Task 10: Einstellung `quitConfirmation` im Core

- **Zweck & Ziel:** Bestätigung (an/aus, Geste) speichern, laden, validieren.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/QuitConfirmation.swift`
  - Ändern: `GestoCore/Sources/GestoCore/GestoSettings.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/QuitConfirmationTests.swift` (neu)
- **Imports:** `import Foundation`
- **Exakte Schnittstellen:**
  ```swift
  /// The confirmation step of "quit app" (issue #77): after the quit gesture, only `gesture` quits,
  /// any other stroke cancels. No time limit.
  public struct QuitConfirmation: Equatable, Sendable {
      public static let defaultGesture = Gesture(.up, .down, .up, .right)
      public static let `default` = QuitConfirmation()

      /// `false`: the quit gesture sends ⌘Q at once. Default `true`.
      public var isEnabled: Bool
      /// Non-empty, at most `RecognizerConfiguration.defaultMaximumDirections` directions.
      /// Change it through `GestoSettings.setQuitConfirmationGesture(_:defaults:)`.
      public internal(set) var gesture: Gesture

      /// An empty or too long `gesture` becomes `defaultGesture`.
      public init(isEnabled: Bool = true, gesture: Gesture = QuitConfirmation.defaultGesture) {
          self.isEnabled = isEnabled
          self.gesture = (gesture.isEmpty || gesture.directions.count > RecognizerConfiguration.defaultMaximumDirections)
              ? Self.defaultGesture : gesture
      }
  }

  /// Why a recorded confirmation gesture is refused.
  public enum QuitConfirmationRejection: Equatable, Sendable {
      case emptyGesture
      case tooManyDirections
      /// The gesture already quits globally; confirming with it would be the same stroke twice.
      case sameAsQuitGesture(Gesture)
  }

  extension GestoSettings {
      /// Global gestures whose effective action is `quitApp`, in hint order.
      public func quitGestures(defaults: ActionMap) -> [Gesture] {
          globalGestures(for: .builtIn(.quitApp), defaults: defaults)
      }

      public mutating func setQuitConfirmationEnabled(_ enabled: Bool) {
          quitConfirmation.isEnabled = enabled
      }

      /// Stores `gesture` as the confirmation gesture. `nil` on success. Refuses empty or too long
      /// gestures and every global quit gesture. Gestures bound to other actions are allowed: the
      /// confirmation is modal, so it wins while pending. Profile bindings are not consulted.
      @discardableResult
      public mutating func setQuitConfirmationGesture(_ gesture: Gesture, defaults: ActionMap) -> QuitConfirmationRejection? {
          guard !gesture.isEmpty else { return .emptyGesture }
          guard gesture.directions.count <= RecognizerConfiguration.defaultMaximumDirections else { return .tooManyDirections }
          if quitGestures(defaults: defaults).contains(gesture) { return .sameAsQuitGesture(gesture) }
          quitConfirmation.gesture = gesture
          return nil
      }
  }

  /// Stored value that never fails to decode: field-wise defaults. A non-boolean "enabled" takes
  /// `true`; a "gesture" that is not valid by the `LossyGesture` rules takes `defaultGesture`.
  struct LossyQuitConfirmation: Decodable {
      let value: QuitConfirmation
      init(from decoder: any Decoder) throws
  }

  /// Encoded form: {"enabled": true, "gesture": ["up","down","up","right"]}.
  struct EncodedQuitConfirmation: Encodable, Equatable {
      let enabled: Bool
      let gesture: [String]
      init(_ confirmation: QuitConfirmation)
  }
  ```
  `ActionReference.builtIn` – prüfen, wie die Referenz für eingebaute Aktionen in `BindingOverride.swift:8` heißt, und genau diesen Fall verwenden. Falls `Gesture.isEmpty` nicht existiert, `gesture.directions.isEmpty` verwenden.
- **Schritt-für-Schritt:**
  1. Tests → rot.
  2. `QuitConfirmation.swift` anlegen. `LossyQuitConfirmation.init`: `let json = try JSONValue(from: decoder)`; wenn nicht `.object(fields)` → `value = .default`; `enabled` = `fields["enabled"]` als `.bool(b)` sonst `true`; `gesture` = `fields["gesture"]` als `.array` aus `.string`-Elementen → `LossyGesture.gesture(fromNames:)` sonst `defaultGesture` (bei einem Nicht-String-Element ebenfalls `defaultGesture`). `EncodedQuitConfirmation.init`: `enabled = confirmation.isEnabled`, `gesture = confirmation.gesture.directions.map(\.rawValue)` (Rohwert-Name der Richtung wie in `BindingOverride`-Codierung; dort nachsehen und gleich verwenden).
  3. `GestoSettings.swift`:
     - Eigenschaft nach `appProfiles`:
       ```swift
       /// Confirmation of "quit app" (issue #77). Default: on with ↑↓↑→. Stored as an object
       /// {"enabled": Bool, "gesture": [direction raw values]}; a missing, `null` or non-object value
       /// takes the default, inside the object each invalid field takes its default.
       public var quitConfirmation: QuitConfirmation
       ```
     - `init`: letzter Parameter `quitConfirmation: QuitConfirmation = .default`.
     - `CodingKeys`: `case quitConfirmation`.
     - Decode (nach `appProfiles`):
       ```swift
       if let stored = try? container.decodeIfPresent(LossyQuitConfirmation.self, forKey: .quitConfirmation) {
           quitConfirmation = stored.value
       } else {
           quitConfirmation = defaults.quitConfirmation
       }
       ```
       (`defaults` = die in `init(from:)` bereits genutzte Default-Instanz; Namen aus dem Code übernehmen.)
     - Encode: `try container.encode(EncodedQuitConfirmation(quitConfirmation), forKey: .quitConfirmation)`.
  4. `resetAllGlobalBindings` **nicht** ändern.
- **Test-Spezifikation (`@Suite("Quit confirmation") struct QuitConfirmationTests`):** `defaultIsOnWithUpDownUpRight`, `initReplacesEmptyGesture`, `missingFieldDecodesToDefault`, `nullOrNonObjectDecodesToDefault` (`null`, `5`, `"x"`), `invalidFieldsFallBackFieldwise` (`{"enabled":"x","gesture":["up","up"]}` → Default; `{"enabled":false,"gesture":["sideways"]}` → aus, Default-Geste), `roundTripsThroughEncodedData`, `encodesEnabledAndGestureNames` (JSON enthält `"quitConfirmation":{"enabled":true,"gesture":["up","down","up","right"]}` – Schlüsselreihenfolge über `JSONEncoder.outputFormatting = .sortedKeys` absichern, wie bestehende Encode-Tests der Datei `GestoSettingsTests`), `setGestureRejectsEmpty`, `setGestureRejectsTooLong` (9 Richtungen), `setGestureRejectsDefaultQuitGesture`, `setGestureRejectsMovedQuitGesture` (`moveGlobalBinding(from: ↑↓↑←, to: ↓↑↓, defaults:)`, dann ↓↑↓ → `.sameAsQuitGesture`; ↑↓↑← → angenommen), `setGestureAllowsGestureOfOtherAction` (↑← → angenommen), `setEnabledToggles`, `resetAllGlobalBindingsKeepsQuitConfirmation`, `quitGesturesListsEveryGlobalQuitBinding`.
- **Verifikationsbefehl:** CORE-FILTER `QuitConfirmationTests`, `GestoSettingsTests`; CORE; MAC-ALL.
- **Commit:** `Store the quit confirmation in settings`
- **Akzeptanzkriterien:**
  - [ ] Alte Settings laden mit Default
  - [ ] Signaturen exakt, Tests grün

### Task 11: Zustandsautomat im `GestureActionDispatcher`

- **Zweck & Ziel:** Beenden wartet auf die Bestätigungsgeste; jeder andere Strich bricht ab, ohne etwas auszuführen.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/ActionResolver.swift`, `GestoCore/Sources/GestoCore/GestureActionDispatcher.swift`
  - Ändern: `GestoMac/Sources/GestoMac/ActionPresentation.swift`, `GestoMac/Sources/GestoMac/AppDelegate.swift` (nur `feedbackLabel`-Rumpf, damit der erschöpfende Switch kompiliert)
  - Tests: `GestoCore/Tests/GestoCoreTests/GestureActionDispatcherTests.swift`, `GestoMac/Tests/GestoMacTests/ActionPresentationTests.swift`
- **Exakte Schnittstellen:**
  - `ActionResolution` ergänzen:
    ```swift
    /// The quit gesture with confirmation on (issue #77): nothing is performed until
    /// the associated confirmation gesture follows. Produced only by `GestureActionDispatcher`.
    case awaitingConfirmation(Gesture)
    /// A recognized stroke ended a pending quit confirmation without confirming. Nothing is
    /// performed. Produced only by `GestureActionDispatcher`.
    case confirmationCancelled
    ```
    `actionToPerform`: `.awaitingConfirmation, .confirmationCancelled` → `nil` (zu `.unbound, .disabled` hinzufügen). `description`: `"quitApp (awaiting confirmation)"` bzw. `"confirmation cancelled"`. `opensMenu` unverändert (beide → `false`).
  - `GestureActionDispatcher` (bestehende Docs behalten, ergänzen):
    ```swift
    /// Copied from the settings by `apply(_:)`.
    public private(set) var quitConfirmation: QuitConfirmation = .default
    /// The confirmation gesture while a quit waits for it (issue #77), else `nil`. No timer:
    /// only a gesture, `cancelPendingConfirmation()` or a changed `quitConfirmation` ends it.
    public private(set) var pendingConfirmation: Gesture? {
        didSet { if pendingConfirmation != oldValue { onPendingConfirmationChange?(pendingConfirmation) } }
    }
    /// Fires only on actual changes; the platform shows or hides the hint. Called synchronously
    /// (possibly inside the input hook), so it must return quickly.
    public var onPendingConfirmationChange: (@MainActor (Gesture?) -> Void)?
    public var isAwaitingConfirmation: Bool { pendingConfirmation != nil }

    /// Applies the action switches and the quit confirmation. A changed confirmation cancels a pending one.
    public func apply(_ settings: GestoSettings) {
        resolver.disabledActions = settings.disabledActions
        if settings.quitConfirmation != quitConfirmation {
            quitConfirmation = settings.quitConfirmation
            pendingConfirmation = nil
        }
    }

    /// What `dispatch` would return for `gesture`, without side effects. Cheap (one comparison or
    /// one resolver lookup); used for the HUD label and the menu check.
    public func preview(_ gesture: Gesture) -> ActionResolution {
        if let confirmation = pendingConfirmation {
            guard gesture == confirmation else { return .confirmationCancelled }
            return resolver.disabledActions.contains(.quitApp) ? .disabled(.quitApp) : .enabled(.builtIn(.quitApp))
        }
        let resolution = resolver.resolve(gesture)
        if resolution == .enabled(.builtIn(.quitApp)), quitConfirmation.isEnabled {
            return .awaitingConfirmation(quitConfirmation.gesture)
        }
        return resolution
    }

    /// Called synchronously from the input hook for every recognized gesture. Any recognized
    /// gesture ends a pending confirmation; only `.awaitingConfirmation` starts one. A cancelling
    /// stroke performs nothing. Returns the resolution for logging. Never throws.
    @discardableResult
    public func dispatch(_ gesture: Gesture) -> ActionResolution {
        let resolution = preview(gesture)
        if case .awaitingConfirmation(let confirmation) = resolution {
            pendingConfirmation = confirmation
        } else {
            pendingConfirmation = nil
        }
        // The input source opens the menu itself; the performer has no access to it.
        if let action = resolution.actionToPerform, action != .builtIn(.openAppMenu) {
            performer.perform(action)
        }
        return resolution
    }

    /// Ends a pending confirmation without quitting (plain click, discarded stroke, app switch,
    /// paused input). Idempotent.
    public func cancelPendingConfirmation() { pendingConfirmation = nil }
    ```
    Falls `.disabled` einen anderen assoziierten Typ trägt (z. B. `ActionReference` statt `GestureAction`), den Ausdruck in `preview` exakt an die bestehende Form anpassen; ebenso die Prüfung `disabledActions.contains(...)`.
  - `ActionPresentation` ergänzen:
    ```swift
    static let quitCancelledTitle = "Beenden abgebrochen"
    /// Persistent HUD hint while a quit waits for confirmation (issue #77).
    static func quitConfirmationPrompt(_ gesture: Gesture) -> String { "Zum Beenden bestätigen: \(gesture.description)" }
    /// Name after the arrows in the bottom HUD for a previewed resolution; `nil` if unbound.
    static func feedbackLabel(for resolution: ActionResolution) -> String?
    ```
    `feedbackLabel(for:)`: `.unbound` → `nil`; `.enabled(a)` → `title(for: a)`; `.disabled(a)` → genau der Text, den `AppDelegate.feedbackLabel` heute für `.disabled` erzeugt (dort übernehmen); `.awaitingConfirmation` → `title(for: .quitApp)`; `.confirmationCancelled` → `quitCancelledTitle`. Den `.enabled`/`.disabled`-Text 1:1 aus dem heutigen `AppDelegate.feedbackLabel` (`:83-95`) übernehmen, damit sich die bestehende Anzeige nicht ändert.
  - `AppDelegate.feedbackLabel`: Capture-Guard behalten, Rest: `return actionDispatcher.flatMap { ActionPresentation.feedbackLabel(for: $0.preview(gesture)) }`.
- **Test-Spezifikation (`GestureActionDispatcherTests.swift`, bestehender Performer-Fake der Datei):** `quitGestureWaitsForConfirmation`, `confirmationGesturePerformsQuit`, `otherGestureCancelsWithoutPerforming`, `cancellingStrokeBoundElsewhereRunsNothing` (↑← → nichts ausgeführt), `menuGestureDoesNotOpenMenuWhilePending` (`preview(Gesture(.down)).opensMenu == false`, `dispatch` → `.confirmationCancelled`), `cancelPendingConfirmationClearsState`, `changeCallbackFiresOnlyOnChange` (aufgezeichnet `[↑↓↑→, nil]`, zweites Cancel fügt nichts hinzu), `confirmationOffSendsQuitImmediately`, `confirmationWinsOverProfileBinding` (Resolver bindet ↑↓↑→ an redo), `profileQuitBindingAsksForConfirmation`, `profileOverrideOfQuitGestureDoesNotAsk`, `disabledQuitNeverAsks`, `disablingQuitWhilePendingBlocksConfirm`, `applyWithChangedConfirmationCancelsPending`, `applyWithSameConfirmationKeepsPending`, `previewHasNoSideEffects`, `quitGestureEqualToConfirmationQuitsOnSecondStroke`, `pendingResolutionsHaveNoActionToPerform` (inkl. `description`). Bestehendes `disabledActionNeverReachesPerformer` bleibt grün.
  - `ActionPresentationTests.swift`: `feedbackLabelForEveryResolution`, `quitConfirmationPromptText` (`== "Zum Beenden bestätigen: ↑↓↑→"`).
- **Verifikationsbefehl:** CORE-FILTER `GestureActionDispatcherTests`; CORE; MAC-ONE `ActionPresentationTests`; MAC-ALL.
- **Commit:** `Wait for the confirmation gesture before quitting`
- **Akzeptanzkriterien:**
  - [ ] Akzeptanzkriterium 2 von #77 per Test belegt
  - [ ] Kein Timer, keine neue Abhängigkeit

### Task 12: Dauerhafter HUD-Text ohne Timer

- **Zweck & Ziel:** HUD zeigt „Zum Beenden bestätigen: …“, bis er ausdrücklich ausgeblendet wird.
- **Betroffene Dateien:** Ändern `GestoMac/Sources/GestoMac/GestureFeedbackController.swift`; Test `GestoMac/Tests/GestoMacTests/GestureFeedbackControllerTests.swift`.
- **Exakte Schnittstelle:**
  ```swift
  /// `true` while a persistent hint (issue #77) is shown or waits behind a stroke.
  private(set) var isPersistentTextShown = false

  /// Shows `text` in the HUD until `hidePersistentText()`. Ends a linger without scheduling
  /// anything. A following stroke draws over it as usual.
  func showPersistentText(_ text: String) {
      timer.cancel()
      isLingering = false
      isPersistentTextShown = true
      surface.setHUDText(text, hints: [])
  }

  /// Ends the persistent hint. Hides the HUD only when no stroke is visible and no linger runs
  /// (a finished stroke's linger hides it on its own).
  func hidePersistentText() {
      guard isPersistentTextShown else { return }
      isPersistentTextShown = false
      if !isStrokeVisible && !isLingering { surface.hideHUD() }
  }
  ```
  Namen `timer`, `isLingering`, `surface.setHUDText(_:hints:)`, `surface.hideHUD()` an die tatsächlichen Namen im Controller anpassen (bestehende Linger-Logik `:105-130` lesen). Falls kein `isLingering` existiert, den bestehenden Zustand verwenden, der eine laufende Linger anzeigt.
- **Test-Spezifikation:** `persistentTextShowsWithoutTimer` (`timer.pendingDelay == nil`, Surface hat `setHUDText(text)` erhalten), `persistentTextEndsLingerOfQuitStroke`, `hidePersistentHidesWhenIdle`, `hidePersistentKeepsLingerOfFinishedStroke` (show → Strich → recognized → hide → kein `hideHUD` bis `timer.fire()`), `strokeDrawsOverPersistentText`, `hideWithoutShowIsNoOp`, `discardedStrokeDuringPersistentHidesOnce`. Testdoubles `RecordingFeedbackSurface`, `ManualOneShotTimer`.
- **Verifikationsbefehl:** MAC-ONE `GestureFeedbackControllerTests`; MAC-ALL.
- **Commit:** `Show a persistent hint in the gesture HUD`
- **Akzeptanzkriterien:**
  - [ ] Akzeptanzkriterium 3 von #77 (kein Timer) per Test belegt

### Task 13: Abbruchsignale aus Event-Tap und App-Wechsel

- **Zweck & Ziel:** Rechtsklick, verworfene/abgefangene Striche und App-Wechsel melden sich, damit eine offene Bestätigung abbricht.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/MacGestureEventTap.swift`, `GestoMac/Sources/GestoMac/AppActivationCoordinator.swift`
  - Tests: `GestoMac/Tests/GestoMacTests/MacGestureEventTapStrokeEndTests.swift` (neu), `AppActivationCoordinatorTests.swift`
- **Exakte Änderungen:**
  1. `MacGestureEventTap.init`: neuer Parameter direkt vor `onGesture`:
     ```swift
     ///   - onStrokeWithoutGesture: Called once for every trigger stroke that ends without reaching
     ///     `onGesture`: a replayed click, a discarded (overflowed) stroke, a captured stroke or a
     ///     gesture that opened the menu (issue #77). Runs inside the tap callback; must return quickly.
     onStrokeWithoutGesture: @escaping @MainActor () -> Void = {},
     ```
     gespeichert als `private let onStrokeWithoutGesture`.
  2. In `process` (`:205-224`): im Capture-Zweig nach `handler?(capture)` → `onStrokeWithoutGesture()`; im Menü-Zweig (`:213-219`) nach `syncMenuTap()` → `onStrokeWithoutGesture()`; nach dem `if case .deliver`-Block:
     ```swift
     switch decision {
     case .replayClick: onStrokeWithoutGesture()
     case .suppress where event.phase == .up && outcome.feedback == .end(.discarded): onStrokeWithoutGesture()
     default: break
     }
     ```
     Variablennamen (`decision`, `event.phase`, `outcome.feedback`) an den Code anpassen. Sicherstellen, dass ein Strich höchstens einmal meldet (Capture- und Menü-Zweig kehren vor dem `switch` zurück oder der `switch` greift dort nicht – im Code prüfen). Den Debug-Fixture-Zweig (`:198-204`) nicht anfassen.
  3. `AppActivationCoordinator.init`: neuer letzter Parameter `cancelPendingConfirmation: @escaping () -> Void = {}` (gespeichert; `@MainActor` wie die übrigen Closures des Typs). In `handleAppActivation` als **erste** Zeile aufrufen, vor `dismissMenu()`. Doc: „A pending quit confirmation belongs to the app it was started in (issue #77).“
- **Test-Spezifikation:**
  - `@MainActor @Suite("Event tap stroke end") struct MacGestureEventTapStrokeEndTests` (Helfer wie `MacGestureEventTapTriggerPressTests.swift:10-28`): `plainClickReportsOnce`, `recognizedGestureDoesNotReport`, `overflowedStrokeReportsOnce` (> 8 Richtungen), `capturedStrokeReportsOnce`, `menuOpeningGestureReportsOnce`, `dragAndDownDoNotReport`.
  - `AppActivationCoordinatorTests.swift`: `activationCancelsPendingConfirmationFirst` (Harness übergibt `cancelPendingConfirmation: { events.append("cancelConfirmation") }`, `events.first == "cancelConfirmation"`).
- **Verifikationsbefehl:** MAC-ONE `MacGestureEventTapStrokeEndTests`, `AppActivationCoordinatorTests`; MAC-ALL (alle `MacGestureEventTap*Tests` grün).
- **Commit:** `Report strokes that end without a gesture`
- **Akzeptanzkriterien:**
  - [ ] Genau eine Meldung pro Strich ohne Geste, keine bei erkannter Geste
  - [ ] Hot Path: nur ein Enum-Vergleich am Strichende, keine Allokation

### Task 14: Verdrahtung im `AppDelegate`

- **Zweck & Ziel:** Dispatcher, HUD, Tap und Koordinator verbinden.
- **Betroffene Dateien:** Ändern `GestoMac/Sources/GestoMac/AppDelegate.swift` (nicht im Testtarget).
- **Exakte Änderungen:**
  1. `feedbackHints` (`:100-105`): nach dem Capture-Guard `if actionDispatcher?.isAwaitingConfirmation == true { return [] }`.
  2. Nach dem Erzeugen des Dispatchers (`:140-145`):
     ```swift
     dispatcher.onPendingConfirmationChange = { [weak self] gesture in
         if let gesture {
             self?.gestureFeedback.showPersistentText(ActionPresentation.quitConfirmationPrompt(gesture))
         } else {
             self?.gestureFeedback.hidePersistentText()
         }
     }
     ```
     (`gestureFeedback` = tatsächlicher Name der `GestureFeedbackController`-Eigenschaft.)
  3. `MacGestureEventTap(...)`: `opensMenu: { gesture in dispatcher.preview(gesture).opensMenu }` (bestehenden Kommentar behalten, ergänzen: „(and never while a quit waits for confirmation, issue #77)“); `onStrokeWithoutGesture: { dispatcher.cancelPendingConfirmation() }`.
  4. `onStatusChange` (`:180-184`): `if status != .running { self?.actionDispatcher?.cancelPendingConfirmation() }`.
  5. `activationCoordinator` (`:108-118`): `cancelPendingConfirmation: { [weak self] in self?.actionDispatcher?.cancelPendingConfirmation() }`.
  6. Prüfen, dass `dispatcher.apply(settings)` beim Start einmal läuft (sonst `quitConfirmation` bleibt `.default` bis zur ersten Änderung – Default ist korrekt, aber gespeicherte „aus“ muss beim Start greifen). Falls `apply` nur in `onChange` aufgerufen wird: direkt nach dem Erzeugen `dispatcher.apply(settingsModel.settings)` (bzw. bestehender Aufruf) sicherstellen.
- **Test-Spezifikation:** keine Unit-Tests möglich. MAC-ALL + Build.
- **Verifikationsbefehl:** MAC-ALL.
- **Commit:** `Wire the quit confirmation into the gesture pipeline`
- **Akzeptanzkriterien:**
  - [ ] Build ohne Warnungen
  - [ ] Gespeicherte Einstellung greift beim Start

### Task 15: Einstellungsmodell für die Bestätigungsgeste

- **Zweck & Ziel:** Schalter und „Neu aufnehmen“ im `GlobalBindingsSettingsModel`, eine Aufnahme gleichzeitig.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/SettingsModel.swift`, `GestoMac/Sources/GestoMac/GlobalBindingsSettingsModel.swift`
  - Tests: `GestoMac/Tests/GestoMacTests/GlobalBindingsQuitConfirmationTests.swift` (neu), `SettingsModelTests.swift`
- **Exakte Schnittstellen:**
  - `SettingsModel` (nach den User-Shortcut-Weiterleitungen):
    ```swift
    /// Quit confirmation (issue #77). Reads the mirror, so SwiftUI tracks it.
    var quitConfirmation: QuitConfirmation { settings.quitConfirmation }
    func setQuitConfirmationEnabled(_ enabled: Bool) { store.update { $0.setQuitConfirmationEnabled(enabled) } }
    @discardableResult
    func setQuitConfirmationGesture(_ gesture: GestoGesture, defaults: ActionMap) -> QuitConfirmationRejection? {
        var rejection: QuitConfirmationRejection?
        store.update { rejection = $0.setQuitConfirmationGesture(gesture, defaults: defaults) }
        return rejection
    }
    ```
  - `GlobalBindingsSettingsModel`:
    ```swift
    struct QuitConfirmationRow: Equatable {
        let isEnabled: Bool
        let gesture: GestoGesture
        /// "↑↓↑→"
        let gestureText: String
        let accessibilityLabel: String
    }
    struct QuitConfirmationHint: Equatable { let text: String; let isError: Bool }

    /// `true` while the confirmation gesture is being recorded (issue #77). Part of `isRecording`.
    private(set) var isRecordingQuitConfirmation = false
    private(set) var quitConfirmationHint: QuitConfirmationHint?

    static let quitConfirmationTitle = "Bestätigungsgeste"
    static let quitConfirmationCaption = "Nach „App beenden“ beendet erst diese Geste die App. Jeder andere Strich, ein Rechtsklick oder ein App-Wechsel bricht ab."
    static let quitConfirmationRecordButton = "Neu aufnehmen"
    static func quitConfirmationSameAsQuitHint(gesture: String) -> String { "\(gesture) beendet schon die App. Wähle eine andere Bestätigungsgeste." }
    static func quitConfirmationSavedHint(gesture: String) -> String { "Gespeichert: \(gesture) bestätigt „App beenden“." }
    static func quitConfirmationAccessibilityLabel(gesture: GestoGesture, isEnabled: Bool) -> String {
        "Bestätigungsgeste \(GesturePresentation.accessibilityLabel(for: gesture)), \(isEnabled ? "an" : "aus")"
    }

    var quitConfirmationRow: QuitConfirmationRow
    var quitConfirmationAnchor: GestoGesture? { rows.first { $0.reference == .builtIn(.quitApp) }?.gesture }
    func setQuitConfirmationEnabled(_ enabled: Bool)
    func toggleQuitConfirmationRecording()
    private func finishQuitConfirmation(_ result: GestureCapture, session current: Int)
    ```
    Namen `settings`, `rows`, `.reference`, `capture`, `session`, `hint`, `pendingDuplicate`, `defaults`, `GesturePresentation.accessibilityLabel(for:)` an das bestehende Modell anpassen (dort lesen). `settings` ist hier das `SettingsModel`.
- **Schritt-für-Schritt:**
  1. Tests → rot.
  2. `isRecording` (`:55`) → `var isRecording: Bool { recordingTarget != nil || isRecordingQuitConfirmation }`.
  3. `quitConfirmationRow`: aus `settings.quitConfirmation` (`gestureText = gesture.description`, Label über die statische Funktion).
  4. `setQuitConfirmationEnabled`: `guard !isRecording else { return }`; `settings.setQuitConfirmationEnabled(enabled)`; `quitConfirmationHint = nil`.
  5. `toggleQuitConfirmationRecording()`:
     1. `if isRecordingQuitConfirmation { cancelRecording(); return }`
     2. `if recordingTarget != nil { cancelRecording() }`
     3. `guard settings.quitConfirmation.isEnabled else { return }`
     4. `session += 1; let current = session; hint = nil; pendingDuplicate = nil; quitConfirmationHint = nil`
     5. `let started = capture.beginCapture { [weak self] in self?.finishQuitConfirmation($0, session: current) }`
     6. `guard started else { quitConfirmationHint = QuitConfirmationHint(text: Self.unavailableHint, isError: true); return }`
     7. `isRecordingQuitConfirmation = true`
  6. `finishQuitConfirmation`: `guard current == session, isRecordingQuitConfirmation else { return }`; `isRecordingQuitConfirmation = false`; Ergebnis abbilden (Fallnamen von `GestureCapture` aus dem Code): Klick → `noGestureHint`, Overflow → `tooManyHint`, unterbrochen → `interruptedHint` (alle `isError: true`); Geste `g` → `settings.setQuitConfirmationGesture(g, defaults: defaults)`: `nil` → `quitConfirmationSavedHint(g.description)` (`isError: false`), `.emptyGesture` → `noGestureHint`, `.tooManyDirections` → `tooManyHint`, `.sameAsQuitGesture(q)` → `quitConfirmationSameAsQuitHint(q.description)`.
  7. `toggleRecording(for:)` (`:351`): direkt nach der Prüfung `recordingTarget == target` → `if isRecordingQuitConfirmation { cancelRecording() }`.
  8. `cancelRecording()` (`:374-380`):
     ```swift
     session += 1
     guard isRecording else { return }
     capture.cancelCapture()
     recordingTarget = nil
     isRecordingQuitConfirmation = false
     hint = nil
     quitConfirmationHint = nil
     ```
     (Bestehende weitere Zeilen der Funktion behalten.)
- **Test-Spezifikation (`@MainActor @Suite("Quit confirmation settings") struct GlobalBindingsQuitConfirmationTests`, Fixture wie `GlobalBindingsReRecordingTests.swift:30-50`, `FakeGestureCaptureSource`, `InMemorySettingsStorage`):** `rowShowsDefault`, `anchorIsQuitRow`, `anchorNilWhenQuitRemoved`, `toggleOffPersists` (Neuladen aus Storage), `recordingSetsIsRecording`, `acceptedGestureIsSavedWithHint`, `quitGestureIsRefusedWithHint`, `clickOverflowInterruptedHints`, `recordWhileDisabledDoesNothing`, `unavailableCaptureShowsHint`, `cancelRecordingStopsConfirmationRecording`, `startingRowRecordingCancelsConfirmationRecording`, `staleCaptureAfterCancelIsIgnored`, `rowEditsBlockedWhileRecordingConfirmation` (`setAction` ist No-Op).
  - `SettingsModelTests.swift`: `quitConfirmationPassThroughPersists`.
- **Verifikationsbefehl:** MAC-ONE `GlobalBindingsQuitConfirmationTests`, `SettingsModelTests`, `GlobalBindingsReRecordingTests`, `GlobalBindingsSettingsModelTests`; MAC-ALL.
- **Commit:** `Add quit confirmation state to the gestures settings`
- **Akzeptanzkriterien:**
  - [ ] Nie zwei Aufnahmen gleichzeitig
  - [ ] Akzeptanzkriterium 4 von #77 im Modell belegt

### Task 16: Zeile „Bestätigungsgeste“ im Tab „Gesten“

- **Zweck & Ziel:** UI für Schalter, Gestenanzeige und „Neu aufnehmen“.
- **Betroffene Dateien:** Ändern `GestoMac/Sources/GestoMac/GlobalBindingsSection.swift`; Test `GestoMac/Tests/GestoMacTests/GesturesSettingsPaneTests.swift`.
- **Schritte:**
  1. In `ForEach(model.rows)`: nach `BindingRowView(...)` → `if row.gesture == model.quitConfirmationAnchor { QuitConfirmationRowView(model: model) }`.
  2. Nach dem `ForEach`, vor `NewBindingRowView`: `if model.quitConfirmationAnchor == nil { QuitConfirmationRowView(model: model) }`.
  3. Neue private View:
     ```swift
     /// "Bestätigungsgeste" (issue #77): switch, gesture badge and "Neu aufnehmen". Layout only.
     private struct QuitConfirmationRowView: View {
         let model: GlobalBindingsSettingsModel
         var body: some View
     }
     ```
     Body: `VStack(alignment: .leading, spacing: 4)` mit
     - `HStack(spacing: 10)`: `Toggle(isOn: Binding(get: { model.quitConfirmationRow.isEnabled }, set: { model.setQuitConfirmationEnabled($0) })) { Text(GlobalBindingsSettingsModel.quitConfirmationTitle) }.disabled(model.isRecording)`; Gesten-Badge `Text(row.gestureText)` im Stil von `GesturesSettingsPane.swift:112-117` (dieselben Modifier kopieren); `Spacer()`; bei `model.isRecordingQuitConfirmation`: `Button(GlobalBindingsSettingsModel.cancelButton) { model.toggleQuitConfirmationRecording() }.keyboardShortcut(.cancelAction)`, sonst `Button(GlobalBindingsSettingsModel.quitConfirmationRecordButton) { model.toggleQuitConfirmationRecording() }.disabled(!row.isEnabled || model.isRecording)`.
     - darunter: bei Aufnahme `Text(GlobalBindingsSettingsModel.recordingHint)`; sonst bei Hinweis `Text(hint.text).foregroundStyle(hint.isError ? .red : .secondary)`; sonst `Text(GlobalBindingsSettingsModel.quitConfirmationCaption).font(.caption).foregroundStyle(.secondary)`.
     - `.accessibilityElement(children: .contain)`, `.accessibilityLabel(row.accessibilityLabel)` am Badge.
     Schriftgrößen/Abstände wie `BindingRowView` (keine Animationen).
- **Test-Spezifikation (`GesturesSettingsPaneTests.swift`, gleicher `NSHostingController`-Layoutcheck wie bestehende Tests):** `paneLaysOutWithQuitConfirmation`, `paneLaysOutWithQuitConfirmationOff`, `paneLaysOutWhenQuitGestureRemoved`.
- **Verifikationsbefehl:** MAC-ALL; CORE.
- **Commit:** `Add the confirmation gesture row to the gestures tab`
- **Akzeptanzkriterien:**
  - [ ] Zeile erscheint unter „App beenden“ bzw. am Listenende
  - [ ] Layout-Tests grün, keine Warnungen

### Task 17: Dokumentation #77

- **Zweck & Ziel:** Entscheidung und Verhalten dokumentieren.
- **Betroffene Dateien:** `gesto_features.md`, `README.md` (englisch), `gesten-standard-vorschlag.md`.
- **Schritte:**
  1. `gesto_features.md` ~Zeile 30-37 (Liste der Aktionen): „App beenden (⌘Q, ↑↓↑←) mit Bestätigungsgeste ↑↓↑→, abschaltbar (Issue #77)“.
  2. `gesto_features.md` ~Zeile 141: „Offen bleibt „App schließen“ (⌘Q).“ ersetzen durch die Entscheidung; neuer Punkt „**App beenden mit Bestätigung (entschieden, Issue #77):** …“ mit: HUD-Hinweis, Abbruch durch anderen Strich (führt nichts aus), Rechtsklick (Kontextmenü öffnet trotzdem), App-Wechsel; kein Timer; Zeile im Tab „Gesten“ mit Schalter und „Neu aufnehmen“; Bestätigungsgeste darf keine globale Beenden-Geste sein; eigene Kürzel mit ⌘Q bleiben gesperrt.
  3. `README.md`: „Quit App“ in die Listen der eingebauten Aktionen (um Zeilen 17, 133, 236); neuer Abschnitt „Quit confirmation“.
  4. `gesten-standard-vorschlag.md` Zeile ~102 („Ob die Bestätigungsgeste ↑↓↑→ bleibt“): als entschieden markieren (bleibt, änderbar, #77).
  5. **`CLAUDE.md` nicht ändern.** Im Abschlussbericht dem Nutzer vorschlagen, die Zeile unter „Offene Entscheidungen“ zu ersetzen durch: „**„App beenden“ (⌘Q)** ist entschieden (Issue #77): globale Aktion ↑↓↑← mit abschaltbarer Bestätigungsgeste ↑↓↑→.“
- **Verifikationsbefehl:** CORE; MAC-ALL.
- **Commit:** `Document the quit confirmation`
- **Manuelle Prüfung auf dem Mac (Nutzer):**
  - M6: ↑↓↑← zeigt „Zum Beenden bestätigen: ↑↓↑→“ bis zum nächsten Strich; ↑↓↑→ beendet die App.
  - M7: ← nach dem Hinweis geht **nicht** zurück, der Hinweis verschwindet.
  - M8: Rechtsklick nach dem Hinweis bricht ab, Kontextmenü öffnet sich trotzdem.
  - M9: ⌘Tab zu anderer App bricht ab.
  - M10: Bestätigung aus → Geste beendet sofort.
  - M11: Bei vorderem Einstellungsfenster beendet Geste + Bestätigung Gesto selbst (erwartet, wie ⌘W).
  - M12: Neu aufnehmen und Schalter wirken ohne Neustart.
- **Nach Task 17 (Nutzer):** PR `feat/77-quit-confirmation` mit `Closes #77`.
- **Akzeptanzkriterien:**
  - [ ] Doku aktuell, `CLAUDE.md` unverändert
  - [ ] CORE und MAC-ALL grün

## Risiken

- **⌘Tab per CGEvent (M3):** ohne echte Modifier-Events kann der App-Umschalter ausbleiben. Kein Fix in #76, ggf. Folge-Issue.
- **Downgrade:** Ein älterer Build verwirft eigene Kürzel mit Sondertasten. Für privaten Frühstand akzeptiert, im PR erwähnen.
- **Debug „Hilfeleiste zeigen“** kann einen offenen Hinweis überlagern – akzeptiert.
- **Testerwartungen, die Defaults aufzählen** (Task 9): nach dem ersten MAC-ALL-Lauf gezielt ergänzen.
