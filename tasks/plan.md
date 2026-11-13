# Plan: App-Profile – Format, Loader und Zuordnung nach aktiver App (Issues #11, #12)

Branch: `feat/11-12-app-profiles`, neu von `origin/main` (`git fetch && git checkout -b feat/11-12-app-profiles origin/main`). PR gegen `main`.
Vor dem ersten Commit: `git config user.email` muss `283554802+paulp143@users.noreply.github.com` sein. `GestoMac/Signing.xcconfig` nie committen, nie `git add -A`, immer Dateien einzeln adden.
Commit-Nachrichten: Englisch, Imperativ, mit Issue-Nummer, z. B. `Add KeyCombination and BoundAction (#11)`, Trailer `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Ziel

- **#11:** Eine JSON-Datei pro App (Bundle-ID + Geste → Aktion). `GestoCore` dekodiert aus `Data`, ohne Dateisystem. Ungültige Einträge werden gemeldet (nicht still verworfen), unbekannte Aktionsnamen ergeben eine klare Meldung ohne Absturz. Tests mit gültigen und ungültigen Beispieldateien.
- **#12:** Bei jeder App-Aktivierung (NSWorkspace-Benachrichtigung, kein Polling) wird das passende Profil gewählt; ohne Profil gilt `ActionMap.globalDefaults`. Zuordnung als reine Logik in `GestoCore`.

Nicht enthalten: echtes VS-Code-Profil (#13), Profile in Application Support, Profilanzeige im Einstellungsfenster, Schalter pro Profil-Eintrag, Sondertasten (F-Tasten, Pfeile, Return, Delete) in Kürzeln.

## Nutzerentscheidungen (fest)

- **Überlagern:** Profil-Einträge überschreiben einzelne globale Gesten, alle anderen globalen Gesten gelten weiter.
- **Aktionen:** Ein Eintrag nennt entweder einen bekannten Aktionsnamen (`GestureAction.rawValue`) oder ein frei definiertes Tastenkürzel mit Titel.
- **Ablage:** Profile liegen im App-Bundle (`Profiles/` im Repo, als Ordner-Ressource kopiert).

## Architekturentscheidungen

- **D1 `ActionMap` bleibt unverändert** (globale, nur eingebaute Aktionen). Übersicht, Fixtures und Einstellungen bleiben unberührt.
- **D2 Neuer Lookup-Typ `ActionBindings`** (`[Gesture: BoundAction]`) im `ActionResolver`. `BoundAction = .builtIn(GestureAction) | .custom(CustomAction)`; `CustomAction` = Titel + `KeyCombination`.
- **D3 API-Änderung `ActionResolution.enabled(BoundAction)`** und `GestureActionPerformer.perform(_: BoundAction)`. Einziger saubere Weg, eigene Kürzel durch Dispatcher und Performer zu tragen. `.disabled(GestureAction)` bleibt, weil nur eingebaute Aktionen abschaltbar sind. Bestehende Tests werden mechanisch angepasst (Task 5).
- **D4 Überlagerung einmal beim Laden:** `ProfileCatalog` speichert pro Bundle-ID (kleingeschrieben) die fertig gemischten Bindings. Hot Path bleibt ein Dictionary- plus ein Set-Lookup; App-Wechsel = ein `lowercased()`, ein Dictionary-Lookup, eine Zuweisung.
- **D5 Fehlerbehandlung:** Eintragsfehler → nur der Eintrag fällt weg und wird gemeldet. Dateifehler (unlesbar, kein JSON, falsche `formatVersion`, fehlende `bundleIdentifier`/`bindings`, doppelte Bundle-ID) → ganze Datei fällt weg und wird gemeldet. Nie `throw`, nie Absturz, kein Force-Unwrap. Mac-Schicht loggt jede Meldung per `os.Logger`.
- **D6 Duplikate:** doppelte Bundle-ID über Dateien (ohne Groß/Klein) → erste Datei in Namensreihenfolge gewinnt. Doppelte Geste in einer Datei → erster Eintrag gewinnt. Leere Geste, benachbarte gleiche Richtungen (`["up","up"]`), mehr als `maximumDirections` Richtungen → Eintragsfehler.
- **D7 Abschalter (#53):** Ein Profil-Eintrag mit eingebautem Namen respektiert den globalen Schalter. Eigene Kürzel sind nicht abschaltbar (keine stabile Identität in den Einstellungen; Abschalten durch Bearbeiten des Profils).
- **D8 Sicherheit eigener Kürzel:** Taste genau ein Zeichen aus `a–z 0–9 - = [ ] \ ; ' , . / \``; Modifier müssen `command` oder `control` enthalten. So tippt ein Profil nie Text in eine App und kann keine Lösch-/Return-Tasten senden.
- **D9 Dekodierung über privates `JSONValue`** (mit `JSONDecoder`), danach Prüfung in Swift. Grund: pro Eintrag und Feld präzise Meldungen („fehlt“ vs. „falscher Typ“), was `Codable`-Structs nicht leisten.
- **D10 Mac-Seite:** `BundleProfileStorage` (implementiert Core-Protokoll `ProfileStorage`) liest `Contents/Resources/Profiles/*.json` einmal beim Start. `WorkspaceActivationObserver` reicht die Bundle-ID aus `NSWorkspace.didActivateApplicationNotification` an `ProfileSwitcher` (Core). Beim Start wird `NSWorkspace.shared.frontmostApplication` einmal ausgewertet.
- **D11 Logging:** Ladefehler `.public` (beschreiben nur mitgelieferte Dateien). Aktive App/aktives Profil nur `.debug` mit `.private`. Keine Koordinaten.
- **D12 `Profiles/` leer** mit `.gitkeep`. Ein Beispielprofil würde das Verhalten in einer echten App ändern; der manuelle Test kopiert ein Fixture temporär hinein.
- **D13 Groß-/Kleinschreibung:** Bundle-ID-Vergleich ohne Groß/Klein. JSON-Schlüssel, Richtungs-, Aktions- und Modifier-Namen sind case-sensitive. Großbuchstaben als Taste (`"R"`) werden abgelehnt (unklar, ob ⇧ gemeint ist).

Verworfen: `ActionMap` auf `BoundAction` umstellen (viel Churn ohne Nutzen); zweite Performer-Methode für eigene Kürzel; ganze Datei bei jedem Eintragsfehler verwerfen; `Codable`-Structs; eigenes Core-Protokoll für die Aktivierungsquelle (`ProfileSwitcher.activate` ist bereits die Naht).

## JSON-Format (formatVersion 1)

Top-Level (Pflicht): `formatVersion` (Zahl `1`), `bundleIdentifier` (nicht leerer String, wird getrimmt), `bindings` (Array, darf leer sein). Unbekannte Schlüssel werden ignoriert.

Eintrag:
- `gesture`: nicht leeres Array aus `"up" | "down" | "left" | "right"`, keine gleichen Nachbarn, höchstens `maximumDirections` (8).
- Genau eins von:
  - `action`: Rohwert einer `GestureAction` (`back`, `undo`, `redo`, `closeWindow`, `openSettings`). `title` ist hier nicht erlaubt.
  - `shortcut`: `{ "key": "<ein Zeichen>", "modifiers": ["command" | "shift" | "option" | "control", …] }` plus Pflichtfeld `title` (nicht leer nach Trim).

Vollständiges Beispiel (`ProfileFixtures/valid_full.json`):

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.example.editor",
  "bindings": [
    { "gesture": ["down"], "action": "undo" },
    { "gesture": ["up", "left"], "action": "redo" },
    {
      "gesture": ["down", "up"],
      "title": "Reload Window",
      "shortcut": { "key": "r", "modifiers": ["control", "option", "command"] }
    },
    {
      "gesture": ["right", "down"],
      "title": "Toggle Sidebar",
      "shortcut": { "key": "b", "modifiers": ["command"] }
    }
  ]
}
```

Überlagert mit `globalDefaults` ergibt das: ← back, ↑← **redo** (überschreibt undo), ↑→ redo, ↓→ closeWindow, ↑↓ openSettings, ↓ undo, ↓↑ „Reload Window“ (⌃⌥⌘R), →↓ „Toggle Sidebar“ (⌘B).

## Befehle

- **Core:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Core gefiltert:** `cd /Users/paul/projects/Gesto/GestoCore && swift test --filter <SuiteTypeName>`
- **Mac:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test 2>&1 | grep -E "Test run with|TEST (SUCCEEDED|FAILED)|✘|: error:|swift.*: warning:"`
- **Mac gefiltert:** gleicher Befehl mit `-only-testing:GestoMacTests/<SuiteTypeName>` vor `test`.
- **Release ohne Warnungen:** `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Release -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "warning:|error:|BUILD"`

Konventionen: Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`), 4 Leerzeichen, alles Englisch, jede neue Mac-Datei, die getestet wird, in `GestoMac/project.yml` unter `GestoMacTests.sources` eintragen und `xcodegen generate` laufen lassen.

---

### Task 1: KeyCombination und BoundAction (Core)

- **Zweck & Ziel:** Plattformunabhängiges Tastenkürzel und die Aktion, die eine Geste auslöst (eingebaut oder eigenes Kürzel).
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/KeyCombination.swift`
  - Erstellen: `GestoCore/Sources/GestoCore/BoundAction.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/KeyCombinationTests.swift`
- **Imports:** Quellen ohne Import. Test: `import Testing`, `@testable import GestoCore`.
- **Schnittstellen:**

```swift
// KeyCombination.swift
/// Modifier keys of a profile shortcut. Platform-independent; the platform layer maps them to its flags.
public struct ShortcutModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let command = ShortcutModifiers(rawValue: 1 << 0)
    public static let shift = ShortcutModifiers(rawValue: 1 << 1)
    public static let option = ShortcutModifiers(rawValue: 1 << 2)
    public static let control = ShortcutModifiers(rawValue: 1 << 3)

    /// JSON names in documentation order.
    public static let knownNames: [String] = ["command", "shift", "option", "control"]

    /// Modifier for a JSON name; case-sensitive. `nil` for unknown names such as "cmd" or "Command".
    public static func named(_ name: String) -> ShortcutModifiers? {
        switch name {
        case "command": .command
        case "shift": .shift
        case "option": .option
        case "control": .control
        default: nil
        }
    }
}

/// One key plus modifiers, e.g. ⌃⌥⌘R. Only printable keys of the US ANSI main block are allowed,
/// and command or control is required, so a profile can never type plain text into an app.
public struct KeyCombination: Hashable, Sendable {
    /// Keys a profile may use, as typed without shift on a US layout.
    public static let supportedKeys = "abcdefghijklmnopqrstuvwxyz0123456789-=[]\\;',./`"

    public let key: Character
    public let modifiers: ShortcutModifiers

    /// `nil` unless `key` is in `supportedKeys` and `modifiers` contains `.command` or `.control`.
    public init?(key: Character, modifiers: ShortcutModifiers) {
        guard Self.isSupportedKey(key), !modifiers.isDisjoint(with: [.command, .control]) else { return nil }
        self.key = key
        self.modifiers = modifiers
    }

    public static func isSupportedKey(_ key: Character) -> Bool {
        supportedKeys.contains(key)
    }
}
```

```swift
// BoundAction.swift
/// A profile action that sends a freely defined shortcut (issue #11).
public struct CustomAction: Hashable, Sendable {
    /// Display title, non-empty and trimmed (the decoder guarantees this).
    public let title: String
    public let keys: KeyCombination

    public init(title: String, keys: KeyCombination) {
        self.title = title
        self.keys = keys
    }
}

/// What a gesture triggers: a built-in action or a profile-defined shortcut.
public enum BoundAction: Hashable, Sendable, CustomStringConvertible {
    case builtIn(GestureAction)
    case custom(CustomAction)

    /// Log text: "undo" or "custom(Reload Window)". Contains no coordinates.
    public var description: String {
        switch self {
        case .builtIn(let action): action.rawValue
        case .custom(let action): "custom(\(action.title))"
        }
    }
}
```

- **Randfälle:** `Character("R")`, `"ö"`, `" "`, `"F"` (Großbuchstabe) → `nil`. Nur `.shift` oder nur `.option` → `nil`. Leere Modifier → `nil`.
- **Tests (`@Suite("KeyCombination") struct KeyCombinationTests`):**
  1. `namedMapsAllKnownNames`: alle vier Namen aus `knownNames` liefern den passenden Wert.
  2. `namedRejectsUnknownNames`: `"Command"`, `"cmd"`, `""` → `nil`.
  3. `acceptsControlOptionCommandR`: `KeyCombination(key: "r", modifiers: [.control, .option, .command])` nicht `nil`, Felder stimmen.
  4. `acceptsEverySupportedKeyWithCommand`: Schleife über `KeyCombination.supportedKeys` mit `[.command]` → nie `nil`.
  5. `rejectsUnsupportedKeys`: `"R"`, `"ö"`, `" "`, `"\n"` mit `[.command]` → `nil`.
  6. `requiresCommandOrControl`: `[]`, `[.shift]`, `[.option]`, `[.shift, .option]` → `nil`; `[.control]` → nicht `nil`.
  7. `boundActionDescription`: `.builtIn(.undo)` → `"undo"`; `.custom(CustomAction(title: "Reload Window", keys: …))` → `"custom(Reload Window)"`.
- **Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test --filter KeyCombinationTests`
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] 7 Tests grün, `swift build` ohne Warnungen
  - [ ] `PlatformPurityTests` weiter grün (keine Imports)
- **Commit:** `Add KeyCombination and BoundAction (#11)`

---

### Task 2: ActionBindings mit Überlagerung (Core)

- **Zweck & Ziel:** Lookup-Tabelle Geste → `BoundAction` mit Überlagerung eines Profils über die globalen Gesten.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/ActionBindings.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/ActionBindingsTests.swift`
- **Schnittstelle:**

```swift
/// Gesture → bound action lookup used on the gesture hot path. Global bindings plus, if a
/// profile is active, the profile's bindings overlaid at load time (issue #12).
public struct ActionBindings: Sendable, Equatable {
    /// Never contains `Gesture.empty`.
    public let actions: [Gesture: BoundAction]

    /// Drops a binding for `Gesture.empty`, like `ActionMap.init`.
    public init(_ actions: [Gesture: BoundAction] = [:]) {
        self.actions = actions.filter { !$0.key.isEmpty }
    }

    /// Wraps every binding of `map` as `.builtIn`.
    public init(_ map: ActionMap) {
        self.actions = map.bindings.mapValues { .builtIn($0) }
    }

    /// Bound action or `nil`. One dictionary lookup, never throws.
    public func action(for gesture: Gesture) -> BoundAction? {
        actions[gesture]
    }

    /// Copy where every gesture of `overrides` replaces or adds its binding; all other bindings stay.
    public func overlaid(with overrides: ActionBindings) -> ActionBindings {
        ActionBindings(actions.merging(overrides.actions) { _, override in override })
    }
}
```

- **Tests (`@Suite("ActionBindings") struct ActionBindingsTests`):**
  1. `wrapsActionMapAsBuiltIn`: `ActionBindings(.globalDefaults).actions.count == 5`, jede Geste liefert `.builtIn(globalDefaults.action(for:)!)` (im Test per `try #require`).
  2. `dropsEmptyGesture`: `ActionBindings([.empty: .builtIn(.undo), Gesture(.down): .builtIn(.redo)]).actions.count == 1`.
  3. `overlayReplacesOnlyOverlappingGesture`: Global überlagert mit `[Gesture(.up, .left): .builtIn(.redo)]` → ↑← ist `.builtIn(.redo)`, die anderen vier globalen Gesten unverändert.
  4. `overlayAddsNewGestures`: Overlay `[Gesture(.down): .custom(…)]` → 6 Bindings, ↓ ist das eigene Kürzel.
  5. `emptyOverlayIsIdentity`: `g.overlaid(with: ActionBindings()) == g`.
- **Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift test --filter ActionBindingsTests`
- **Akzeptanzkriterien:**
  - [ ] Signatur exakt
  - [ ] 5 Tests grün
- **Commit:** `Add ActionBindings with profile overlay (#12)`

---

### Task 3: US-ANSI-Tastencodes (Mac)

- **Zweck & Ziel:** Rückfall-Tastencode für jedes erlaubte Profilzeichen, wenn das aktuelle Layout das Zeichen nicht tippen kann (wie `ActionShortcut.fallbackKeyCode`).
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/USANSIKeyCode.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/USANSIKeyCodeTests.swift`
  - Ändern: `GestoMac/project.yml` – unter `GestoMacTests.sources` nach `- path: Sources/GestoMac/ActionShortcut.swift` ergänzen: `- path: Sources/GestoMac/USANSIKeyCode.swift`
- **Imports:** `import Carbon.HIToolbox`, `import CoreGraphics`. Test zusätzlich `import Carbon.HIToolbox`, `import GestoCore`, `import Testing`, `@testable import Gesto` (Muster aus `ActionShortcutTests.swift` übernehmen, dort die erste Zeilen prüfen und exakt gleich importieren).
- **Schnittstelle:**

```swift
/// Virtual key codes of the US ANSI layout for every character of `KeyCombination.supportedKeys`.
enum USANSIKeyCode {
    /// Key code for `character`, `nil` for characters outside `KeyCombination.supportedKeys`.
    static func keyCode(for character: Character) -> CGKeyCode? {
        let code: Int
        switch character {
        case "a": code = kVK_ANSI_A
        // … one case per character: b…z → kVK_ANSI_B…kVK_ANSI_Z, 0…9 → kVK_ANSI_0…kVK_ANSI_9,
        // "-" kVK_ANSI_Minus, "=" kVK_ANSI_Equal, "[" kVK_ANSI_LeftBracket, "]" kVK_ANSI_RightBracket,
        // "\\" kVK_ANSI_Backslash, ";" kVK_ANSI_Semicolon, "'" kVK_ANSI_Quote, "," kVK_ANSI_Comma,
        // "." kVK_ANSI_Period, "/" kVK_ANSI_Slash, "`" kVK_ANSI_Grave
        default: return nil
        }
        return CGKeyCode(code)
    }
}
```
  Alle 47 Fälle ausschreiben (26 Buchstaben, 10 Ziffern, 11 Satzzeichen). Kein Dictionary (keine Allokation, Compiler prüft Vollständigkeit über den Test).
- **Tests (`@Suite("USANSIKeyCode") struct USANSIKeyCodeTests`):**
  1. `everySupportedKeyHasACode`: Schleife über `KeyCombination.supportedKeys` → nie `nil`.
  2. `codesAreDistinct`: `Set` der Codes hat 47 Elemente.
  3. `spotChecks`: `z` = `kVK_ANSI_Z`, `w` = `kVK_ANSI_W`, `[` = `kVK_ANSI_LeftBracket`, `,` = `kVK_ANSI_Comma`, `` ` `` = `kVK_ANSI_Grave`, `0` = `kVK_ANSI_0`.
  4. `unsupportedCharactersHaveNoCode`: `"ö"`, `"R"`, `" "` → `nil`.
- **Verifikation:** Mac-Befehl mit `-only-testing:GestoMacTests/USANSIKeyCodeTests`
- **Akzeptanzkriterien:**
  - [ ] 4 Tests grün, keine Warnungen
- **Commit:** `Add US ANSI key code table for profile shortcuts (#11)`

---

### Task 4: ActionShortcut für eigene Kürzel (Mac)

- **Zweck & Ziel:** `KeyCombination` und `BoundAction` in ein postbares `ActionShortcut` übersetzen.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/ActionShortcut.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/ActionShortcutTests.swift` (Tests ergänzen, bestehende nicht ändern)
- **Änderungen:**
  1. Doc-Kommentar von `modifiers` (aktuell „Only `.maskCommand` and `.maskShift` are used.“) ersetzen durch: `/// Shortcut modifiers. Built-in actions use \`.maskCommand\` and \`.maskShift\`; profile shortcuts may add \`.maskControl\` and \`.maskAlternate\`.`
  2. Neue Extension am Dateiende:

```swift
extension ActionShortcut {
    /// Shortcut of a profile key combination. `nil` only if the key has no US ANSI key code,
    /// which cannot happen for a validated `KeyCombination`.
    init?(keys: KeyCombination) {
        guard let fallback = USANSIKeyCode.keyCode(for: keys.key) else { return nil }
        self.init(
            characters: Array(String(keys.key).utf16),
            fallbackKeyCode: fallback,
            modifiers: Self.eventFlags(keys.modifiers)
        )
    }

    /// CGEvent flags of platform-independent modifiers.
    static func eventFlags(_ modifiers: ShortcutModifiers) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        return flags
    }

    /// Shortcut of a bound action: built-ins use `shortcut(for: GestureAction)`, profile
    /// shortcuts their key combination.
    static func shortcut(for action: BoundAction) -> ActionShortcut? {
        switch action {
        case .builtIn(let builtIn): shortcut(for: builtIn)
        case .custom(let custom): ActionShortcut(keys: custom.keys)
        }
    }
}
```
  Hinweis: Der memberwise Init von `ActionShortcut` ist im Struct-Rumpf implizit; in einer Extension in derselben Datei ist `self.init(characters:fallbackKeyCode:modifiers:)` erlaubt.
- **Tests (in bestehender Suite oder neue `@Suite("ActionShortcut custom") struct CustomActionShortcutTests`):**
  1. `customShortcutForControlOptionCommandR`: `characters == Array("r".utf16)`, `fallbackKeyCode == CGKeyCode(kVK_ANSI_R)`, `modifiers == [.maskControl, .maskAlternate, .maskCommand]`.
  2. `eventFlagsMapsEachModifier`: je Modifier einzeln geprüft, plus leer → `[]`.
  3. `builtInBoundActionMatchesGestureAction`: für alle `GestureAction.allCases`: `shortcut(for: BoundAction.builtIn(a)) == shortcut(for: a)`.
  4. `customDisplayText`: `displayText == "⌃⌥⌘R"`.
- **Verifikation:** Mac-Befehl mit `-only-testing:GestoMacTests/ActionShortcutTests` (und ggf. `/CustomActionShortcutTests`)
- **Akzeptanzkriterien:**
  - [ ] bestehende ActionShortcut-Tests unverändert grün
  - [ ] 4 neue Tests grün
- **Commit:** `Build shortcuts for profile key combinations (#11)`

---

### Task 5: Resolver, Dispatcher und Performer auf BoundAction umstellen (Core + Mac, atomar)

- **Zweck & Ziel:** Eigene Kürzel durch den Hot Path tragen. Muss Core und Mac in einem Commit ändern, damit beide Builds grün bleiben (bewusst > 3 Dateien).
- **Betroffene Dateien:**
  - `GestoCore/Sources/GestoCore/ActionResolver.swift`
  - `GestoCore/Sources/GestoCore/GestureActionPerformer.swift`
  - `GestoCore/Sources/GestoCore/GestureActionDispatcher.swift` (nur Doku)
  - `GestoCore/Tests/GestoCoreTests/ActionResolverTests.swift`
  - `GestoCore/Tests/GestoCoreTests/GestureActionDispatcherTests.swift`
  - `GestoMac/Sources/GestoMac/MacShortcutActionPerformer.swift`
  - `GestoMac/Sources/GestoMac/ActionPresentation.swift`
  - `GestoMac/Tests/GestoMacTests/ActionPresentationTests.swift`
  - `GestoMac/Sources/GestoMac/AppDelegate.swift` (nur `feedbackLabel`)
  - `GestoMac/Tests/GestoMacTests/SettingsModelTests.swift`
- **Neue `ActionResolver.swift` (Doc-Kommentare der bestehenden Cases beibehalten, nur ergänzen):**

```swift
public enum ActionResolution: Equatable, Sendable, CustomStringConvertible {
    /// No binding (unknown or empty gesture).
    case unbound
    /// Bound, but the user switched the action off (issue #53). Nothing is performed. Only
    /// built-in actions can be switched off; profile shortcuts are always enabled.
    case disabled(GestureAction)
    /// Bound and enabled: a built-in action or a profile shortcut.
    case enabled(BoundAction)

    /// The action to perform, `nil` for `.unbound` and `.disabled`.
    public var actionToPerform: BoundAction? {
        switch self {
        case .enabled(let action): action
        case .unbound, .disabled: nil
        }
    }

    /// Log text: "none", "undo", "custom(Reload Window)", "closeWindow (disabled)". Contains no coordinates.
    public var description: String {
        switch self {
        case .unbound: "none"
        case .disabled(let action): "\(action.rawValue) (disabled)"
        case .enabled(let action): action.description
        }
    }
}

public struct ActionResolver: Sendable, Equatable {
    /// Gesture → action bindings. `ProfileSwitcher` replaces them when the active app changes.
    public var bindings: ActionBindings
    /// Actions that must not fire. Entries without a binding have no effect.
    public var disabledActions: Set<GestureAction>

    public init(bindings: ActionBindings, disabledActions: Set<GestureAction> = []) {
        self.bindings = bindings
        self.disabledActions = disabledActions
    }

    /// Global bindings only, all wrapped as `.builtIn`.
    public init(map: ActionMap, disabledActions: Set<GestureAction> = []) {
        self.init(bindings: ActionBindings(map), disabledActions: disabledActions)
    }

    public func resolve(_ gesture: Gesture) -> ActionResolution {
        guard let action = bindings.action(for: gesture) else { return .unbound }
        if case .builtIn(let builtIn) = action, disabledActions.contains(builtIn) {
            return .disabled(builtIn)
        }
        return .enabled(action)
    }
}
```
  Der Kommentar über `ActionResolver` („Hot-path lookup … one dictionary and one set lookup, no allocation, no I/O. Mutated only when settings change.“) wird zu „… Mutated only when settings or the active profile change.“ geändert.
- **`GestureActionPerformer.swift`:** `func perform(_ action: BoundAction)`. Doc: „Executes \`action\` (a built-in action or a profile shortcut). …“ Rest unverändert.
- **`GestureActionDispatcher.swift`:** Kommentar von `resolver` ergänzen: „\`ProfileSwitcher\` replaces \`resolver.bindings\` when the active app changes.“ Kommentar von `apply(_:)`: „the bindings stay untouched“ bleibt (stimmt weiterhin).
- **`MacShortcutActionPerformer.swift`:** `func perform(_ action: BoundAction)`; Lookup `ActionShortcut.shortcut(for: action)`; Debug-Log `"No shortcut for \(action.description, privacy: .private)"`.
- **`ActionPresentation.swift`:** ergänzen:

```swift
    /// Title of a bound action: German name for built-ins, the profile's title for shortcuts.
    static func title(for action: BoundAction) -> String {
        switch action {
        case .builtIn(let builtIn): title(for: builtIn)
        case .custom(let custom): custom.title
        }
    }
```
- **`AppDelegate.swift` `feedbackLabel`:** Case `.enabled(let action)` bleibt textlich gleich (`ActionPresentation.title(for: action)` löst jetzt die `BoundAction`-Überladung auf). Nur prüfen, dass es kompiliert; `.disabled` unverändert.
- **Testanpassungen (mechanisch, keine Tests löschen):**
  - `ActionResolverTests.swift`: jedes `.enabled(.x)` → `.enabled(.builtIn(.x))`; `actionToPerform == .undo` → `== .builtIn(.undo)`; in `disablingOneActionKeepsOthers` `.enabled(action)` → `.enabled(.builtIn(action))`; `ActionResolution.enabled(.undo).description` → `ActionResolution.enabled(.builtIn(.undo)).description`.
  - `GestureActionDispatcherTests.swift`: `RecordingPerformer.performed: [BoundAction]`, `perform(_ action: BoundAction)`; Vergleiche `== [.undo]` → `== [.builtIn(.undo)]` usw.; `.enabled(.redo)` → `.enabled(.builtIn(.redo))`; `dispatcher.resolver.map == .globalDefaults` → `dispatcher.resolver.bindings == ActionBindings(.globalDefaults)`.
  - `SettingsModelTests.swift`: `RecordingActionPerformer.performed: [BoundAction]`, `perform(_ action: BoundAction)`; `== [.undo, .undo]` → `== [.builtIn(.undo), .builtIn(.undo)]`; ebenso alle weiteren Vergleiche in der Datei (per Suche nach `performed ==`).
- **Neue Tests:**
  - `ActionResolverTests`:
    1. `profileBuiltInRespectsSwitch`: `ActionResolver(bindings: ActionBindings(.globalDefaults).overlaid(with: ActionBindings([Gesture(.down): .builtIn(.undo)])), disabledActions: [.undo])` → ↓ ist `.disabled(.undo)`.
    2. `customActionIsNeverDisabled`: Bindings `[Gesture(.down): .custom(reload)]`, `disabledActions: Set(GestureAction.allCases)` → `.enabled(.custom(reload))`.
    3. `customDescription`: `.enabled(.custom(reload)).description == "custom(Reload Window)"`.
    4. `resolveWithOverlaidBindingsStaysFarBelowTheHotPathBudget`: wie bestehender Performance-Test, aber mit überlagerten Bindings inkl. eines eigenen Kürzels; `< .microseconds(50)` pro Aufruf.
  - `GestureActionDispatcherTests`:
    5. `dispatchesCustomActionToPerformer`: eigenes Kürzel kommt beim Performer an.
    6. `applyKeepsSwappedBindings`: `dispatcher.resolver.bindings = X`; `apply(GestoSettings(disabledActions: [.redo]))` → `resolver.bindings == X`.
  - `ActionPresentationTests`:
    7. `boundActionTitles`: `.builtIn(.undo)` → „Rückgängig“; `.custom(… "Reload Window" …)` → „Reload Window“.
  Hilfswert für Tests (in jeder Testdatei, die ihn braucht, als `private let`): `let reload = CustomAction(title: "Reload Window", keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!)` — im Test besser `try #require(KeyCombination(...))` innerhalb der Testfunktion.
- **Verifikation:** Core komplett (`swift build && swift test`), dann Mac komplett.
- **Akzeptanzkriterien:**
  - [ ] Alle bestehenden Tests grün (nur mechanisch angepasst, keiner gelöscht)
  - [ ] 7 neue Tests grün
  - [ ] Keine Warnungen in Core und Mac
- **Commit:** `Carry profile shortcuts through resolver and performer (#11)`

---

### Task 6: ProfileLoadError und ActionProfile (Core)

- **Zweck & Ziel:** Fehler- und Ergebnistypen mit klaren englischen Meldungen.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/ProfileLoadError.swift`
  - Erstellen: `GestoCore/Sources/GestoCore/ActionProfile.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/ProfileLoadErrorTests.swift`
- **Schnittstellen:**

```swift
// ProfileLoadError.swift
/// A problem in a profile file. File-level errors (`entryIndex == nil`) reject the whole file;
/// entry errors skip only that entry. Never thrown; collected and reported (issue #11).
public struct ProfileLoadError: Error, Sendable, Equatable, CustomStringConvertible {
    public enum Reason: Sendable, Equatable, CustomStringConvertible {
        // File level
        case unreadableFile
        case invalidJSON
        case unsupportedFormatVersion
        case missingBundleIdentifier
        case missingBindings
        case duplicateBundleIdentifier(firstSource: String)
        // Entry level
        case invalidEntry
        case missingField(String)
        case wrongType(field: String, expected: String)
        case emptyGesture
        case unknownDirection(String)
        case repeatedDirection(Direction)
        case gestureTooLong(count: Int, maximum: Int)
        case missingAction
        case conflictingAction
        case unknownAction(String)
        case unexpectedTitle
        case missingTitle
        case unsupportedKey(String)
        case unknownModifier(String)
        case missingCommandModifier
        case duplicateGesture(gesture: Gesture, firstEntryIndex: Int)

        public var description: String { /* exact texts below */ }
    }

    /// File name, e.g. "com.example.editor.json".
    public let source: String
    /// 0-based index into "bindings"; `nil` for file-level errors.
    public let entryIndex: Int?
    public let reason: Reason

    public init(source: String, entryIndex: Int? = nil, reason: Reason)

    /// `true` if the whole file was rejected.
    public var isFatal: Bool { entryIndex == nil }

    /// "<source>: <reason>" or "<source>: bindings[<i>]: <reason>".
    public var description: String
}
```

  Exakte Meldungstexte (`Reason.description`), `known…`-Listen dynamisch:
  | Reason | Text |
  |---|---|
  | `unreadableFile` | `file could not be read` |
  | `invalidJSON` | `not valid JSON or the top level is not an object` |
  | `unsupportedFormatVersion` | `formatVersion must be 1` |
  | `missingBundleIdentifier` | `bundleIdentifier is missing, not a string or empty` |
  | `missingBindings` | `bindings is missing or not an array` |
  | `duplicateBundleIdentifier(firstSource: f)` | `bundle identifier is already defined in <f>; file ignored` |
  | `invalidEntry` | `entry is not a JSON object` |
  | `missingField(f)` | `<f> is missing` |
  | `wrongType(field: f, expected: e)` | `<f> must be <e>` |
  | `emptyGesture` | `gesture must contain at least one direction` |
  | `unknownDirection(d)` | `unknown direction "<d>" (known: up, down, left, right)` – Liste aus `Direction.allCases.map(\.rawValue).joined(separator: ", ")` |
  | `repeatedDirection(d)` | `direction "<d.rawValue>" repeats; neighboring directions must differ` |
  | `gestureTooLong(c, m)` | `gesture has <c> directions; at most <m> can be recognized` |
  | `missingAction` | `entry needs either action or shortcut` |
  | `conflictingAction` | `entry has both action and shortcut; use one` |
  | `unknownAction(a)` | `unknown action "<a>" (known: back, undo, redo, closeWindow, openSettings)` – Liste aus `GestureAction.allCases.map(\.rawValue)` |
  | `unexpectedTitle` | `title is only allowed together with shortcut` |
  | `missingTitle` | `a shortcut needs a non-empty title` |
  | `unsupportedKey(k)` | `key "<k>" is not supported; use one lowercase character of a-z, 0-9 or -=[]\;',./`` ` (Satzzeichen aus `KeyCombination.supportedKeys.dropFirst(36)`) |
  | `unknownModifier(m)` | `unknown modifier "<m>" (known: command, shift, option, control)` – aus `ShortcutModifiers.knownNames` |
  | `missingCommandModifier` | `shortcut needs command or control` |
  | `duplicateGesture(g, i)` | `gesture <g.description> is already bound by bindings[<i>]` |

```swift
// ActionProfile.swift
/// A decoded app profile: the bundle identifier and its own valid bindings (not yet overlaid).
public struct ActionProfile: Sendable, Equatable {
    /// As written in the file, trimmed.
    public let bundleIdentifier: String
    /// File name, for logs.
    public let source: String
    /// Valid entries only.
    public let bindings: ActionBindings

    public init(bundleIdentifier: String, source: String, bindings: ActionBindings)
}
```
- **Tests (`@Suite("ProfileLoadError") struct ProfileLoadErrorTests`):**
  1. Parametrisierter Test über ein Array `[(ProfileLoadError.Reason, String)]` mit allen 22 Fällen → `reason.description == text`.
  2. `fileLevelFormat`: `ProfileLoadError(source: "a.json", reason: .invalidJSON).description == "a.json: not valid JSON or the top level is not an object"`, `isFatal == true`.
  3. `entryLevelFormat`: `entryIndex: 2, reason: .missingTitle` → `"a.json: bindings[2]: a shortcut needs a non-empty title"`, `isFatal == false`.
- **Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift test --filter ProfileLoadErrorTests`
- **Akzeptanzkriterien:**
  - [ ] Alle Meldungen exakt wie in der Tabelle
  - [ ] Tests grün
- **Commit:** `Add profile error and profile types (#11)`

---

### Task 7: ProfileDecoder mit Fixtures (Core)

- **Zweck & Ziel:** `Data` → `ActionProfile` plus Fehlerliste. Kern von #11.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/ProfileDecoder.swift`
  - Ändern: `GestoCore/Package.swift` → `resources: [.copy("Fixtures"), .copy("ProfileFixtures")]`
  - Erstellen: `GestoCore/Tests/GestoCoreTests/ProfileFixtures/*.json` (Liste unten)
  - Testdatei: `GestoCore/Tests/GestoCoreTests/ProfileDecoderTests.swift`
- **Imports:** `import Foundation` (nur `Data`, `JSONDecoder`; `PlatformPurityTests` erlaubt Foundation).
- **Schnittstelle:**

```swift
/// Result of decoding one profile file. `profile` is `nil` if and only if a file-level error occurred.
public struct ProfileDecodingResult: Sendable, Equatable {
    public let profile: ActionProfile?
    /// In entry order; at most one error per entry, plus at most one file-level error.
    public let errors: [ProfileLoadError]
}

/// Decodes profile JSON (format version 1). No file access; never throws (issue #11).
public enum ProfileDecoder {
    public static let formatVersion = 1

    public static func decode(
        _ data: Data,
        source: String,
        maximumDirections: Int = RecognizerConfiguration.defaultMaximumDirections
    ) -> ProfileDecodingResult
}

/// Untyped JSON tree, decoded with `JSONDecoder`. Private to this file.
private enum JSONValue: Decodable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: JSONValue].self)) }
    }
}
```
  Hinweis: `JSONDecoder` dekodiert `1` nicht als `Bool` und `true` nicht als `Double` (Foundation unterscheidet `NSNumber`-Booleans). Der Test `invalid_format_version_bool.json` sichert das ab. Falls der Test zeigt, dass `true` doch als Zahl 1 durchgeht, Reihenfolge Bool vor Double beibehalten und den Fall dokumentieren – nicht den Test aufweichen.
- **Logik `decode`:**
  1. `guard let root = try? JSONDecoder().decode(JSONValue.self, from: data), case .object(let top) = root` sonst → fatal `.invalidJSON`.
  2. `guard case .number(let v) = top["formatVersion"], v == Double(formatVersion)` sonst → fatal `.unsupportedFormatVersion`.
  3. `guard case .string(let raw) = top["bundleIdentifier"]`, `let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)`, `!id.isEmpty` sonst → fatal `.missingBundleIdentifier`.
  4. `guard case .array(let entries) = top["bindings"]` sonst → fatal `.missingBindings`.
  5. `var accepted: [Gesture: BoundAction] = [:]`, `var firstIndex: [Gesture: Int] = [:]`, `var errors: [ProfileLoadError] = []`. Für jedes `(i, entry)`: `switch decodeEntry(entry, maximumDirections:)` →
     - `.failure(reason)` → `errors.append(ProfileLoadError(source:, entryIndex: i, reason:))`
     - `.success((gesture, action))`: wenn `firstIndex[gesture]` existiert → Fehler `.duplicateGesture(gesture: gesture, firstEntryIndex: first)`; sonst eintragen.
  6. Rückgabe `ProfileDecodingResult(profile: ActionProfile(bundleIdentifier: id, source: source, bindings: ActionBindings(accepted)), errors: errors)`.
  Fatale Fälle geben `ProfileDecodingResult(profile: nil, errors: [ProfileLoadError(source: source, reason: …)])` zurück.
- **Logik `decodeEntry` (private static, `-> Result<(Gesture, BoundAction), ProfileLoadError.Reason>`; `Reason` dafür `Error`-konform machen über eine private Wrapper-Struct oder eine eigene private `enum EntryResult { case ok(Gesture, BoundAction), failed(ProfileLoadError.Reason) }` — **Entscheidung: private `enum EntryResult`**, kein `Result`):** Reihenfolge, erster Fehler gewinnt:
  1. `case .object(let e) = entry` sonst `.invalidEntry`.
  2. Gesture: `e["gesture"] == nil` → `.missingField("gesture")`; nicht `.array` oder ein Element nicht `.string` → `.wrongType(field: "gesture", expected: "an array of direction names")`; leer → `.emptyGesture`; Element ohne `Direction(rawValue:)` → `.unknownDirection(name)`; zwei gleiche Nachbarn → `.repeatedDirection(d)`; `count > max(1, maximumDirections)` → `.gestureTooLong(count:, maximum:)`. Danach `Gesture(directions)`.
  3. `let hasAction = e["action"] != nil`, `let hasShortcut = e["shortcut"] != nil`. Beide → `.conflictingAction`; keins → `.missingAction`.
  4. Action-Pfad: nicht `.string` → `.wrongType(field: "action", expected: "a string")`; `GestureAction(rawValue:)` nil → `.unknownAction(name)`; `e["title"] != nil` → `.unexpectedTitle`. Ergebnis `.builtIn(a)`.
  5. Shortcut-Pfad: nicht `.object` → `.wrongType(field: "shortcut", expected: "an object")`; `key` fehlt → `.missingField("shortcut.key")`; nicht `.string` → `.wrongType(field: "shortcut.key", expected: "a string")`; nicht genau ein `Character` oder `!KeyCombination.isSupportedKey` → `.unsupportedKey(raw)`; `modifiers` fehlt → `.missingField("shortcut.modifiers")`; nicht `.array` oder Element nicht `.string` → `.wrongType(field: "shortcut.modifiers", expected: "an array of modifier names")`; Name ohne `ShortcutModifiers.named` → `.unknownModifier(name)`; Union ohne `.command`/`.control` → `.missingCommandModifier`; `title` fehlt, nicht `.string` oder nach Trim leer → `.missingTitle`. Ergebnis `.custom(CustomAction(title: trimmed, keys: KeyCombination(key:modifiers:)!))` – **kein `!`**: stattdessen `guard let keys = KeyCombination(...) else { return .failed(.missingCommandModifier) }` (kann nach den Prüfungen nicht eintreten).
- **Fixtures (`GestoCore/Tests/GestoCoreTests/ProfileFixtures/`):**
  - `valid_full.json`: Beispiel aus Abschnitt „JSON-Format“.
  - `valid_empty_bindings.json`: `{"formatVersion": 1, "bundleIdentifier": "com.example.empty", "bindings": []}`
  - `valid_unknown_keys.json`: wie `valid_empty_bindings` plus `"comment": "ignored"` auf Top-Level und eine Binding `{"gesture": ["left"], "action": "back", "note": "ignored"}`.
  - `invalid_json.json`: `{"formatVersion": 1, "bundleIdentifier": ` (abgeschnitten)
  - `invalid_not_object.json`: `[]`
  - `invalid_format_version.json`: `formatVersion: 2`, sonst gültig
  - `invalid_format_version_bool.json`: `formatVersion: true`, sonst gültig
  - `invalid_missing_bundle_identifier.json`: ohne `bundleIdentifier`
  - `invalid_missing_bindings.json`: ohne `bindings`
  - `invalid_entries.json`: `bundleIdentifier: "com.example.broken"`, `bindings` in dieser Reihenfolge (Index → erwarteter Fehler):
    0. `{"gesture": ["down"], "action": "undo"}` → gültig
    1. `"not an object"` → `invalidEntry`
    2. `{"action": "undo"}` → `missingField("gesture")`
    3. `{"gesture": "down", "action": "undo"}` → `wrongType(gesture, …)`
    4. `{"gesture": [], "action": "undo"}` → `emptyGesture`
    5. `{"gesture": ["upp"], "action": "undo"}` → `unknownDirection("upp")`
    6. `{"gesture": ["up", "up"], "action": "undo"}` → `repeatedDirection(.up)`
    7. `{"gesture": ["up","down","up","down","up","down","up","down","up"], "action": "undo"}` → `gestureTooLong(count: 9, maximum: 8)`
    8. `{"gesture": ["left", "up"]}` → `missingAction`
    9. `{"gesture": ["left", "up"], "action": "undo", "shortcut": {"key": "r", "modifiers": ["command"]}, "title": "X"}` → `conflictingAction`
    10. `{"gesture": ["left", "up"], "action": 5}` → `wrongType(action, "a string")`
    11. `{"gesture": ["left", "up"], "action": "undoo"}` → `unknownAction("undoo")`
    12. `{"gesture": ["left", "up"], "action": "undo", "title": "X"}` → `unexpectedTitle`
    13. `{"gesture": ["left", "up"], "title": "X", "shortcut": "cmd+r"}` → `wrongType(shortcut, "an object")`
    14. `{"gesture": ["left", "up"], "title": "X", "shortcut": {"modifiers": ["command"]}}` → `missingField("shortcut.key")`
    15. `{"gesture": ["left", "up"], "title": "X", "shortcut": {"key": 5, "modifiers": ["command"]}}` → `wrongType(shortcut.key, "a string")`
    16. `{"gesture": ["left", "up"], "title": "X", "shortcut": {"key": "F5", "modifiers": ["command"]}}` → `unsupportedKey("F5")`
    17. `{"gesture": ["left", "up"], "title": "X", "shortcut": {"key": "r"}}` → `missingField("shortcut.modifiers")`
    18. `{"gesture": ["left", "up"], "title": "X", "shortcut": {"key": "r", "modifiers": "command"}}` → `wrongType(shortcut.modifiers, …)`
    19. `{"gesture": ["left", "up"], "title": "X", "shortcut": {"key": "r", "modifiers": ["cmd"]}}` → `unknownModifier("cmd")`
    20. `{"gesture": ["left", "up"], "title": "X", "shortcut": {"key": "r", "modifiers": ["shift"]}}` → `missingCommandModifier`
    21. `{"gesture": ["left", "up"], "title": "  ", "shortcut": {"key": "r", "modifiers": ["command"]}}` → `missingTitle`
    22. `{"gesture": ["down"], "action": "redo"}` → `duplicateGesture(gesture: Gesture(.down), firstEntryIndex: 0)`
- **Tests (`@Suite("ProfileDecoder") struct ProfileDecoderTests`):** Fixture-Lader als `enum ProfileFixtures { static func data(_ name: String) throws -> Data }` über `Bundle.module.url(forResource: "ProfileFixtures", withExtension: nil)` (Muster `Fixtures` in `FixtureTests.swift`).
  1. `decodesFullProfile`: `valid_full` → `errors.isEmpty`, `profile == ActionProfile(bundleIdentifier: "com.example.editor", source: "valid_full.json", bindings: ActionBindings([↓: .builtIn(.undo), ↑←: .builtIn(.redo), ↓↑: .custom(Reload ⌃⌥⌘R), →↓: .custom(Toggle Sidebar ⌘B)]))`.
  2. `decodesEmptyBindings`: Profil mit 0 Bindings, keine Fehler.
  3. `ignoresUnknownKeys`: `valid_unknown_keys` → 1 Binding, keine Fehler.
  4. Parametrisiert über `[("invalid_json", .invalidJSON), ("invalid_not_object", .invalidJSON), ("invalid_format_version", .unsupportedFormatVersion), ("invalid_format_version_bool", .unsupportedFormatVersion), ("invalid_missing_bundle_identifier", .missingBundleIdentifier), ("invalid_missing_bindings", .missingBindings)]` → `profile == nil`, `errors == [ProfileLoadError(source: "<name>.json", reason: r)]`.
  5. `reportsEveryInvalidEntryAndKeepsValidOnes`: `invalid_entries` → `profile?.bindings == ActionBindings([Gesture(.down): .builtIn(.undo)])`, `errors.map(\.entryIndex) == Array(1...22)`, `errors.map(\.reason)` gleich der Liste oben.
  6. `trimsBundleIdentifierAndTitle`: Inline-JSON mit `"  com.x  "` und Titel `" Reload "` → `"com.x"`, `"Reload"`.
  7. `respectsMaximumDirections`: Inline-JSON mit `["up","left","down"]`, `maximumDirections: 2` → `gestureTooLong(count: 3, maximum: 2)`.
  8. `emptyDataIsInvalidJSON`: `Data()` → `.invalidJSON`.
- **Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift test --filter ProfileDecoderTests`, danach komplett `swift test` (bestehende `FixtureTests` prüfen nur den Ordner `Fixtures`, bleiben grün).
- **Akzeptanzkriterien:**
  - [ ] Kein `throw`, kein `!`, kein `try!`
  - [ ] Alle Fixtures vorhanden, 8 Tests grün
  - [ ] `PlatformPurityTests` grün
- **Commit:** `Decode app profiles from JSON with entry-level errors (#11)`

---

### Task 8: ProfileStorage und ProfileCatalog (Core)

- **Zweck & Ziel:** Mehrere Dateien laden, Duplikate abweisen, Profile einmal über die globalen Gesten legen, Zuordnung nach Bundle-ID (#12, reine Logik).
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/ProfileStorage.swift`
  - Erstellen: `GestoCore/Sources/GestoCore/ProfileCatalog.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/ProfileCatalogTests.swift`
- **Schnittstellen:**

```swift
// ProfileStorage.swift
import Foundation

/// Raw profile file delivered by the platform layer.
public struct ProfileFile: Sendable, Equatable {
    /// File name including extension, e.g. "com.example.editor.json".
    public let name: String
    /// File contents; `nil` if the file could not be read (reported as `.unreadableFile`).
    public let data: Data?

    public init(name: String, data: Data?)
}

/// Platform seam: delivers profile files in a deterministic order (macOS: app bundle, sorted by name).
public protocol ProfileStorage {
    func loadProfileFiles() -> [ProfileFile]
}
```

```swift
// ProfileCatalog.swift
/// Result of loading all profile files.
public struct ProfileLoadResult: Sendable, Equatable {
    public let catalog: ProfileCatalog
    /// All errors of all files, in file order.
    public let errors: [ProfileLoadError]
}

/// Accepted profiles with their bindings already overlaid on the globals (issue #12).
public struct ProfileCatalog: Sendable, Equatable {
    /// Bindings when no profile matches.
    public let globalBindings: ActionBindings
    /// Accepted profiles in load order.
    public let profiles: [ActionProfile]

    private struct Entry: Sendable, Equatable {
        let profile: ActionProfile
        let bindings: ActionBindings
    }
    /// Key: lowercased bundle identifier.
    private let entries: [String: Entry]

    /// Builds the catalog and overlays each profile once. On duplicate bundle identifiers
    /// (case-insensitive) the first profile wins; `load` reports the others.
    public init(global: ActionMap, profiles: [ActionProfile] = [])

    /// Decodes `files` in the given order, skips rejected files and duplicate bundle identifiers,
    /// and collects every error.
    public static func load(
        _ files: [ProfileFile],
        global: ActionMap,
        maximumDirections: Int = RecognizerConfiguration.defaultMaximumDirections
    ) -> ProfileLoadResult

    /// Matching profile (case-insensitive) or `nil`. `nil` input → `nil`.
    public func profile(forBundleIdentifier bundleIdentifier: String?) -> ActionProfile?

    /// Overlaid bindings of the matching profile, else `globalBindings`.
    public func bindings(forBundleIdentifier bundleIdentifier: String?) -> ActionBindings
}
```
- **Logik:**
  - `init`: `globalBindings = ActionBindings(global)`; für jedes Profil `key = bundleIdentifier.lowercased()`; nur eintragen, wenn `entries[key] == nil`; `Entry(profile:, bindings: globalBindings.overlaid(with: profile.bindings))`; `profiles` = nur die eingetragenen, in Reihenfolge.
  - `load`: `var accepted: [ActionProfile] = []`, `var owners: [String: String] = [:]` (lowercased ID → source), `var errors`. Pro Datei: `data == nil` → `.unreadableFile`, weiter. Sonst `ProfileDecoder.decode(data, source: name, maximumDirections:)`, `errors += result.errors`. Mit Profil: wenn `owners[key]` existiert → `errors.append(ProfileLoadError(source: name, reason: .duplicateBundleIdentifier(firstSource: owner)))`, sonst übernehmen. Rückgabe `ProfileLoadResult(catalog: ProfileCatalog(global:, profiles: accepted), errors:)`.
  - Lookup: `guard let id = bundleIdentifier else { return nil }`, `entries[id.lowercased()]?.profile` bzw. `?.bindings ?? globalBindings`.
- **Tests (`@Suite("ProfileCatalog") struct ProfileCatalogTests`):** Daten aus `ProfileFixtures.data("valid_full")` (Typ aus Task 7) oder Inline-JSON.
  1. `noFilesMeansGlobal`: `load([], global: .globalDefaults)` → `errors.isEmpty`, `bindings(forBundleIdentifier: "com.any") == ActionBindings(.globalDefaults)`, `bindings(forBundleIdentifier: nil)` ebenso.
  2. `overlaysMatchingProfile`: `valid_full` → ↑← ist `.builtIn(.redo)`, ← `.builtIn(.back)`, ↓ `.builtIn(.undo)`, `actions.count == 8`.
  3. `matchesCaseInsensitively`: `"COM.EXAMPLE.EDITOR"` liefert das Profil.
  4. `unknownIdentifierFallsBackToGlobal`.
  5. `firstDuplicateWins`: Dateien `a.json` (`com.x`, ↓ undo) und `b.json` (`COM.X`, ↓ redo) → ↓ undo, Fehler `ProfileLoadError(source: "b.json", reason: .duplicateBundleIdentifier(firstSource: "a.json"))`, `catalog.profiles.count == 1`.
  6. `unreadableFileIsReported`: `ProfileFile(name: "x.json", data: nil)` → Fehler `.unreadableFile`, kein Profil.
  7. `collectsErrorsInFileOrder`: `invalid_json` + `invalid_entries` → erste Fehlerquelle `invalid_json.json`, danach die 22 Eintragsfehler; das Profil `com.example.broken` ist geladen.
- **Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift test --filter ProfileCatalogTests`
- **Akzeptanzkriterien:**
  - [ ] 7 Tests grün
  - [ ] Überlagerung nur in `init` (kein Mischen im Lookup)
- **Commit:** `Load profile catalog and match by bundle identifier (#12)`

---

### Task 9: ProfileSwitcher (Core)

- **Zweck & Ziel:** Bei App-Aktivierung die Bindings im Dispatcher tauschen, nur wenn sich das Profil ändert.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/ProfileSwitcher.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/ProfileSwitcherTests.swift`
- **Schnittstelle:**

```swift
/// Selects the profile of the active app and swaps the dispatcher's bindings (issue #12).
/// The platform layer calls `activate` on every app activation; no polling.
@MainActor
public final class ProfileSwitcher {
    public let catalog: ProfileCatalog
    /// `nil` while global bindings apply.
    public private(set) var activeProfile: ActionProfile?
    private let dispatcher: GestureActionDispatcher
    /// Lowercased bundle identifier of the active profile, `nil` for global.
    private var activeKey: String?
    /// `false` until the first `activate`, so the first call always writes the bindings.
    private var hasActivated = false

    public init(catalog: ProfileCatalog, dispatcher: GestureActionDispatcher)

    /// Selects the profile for `bundleIdentifier` (`nil`: unknown app → global). Replaces
    /// `dispatcher.resolver.bindings` only if the selected profile changes; switches
    /// (`disabledActions`) stay. Returns `true` if the bindings were replaced.
    @discardableResult
    public func activate(bundleIdentifier: String?) -> Bool
}
```
- **Logik `activate`:**
  1. `let profile = catalog.profile(forBundleIdentifier: bundleIdentifier)`
  2. `let key = profile?.bundleIdentifier.lowercased()` (App ohne Profil → `nil`, also global; so lösen zwei verschiedene Apps ohne Profil keinen Tausch aus).
  3. `if hasActivated && key == activeKey { return false }`
  4. `hasActivated = true; activeKey = key; activeProfile = profile`
  5. `dispatcher.resolver.bindings = catalog.bindings(forBundleIdentifier: bundleIdentifier)`; `return true`
- **Tests (`@MainActor @Suite("ProfileSwitcher") struct ProfileSwitcherTests`, eigener privater `RecordingPerformer` mit `[BoundAction]`):** Katalog aus `valid_full`.
  1. `profileBindingsApplyAfterActivation`: `activate("com.example.editor")` → `dispatch(↓)` performt `.builtIn(.undo)`, `dispatch(↓↑)` das eigene Kürzel, `dispatch(←)` `.builtIn(.back)`.
  2. `otherAppRestoresGlobal`: danach `activate("com.apple.finder")` → `dispatch(↓) == .unbound`, `dispatch(↑←) == .enabled(.builtIn(.undo))`, Rückgabe `true`.
  3. `sameProfileTwiceDoesNotSwap`: zweites `activate` mit gleicher ID (auch anders geschrieben) → `false`.
  4. `twoAppsWithoutProfileDoNotSwap`: `activate("a")` → `true` (erstes Mal), `activate("b")` → `false`.
  5. `firstActivationWithNilWritesGlobal`: Dispatcher mit leeren Bindings starten (`ActionResolver(bindings: ActionBindings())`), `activate(nil)` → `true`, Bindings `== ActionBindings(.globalDefaults)`.
  6. `switchesSurviveProfileChange`: `dispatcher.resolver.disabledActions = [.undo]`, `activate("com.example.editor")` → `dispatch(↓) == .disabled(.undo)`, eigenes Kürzel weiterhin `.enabled`.
  7. `activeProfileIsExposed`: `activeProfile?.source == "valid_full.json"` nach Aktivierung, `nil` nach Wechsel auf Finder.
- **Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift test --filter ProfileSwitcherTests`, dann komplett `swift build && swift test`.
- **Akzeptanzkriterien:**
  - [ ] 7 Tests grün, Core komplett grün, keine Warnungen
- **Commit:** `Switch bindings when the active app changes (#12)`

---

### Task 10: BundleProfileStorage und Profiles-Ressource (Mac)

- **Zweck & Ziel:** Profile aus `Gesto.app/Contents/Resources/Profiles/` lesen.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/BundleProfileStorage.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/BundleProfileStorageTests.swift`
  - Erstellen: `Profiles/.gitkeep` (leere Datei im Repo-Root)
  - Ändern: `GestoMac/project.yml`
- **`project.yml`:** unter `targets.Gesto.sources` nach `- path: Sources/GestoMac` ergänzen:
  ```yaml
      - path: ../Profiles
        type: folder
        buildPhase: resources
  ```
  und unter `GestoMacTests.sources` ergänzen: `- path: Sources/GestoMac/BundleProfileStorage.swift`.
- **Schnittstelle:**

```swift
import Foundation
import GestoCore
import os

/// Reads the profiles shipped in the app bundle (`Contents/Resources/Profiles/*.json`). Runs once at launch.
struct BundleProfileStorage: ProfileStorage {
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "profile")

    /// `nil` if the bundle has no Profiles folder.
    let directory: URL?

    init(bundle: Bundle = .main) {
        self.init(directory: bundle.url(forResource: "Profiles", withExtension: nil))
    }

    init(directory: URL?) {
        self.directory = directory
    }

    func loadProfileFiles() -> [ProfileFile]
}
```
- **Logik `loadProfileFiles`:**
  1. `guard let directory else { return [] }`
  2. `let urls: [URL]`; `do { urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) } catch { if Fehler ist „nicht vorhanden“ (CocoaError.fileReadNoSuchFile) → return [] ohne Log; sonst Self.logger.error("Could not list profiles: \(error.localizedDescription, privacy: .public)"); return [] }`
  3. `urls.filter { $0.pathExtension.lowercased() == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }`
  4. `map { ProfileFile(name: $0.lastPathComponent, data: try? Data(contentsOf: $0)) }`
- **Tests (`@Suite("BundleProfileStorage") struct BundleProfileStorageTests`):** Temp-Verzeichnis per `FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)`, am Testende `removeItem` (per `defer`).
  1. `returnsJSONFilesSortedByName`: `b.json`, `a.JSON`, `c.txt`, `.hidden.json`, `.gitkeep` → Namen `["a.JSON", "b.json"]`, Daten korrekt.
  2. `nilDirectoryReturnsEmpty`.
  3. `missingDirectoryReturnsEmpty`.
  4. `unreadableEntryHasNilData`: Unterordner `dir.json` → `ProfileFile(name: "dir.json", data: nil)`.
- **Verifikation:** Mac-Befehl mit `-only-testing:GestoMacTests/BundleProfileStorageTests`, dann Build ohne Tests und `ls /Users/paul/projects/Gesto/GestoMac/build/Build/Products/Debug/Gesto.app/Contents/Resources/` → enthält `Profiles`.
- **Akzeptanzkriterien:**
  - [ ] 4 Tests grün
  - [ ] `Profiles`-Ordner im App-Bundle
- **Commit:** `Read profiles from the app bundle (#11)`

---

### Task 11: WorkspaceActivationObserver (Mac)

- **Zweck & Ziel:** App-Aktivierung per `NSWorkspace`-Benachrichtigung melden, ohne Polling.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/WorkspaceActivationObserver.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/WorkspaceActivationObserverTests.swift`
  - Ändern: `GestoMac/project.yml` (`GestoMacTests.sources` + `- path: Sources/GestoMac/WorkspaceActivationObserver.swift`)
- **Schnittstelle:**

```swift
import AppKit

/// Reports the bundle identifier of every newly activated app (`NSWorkspace.didActivateApplicationNotification`).
/// Event-driven; no polling (issue #12).
@MainActor
final class WorkspaceActivationObserver {
    private let center: NotificationCenter
    private var token: (any NSObjectProtocol)?

    /// Registers immediately. `onActivate` receives `nil` if the app has no bundle identifier.
    init(
        center: NotificationCenter = NSWorkspace.shared.notificationCenter,
        onActivate: @escaping @MainActor (String?) -> Void
    )

    /// Removes the observer. Idempotent. Called from `applicationWillTerminate`.
    func invalidate()

    /// Bundle identifier of the activated app in `notification`, `nil` if missing.
    nonisolated static func bundleIdentifier(from notification: Notification) -> String?
}
```
- **Logik `init`:** `token = center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { notification in let id = Self.bundleIdentifier(from: notification); MainActor.assumeIsolated { onActivate(id) } }`. Die `Notification` wird vor `assumeIsolated` ausgewertet, nur `String?` (Sendable) geht in den Main-Actor-Block. Kein `[weak self]` nötig, `self` wird nicht gefangen. `bundleIdentifier(from:)`: `(notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier`.
- **`invalidate`:** `if let token { center.removeObserver(token) }; token = nil`.
- Falls der Compiler bei der `@MainActor`-Closure in `addObserver` eine Sendable-Warnung meldet: Muster aus `AppDelegate` (`queue: .main` + `MainActor.assumeIsolated`) ist bereits im Projekt warnungsfrei; Closure-Typ `onActivate` als `@escaping @MainActor @Sendable (String?) -> Void` deklarieren, nicht `@unchecked`.
- **Tests (`@MainActor @Suite("WorkspaceActivationObserver") struct WorkspaceActivationObserverTests`):** eigenes `NotificationCenter()`.
  1. `reportsBundleIdentifierOfActivatedApp`: `post(name: NSWorkspace.didActivateApplicationNotification, object: nil, userInfo: [NSWorkspace.applicationUserInfoKey: NSRunningApplication.current])` → empfangen `[NSRunningApplication.current.bundleIdentifier]`. (Testbundle hat ggf. eine Bundle-ID oder `nil` – mit dem tatsächlichen Wert vergleichen.)
  2. `missingUserInfoReportsNil`: Post ohne `userInfo` → `[nil]`.
  3. `invalidateStopsCallbacks`: `invalidate()`, Post → keine Aufrufe; zweites `invalidate()` stürzt nicht ab.
  4. `bundleIdentifierFromNotification`: statische Funktion direkt mit falschem `userInfo`-Typ (`[key: "x"]`) → `nil`.
- **Verifikation:** Mac-Befehl mit `-only-testing:GestoMacTests/WorkspaceActivationObserverTests`
- **Akzeptanzkriterien:**
  - [ ] 4 Tests grün, keine Concurrency-Warnungen, kein `@unchecked`/`nonisolated(unsafe)`
- **Commit:** `Observe app activation via NSWorkspace (#12)`

---

### Task 12: Verdrahtung im AppDelegate (Mac)

- **Zweck & Ziel:** Profile beim Start laden, Fehler loggen, Profil bei Start und App-Wechsel wählen.
- **Betroffene Dateien:** `GestoMac/Sources/GestoMac/AppDelegate.swift`
- **Änderungen:**
  1. Neue Properties unter `actionDispatcher`:
     ```swift
     /// Selects the profile of the active app (issue #12). Created at launch.
     private var profileSwitcher: ProfileSwitcher?
     /// App activation notifications for the profile switch.
     private var workspaceActivationObserver: WorkspaceActivationObserver?
     ```
     und neben `logger`: `private static let profileLogger = Logger(subsystem: "com.paulp143.gesto", category: "profile")`.
  2. In `applicationDidFinishLaunching` direkt nach `actionDispatcher = dispatcher`:
     ```swift
     startProfiles(dispatcher: dispatcher)
     ```
  3. Neue Methode:
     ```swift
     /// Loads the bundled profiles once, reports every problem, selects the profile of the
     /// frontmost app and follows app activations (issues #11, #12).
     private func startProfiles(dispatcher: GestureActionDispatcher) {
         let result = ProfileCatalog.load(BundleProfileStorage().loadProfileFiles(), global: actionMap)
         for error in result.errors {
             Self.profileLogger.error("\(error.description, privacy: .public)")
         }
         Self.profileLogger.info("Loaded \(result.catalog.profiles.count, privacy: .public) profiles")
         let switcher = ProfileSwitcher(catalog: result.catalog, dispatcher: dispatcher)
         switcher.activate(bundleIdentifier: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
         profileSwitcher = switcher
         workspaceActivationObserver = WorkspaceActivationObserver { [weak self] bundleIdentifier in
             self?.activateProfile(for: bundleIdentifier)
         }
     }

     private func activateProfile(for bundleIdentifier: String?) {
         guard let switcher = profileSwitcher, switcher.activate(bundleIdentifier: bundleIdentifier) else { return }
         Self.profileLogger.debug("Active profile: \(switcher.activeProfile?.source ?? "global", privacy: .private)")
     }
     ```
  4. In `applicationWillTerminate` vor `inputController?.deactivate()`: `workspaceActivationObserver?.invalidate()`.
  5. Kommentar von `actionMap` ergänzen: „Global bindings (issue #52): base of every profile, shown in the gestures tab.“
- **Randfälle:** Kein `Profiles`-Ordner → 0 Profile, global. Gesto selbst aktiv (Einstellungsfenster) → kein Profil → global. `feedbackLabel` folgt automatisch, da es den aktuellen Resolver nutzt.
- **Verifikation:** Mac-Befehl komplett (alle Tests), Release-Build ohne Warnungen.
- **Manueller Test auf echtem Mac (Nutzer, CLAUDE.md-Pflicht):**
  - M1: `valid_full.json` nach `Profiles/textedit.json` kopieren, `bundleIdentifier` auf `com.apple.TextEdit` ändern (**nicht committen**), in Xcode signiert bauen und starten.
  - M2: In TextEdit: ↓ macht Rückgängig, ↑← macht Wiederholen, ↓↑ sendet ⌃⌥⌘R, HUD zeigt „Reload Window“.
  - M3: Wechsel zu Finder: ↓ tut nichts, ← geht zurück, ↑← macht Rückgängig.
  - M4: Zurück zu TextEdit: Profil gilt sofort wieder (ohne Neustart).
  - M5: In der Datei einen Eintrag mit `"action": "undoo"` ergänzen, neu starten: Console.app (Subsystem `com.paulp143.gesto`, Kategorie `profile`) zeigt `textedit.json: bindings[4]: unknown action "undoo" (known: …)`, App läuft, übrige Einträge funktionieren.
  - M6: Aktivitätsanzeige: keine CPU-Last im Leerlauf beim App-Wechsel.
  - Danach `Profiles/textedit.json` löschen.
- **Akzeptanzkriterien:**
  - [ ] Mac komplett grün, Release ohne Warnungen
  - [ ] M1–M6 vom Nutzer bestätigt
- **Commit:** `Wire app profiles into the app delegate (#11, #12)`

---

### Task 13: Dokumentation

- **Zweck & Ziel:** README, Feature-Liste und CLAUDE.md auf den neuen Stand bringen.
- **Betroffene Dateien:**
  - `README.md` (Englisch, wie bisher): 
    - Features: „App-specific profiles defined as JSON files …“ von „Planned“ nach „Available now“ verschieben, Zusatz „(format and loader; first real profile follows with VS Code)“.
    - Projektstruktur: `├── Profiles/         # App profiles as JSON files, shipped in the app bundle` ergänzen; Satz „App profiles as JSON files are planned but not added yet.“ entfernen.
    - Neuer Abschnitt `## App profiles` nach „Gesture recognition“: Ablage (`Profiles/`, ein File pro App), Überlagerungsregel, Beispiel `valid_full.json`, Regeln (Richtungsnamen, Aktionsnamen, Kürzel nur mit command/control, erlaubte Tasten), Fehlerverhalten (Eintrag oder Datei wird übersprungen und in Console unter Kategorie `profile` gemeldet), Bundle-ID ohne Groß/Klein, erste Datei in Namensreihenfolge gewinnt.
  - `gesto_features.md` (Deutsch): unter „Offene Entscheidungen“ bzw. passender Stelle einen Punkt „**App-Profile (entschieden, Issues #11, #12):** Profil überlagert globale Gesten; Einträge mit Aktionsnamen oder eigenem Kürzel (mit ⌘ oder ⌃); Profile im App-Bundle.“
  - `CLAUDE.md` (Deutsch, Repo-Struktur): `Profiles/` aus „Geplant, aber noch nicht angelegt“ in den Strukturblock übernehmen: `Profiles/      App-Profile als JSON (im App-Bundle)`. Die Zeile „Geplant …“ auf `Tests/` reduzieren bzw. entfernen, falls sie danach leer wäre (Tests liegen in `GestoCore/Tests/`). **Diese Änderung ist mit der Freigabe dieses Plans genehmigt; ohne Freigabe weglassen.**
- **Verifikation:** Markdown lesen; keine Codeänderung, Core-Tests nicht nötig.
- **Commit:** `Document app profiles (#11, #12)`

---

### Task 14: Abschlussprüfung

- Core: `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test` → alles grün, Anzahl Tests notieren.
- Mac: kompletter Testbefehl → `TEST SUCCEEDED`, Anzahl notieren.
- Release-Build ohne Warnungen.
- `git status` sauber bis auf `GestoMac/Signing.xcconfig`; `Profiles/` enthält nur `.gitkeep`.
- Ergebnisse und manuelle Checks M1–M6 in `tasks/todo.md` abhaken; PR gegen `main` erst auf Anweisung des Nutzers.
