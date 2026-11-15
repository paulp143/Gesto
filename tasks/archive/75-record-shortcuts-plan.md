# Plan: Issue #75 – Eigene Tastenkürzel über Tastendruck anlegen

> **Status:** Bereit. Baut auf `feat/74-edit-bundled-profiles` auf (noch nicht gemergt). Der fertige #74-Plan liegt in `tasks/archive/74-edit-bundled-profiles-plan.md`.

## Ziel

Ein Tastenkürzel wird durch Drücken der Tasten eingegeben, wie in den Tastatureinstellungen von macOS. Jedes Kürzel hat einen frei wählbaren Namen, der im HUD (Hilfeleiste) erscheint.

Akzeptanzkriterien (Issue #75):
- Eingabefeld erkennt Modifier und Taste (z. B. ⌘⇧R)
- Ungültige Kombinationen werden mit Hinweis abgelehnt
- Name der Aktion ist frei wählbar und erscheint im HUD
- Kürzel werden ohne Datei gespeichert (UserDefaults über `SettingsStore`, gibt es schon)

## Entscheidungen des Nutzers (2026-11-14, fest)

1. Verwaltung (anlegen, umbenennen, Tasten neu aufnehmen, löschen) in einem **neuen Abschnitt „Eigene Tastenkürzel“ im Tab „Gesten“**, unter der Liste „Global“. Kein neuer Tab.
2. **Kein** Eintrag „Neues Kürzel…“ im Aktions-Menü. Ein Kürzel wird im Abschnitt angelegt und danach im Aktions-Menü unter der bestehenden Gruppe „Eigene Kürzel“ gewählt.
3. Löschen eines belegten Kürzels: **Rückfrage mit Anzahl der Gesten**, danach werden alle Belegungen mit diesem Kürzel entfernt (global, eigene Profile, Diffs mitgelieferter Profile). Unbelegte Kürzel werden ohne Rückfrage gelöscht.
4. Abgelehnt werden: kein ⌘/⌃, Tasten außerhalb `KeyCombination.supportedKeys` (Sondertasten kommen mit #76) und eine **feste Liste von macOS-Systemkürzeln**. Doppelte Tasten und doppelte Namen sind **erlaubt**.

## Bestand (geprüft)

- `UserShortcut(id:title:keys:)` failable, trimmt, lehnt leere Werte und Steuerzeichen ab ([UserShortcut.swift:12-24](../GestoCore/Sources/GestoCore/UserShortcut.swift)). `customAction` ist die Aktion des Hot Path.
- `GestoSettings.userShortcuts` wird gespeichert, geladen (`LossyUserShortcut`, `uniqueByID`) und codiert. **Keine** Mutations-API.
- `ActionReference.userShortcut(id:)` ([BindingOverride.swift:8](../GestoCore/Sources/GestoCore/BindingOverride.swift)). `setGlobalBinding`/`setAppProfileBinding`/`setBundledProfileBinding` nehmen nur auflösbare Referenzen an.
- `StoredAppProfile.bindingOverrides` ist `public internal(set)`, `key` = kleingeschriebene Bundle-ID ([StoredAppProfile.swift:15,41](../GestoCore/Sources/GestoCore/StoredAppProfile.swift)) → Bereinigung muss im Core liegen.
- `writeBundledDiff` entfernt einen Eintrag, wenn der Diff leer und das Profil aktiv ist ([BundledProfiles.swift:201-240](../GestoCore/Sources/GestoCore/BundledProfiles.swift)). `bundledProfileHasChanges` ist wahr, sobald ein Eintrag existiert.
- HUD: `ActionPresentation.hintText(for:)` → `title(for: BoundAction)` → `.custom(c)` liefert `c.title` ([ActionPresentation.swift:32-44](../GestoMac/Sources/GestoMac/ActionPresentation.swift)). **Kriterium 3 braucht nur einen Test.**
- Gruppe „Eigene Kürzel“ im Aktions-Menü: `GlobalBindingsSettingsModel.choiceGroups(userShortcuts:)` – zeigt neue Kürzel automatisch.
- `SettingsModel` kapselt Core-Mutationen in `store.update { }`, Bool-Ergebnisse über `var success` ([SettingsModel.swift:81-145](../GestoMac/Sources/GestoMac/SettingsModel.swift)). `SettingsStore.update` überspringt gleiche Werte, speichert und ruft `onChange` (AppDelegate wendet an).
- Senden: `KeyboardLayoutResolver.keyCode(for:in:keyboardType:)` per `UCKeyTranslate` mit ⌘-Status und `kUCKeyTranslateNoDeadKeysMask` ([KeyboardLayoutResolver.swift:9-35](../GestoMac/Sources/GestoMac/KeyboardLayoutResolver.swift)). `ActionShortcut(keys:)?.displayText` liefert „⌃⌥⇧⌘R“ ([ActionShortcut.swift:69-97](../GestoMac/Sources/GestoMac/ActionShortcut.swift)).
- Seam-Muster für OS-Hooks: Struct aus `@MainActor`-Closures mit Token (`MouseDownTapDriver`, [SystemMouseDownMonitor.swift:7-37](../GestoMac/Sources/GestoMac/SystemMouseDownMonitor.swift)).
- `SettingsWindow.performKeyEquivalent` macht aus ⌘W ein `performClose` ([SettingsWindow.swift:15-21](../GestoMac/Sources/GestoMac/SettingsWindow.swift)). Es gibt noch keinen `NSEvent`-Monitor.
- **Mac-Testtarget ohne Host-App:** getestete Quelldateien stehen einzeln in [GestoMac/project.yml:62-118](../GestoMac/project.yml). Jede neue Mac-Datei dort eintragen und `xcodegen generate` ausführen.
- Testdoubles: `InMemorySettingsStorage`, `SettingsStore(storage:)`, `SettingsModel(store:)` ([SettingsTestDoubles.swift](../GestoMac/Tests/GestoMacTests/SettingsTestDoubles.swift)); Fixture-Muster in [GlobalBindingsSettingsModelTests.swift:9-34](../GestoMac/Tests/GestoMacTests/GlobalBindingsSettingsModelTests.swift).

## Architekturentscheidungen

| Punkt | Entscheidung | Begründung |
|---|---|---|
| Prüfung eines Tastendrucks | Reine Funktion `ShortcutRecorder.evaluate(character:modifiers:)` in GestoCore → `.accepted(KeyCombination)` / `.rejected(ShortcutRejection)`; feste Liste `SystemShortcuts.reserved` | Testbar mit `swift test`, kein AppKit im Core |
| Zeichen eines Tastendrucks | Aus dem **Key-Code** über `UCKeyTranslate` mit ⌘-Status und ohne Dead Keys (neue Funktion `KeyboardLayoutResolver.character(forKeyCode:in:keyboardType:)`), über `currentLayouts()`; erstes Zeichen in `supportedKeys` gewinnt | Exakt die Umkehrung des Sendewegs → Aufnahme und Senden passen zusammen. Deutsche Taste „Z“ ergibt „z“. ⇧/⌥ ändern das Zeichen nicht (bleiben Modifier). Russisch liefert mit ⌘ lateinische Zeichen |
| Abgelehnt | `NSEvent.charactersIgnoringModifiers` (⇧3 → „#“, nicht-lateinische Zeichen); US-ANSI-Fallback bei der Aufnahme („ü“ → „[“ zeigt eine andere Taste an als gedrückt); globaler Monitor/zweiter Event-Tap (Rechte, läuft dauerhaft); First-Responder-`NSViewRepresentable` (bekommt ⌘-Kürzel erst nach `performKeyEquivalent`) | |
| Tastenerfassung | **Lokaler** `NSEvent`-Monitor für `.keyDown`, **nur während einer Aufnahme** installiert, über Seam `ShortcutKeyDriver`. Handler gibt `true` zurück → Event wird geschluckt (`nil`), damit ⌘W/⌘,/⌘Q nicht in Gesto selbst auslösen | Kein Timer, kein Polling, Event-Tap unberührt |
| Mutationen | `GestoSettings`-Extension in neuer Datei `UserShortcuts.swift`: `addUserShortcut`, `renameUserShortcut`, `setUserShortcutKeys`, `userShortcutUsageCount`, `removeUserShortcut(id:bundledBundleIdentifiers:)` | `bindingOverrides` ist `internal(set)`; ein Ort |
| Löschen | Entfernt jeden Eintrag `.bound(.userShortcut(id))` (keine Tombstones): Standardgesten bekommen ihre Standardaktion zurück, hinzugefügte Gesten verschwinden. Ein mitgelieferter Eintrag, der leer und aktiv wird, wird entfernt (wie `writeBundledDiff`). Ein eigenes Profil bleibt, auch wenn leer | Nutzerentscheidung 3, „Werkseinstellung“-Anzeige bleibt korrekt |
| Name | Leer/nur Leerraum wird abgelehnt (Hinweis), **kein** Standardname. Getrimmt, max. 40 Zeichen (`UserShortcut.maximumTitleLength`) | Eindeutige HUD-Texte, Fehler nicht verstecken |
| Eingaberegel bei Ablehnung | Hinweis anzeigen, Aufnahme **bleibt aktiv** (nächster Versuch ohne Klick). Escape oder erneuter Klick bricht ab | Wie macOS-Tastatureinstellungen |
| Umbenennen | Lokaler Textzustand, Speichern bei Enter oder Fokusverlust (nicht pro Tastenanschlag) | Kein Neuaufbau des Katalogs pro Zeichen |
| Systemkürzel-Liste | ⌘Q, ⇧⌘Q, ⌥⇧⌘Q, ⌃⌘Q, ⇧⌘3, ⇧⌘4, ⇧⌘5, ⌃⇧⌘3, ⌃⇧⌘4, ⌥⌘D (exakte Modifier) | ⌘Q ist eine offene Entscheidung (#77) und darf nicht durch die Hintertür kommen; Abmelden/Sperren/Bildschirmfoto/Dock. ⌘Tab, ⌘Leertaste, ⌥⌘Esc sind ohnehin nicht darstellbar (`unsupportedKey`) |
| Kein Core-Update von `UserShortcut.init` | Gespeicherte Daten bleiben ladbar (auch Namen > 40 Zeichen) | Abwärtskompatibel |

## Datenfluss

1. Klick auf „Kürzel aufnehmen“ (Entwurf) oder auf die Tastenanzeige einer Zeile → `toggleRecording(for:)` → `driver.install`.
2. Tastendruck → lokaler Monitor (Main Thread) → `ShortcutKeyMonitor.keyEvent(keyCode:modifierFlags:character:)` → Handler → `handle(_:session:)` → `ShortcutRecorder.evaluate`.
3. Abgelehnt → Hinweis, Aufnahme läuft weiter. Angenommen → Monitor weg; Entwurf: `draftKeys` gesetzt; Zeile: `SettingsModel.setUserShortcutKeys` sofort.
4. „Hinzufügen“ → `SettingsModel.addUserShortcut` → `store.update` → UserDefaults + `onChange` → AppDelegate wendet an.
5. Kürzel erscheint im Aktions-Menü unter „Eigene Kürzel“ → Belegung `.bound(.userShortcut(id))` → Geste sendet `custom.keys`, HUD zeigt `custom.title`.
6. Umbenennen/Neu aufnehmen ändert nur das Kürzel (ID bleibt) → alle Belegungen zeigen sofort Name und Tasten.

## Feste Konventionen

- Branch `feat/75-record-shortcuts` von `feat/74-edit-bundled-profiles`. Commits Englisch, Imperativ, Trailer `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Dateien einzeln adden. **Nie committen:** `tasks/*`, `GestoMac/Signing.xcconfig`, `*.xcscheme`, `CLAUDE.md`. Vor dem ersten Commit `git config user.email` prüfen (noreply-Adresse).
- Code/Bezeichner/Kommentare Englisch, UI-Texte Deutsch. Swift Testing. 4 Leerzeichen. Kein `@unchecked Sendable`/`nonisolated(unsafe)`, keine unterdrückten Warnungen. Bestehende Kommentare/Tests nicht kürzen.
- GestoCore-Dateien importieren nur `Foundation`.
- **Core-Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Mac-Build:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build`
- **Mac-Tests:** `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test` (einzeln: `-only-testing:GestoMacTests/<SuiteStruct>`)

---

### Task 0: Branch anlegen

- **Zweck & Ziel:** Arbeitsbranch auf dem Stand von #74.
- **Schritte:**
  1. `cd /Users/paul/projects/Gesto && git status --short` → nur `tasks/*` darf geändert/unversioniert sein.
  2. `git checkout -b feat/75-record-shortcuts` (von `feat/74-edit-bundled-profiles`).
  3. `git config user.email` → muss auf `@users.noreply.github.com` enden, sonst stoppen und Nutzer fragen.
- **Verifikationsbefehl:** Core-Verifikation (muss grün sein, Ausgangslage).
- **Akzeptanzkriterien:**
  - [ ] Branch existiert, Core-Tests grün

---

### Task 1: Core – `ShortcutRecorder` und `SystemShortcuts`

- **Zweck & Ziel:** Reine Prüfung eines Tastendrucks (Zeichen + Modifier) mit genau einem Ablehnungsgrund.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/ShortcutRecorder.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/ShortcutRecorderTests.swift`
- **Imports:** Quelle: `import Foundation`. Test: `import Testing`, `@testable import GestoCore`.
- **Exakte Schnittstellen:**

```swift
import Foundation

/// Why a pressed combination cannot become a user shortcut (issue #75).
public enum ShortcutRejection: Hashable, Sendable {
    /// No printable key, or a key outside `KeyCombination.supportedKeys` (arrows, Tab, Esc,
    /// Space, keypad, F-keys, umlauts). Special keys come with issue #76.
    case unsupportedKey
    /// Neither ⌘ nor ⌃ is held.
    case missingCommandOrControl
    /// The combination belongs to macOS (see `SystemShortcuts`).
    case reservedBySystem(KeyCombination)
}

/// Outcome of one key press while recording.
public enum ShortcutRecordingResult: Hashable, Sendable {
    case accepted(KeyCombination)
    case rejected(ShortcutRejection)
}

/// Turns one key press into a `KeyCombination`. Pure; the platform layer resolves `character`
/// through the keyboard layout.
public enum ShortcutRecorder {
    /// Checks in this order, so one press gives exactly one hint:
    /// 1. `character` lowercased is a single supported key, else `.unsupportedKey`
    /// 2. `modifiers` contains ⌘ or ⌃, else `.missingCommandOrControl`
    /// 3. not reserved by `SystemShortcuts`, else `.reservedBySystem`
    public static func evaluate(character: Character?, modifiers: ShortcutModifiers) -> ShortcutRecordingResult
}

/// macOS system shortcuts the recorder refuses. Only combinations `KeyCombination` can express:
/// ⌘Tab, ⌘Space, ⌃Space and ⌥⌘Esc have no supported key and are refused as `.unsupportedKey`.
public enum SystemShortcuts {
    /// Exact matches (key and full modifier set).
    public static let reserved: Set<KeyCombination>
    public static func isReserved(_ keys: KeyCombination) -> Bool
}
```

- **Implementierungslogik:**
  1. `evaluate`: `guard let character` sonst `.rejected(.unsupportedKey)`. `let lowered = String(character).lowercased()`; `guard lowered.count == 1, let key = lowered.first, KeyCombination.isSupportedKey(key)` sonst `.rejected(.unsupportedKey)`.
  2. `guard let keys = KeyCombination(key: key, modifiers: modifiers)` sonst `.rejected(.missingCommandOrControl)` (der Schlüssel ist an dieser Stelle gültig, also fehlt nur ⌘/⌃).
  3. `if SystemShortcuts.isReserved(keys) { return .rejected(.reservedBySystem(keys)) }`; sonst `.accepted(keys)`.
  4. `reserved` als privates Helper-Literal: `private static func combo(_ key: Character, _ modifiers: ShortcutModifiers) -> KeyCombination { KeyCombination(key: key, modifiers: modifiers)! }` – Force-Unwrap hier ist zulässig, weil alle Literale ⌘ oder ⌃ enthalten und der Test `everyReservedEntryIsValid` das absichert. Liste:
     `("q", [.command])`, `("q", [.command, .shift])`, `("q", [.command, .option, .shift])`, `("q", [.command, .control])`, `("3", [.command, .shift])`, `("4", [.command, .shift])`, `("5", [.command, .shift])`, `("3", [.command, .control, .shift])`, `("4", [.command, .control, .shift])`, `("d", [.command, .option])`.
  5. `isReserved(_:)` → `reserved.contains(keys)`.
- **Randfälle:** Großbuchstabe „R“ → „r“. Zeichen aus mehreren Scalars/„ß“ (`"ß".lowercased()` = „ß“, nicht unterstützt) → `.unsupportedKey`. Leere Modifier mit „r“ → `.missingCommandOrControl`. Nur ⇧/⌥ → `.missingCommandOrControl`. „ü“ ohne Modifier → `.unsupportedKey` (Reihenfolge).
- **Test-Spezifikation** (`@Suite("Shortcut recorder") struct ShortcutRecorderTests`):
  - `acceptsCommandShiftR`: `evaluate("r", [.command, .shift]) == .accepted(KeyCombination(key: "r", modifiers: [.command, .shift])!)`
  - `lowercasesUppercaseCharacter`: `"R"` → accepted mit `"r"`
  - `controlOnlyIsAccepted`: `("k", [.control])` accepted
  - `rejectsNilCharacter`: `nil` → `.rejected(.unsupportedKey)`
  - `rejectsUnsupportedCharacter` (parametrisiert über `["ü", "ß", " ", "\t", "§"]` mit `[.command]`) → `.unsupportedKey`
  - `rejectsMissingCommandOrControl` (parametrisiert über `[[], [.shift], [.option], [.shift, .option]] as [ShortcutModifiers]`) → `.missingCommandOrControl`
  - `reportsUnsupportedKeyBeforeMissingModifier`: `("ü", [])` → `.unsupportedKey`
  - `rejectsEveryReservedCombination`: für jedes `keys` in `SystemShortcuts.reserved`: `evaluate(Character(String(keys.key)), keys.modifiers) == .rejected(.reservedBySystem(keys))`
  - `reservedMatchNeedsExactModifiers`: `("q", [.command, .option])` accepted; `("3", [.command])` accepted
  - `reservedListHasTenEntries`: `SystemShortcuts.reserved.count == 10`
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test --filter ShortcutRecorderTests && swift test`
- **Commit:** `Add shortcut recorder validation`
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] Alle Tests grün, inkl. `PlatformPurityTests`
  - [ ] Keine Warnungen

---

### Task 2: Core – Mutationen der eigenen Kürzel

- **Zweck & Ziel:** Anlegen, umbenennen, Tasten ändern, Belegungen zählen und Löschen mit Bereinigung aller Belegungen.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/UserShortcuts.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/UserShortcutMutationTests.swift`
- **Imports:** Quelle `import Foundation` (für `UUID`, `trimmingCharacters`). Test `import Foundation`, `import Testing`, `@testable import GestoCore`.
- **Exakte Schnittstellen:**

```swift
import Foundation

extension UserShortcut {
    /// Longest name the settings accept (issue #75). Stored longer names still load.
    public static let maximumTitleLength = 40

    /// Trimmed (whitespace and newlines) and truncated to `maximumTitleLength`.
    /// `nil` if the result is empty or contains a control character.
    public static func normalizedTitle(_ title: String) -> String?
}

extension GestoSettings {
    /// Appends a shortcut. `nil` and no change for a rejected title or an id already in use.
    @discardableResult
    public mutating func addUserShortcut(title: String, keys: KeyCombination, id: String = UUID().uuidString) -> UserShortcut?

    /// Renames the shortcut; id and keys stay, so every binding shows the new name.
    /// `false` and no change for an unknown id or a rejected title.
    @discardableResult
    public mutating func renameUserShortcut(id: String, to title: String) -> Bool

    /// Replaces the keys; id and title stay. `false` for an unknown id.
    @discardableResult
    public mutating func setUserShortcutKeys(_ keys: KeyCombination, forID id: String) -> Bool

    /// Number of stored bindings that use `.userShortcut(id)`: global overrides plus every
    /// `appProfiles` diff (user profiles and bundled diffs, switched-off ones included).
    public func userShortcutUsageCount(id: String) -> Int

    /// Removes every `.bound(.userShortcut(id))` override from `globalBindingOverrides` and from
    /// every `appProfiles` entry, then the shortcut itself. Default gestures get their default
    /// back, added gestures disappear (no tombstones). An entry whose bundle identifier is in
    /// `bundledBundleIdentifiers` (case-insensitive) and that ends up with no overrides while
    /// switched on is removed, like a bundled diff write. User profiles stay even when empty.
    /// `false` and no change for an unknown id.
    @discardableResult
    public mutating func removeUserShortcut(id: String, bundledBundleIdentifiers: [String] = []) -> Bool
}
```

- **Implementierungslogik:**
  1. `normalizedTitle`: `let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)`; `guard !trimmed.isEmpty, !trimmed.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)` sonst `nil`; Rückgabe `String(trimmed.prefix(maximumTitleLength))`. (Gleiche Steuerzeichenregel wie `UserShortcut.init`, Zeile 18-19.)
  2. `addUserShortcut`: `guard let name = UserShortcut.normalizedTitle(title), !userShortcuts.contains(where: { $0.id == id }), let shortcut = UserShortcut(id: id, title: name, keys: keys) else { return nil }`; `userShortcuts.append(shortcut)`; `return shortcut`.
  3. `renameUserShortcut`: `guard let index = userShortcuts.firstIndex(where: { $0.id == id }), let name = UserShortcut.normalizedTitle(title), let renamed = UserShortcut(id: id, title: name, keys: userShortcuts[index].keys) else { return false }`; `userShortcuts[index] = renamed`; `true`.
  4. `setUserShortcutKeys`: analog mit `title: userShortcuts[index].title, keys: keys`.
  5. `userShortcutUsageCount`: `let target = BindingOverride.bound(.userShortcut(id: id))`; `globalBindingOverrides.values.filter { $0 == target }.count + appProfiles.reduce(0) { $0 + $1.bindingOverrides.values.filter { $0 == target }.count }`. (`BindingOverride` ist `Equatable`; falls nicht, per `if case .bound(.userShortcut(let other)) = value, other == id` vergleichen.)
  6. `removeUserShortcut`:
     1. `guard userShortcuts.contains(where: { $0.id == id }) else { return false }`
     2. `let isTarget: (BindingOverride) -> Bool = { $0 == .bound(.userShortcut(id: id)) }`
     3. `globalBindingOverrides = globalBindingOverrides.filter { !isTarget($0.value) }`
     4. `let bundledKeys = Set(bundledBundleIdentifiers.map { $0.lowercased() })`
     5. Für jeden Index von `appProfiles` (rückwärts oder per neuem Array): `appProfiles[i].bindingOverrides = appProfiles[i].bindingOverrides.filter { !isTarget($0.value) }`; danach `appProfiles.removeAll { bundledKeys.contains($0.key) && $0.bindingOverrides.isEmpty && $0.isEnabled }` – **nur** Einträge, die durch diesen Aufruf leer wurden: dafür vorher die Keys sammeln, deren Overrides sich geändert haben (`changedKeys`), und `removeAll` zusätzlich auf `changedKeys.contains($0.key)` beschränken.
     6. `userShortcuts.removeAll { $0.id == id }`; `return true`.
- **Randfälle:** Doppelter Name/Tasten erlaubt. Leerer/Steuerzeichen-Name → `nil`/`false`. Unbekannte ID → `false`, keine Änderung. Abgeschaltetes mitgeliefertes Profil (isEnabled false) mit leerem Diff bleibt (Schalter bleibt gespeichert). Andere Kürzel und andere Belegungen bleiben unverändert.
- **Test-Spezifikation** (`@Suite("User shortcut mutations") struct UserShortcutMutationTests`). Helfer:
  ```swift
  private let keysR = KeyCombination(key: "r", modifiers: [.command, .shift])!
  private let keysK = KeyCombination(key: "k", modifiers: [.control])!
  private func vsCode() -> BundledProfileBase {
      BundledProfileBase(ActionProfile(
          bundleIdentifier: "com.microsoft.VSCode",
          source: "com.microsoft.VSCode.json",
          bindings: ActionBindings([Gesture(.up, .left): .builtIn(.undo)])
      ))
  }
  private func app(_ id: String) -> LauncherApp { LauncherApp(bundleIdentifier: id, name: "App")! }
  ```
  - `normalizedTitleTrimsAndTruncates`: `"  Neu laden  "` → `"Neu laden"`; 50 × „a“ → 40 Zeichen
  - `normalizedTitleRejectsEmptyAndControlCharacters`: `""`, `"   "`, `"A\u{0007}B"` → `nil`
  - `addAppendsAndReturnsShortcut`: `add(title: "Neu laden", keys: keysR, id: "s1")` → nicht nil, `userShortcuts.map(\.id) == ["s1"]`, Titel und Tasten stimmen
  - `addRejectsEmptyTitle`: `"  "` → `nil`, Liste leer
  - `addRejectsDuplicateID`: zweimal `id: "s1"` → zweites `nil`, Anzahl 1
  - `addAllowsDuplicateNamesAndKeys`: zwei Einträge mit gleichem Namen und `keysR`, IDs `s1`, `s2` → Anzahl 2
  - `addGeneratesIDByDefault`: ohne `id` → ID nicht leer
  - `renameKeepsIDAndKeys`
  - `renameRejectsEmptyTitleAndUnknownID`: beide `false`, unverändert
  - `setKeysKeepsIDAndTitle`; `setKeysUnknownIDReturnsFalse`
  - `usageCountCountsGlobalUserAndBundledDiffs`: `s1` anlegen; `setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)`; `addAppProfile(app("com.example.app"), reservedBundleIdentifiers: [])` + `setAppProfileBinding(.userShortcut(id: "s1"), for: Gesture(.down), bundleIdentifier: "com.example.app")`; `setBundledProfileBinding(.userShortcut(id: "s1"), for: Gesture(.up, .left), base: vsCode())` → Anzahl 3; für `"other"` → 0
  - `removeUnboundShortcut`: → `true`, Liste leer
  - `removeRestoresGlobalDefault`: wie oben global auf `Gesture(.left)` → nach `remove` `globalBindingOverrides[Gesture(.left)] == nil` und `globalBindings(defaults: .globalDefaults).action(for: Gesture(.left)) == .builtIn(.back)`
  - `removeDropsAddedGlobalGesture`: Bindung auf `Gesture(.down, .left, .up)` (keine Standardgeste) → danach keine Aktion für diese Geste
  - `removeClearsUserProfileBindingButKeepsEmptyProfile`: Profil existiert noch, `bindingOverrides.isEmpty`
  - `removeDropsEmptyEnabledBundledEntry`: Diff nur mit dem Kürzel, `remove(id: "s1", bundledBundleIdentifiers: ["com.microsoft.VSCode"])` → `bundledProfileHasChanges(vsCode()) == false`
  - `removeKeepsDisabledBundledEntry`: zusätzlich `setBundledProfileEnabled(false, base: vsCode())` → Eintrag bleibt, `isBundledProfileEnabled(vsCode()) == false`
  - `removeKeepsBundledEntryWithOtherChanges`: zweite Änderung `.builtIn(.redo)` auf `Gesture(.down, .up)` → Eintrag bleibt mit genau dieser Änderung
  - `removeLeavesOtherShortcutsAndBindingsUntouched`: `s2` global auf `Gesture(.right, .down)` bleibt
  - `removeUnknownIDReturnsFalse`: Settings unverändert (`==` vorher/nachher)
  - `mutationsSurviveEncodeDecodeRoundTrip`: `add`, `rename`, `setKeys`; dann über `SettingsStore(storage:)` mit In-Memory-Storage wie in `SettingsStoreTests` speichern und neu laden → gleiche `userShortcuts`. (Muster aus `GestoCore/Tests/GestoCoreTests/SettingsStoreTests.swift` übernehmen; falls dort ein In-Memory-Storage-Typ existiert, ihn wiederverwenden.)
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test --filter UserShortcutMutationTests && swift test`
- **Commit:** `Add user shortcut mutations to settings`
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] Alle Tests grün, keine Warnungen

---

### Task 3: Mac – Zeichen aus Key-Code (`KeyboardLayoutResolver`)

- **Zweck & Ziel:** Umkehrung des Sendewegs: Key-Code → Zeichen aus `supportedKeys`.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/KeyboardLayoutResolver.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/KeyboardLayoutResolverTests.swift` (erweitern)
- **Imports:** unverändert (`Carbon.HIToolbox`, `CoreGraphics`); `GestoCore` in der Quelle ergänzen (`import GestoCore`) für `KeyCombination`.
- **Exakte Schnittstellen:**

```swift
/// Character the key with `keyCode` types while ⌘ is held, on the first layout in `layouts`
/// whose result is in `KeyCombination.supportedKeys` (lowercased). Same translate state as
/// `keyCode(for:in:keyboardType:)`, so recording and sending round-trip. `nil` if no layout
/// yields a supported character (arrows, umlauts, empty data).
static func character(forKeyCode keyCode: CGKeyCode, in layouts: [CFData], keyboardType: UInt32) -> Character?

/// Single-layout variant; `nil` for empty data or a result that is not exactly one UTF-16 unit.
static func character(forKeyCode keyCode: CGKeyCode, in layoutData: CFData, keyboardType: UInt32) -> Character?
```

- **Implementierungslogik:**
  1. Einzel-Layout: gleiche Vorbereitung wie `keyCode(for:in:keyboardType:)` (Zeilen 10-14: Länge prüfen, `UCKeyboardLayout`-Pointer, `modifierState = UInt32((cmdKey >> 8) & 0xFF)`). Ein einziger `UCKeyTranslate`-Aufruf mit `UInt16(keyCode)`, `kUCKeyActionDown`, `kUCKeyTranslateNoDeadKeysMask`. Bei `status == noErr, length == 1` → `Unicode.Scalar(buffer[0]).map(Character.init)`; sonst `nil`.
  2. Liste: `for layout in layouts { if let c = character(forKeyCode:in: layout,…), let lowered = String(c).lowercased().first, KeyCombination.isSupportedKey(lowered) { return lowered } }`; `return nil`.
  3. Gemeinsamen Code mit `keyCode(for:)` nur extrahieren, wenn es ohne Verhaltensänderung geht (privater Helper `translate(_ code: UInt16, layout:keyboardType:) -> UniChar?`); bestehende Doku nicht kürzen.
- **Test-Spezifikation** (neue Tests in `KeyboardLayoutResolverTests`, Helfer `layout(_:)` vorhanden):
  - `characterForKeyCodeOnUSLayout`: parametrisiert `[(6, "z"), (13, "w"), (15, "r"), (43, ","), (33, "[")]` mit `"com.apple.keylayout.US"`
  - `characterForKeyCodeOnGermanLayout`: `"com.apple.keylayout.German"`: Code 16 → „z“, Code 6 → „y“
  - `germanUmlautKeyIsUnsupported`: German, Code 33 (Position „ü“) → Listenvariante `nil`
  - `fallsBackToNextLayout`: Liste `[German, US]`, Code 33 → „[“
  - `arrowKeyHasNoCharacter`: US, Code 123 → `nil`
  - `emptyLayoutDataHasNoCharacter`: `Data() as CFData` → `nil`
  - `roundTripsEverySupportedKeyOnUS`: für jedes Zeichen in `KeyCombination.supportedKeys`: `keyCode(for:)` auf US → nicht nil → `character(forKeyCode:)` == Zeichen
- **Verifikationsbefehl:** Mac-Tests mit `-only-testing:GestoMacTests/KeyboardLayoutResolverTests`, danach Mac-Build.
- **Commit:** `Resolve recorded key codes through the keyboard layout`
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt, alle Tests grün, keine Warnungen

---

### Task 4: Mac – `SettingsModel`-Weiterleitungen und Tastenmonitor-Seam

- **Zweck & Ziel:** Mutationen über `store.update` erreichbar machen; Tastenerfassung hinter einem testbaren Seam.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/SettingsModel.swift`
  - Erstellen: `GestoMac/Sources/GestoMac/ShortcutKeyMonitor.swift`
  - Ändern: `GestoMac/project.yml` (unter `GestoMacTests.sources` nach `KeyboardLayoutResolver.swift`: `- path: Sources/GestoMac/ShortcutKeyMonitor.swift`)
  - Testdatei: `GestoMac/Tests/GestoMacTests/ShortcutKeyMonitorTests.swift`
- **Imports:** `ShortcutKeyMonitor.swift`: `import AppKit`, `import Carbon.HIToolbox` (für `kVK_Escape`), `import GestoCore`.
- **`SettingsModel` (nach `moveGlobalBinding`, gleiche Doku-Form „(issue #75). Writing persists and reaches the profile switcher through `onChange`.“):**

```swift
@discardableResult
func addUserShortcut(title: String, keys: KeyCombination, id: String) -> UserShortcut? {
    var added: UserShortcut?
    store.update { added = $0.addUserShortcut(title: title, keys: keys, id: id) }
    return added
}
@discardableResult
func renameUserShortcut(id: String, to title: String) -> Bool
@discardableResult
func setUserShortcutKeys(_ keys: KeyCombination, forID id: String) -> Bool
func userShortcutUsageCount(id: String) -> Int { settings.userShortcutUsageCount(id: id) }
@discardableResult
func removeUserShortcut(id: String, bundledBundleIdentifiers: [String]) -> Bool
```
  (Bool-Varianten mit `var success = false` wie `moveGlobalBinding`.)

- **`ShortcutKeyMonitor.swift`:**

```swift
/// One key press seen while recording a shortcut (issue #75); the character is already
/// resolved through the keyboard layout.
enum ShortcutKeyEvent: Equatable, Sendable {
    /// Escape without modifiers: cancels the recording.
    case escape
    /// Any other key. `character` is `nil` for keys without a supported character (keypad, arrows).
    case key(character: Character?, modifiers: ShortcutModifiers)
}

/// Installs and removes the key capture. A seam like `MouseDownTapDriver`, so the recording
/// model is testable without AppKit events.
struct ShortcutKeyDriver {
    /// Starts capturing key-down events of Gesto's own windows. `handler` returns `true` to
    /// swallow the event. Returns an opaque token, `nil` if capture could not start.
    let install: @MainActor (_ handler: @escaping @MainActor (ShortcutKeyEvent) -> Bool) -> AnyObject?
    let remove: @MainActor (AnyObject) -> Void

    /// Local `NSEvent` monitor for `.keyDown`, only while installed. Never a global monitor.
    static let system = ShortcutKeyDriver(install: { handler in ... }, remove: { token in ... })
}

extension ShortcutModifiers {
    /// ⌘, ⇧, ⌥ and ⌃ of `flags`; caps lock, fn and the rest are ignored.
    init(_ flags: NSEvent.ModifierFlags)
}

enum ShortcutKeyMonitor {
    /// Pure mapping of one key-down event. Escape (`kVK_Escape`) without ⌘⇧⌥⌃ → `.escape`.
    /// Keypad keys (`.numericPad`) → `.key(character: nil, …)`, because they would send the
    /// main-block key. Otherwise `.key(character: character, modifiers:)`.
    static func keyEvent(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags, character: Character?) -> ShortcutKeyEvent
}

/// Token of the local monitor.
@MainActor
private final class LocalKeyMonitorToken {
    let monitor: Any
    init(monitor: Any) { self.monitor = monitor }
}
```

- **Implementierungslogik `system`:**
  1. `install`: `let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in ... }`; `guard let monitor else { return nil }`; `return LocalKeyMonitorToken(monitor: monitor)`.
  2. Im Block: `let swallow = MainActor.assumeIsolated { () -> Bool in`
     - `if event.isARepeat { return true }` (Wiederholung schlucken, nicht melden)
     - `let character = KeyboardLayoutResolver.character(forKeyCode: CGKeyCode(event.keyCode), in: KeyboardLayoutResolver.currentLayouts(), keyboardType: KeyboardLayoutResolver.currentKeyboardType)`
     - `return handler(ShortcutKeyMonitor.keyEvent(keyCode: event.keyCode, modifierFlags: event.modifierFlags, character: character))`
     - `}`; `return swallow ? nil : event`. (Nur `Bool` aus `assumeIsolated` zurückgeben, weil `NSEvent` nicht `Sendable` ist; Muster `SystemMouseDownMonitor.swift:58`.)
  3. `remove`: `guard let token = token as? LocalKeyMonitorToken else { return }`; `NSEvent.removeMonitor(token.monitor)`.
  4. `ShortcutModifiers.init(_ flags:)`: `var m: ShortcutModifiers = []`; je `.command/.shift/.option/.control` einfügen; `self = m`.
  5. `keyEvent`: `let modifiers = ShortcutModifiers(modifierFlags)`; `if keyCode == UInt16(kVK_Escape) && modifiers.isEmpty { return .escape }`; `if modifierFlags.contains(.numericPad) { return .key(character: nil, modifiers: modifiers) }`; `return .key(character: character, modifiers: modifiers)`.
- **Randfälle:** Pfeiltasten setzen in AppKit `.numericPad` → `character: nil` (passt, ohnehin nicht unterstützt). Feststelltaste ignoriert. Kompiliert `static let system` nicht als `Sendable`, prüfen, dass alle Closures `@MainActor` sind (wie `MouseDownTapDriver`) – **kein** `@unchecked Sendable`.
- **Test-Spezifikation** (`@MainActor @Suite("Shortcut key monitor") struct ShortcutKeyMonitorTests`):
  - `modifierMappingCoversFourModifiers`: `[.command, .shift, .option, .control]` → alle vier
  - `modifierMappingIgnoresCapsLockAndFunction`: `[.capsLock, .function, .command]` → `[.command]`
  - `plainEscapeCancels`: `keyEvent(53, [], nil) == .escape`
  - `escapeWithCommandIsAKey`: `keyEvent(53, [.command], nil) == .key(character: nil, modifiers: [.command])`
  - `numericPadDropsCharacter`: `keyEvent(83, [.numericPad, .command], "1") == .key(character: nil, modifiers: [.command])`
  - `regularKeyPassesCharacter`: `keyEvent(15, [.command, .shift], "r") == .key(character: "r", modifiers: [.command, .shift])`
  - In `SettingsModelTests.swift` (bestehend) ergänzen: `userShortcutMutationsPersist`: `addUserShortcut` → `InMemorySettingsStorage.data` neu laden (`SettingsStore(storage:)` + `SettingsModel(store:)`) → Kürzel vorhanden; `renameUserShortcut`, `setUserShortcutKeys`, `removeUserShortcut` liefern `true` und wirken.
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate`, dann Mac-Tests mit `-only-testing:GestoMacTests/ShortcutKeyMonitorTests -only-testing:GestoMacTests/SettingsModelTests`, danach Mac-Build.
- **Commit:** `Add shortcut key capture seam and settings passthrough`
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt, Tests grün, keine Warnungen, kein globaler Monitor

---

### Task 5: Mac – `UserShortcutsSettingsModel`

- **Zweck & Ziel:** Zustand des neuen Abschnitts: Zeilen, Entwurf, Aufnahme, Hinweise, Löschrückfrage.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/UserShortcutsSettingsModel.swift`
  - Ändern: `GestoMac/project.yml` (`- path: Sources/GestoMac/UserShortcutsSettingsModel.swift` unter `GestoMacTests.sources`)
  - Ändern: `GestoMac/Tests/GestoMacTests/SettingsTestDoubles.swift` (Fake-Driver)
  - Testdatei: `GestoMac/Tests/GestoMacTests/UserShortcutsSettingsModelTests.swift`
- **Imports:** `import Foundation`, `import GestoCore`, `import Observation`.
- **Exakte Schnittstellen:**

```swift
/// State of the "Eigene Tastenkürzel" section in the gestures tab (issue #75): list, draft row,
/// key recording, hints and delete confirmation. Key capture runs only while recording.
@MainActor
@Observable
final class UserShortcutsSettingsModel {
    struct Row: Identifiable, Equatable {
        let id: String
        let title: String
        /// "⌘⇧R"
        let keysText: String
        /// "Auf 1 Geste" / "Auf 3 Gesten"; `nil` when unbound.
        let usageText: String?
        let accessibilityLabel: String
    }

    enum Target: Hashable {
        case draft
        case row(String)
    }

    struct Hint: Equatable {
        let target: Target
        let text: String
        let isError: Bool
    }

    struct PendingDeletion: Equatable {
        let id: String
        let title: String
        let usageCount: Int
    }

    // German UI strings
    static let sectionTitle = "Eigene Tastenkürzel"
    static let footer = "Lege ein Kürzel an, indem du die Tasten drückst, und gib ihm einen Namen. Der Name erscheint in der Hilfeleiste. Wähle das Kürzel danach bei einer Geste unter „Eigene Kürzel“ aus."
    static let emptyText = "Noch keine eigenen Kürzel."
    static let namePlaceholder = "Name"
    static let recordTitle = "Kürzel aufnehmen"
    static let recordingTitle = "Tasten drücken …"
    static let recordingPrompt = "Drücke jetzt die Tastenkombination. Escape bricht ab."
    static let recordingUnavailable = "Die Aufnahme konnte nicht starten."
    static let addTitle = "Hinzufügen"
    static let deleteTitle = "Löschen"
    static let cancelTitle = "Abbrechen"
    static let missingModifierHint = "Ein Kürzel braucht ⌘ oder ⌃. Halte eine davon gedrückt."
    static let unsupportedKeyHint = "Diese Taste geht noch nicht. Erlaubt sind Buchstaben, Ziffern und Satzzeichen. Pfeil-, Tab-, Leer- und Esc-Taste kommen später."
    static let emptyNameHint = "Gib dem Kürzel einen Namen."
    static func reservedHint(_ keysText: String) -> String { "\(keysText) ist ein Systemkürzel von macOS. Wähle eine andere Kombination." }
    static func savedHint(title: String, keysText: String) -> String { "Gespeichert: „\(title)“ auf \(keysText)." }
    static func usageText(_ count: Int) -> String? { count == 0 ? nil : (count == 1 ? "Auf 1 Geste" : "Auf \(count) Gesten") }
    static func rerecordLabel(_ title: String) -> String { "Tasten von „\(title)“ neu aufnehmen" }
    static func deletionTitle(_ title: String) -> String { "Kürzel „\(title)“ löschen?" }
    static func deletionMessage(_ pending: PendingDeletion) -> String {
        let place = pending.usageCount == 1 ? "einer Geste" : "\(pending.usageCount) Gesten"
        let what = pending.usageCount == 1 ? "wird diese Belegung" : "werden diese Belegungen"
        return "„\(pending.title)“ liegt auf \(place). Beim Löschen \(what) entfernt. Standardgesten bekommen wieder ihre Standardaktion."
    }

    private(set) var recordingTarget: Target?
    var isRecording: Bool { recordingTarget != nil }
    private(set) var hint: Hint?
    private(set) var pendingDeletion: PendingDeletion?
    var draftTitle: String = ""
    private(set) var draftKeys: KeyCombination?

    init(
        settings: SettingsModel,
        bundledBundleIdentifiers: [String],
        driver: ShortcutKeyDriver = .system,
        makeID: @escaping () -> String = { UUID().uuidString }
    )

    var rows: [Row] { get }
    var draftKeysText: String? { get }
    var canAddDraft: Bool { get }

    func toggleRecording(for target: Target)
    func cancelRecording()
    func addDraft()
    func rename(id: String, to title: String)
    func requestDelete(id: String)
    func confirmDelete()
    func cancelDelete()
}
```

- **Private Zustände:** `settings`, `bundledBundleIdentifiers`, `driver`, `makeID`, `private var monitorToken: AnyObject?`, `private var session = 0` (alle `@ObservationIgnored` außer den oben `private(set)`-Werten).
- **Hilfsfunktion:** `private static func keysText(_ keys: KeyCombination) -> String { ActionShortcut(keys: keys)?.displayText ?? String(keys.key).uppercased() }`.
- **Implementierungslogik:**
  1. `rows`: `settings.userShortcuts.map { s in let count = settings.userShortcutUsageCount(id: s.id); let text = keysText(s.keys); return Row(id: s.id, title: s.title, keysText: text, usageText: Self.usageText(count), accessibilityLabel: [s.title, text, Self.usageText(count)].compactMap { $0 }.joined(separator: ", ")) }`. Reihenfolge = gespeicherte Reihenfolge.
  2. `draftKeysText`: `draftKeys.map(Self.keysText)`. `canAddDraft`: `draftKeys != nil && UserShortcut.normalizedTitle(draftTitle) != nil`.
  3. `toggleRecording(for target)`: `if recordingTarget == target { cancelRecording(); return }`; `cancelRecording()`; `session += 1`; `let current = session`; `recordingTarget = target`; `hint = Hint(target: target, text: Self.recordingPrompt, isError: false)`; `monitorToken = driver.install { [weak self] event in guard let self else { return false }; return self.handle(event, session: current) }`; wenn `monitorToken == nil`: `recordingTarget = nil`, `hint = Hint(target: target, text: Self.recordingUnavailable, isError: true)`.
  4. `cancelRecording()` (idempotent): `if let token = monitorToken { driver.remove(token) }`; `monitorToken = nil`; wenn `recordingTarget != nil`: `recordingTarget = nil`, `hint = nil`. `session += 1`.
  5. `private func handle(_ event: ShortcutKeyEvent, session: Int) -> Bool`: `guard session == self.session, let target = recordingTarget else { return false }`.
     - `.escape` → `cancelRecording()`, `return true`.
     - `.key(character, modifiers)` → `switch ShortcutRecorder.evaluate(character: character, modifiers: modifiers)`:
       - `.rejected(.unsupportedKey)` → `hint = Hint(target: target, text: Self.unsupportedKeyHint, isError: true)`
       - `.rejected(.missingCommandOrControl)` → `missingModifierHint`
       - `.rejected(.reservedBySystem(let keys))` → `Self.reservedHint(Self.keysText(keys))`
       - `.accepted(let keys)` → `stopMonitor()` (Token entfernen, `recordingTarget = nil`, ohne `hint` zu löschen); bei `.draft`: `draftKeys = keys`, `hint = nil`; bei `.row(let id)`: `settings.setUserShortcutKeys(keys, forID: id)`, `let title = settings.userShortcuts.first { $0.id == id }?.title ?? ""`, `hint = Hint(target: target, text: Self.savedHint(title: title, keysText: Self.keysText(keys)), isError: false)`.
       - immer `return true`.
  6. `addDraft()`: `guard let keys = draftKeys else { return }`; `guard UserShortcut.normalizedTitle(draftTitle) != nil else { hint = Hint(target: .draft, text: Self.emptyNameHint, isError: true); return }`; `guard let added = settings.addUserShortcut(title: draftTitle, keys: keys, id: makeID()) else { return }`; `draftTitle = ""`; `draftKeys = nil`; `hint = Hint(target: .row(added.id), text: Self.savedHint(title: added.title, keysText: Self.keysText(added.keys)), isError: false)`.
  7. `rename(id:to:)`: `guard let current = settings.userShortcuts.first(where: { $0.id == id }) else { return }`; `guard let name = UserShortcut.normalizedTitle(title) else { hint = Hint(target: .row(id), text: Self.emptyNameHint, isError: true); return }`; `if name == current.title { return }`; `settings.renameUserShortcut(id: id, to: name)`; `hint = nil`.
  8. `requestDelete(id:)`: `cancelRecording()`; `guard let s = settings.userShortcuts.first(where: { $0.id == id }) else { return }`; `let count = settings.userShortcutUsageCount(id: id)`; `if count == 0 { settings.removeUserShortcut(id: id, bundledBundleIdentifiers: bundledBundleIdentifiers); hint = nil } else { pendingDeletion = PendingDeletion(id: id, title: s.title, usageCount: count) }`.
  9. `confirmDelete()`: `guard let p = pendingDeletion else { return }`; `pendingDeletion = nil`; `settings.removeUserShortcut(id: p.id, bundledBundleIdentifiers: bundledBundleIdentifiers)`; `hint = nil`.
  10. `cancelDelete()`: `pendingDeletion = nil`.
- **Fake-Driver in `SettingsTestDoubles.swift`:**

```swift
/// Records installs/removes and lets tests send key events (issue #75).
@MainActor
final class FakeShortcutKeyDriver {
    private(set) var installCount = 0
    private(set) var removeCount = 0
    var failsToInstall = false
    private var handler: (@MainActor (ShortcutKeyEvent) -> Bool)?
    var isInstalled: Bool { handler != nil }

    var driver: ShortcutKeyDriver {
        ShortcutKeyDriver(
            install: { [self] handler in
                guard !failsToInstall else { return nil }
                installCount += 1
                self.handler = handler
                return NSObject()
            },
            remove: { [self] _ in
                removeCount += 1
                handler = nil
            }
        )
    }

    /// Sends `event` like the local monitor; returns whether it was swallowed. `false` if not installed.
    @discardableResult
    func send(_ event: ShortcutKeyEvent) -> Bool { handler?(event) ?? false }
}
```

- **Test-Spezifikation** (`@MainActor @Suite("User shortcuts settings model") struct UserShortcutsSettingsModelTests`). Fixture: `InMemorySettingsStorage` → `SettingsStore(storage:)` → `SettingsModel(store:)` → `FakeShortcutKeyDriver` → Modell mit `bundledBundleIdentifiers: ["com.microsoft.VSCode"]`, `makeID` liefert `"s1"`, `"s2"`, … (Zähler). `keysR = KeyCombination(key: "r", modifiers: [.command, .shift])!`.
  - `recordingInstallsAndCancelRemovesMonitor`: `toggleRecording(.draft)` → `isInstalled`, `hint?.text == recordingPrompt`; `cancelRecording()` → `removeCount == 1`, `!isRecording`, `hint == nil`
  - `toggleSameTargetCancels`
  - `switchingTargetRemovesPreviousMonitor`: `.draft` dann `.row("s1")` → `installCount == 2`, `removeCount == 1`
  - `acceptedKeyFillsDraftAndStops`: `send(.key(character: "r", modifiers: [.command, .shift]))` → `true`, `draftKeys == keysR`, `draftKeysText == "⇧⌘R"` (Glyphenfolge aus `ActionShortcut.displayText` übernehmen; Test gegen `ActionShortcut(keys: keysR)!.displayText` prüfen), `!isRecording`
  - `missingModifierShowsHintAndKeepsRecording`: `send(.key(character: "r", modifiers: [.shift]))` → `hint?.text == missingModifierHint`, `isError`, `isRecording`, Settings unverändert
  - `unsupportedKeyShowsHint`: `character: nil, [.command]` → `unsupportedKeyHint`
  - `reservedShowsHintWithGlyphs`: `"q", [.command]` → `reservedHint(ActionShortcut(keys: KeyCombination(key: "q", modifiers: [.command])!)!.displayText)`
  - `escapeCancelsRecording`: `send(.escape)` → `true`, `!isRecording`, `draftKeys == nil`
  - `cancelRecordingIsIdempotent`: zweimal → `removeCount == 1` nach einer Aufnahme
  - `failedInstallShowsUnavailableHint`: `failsToInstall = true` → `!isRecording`, `hint?.text == recordingUnavailable`
  - `addDraftStoresShortcutAndClearsDraft`: Name „Neu laden“, Tasten aufnehmen, `canAddDraft`, `addDraft()` → `settings.userShortcuts.map(\.title) == ["Neu laden"]`, `draftTitle == ""`, `draftKeys == nil`, `hint?.target == .row("s1")`
  - `addDraftWithEmptyNameIsRefused`: `draftTitle = "  "`, Tasten gesetzt → `!canAddDraft`; `addDraft()` → Liste leer, `hint?.text == emptyNameHint`
  - `renameUpdatesTitle`; `renameToEmptyKeepsOldNameWithHint`
  - `rerecordRowUpdatesStoredKeys`: Kürzel `s1`, `toggleRecording(.row("s1"))`, `send("k", [.control])` → gespeicherte Tasten `⌃K`, Hinweis `savedHint`
  - `rowsShowUsage`: `s1` global auf `Gesture(.left)` binden (`settings.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.left), defaults: .globalDefaults)`) → `rows[0].usageText == "Auf 1 Geste"`
  - `deleteUnboundSkipsConfirmation`: `requestDelete("s1")` → Liste leer, `pendingDeletion == nil`
  - `deleteBoundAsksWithCount`: gebunden → `pendingDeletion == PendingDeletion(id: "s1", title: "Neu laden", usageCount: 1)`, Kürzel noch da; `deletionMessage` enthält „einer Geste“
  - `confirmDeleteRemovesShortcutAndBindings`: danach Liste leer, `settings.globalBindingOverrides[Gesture(.left)] == nil`
  - `cancelDeleteChangesNothing`
  - `staleEventAfterCancelIsIgnored`: Handler-Referenz über zweimaliges Toggeln: `toggleRecording(.draft)`, `cancelRecording()`, `send(...)` → `false` (nicht installiert)
  - `deletionMessagePluralizes`: `deletionMessage(PendingDeletion(id: "x", title: "A", usageCount: 3))` enthält „3 Gesten“ und „werden diese Belegungen“
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate`, Mac-Tests mit `-only-testing:GestoMacTests/UserShortcutsSettingsModelTests`, danach alle Mac-Tests.
- **Commit:** `Add user shortcuts settings model`
- **Akzeptanzkriterien:**
  - [ ] Signaturen und Texte exakt, Tests grün, keine Warnungen

---

### Task 6: Mac – Abschnitt „Eigene Tastenkürzel“ im Tab „Gesten“

- **Zweck & Ziel:** UI für Entwurf, Zeilen, Aufnahme, Hinweise und Löschrückfrage.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/UserShortcutsSection.swift`
  - Ändern: `GestoMac/Sources/GestoMac/GesturesSettingsPane.swift`, `GestoMac/Sources/GestoMac/SettingsView.swift`
  - Ändern: `GestoMac/project.yml` (`- path: Sources/GestoMac/UserShortcutsSection.swift`)
  - Testdateien: `GestoMac/Tests/GestoMacTests/GesturesSettingsPaneTests.swift` (erweitern)
- **Imports:** `import GestoCore`, `import SwiftUI`.
- **Schnittstellen:**

```swift
/// "Eigene Tastenkürzel" (issue #75): create, rename, re-record and delete user shortcuts.
/// Layout only; state lives in `UserShortcutsSettingsModel`. No animation, no timers.
struct UserShortcutsSection: View {
    let model: UserShortcutsSettingsModel
    var body: some View
}

/// One shortcut: name field (saved on Enter or focus loss), keys button, usage caption, delete.
private struct UserShortcutRowView: View {
    let row: UserShortcutsSettingsModel.Row
    let model: UserShortcutsSettingsModel
    @State private var title: String
    @FocusState private var isFocused: Bool
    init(row: UserShortcutsSettingsModel.Row, model: UserShortcutsSettingsModel)
}
```

- **Implementierungslogik `UserShortcutsSection.body`:**
  1. `Section { … } header: { Text(UserShortcutsSettingsModel.sectionTitle) } footer: { Text(footer).font(.callout).foregroundStyle(.secondary) }`.
  2. Inhalt: wenn `model.rows.isEmpty` → `Text(emptyText).foregroundStyle(.secondary)`; sonst `ForEach(model.rows) { UserShortcutRowView(row: $0, model: model) }`.
  3. Entwurfszeile: `HStack { TextField(namePlaceholder, text: Bindable(model).draftTitle).onSubmit { model.addDraft() }; recordButton(target: .draft, text: model.draftKeysText); Button(addTitle) { model.addDraft() }.disabled(!model.canAddDraft) }`.
  4. `recordButton(target:text:)`: Titel = `model.recordingTarget == target ? recordingTitle : (text ?? recordTitle)`, Aktion `model.toggleRecording(for: target)`, `.monospacedDigit()`; `.disabled(model.isRecording && model.recordingTarget != target)`.
  5. Hinweiszeile unter der Zeile, deren `Target` gleich `model.hint?.target` ist: `Text(hint.text).font(.callout).foregroundStyle(hint.isError ? Color.red : Color.secondary)`.
  6. Löschrückfrage am Section-Container:
     ```swift
     .confirmationDialog(
         model.pendingDeletion.map { UserShortcutsSettingsModel.deletionTitle($0.title) } ?? "",
         isPresented: Binding(get: { model.pendingDeletion != nil }, set: { if !$0 { model.cancelDelete() } }),
         titleVisibility: .visible,
         presenting: model.pendingDeletion
     ) { _ in
         Button(UserShortcutsSettingsModel.deleteTitle, role: .destructive) { model.confirmDelete() }
         Button(UserShortcutsSettingsModel.cancelTitle, role: .cancel) { model.cancelDelete() }
     } message: { pending in
         Text(UserShortcutsSettingsModel.deletionMessage(pending))
     }
     ```
- **`UserShortcutRowView`:** `init` setzt `_title = State(initialValue: row.title)`. `HStack { TextField(namePlaceholder, text: $title).focused($isFocused).onSubmit { model.rename(id: row.id, to: title) }; Spacer(); if let usage = row.usageText { Text(usage).font(.caption).foregroundStyle(.secondary) }; Button(model.recordingTarget == .row(row.id) ? recordingTitle : row.keysText) { model.toggleRecording(for: .row(row.id)) }.accessibilityLabel(rerecordLabel(row.title)).disabled(model.isRecording && model.recordingTarget != .row(row.id)); Button(deleteTitle, role: .destructive) { model.requestDelete(id: row.id) } }`. `.onChange(of: isFocused) { _, focused in if !focused { model.rename(id: row.id, to: title) } }`. `.onChange(of: row.title) { _, new in title = new }` (abgelehnter Name springt zurück). `.accessibilityElement(children: .contain)`.
- **`GesturesSettingsPane`:**
  1. Neue Property `@State private var userShortcuts: UserShortcutsSettingsModel`.
  2. `init` erhält zusätzlich `bundledBundleIdentifiers: [String] = []` (nach `capture`, vor `planned`); `_userShortcuts = State(initialValue: UserShortcutsSettingsModel(settings: settings, bundledBundleIdentifiers: bundledBundleIdentifiers))`.
  3. Im `Form` direkt nach `GlobalBindingsSection(...)`: `UserShortcutsSection(model: userShortcuts)`.
  4. `.onDisappear` ergänzen: `userShortcuts.cancelRecording()`, `userShortcuts.cancelDelete()`.
  5. Typ-Doku um „#75 user shortcuts“ ergänzen (nichts kürzen).
- **`SettingsView.pane(for:)` `.gestures`:** `bundledBundleIdentifiers: dependencies.bundledProfiles().map(\.bundleIdentifier)` übergeben.
- **Test-Spezifikation** (in `GesturesSettingsPaneTests`, Muster `NSHostingController` wie dort):
  - `paneLaysOutWithUserShortcuts`: Settings mit einem `UserShortcut` (über `store.update { $0.userShortcuts = [...] }`) → Pane lässt sich layouten (gleiche Prüfung wie bestehende Layouttests)
  - `paneLaysOutWithoutUserShortcuts`: leere Liste
  - In `ActionPresentationTests.swift` (HUD, Kriterium 3): `userShortcutNameAppearsInHelpBarHint`: `var s = GestoSettings(); s.addUserShortcut(title: "Neu laden", keys: KeyCombination(key: "r", modifiers: [.command, .shift])!, id: "s1"); s.setGlobalBinding(.userShortcut(id: "s1"), for: Gesture(.up, .down, .up), defaults: .globalDefaults)`; `let binding = try #require(s.globalBindings(defaults: .globalDefaults)` → Binding für `Gesture(.up, .down, .up)` (über die vorhandene API, mit der `AppDelegate.swift:104` die Hint-Liste baut – dort die Quelle der `GestureBinding`-Werte nachsehen) `)`; `#expect(ActionPresentation.hintText(for: binding) == "↑↓↑ Neu laden")` (Pfeiltext aus `Gesture.description`).
- **Verifikationsbefehl:** `xcodegen generate`, alle Mac-Tests, Mac-Build, Core-Verifikation.
- **Commit:** `Add user shortcuts section to the gestures tab`
- **Akzeptanzkriterien:**
  - [ ] Abschnitt unter „Global“, Texte exakt
  - [ ] Alle Tests grün (Core und Mac), Build ohne Warnungen

---

### Task 7: Dokumentation und manuelle Prüfung (Nutzer)

- **Zweck & Ziel:** Doku nachziehen, Verhalten auf echtem Mac prüfen.
- **Betroffene Dateien:** `README.md` (Abschnitt Einstellungen/Gesten: „Eigene Tastenkürzel“ mit Aufnahme, abgelehnten Kombinationen, Löschen), `gesto_features.md` (#75 als umgesetzt markieren, falls dort eine Liste geführt wird). Deutsch.
- **Manuelle Prüfliste (auf echtem Mac, Nutzer):**
  1. Aufnahme starten, ⌘W und ⌘, drücken → Fenster bleibt offen, Einstellungen öffnen sich nicht erneut, Kürzel wird übernommen bzw. abgelehnt. **Falls ⌘W das Fenster doch schließt:** Rückfallebene ist ein Flag in `SettingsWindow.performKeyEquivalent` (`return false` während einer Aufnahme); vor der Umsetzung Nutzer fragen.
  2. ⌘Q während der Aufnahme → Hinweis Systemkürzel, Gesto beendet sich nicht.
  3. Deutsches Layout: Taste „Z“ mit ⌘ → „⌘Z“; „ü“ → Hinweis.
  4. Fenster während der Aufnahme schließen → danach tippen in anderen Apps unbeeinflusst.
  5. Kürzel anlegen, einer Geste zuordnen, in einer anderen App auslösen, Name in der Hilfeleiste prüfen.
  6. Kürzel umbenennen → Aktions-Menü und Hilfeleiste zeigen neuen Namen.
  7. Belegtes Kürzel löschen → Rückfrage mit Anzahl, danach Standardaktion zurück.
  8. Neustart → Kürzel bleiben erhalten.
- **Verifikationsbefehl:** Core-Verifikation, alle Mac-Tests, Mac-Build.
- **Commit:** `Document user shortcuts`
- **Akzeptanzkriterien:**
  - [ ] Doku aktualisiert, alle Läufe grün
  - [ ] Manuelle Prüfung durch den Nutzer bestätigt
