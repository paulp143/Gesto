# Plan: Phase 4 – App-Menü mit 8 Slots (Issues #23, #24, #25; Parent #21)

Branch: `feat/23-25-app-menu`, angelegt von `origin/feat/21-app-menu` (enthält #22, `MenuDirectionClassifier`). PR-Ziel: `feat/21-app-menu`.
Vor dem ersten Commit: `git config user.email` muss `283554802+paulp143@users.noreply.github.com` sein. `GestoMac/Signing.xcconfig` nie committen, nie `git add -A`, Dateien einzeln adden. `Gesto.xcscheme` nie stagen (xcodegen schreibt sie um). `CLAUDE.md` nicht ändern.
Commit-Trailer: `Co-Authored-By: <aktives Modell laut System-Hinweis> <noreply@anthropic.com>`.
Code, Tests, Kommentare, JSON auf Englisch. UI-Texte Deutsch (wie `ActionPresentation.swift`). `gesto_features.md` Deutsch. `README.md` ist faktisch englisch, bleibt englisch.

## Ziel

- **#23** Acht Slots, jeder Aktion oder Untermenü, in einer JSON-Datei. Genau acht Slots, Lücken erlaubt. Ungültige Einträge werden gemeldet, nicht still übergangen.
- **#24** Menü-Panel mit Gruppen (Datei, Bearbeiten, Ansicht, System). Erscheint per Geste, Escape schließt. Untermenüs öffnen über Richtungen. Keine Animationen.
- **#25** Lautstärke, Helligkeit, Mission Control als Menüeinträge. Umsetzung je Funktion dokumentiert.

## Nutzerentscheidungen (fest, 2026-11-13)

1. **Bedienung:** ↓ öffnet das Menü am Zeiger (nach Ende des Strichs). Der nächste Rechts-Zug wählt per Richtung (8 Sektoren, `MenuDirectionClassifier`, Ursprung = Druckpunkt des Zugs) mit Live-Hervorhebung. Loslassen löst aus oder ersetzt den Panelinhalt durch das Untermenü (eine Ebene). Escape oder Klick schließt. Kein Halte-Timer.
2. **Geste:** ↓ allein, neue globale Aktion `openAppMenu`, im Tab „Gesten“ abschaltbar (#53).
3. **Konfiguration:** Standard `Menus/default.json` im App-Bundle. Optionale Datei `~/Library/Application Support/Gesto/menu.json` ersetzt sie vollständig. Fehler werden gemeldet.
4. **Systemfunktionen:** simulierte Medientasten (Lauter, Leiser, Stumm, Heller, Dunkler), Mission Control durch Öffnen der App über `NSWorkspace`.

## Architekturentscheidungen

- **A1 Reine Kern-Zustandsmaschine `MenuTracker`** (Sendable-Struct wie `StrokeTracker`, O(1), keine Allokation pro Event) in GestoCore. `MacGestureEventTap` besitzt sie neben dem `StrokeTracker`. Solange `menu.isEngaged` gilt, gehen Rechtsklick-Events zuerst ans Menü; sonst unverändert an `StrokeTracker`.
- **A2 Öffnen:** `GestureAction.openAppMenu` (Rohwert ist in `PlannedAction.swift:15` reserviert), gebunden an `Gesture(.down)`. Der Tap bekommt einen Hook `opensMenu: (Gesture) -> Bool`, den AppDelegate als `dispatcher.resolver.resolve(g).opensMenu` liefert. Dadurch greifen Schalter (#53) und Profil-Overrides (#12) ohne neuen Code. Ist er `true`, ruft der Tap `menu.open(at: upPoint)` statt `onGesture`. Der Dispatcher reicht `.builtIn(.openAppMenu)` nie an den Performer weiter (defensiv).
- **A3 Escape und Klicks über einen zweiten Event-Tap, nur solange das Menü aktiv ist.** Der Haupt-Tap behält seine Maske nur für die rechte Taste (`MacGestureEventTap.swift:174-181`). Ein dauerhaft breiter Tap (alle Tasten und Linksklicks) würde jeden Tastendruck systemweit hinter Gestos Main-Thread stellen und verletzt „Performance vor Features“. Kosten bei geschlossenem Menü: null.
- **A4 Menüdaten** folgen dem Profil-Muster: Decoder wirft nie, liefert `(Wert?, [Fehler])`, Fehler als Werte mit `Reason`. Gemeinsame JSON-Helfer werden aus `ProfileDecoder.swift` herausgezogen (reiner Refactor).
- **A5 Fehlermeldung:** wie bei Profilen nur im Log (`Logger(category: "menu")`, `privacy: .public`, nur Dateinamen, nie Pfade). Keine Einstellungs-UI in dieser Phase. Damit ist „gemeldet, nicht still übergangen“ erfüllt, ohne neue UI.
- **A6 Verhalten im Menü** (vom Architekten entschieden, kein Nutzer-Blocker):

  | Fall | Verhalten |
  |---|---|
  | Loslassen unter 20 pt | Nichts gewählt, Menü schließt, Event geschluckt (kein Kontextmenü). |
  | Loslassen auf Lücke | Menü bleibt offen, Hervorhebung weg. |
  | Links- oder Mittelklick | Schließt. Down, Drags und Up dieser Taste werden geschluckt. |
  | Escape ohne ⌘⌥⌃ | Schließt. Down, Autorepeat und Up werden geschluckt. Escape mit ⌘⌥⌃ (z. B. ⌥⌘⎋) und alle anderen Tasten gehen durch, Menü bleibt offen. |
  | Escape mitten im Zug | Schließt. Restlicher Rechts-Zug wird bis zum Up geschluckt. |
  | App-Wechsel | `dismiss()`: schließt, gedrückte Tasten werden bis zum Loslassen weiter geschluckt. |
  | Tap deaktiviert / `stop()` | `cancel()`: alles verwerfen, spätere Events gehen durch (wie #9). |
  | Gesten-Schalter | Menüeinträge ignorieren die Schalter einzelner Gesten; nur `openAppMenu` zählt. |
  | Titel | Bei benannter Aktion optional (sonst deutscher Name), bei Kürzel und Untermenü Pflicht. |
  | `openAppMenu` im Menü | Abgelehnt (`actionNotAllowed`). |
  | Neu laden | `menu.json` wird einmal beim Start gelesen. README: nach Änderung Gesto neu starten. |
  | `PlannedAction` | Nur `openAppMenu` entfernen; die übrigen bleiben geplante globale Gesten. |

- **A7 Medientasten** (geprüft gegen `MacOSX27.2.sdk`, `import IOKit.hidsystem`, alle `Int32`): `NX_KEYTYPE_SOUND_UP 0`, `NX_KEYTYPE_SOUND_DOWN 1`, `NX_KEYTYPE_BRIGHTNESS_UP 2`, `NX_KEYTYPE_BRIGHTNESS_DOWN 3`, `NX_KEYTYPE_MUTE 7`, `NX_KEYDOWN 10`, `NX_KEYUP 11`, `NX_SUBTYPE_AUX_CONTROL_BUTTONS 8`, `NX_SYSDEFINED 14`. Event:
  ```swift
  NSEvent.otherEvent(with: .systemDefined, location: .zero,
      modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
      timestamp: 0, windowNumber: 0, context: nil,
      subtype: Int16(NX_SUBTYPE_AUX_CONTROL_BUTTONS),
      data1: Int((keyType << 16) | (state << 8)), data2: -1)?.cgEvent
  ```
  `state` = `NX_KEYDOWN` bzw. `NX_KEYUP`. Beide Events mit `CGEventBridge.syntheticEventMarker` markieren, Down dann Up an `.cghidEventTap` posten. Mission Control: `NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.exposelauncher")`, Rückfall `/System/Applications/Mission Control.app`, Start mit `openApplication(at:configuration:)`.
  Unterschiede (README): Lautstärke wirkt auf das Standard-Ausgabegerät mit System-HUD; Geräte ohne Software-Lautstärke zeigen „nicht verfügbar“. Helligkeit wirkt nur auf eingebaute und Apple-Displays, nicht auf DDC-Monitore. Ein Schritt = 1/16.
- **Verworfen:** dauerhaft breite Tap-Maske; `NSEvent.addGlobalMonitorForEvents` (kann nicht schlucken); Panel key machen oder Gesto aktivieren (stiehlt Fokus); `openAppMenu` über den Performer (zirkuläre Abhängigkeit); festes 8er-Array mit `null` (fehleranfällig von Hand); CoreAudio und private DisplayServices (kein HUD bzw. private API).

## Standardbelegung `Menus/default.json` (zur Bestätigung durch den Nutzer)

Hauptrichtungen sind Untermenüs, Diagonalen bleiben frei (schwerer zu treffen, zeigt „Lücken erlaubt“). Keine Lösch- oder Beenden-Einträge, kein `closeWindow`.

```json
{
  "formatVersion": 1,
  "slots": [
    { "direction": "up", "title": "File", "submenu": [
      { "direction": "up", "title": "New Window", "shortcut": { "key": "n", "modifiers": ["command"] } },
      { "direction": "down", "title": "Save", "shortcut": { "key": "s", "modifiers": ["command"] } }
    ] },
    { "direction": "right", "title": "Edit", "submenu": [
      { "direction": "up", "title": "Copy", "shortcut": { "key": "c", "modifiers": ["command"] } },
      { "direction": "down", "title": "Paste", "shortcut": { "key": "v", "modifiers": ["command"] } },
      { "direction": "left", "title": "Cut", "shortcut": { "key": "x", "modifiers": ["command"] } },
      { "direction": "right", "title": "Select All", "shortcut": { "key": "a", "modifiers": ["command"] } },
      { "direction": "upLeft", "title": "Undo", "action": "undo" },
      { "direction": "upRight", "title": "Redo", "action": "redo" },
      { "direction": "downRight", "title": "Find", "shortcut": { "key": "f", "modifiers": ["command"] } }
    ] },
    { "direction": "down", "title": "View", "submenu": [
      { "direction": "up", "title": "Toggle Full Screen", "shortcut": { "key": "f", "modifiers": ["control", "command"] } }
    ] },
    { "direction": "left", "title": "System", "submenu": [
      { "direction": "up", "title": "Volume Up", "action": "volumeUp" },
      { "direction": "down", "title": "Volume Down", "action": "volumeDown" },
      { "direction": "left", "title": "Mute", "action": "toggleMute" },
      { "direction": "upRight", "title": "Brighter", "action": "brightnessUp" },
      { "direction": "downRight", "title": "Darker", "action": "brightnessDown" },
      { "direction": "right", "title": "Mission Control", "action": "missionControl" }
    ] }
  ]
}
```

## menu.json-Schema (formatVersion 1)

- Oberste Ebene: Objekt mit `formatVersion` (Zahl 1) und `slots` (Array). Weitere Schlüssel werden ignoriert.
- Jeder Eintrag: `direction` ∈ `up, upRight, right, downRight, down, downLeft, left, upLeft` und **genau eins** von:
  - `"action": "<name>"`, `title` optional. Namen: `back, forward, undo, redo, closeWindow, openSettings` und `volumeUp, volumeDown, toggleMute, brightnessUp, brightnessDown, missionControl`. `openAppMenu` ist verboten.
  - `"shortcut": {"key": …, "modifiers": […]}`, `title` Pflicht. Regeln wie Profile (⌘ oder ⌃ Pflicht, `KeyCombination.swift:29-43`).
  - `"submenu": [Einträge]`, `title` Pflicht, nur auf oberster Ebene.
- Fehlende Richtungen sind Lücken. Doppelte Richtung: gemeldet, der erste gewinnt. Mehr als acht Einträge erzeugen zwangsläufig Duplikate und werden so gemeldet.

## Befehle

- **CORE:** `cd /Users/paul/projects/Gesto/GestoCore && swift build 2>&1 | grep -c "warning:"; swift test 2>&1 | grep -E "Test run with|Executed .* tests|error:|✘" | tail -5`
- **GEN:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate` (nur nach Änderung an `project.yml` oder neuen Dateien)
- **MACTEST:** `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test 2>&1 | grep -E "error:|warning:|Test run with|\*\* TEST" | tail -10`
- **MACBUILD:** `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "error:|warning:|\*\* BUILD" | tail -5` (die Meldung „appintentsmetadataprocessor … Metadata extraction skipped“ ist keine Projektwarnung)

Tests: Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`, `@testable import GestoCore` bzw. `@testable import Gesto` wie in bestehenden GestoMacTests); XCTest nur für Zeitbudgets. Vor dem Schreiben eines Mac-Tests das `@testable import` einer bestehenden Datei in `GestoMac/Tests/GestoMacTests/` übernehmen.

---

### Task 1: Globale Aktion `openAppMenu` auf ↓ (atomar über Core und Mac, ein Commit)

- **Zweck & Ziel:** ↓ wird an `openAppMenu` gebunden, ist im Tab „Gesten“ sichtbar und abschaltbar, wird aber nie als Tastenkürzel ausgeführt.
- **Betroffene Dateien:**
  - Core: `GestoCore/Sources/GestoCore/GestureAction.swift`, `ActionMap.swift`, `ActionResolver.swift`, `GestureActionDispatcher.swift`, `GestoCore/Scripts/generate_fixtures.swift`, `GestoCore/Tests/GestoCoreTests/Fixtures/down.json`, `Fixtures/diagonal_ambiguous_vertical.json`
  - Core-Tests: `ActionMapTests.swift`, `ActionResolverTests.swift`, `GestureActionDispatcherTests.swift`, `ProfileSwitcherTests.swift`, `ProfileLoadErrorTests.swift`
  - Mac: `GestoMac/Sources/GestoMac/ActionShortcut.swift`, `ActionPresentation.swift`, `PlannedAction.swift`
  - Mac-Tests: `ActionShortcutTests.swift`, `ActionPresentationTests.swift`, `GestureOverviewTests.swift`, `FinderProfileTests.swift`, `VSCodeProfileTests.swift`
- **Hinweis zum Umfang:** Mehr als drei Dateien, weil der neue Case exhaustive Switches im Mac-Target bricht. Vorbild: Commit `0841c17` „Add global Forward gesture“. Der Mac-Build ist nur innerhalb dieses Tasks kurz rot.
- **Exakte Schnittstellen:**
  ```swift
  // GestureAction.swift – als letzter Case anhängen:
  /// Opens the app menu at the pointer (issue #21). Handled by the input source, never by a performer.
  case openAppMenu

  // ActionMap.swift globalDefaults – Zeile ergänzen:
  Gesture(.down): .openAppMenu,

  // ActionResolver.swift – in ActionResolution:
  /// `true` only for an enabled `openAppMenu`; the input source then opens the menu instead of dispatching.
  public var opensMenu: Bool { self == .enabled(.builtIn(.openAppMenu)) }

  // ActionShortcut.swift – im switch:
  case .openAppMenu: nil // Opens Gesto's menu; no keyboard shortcut.

  // ActionPresentation.swift – im switch:
  case .openAppMenu: "App-Menü öffnen"
  ```
- **Implementierungslogik:**
  1. Core-Tests zuerst anpassen (RED): `ActionMapTests`: ↓ → `.openAppMenu`; Tests, die ein ungebundenes ↓ voraussetzen (`:23`, `:54`), nehmen `Gesture(.up)`; Rohwertliste (`:46`) mit `openAppMenu` am Ende. `ActionResolverTests:28` → `Gesture(.up)`. `GestureActionDispatcherTests:35` → `Gesture(.up)`. `ProfileSwitcherTests:56,85-91`: globales und fremdes-Profil-↓ ergeben `.enabled(.builtIn(.openAppMenu))`. `ProfileLoadErrorTests:22`: Liste bekannter Aktionen um `openAppMenu` ergänzen.
  2. Neue Core-Tests: `opensMenu` ist `true` nur für `.enabled(.builtIn(.openAppMenu))`, `false` für `.disabled(.openAppMenu)`, `.unbound` und `.enabled(.builtIn(.undo))`. Dispatcher: ↓ ergibt `.enabled(.builtIn(.openAppMenu))`, der Fake-Performer bleibt leer.
  3. Implementieren: Enum-Case, Binding, `opensMenu`, im Dispatcher `guard action != .builtIn(.openAppMenu)` vor dem Performer-Aufruf mit Doc-Zeile „The input source opens the menu itself; the performer has no access to it.“
  4. `generate_fixtures.swift`: bei `down` und `diagonal_ambiguous_vertical` `expectedAction: "openAppMenu"`. Dann `cd GestoCore && swift Scripts/generate_fixtures.swift Tests/GestoCoreTests/Fixtures`. `git diff --stat` darf nur diese zwei JSON-Dateien zeigen, je eine eingefügte Zeile. Weicht das ab: Regenerieren verwerfen und die eine Zeile von Hand einfügen.
  5. CORE grün.
  6. Mac: beide Switches ergänzen, `PlannedAction.catalog` Zeile `openAppMenu` entfernen (Doc-Kommentar bleibt).
  7. Mac-Tests: `ActionShortcutTests.swift:40-56`: `.openAppMenu` aus `everyActionHasAShortcut` und `everyGlobalDefaultBindingHasAShortcut` ausnehmen, `noShortcutUsesOptionControlOrFn` überspringt `nil`; neuer Test „openAppMenu has no shortcut“. `ActionPresentationTests`: Zeile „App-Menü öffnen“. `GestureOverviewTests.swift:19-20`: Titel und Symbole um „App-Menü öffnen“ und „↓“ ergänzen. `FinderProfileTests.swift:65`: 9 → 10 plus Assertion für ↓. `VSCodeProfileTests.swift:60`: 11 → 12 plus Assertion für ↓. `PlannedActionTests` unverändert grün.
  8. MACTEST, dann MACBUILD.
- **Randfälle:** Profile, die ↓ überschreiben, öffnen das Menü nicht (Overlay-Regel bleibt). Gespeicherte Einstellungen: neue Aktion ist standardmäßig an (`GestoSettings.swift:19-23`).
- **Verifikation:** CORE, MACTEST, MACBUILD.
- **Commit:** `Add global openAppMenu gesture on down`
- **Akzeptanzkriterien:**
  - [ ] ↓ → `openAppMenu`, Dispatcher führt es nie aus
  - [ ] Fixture-Diff genau zwei Zeilen
  - [ ] Core und Mac grün, keine Warnungen

### Task 2: Gemeinsame JSON-Helfer aus `ProfileDecoder` herauslösen (reiner Refactor)

- **Zweck & Ziel:** Menü- und Profil-Decoder teilen JSON-Typ und Kürzel-Validierung.
- **Betroffene Dateien:** Erstellen `GestoCore/Sources/GestoCore/JSONValue.swift`; Ändern `GestoCore/Sources/GestoCore/ProfileDecoder.swift`.
- **Schnittstellen (internal):**
  ```swift
  enum JSONValue: Decodable { /* unverändert aus ProfileDecoder.swift:213-237 */ }
  enum Checked<Value> { case value(Value); case failure(ProfileLoadError.Reason) } // aus :75-78
  enum ShortcutFieldDecoder {
      /// Validates a "shortcut" value in schema order; failure reasons are exactly those ProfileDecoder reports today.
      static func decode(_ value: JSONValue?) -> Checked<KeyCombination>
  }
  ```
- **Logik:** Typen 1:1 verschieben (von `private` auf internal). Die Prüfungen aus `ProfileDecoder.swift:178-201` in derselben Reihenfolge in `ShortcutFieldDecoder.decode` bündeln. `customAction` und `shortcutFieldError` rufen nur noch diese Funktion.
- **Tests:** keine neuen. `ProfileDecoderTests`, `ProfileLoadErrorTests`, `ProfileCatalogTests` bleiben **ohne Änderung** grün, inklusive der Reihenfolge der Gründe in `invalid_entries.json`.
- **Verifikation:** CORE. `git diff --stat main -- GestoCore/Tests` zeigt keine Testdatei.
- **Commit:** `Extract shared JSON helpers from ProfileDecoder`
- **Akzeptanzkriterien:**
  - [ ] Keine Verhaltensänderung, alle bestehenden Tests unverändert grün

### Task 3: Menü-Datentypen

- **Zweck & Ziel:** Typen für Systemfunktionen, Menüaktionen und das 8-Slot-Layout.
- **Betroffene Dateien:** Erstellen `GestoCore/Sources/GestoCore/SystemFunction.swift`, `MenuAction.swift`, `MenuLayout.swift`; Test `GestoCore/Tests/GestoCoreTests/MenuLayoutTests.swift`.
- **Schnittstellen:**
  ```swift
  /// System functions offered as menu entries, not as gestures (issue #25). Raw values are JSON names.
  public enum SystemFunction: String, Sendable, CaseIterable, Hashable {
      case volumeUp, volumeDown, toggleMute, brightnessUp, brightnessDown, missionControl
  }

  /// What a menu entry triggers.
  public enum MenuAction: Hashable, Sendable, CustomStringConvertible {
      /// Built-in action (never `.openAppMenu`) or a custom shortcut.
      case bound(BoundAction)
      case system(SystemFunction)
      /// "undo", "custom(Copy)", "system(volumeUp)"
      public var description: String
  }

  /// One selectable menu entry.
  public struct MenuEntry: Hashable, Sendable {
      public let action: MenuAction
      /// Trimmed, non-empty title from the file; `nil` for a named action without title.
      public let title: String?
      public init(action: MenuAction, title: String?)
  }

  /// Platform seam: performs a selected menu action. Must return quickly.
  @MainActor
  public protocol MenuActionPerformer: AnyObject {
      func perform(_ action: MenuAction)
  }

  /// Exactly eight slots indexed by `MenuDirection.slotIndex`; `nil` is a gap.
  public struct MenuSlots<Element: Sendable & Equatable>: Sendable, Equatable {
      public static var empty: MenuSlots<Element> { get }
      public init(_ elements: [MenuDirection: Element])
      public subscript(direction: MenuDirection) -> Element? { get } // O(1) array read
      public var isEmpty: Bool { get }
      public var occupiedCount: Int { get }
      private let storage: [Element?] // always count 8
  }

  public struct MenuSubmenu: Sendable, Equatable {
      public let title: String
      /// Never empty (the decoder rejects empty submenus).
      public let entries: MenuSlots<MenuEntry>
      public init(title: String, entries: MenuSlots<MenuEntry>)
  }

  public enum MenuSlot: Sendable, Equatable {
      case entry(MenuEntry)
      case submenu(MenuSubmenu)
  }

  public struct MenuLayout: Sendable, Equatable {
      public static let empty: MenuLayout
      public let root: MenuSlots<MenuSlot>
      public init(root: MenuSlots<MenuSlot>)
      public var isEmpty: Bool { get }
  }

  /// What the panel shows.
  public enum MenuScreen: Sendable, Equatable {
      case root(MenuSlots<MenuSlot>)
      case submenu(MenuSubmenu)
  }
  ```
  `MenuAction.description`: `.bound(.builtIn(a))` → `a.rawValue`; `.bound(.custom(c))` → `"custom(\(c.title))"`; `.system(f)` → `"system(\(f.rawValue))"`. Vor dem Schreiben `BoundAction.swift` und `CustomAction` lesen und deren exakte Case- und Feldnamen verwenden.
- **Tests:** `MenuSlots` hat immer 8 Positionen; Subscript liefert Werte je Richtung und `nil` für Lücken; `occupiedCount`, `isEmpty`; `MenuLayout.empty.isEmpty`; `SystemFunction`-Rohwerte festgenagelt (`["volumeUp","volumeDown","toggleMute","brightnessUp","brightnessDown","missionControl"]`); `MenuAction.description` für alle drei Formen.
- **Verifikation:** CORE.
- **Commit:** `Add menu layout types and system functions`

### Task 4: `MenuLoadError`

- **Betroffene Dateien:** Erstellen `GestoCore/Sources/GestoCore/MenuLoadError.swift`; Test `GestoCore/Tests/GestoCoreTests/MenuLoadErrorTests.swift`.
- **Schnittstelle:**
  ```swift
  public struct MenuLoadError: Error, Sendable, Equatable, CustomStringConvertible {
      public enum Reason: Sendable, Equatable, CustomStringConvertible {
          // File level: the file is rejected (user file → fall back to the bundled default).
          case unreadableFile
          case invalidJSON
          case unsupportedFormatVersion
          case missingSlots                   // "slots" missing or not an array
          case noValidSlots                   // every entry was rejected
          // Entry level: only this entry becomes a gap.
          case invalidEntry
          case missingField(String)
          case wrongType(field: String, expected: String)
          case unknownDirection(String)       // lists MenuDirection raw values
          case duplicateDirection(MenuDirection, firstEntryIndex: Int)
          case missingAction                  // needs exactly one of action, shortcut, submenu
          case conflictingAction              // more than one of them
          case unknownAction(String)          // lists GestureAction (minus openAppMenu) + SystemFunction names
          case actionNotAllowed(String)       // "openAppMenu"
          case missingTitle                   // shortcut or submenu without non-empty title
          case invalidShortcut(ProfileLoadError.Reason) // delegates description
          case nestedSubmenu
          case emptySubmenu
          public var description: String
      }
      public let source: String           // "menu.json" or "default.json"
      /// `nil` for file-level errors; `[2]` = slots[2]; `[0, 3]` = slots[0].submenu[3].
      public let entryPath: [Int]?
      public let reason: Reason
      public init(source: String, entryPath: [Int]? = nil, reason: Reason)
      public var isFatal: Bool { entryPath == nil }
      /// "<source>: <reason>" or "<source>: slots[0].submenu[3]: <reason>"
      public var description: String
  }
  ```
  Texte auf Englisch, Stil wie `ProfileLoadError.swift:53-104` (z. B. `unknownDirection`: `unknown direction "x" (known: up, upRight, …)`).
- **Tests** (parametrisiert wie `ProfileLoadErrorTests`): Beschreibung jedes Grundes; Pfadformat `[2]` → `slots[2]`, `[0,3]` → `slots[0].submenu[3]`; `isFatal`; `unknownAction` listet Built-ins ohne `openAppMenu` plus Systemnamen; `invalidShortcut` übernimmt den Text des Profilgrundes.
- **Verifikation:** CORE.
- **Commit:** `Add MenuLoadError`

### Task 5: `MenuDecoder` mit Fixtures (#23)

- **Betroffene Dateien:** Erstellen `GestoCore/Sources/GestoCore/MenuDecoder.swift`, `GestoCore/Tests/GestoCoreTests/MenuDecoderTests.swift`, Ordner `GestoCore/Tests/GestoCoreTests/MenuFixtures/` mit `valid_full.json`, `valid_gaps.json`, `invalid_entries.json`, `invalid_json.json`, `invalid_format_version.json`, `invalid_missing_slots.json`, `invalid_all_entries.json`, `too_many_slots.json`, `nested_submenu.json`; Ändern `GestoCore/Package.swift` (`resources: [.copy("Fixtures"), .copy("ProfileFixtures"), .copy("MenuFixtures")]`).
- **Schnittstelle:**
  ```swift
  public struct MenuDecodingResult: Sendable, Equatable {
      /// `nil` iff a file-level error occurred.
      public let layout: MenuLayout?
      /// In entry order; a submenu's inner errors directly follow its position, then the submenu's own error.
      public let errors: [MenuLoadError]
  }

  /// Decodes menu JSON (format version 1). No file access; never throws (issue #23).
  public enum MenuDecoder {
      public static let formatVersion = 1
      public static func decode(_ data: Data, source: String) -> MenuDecodingResult
  }
  ```
- **Logik:**
  1. JSON → `JSONValue`, sonst `invalidJSON`. Kein Objekt → `invalidJSON`. `formatVersion` fehlt, kein Integer 1 (auch `true`) → `unsupportedFormatVersion`. `slots` fehlt oder kein Array → `missingSlots`.
  2. Pro Eintrag (Index i), in dieser Reihenfolge: Objekt (`invalidEntry`); `direction` (`missingField("direction")` / `wrongType(field: "direction", expected: "a string")` / `unknownDirection`); Anzahl von `action`, `shortcut`, `submenu` (`missingAction` / `conflictingAction`); `title` falls vorhanden: String, getrimmt nicht leer (sonst `wrongType(field: "title", expected: "a string")` bzw. `missingTitle`); dann der Zweig:
     - **action:** String sonst `wrongType`; `"openAppMenu"` → `actionNotAllowed`; sonst `GestureAction(rawValue:)`, dann `SystemFunction(rawValue:)`, sonst `unknownAction`.
     - **shortcut:** Titel Pflicht (`missingTitle`), dann `ShortcutFieldDecoder.decode` (Fehler → `invalidShortcut(reason)`). Ergebnis `.bound(.custom(CustomAction(title:keys:)))` mit `entry.title = title`.
     - **submenu:** in einem Untermenü → `nestedSubmenu`; Titel Pflicht; kein Array → `wrongType(field: "submenu", expected: "an array of entries")`. Innere Einträge mit Pfad `[i, j]` dekodieren, Fehler sammeln. Null gültige innere Einträge → `emptySubmenu`, Slot wird Lücke.
  3. Doppelte Richtung zuletzt gegen bereits akzeptierte Einträge prüfen → `duplicateDirection(dir, firstEntryIndex:)`, der erste gewinnt.
  4. Kein gültiger Root-Eintrag → `noValidSlots`, `layout = nil`.
- **Fixtures (Inhalt):** `valid_full.json` = Standardbelegung oben. `valid_gaps.json` = 3 Root-Einträge (up action undo, right shortcut ⌘C „Copy“, left system volumeUp). `invalid_entries.json` = je ein gültiger und ein ungültiger Eintrag pro Entry-Grund. `too_many_slots.json` = 9 Einträge, der 9. dupliziert `up`. `nested_submenu.json` = Untermenü mit innerem Untermenü an Index 1. Die übrigen gemäß Name.
- **Tests:** `valid_full` ergibt exakt das Layout; Lücken: 3 Einträge, 5 `nil`, keine Fehler; `too_many_slots`: 9. Eintrag → `duplicateDirection(.up, firstEntryIndex: 0)`, die ersten 8 bleiben; unbekannte, fehlende, falsch typisierte Richtung; unbekannte Aktion; `openAppMenu` → `actionNotAllowed`; `action`+`shortcut` und `action`+`submenu` → `conflictingAction`; keins → `missingAction`; Kürzel ohne bzw. mit leerem Titel → `missingTitle`; Titel kein String → `wrongType`; falsche Taste → `invalidShortcut(.unsupportedKey)`; ohne ⌘/⌃ → `invalidShortcut(.missingCommandModifier)` (exakte Case-Namen aus `ProfileLoadError.Reason` übernehmen); benannte Aktion behält Titel, ohne Titel `title == nil`; jede `SystemFunction` und jedes Built-in außer `openAppMenu` dekodiert (parametrisiert); `nested_submenu` → `nestedSubmenu` bei Pfad `[0, 1]`; `"submenu": []` → `emptySubmenu`; Untermenü nur mit ungültigen Einträgen → innere Fehler plus `emptySubmenu`, Slot ist Lücke; Untermenü kein Array → `wrongType`; Untermenü ohne Titel → `missingTitle`; Dateiebene: ungültiges JSON, kein Objekt, `formatVersion` 2 / fehlt / `true`, `slots` fehlt / kein Array, alle Einträge ungültig → `noValidSlots`; jeweils `layout == nil`; unbekannte Schlüssel oben werden ignoriert.
- **Verifikation:** CORE.
- **Commit:** `Add MenuDecoder for eight-slot menu files (#23)`

### Task 6: `MenuLoader` (Nutzerdatei ersetzt Standard)

- **Betroffene Dateien:** Erstellen `GestoCore/Sources/GestoCore/MenuLoader.swift`, `GestoCore/Tests/GestoCoreTests/MenuLoaderTests.swift`.
- **Schnittstelle:**
  ```swift
  public enum MenuLayoutSource: Sendable, Equatable { case user, bundled, none }

  public struct MenuLoadResult: Sendable, Equatable {
      public let layout: MenuLayout
      public let source: MenuLayoutSource
      /// User-file errors first, then bundled-file errors (only if the bundled file was decoded).
      public let errors: [MenuLoadError]
  }

  public enum MenuLoader {
      /// `user == nil`: no user file (no error). `data == nil`: `.unreadableFile`.
      /// A user file without a file-level error replaces the default entirely, even with entry errors.
      /// Otherwise the bundled default is decoded; if it fails too, the layout is `.empty` and source `.none`.
      public static func load(bundled: ProfileFile, user: ProfileFile?) -> MenuLoadResult
  }
  ```
- **Tests:** keine Nutzerdatei → `.bundled`, keine Fehler; gültige Nutzerdatei → `.user`, Standard wird nicht dekodiert (ungültigen Standard übergeben als Beweis); Nutzerdatei mit Eintragsfehlern → `.user`, Lücken, Fehler; Nutzerdatei ungültiges JSON → `.bundled`, Fehlerquelle `"menu.json"`; Nutzerdatei `data == nil` → `unreadableFile` und Rückfall; Nutzerdatei `noValidSlots` → Rückfall; Standard ungültig ohne Nutzerdatei → `.empty`/`.none`; beide ungültig → `.none`, Fehler in Reihenfolge Nutzer, dann Standard.
- **Verifikation:** CORE.
- **Commit:** `Add MenuLoader with user file fallback`

### Task 7: `MenuTracker`-Zustandsmaschine (#24, Kern)

- **Betroffene Dateien:** Erstellen `GestoCore/Sources/GestoCore/MenuFeedback.swift`, `MenuTracker.swift`, Test `GestoCore/Tests/GestoCoreTests/MenuTrackerTests.swift`.
- **Schnittstellen:**
  ```swift
  public enum MenuEventDisposition: Sendable, Equatable {
      /// The menu does not care; the caller hands the event to `StrokeTracker`.
      case notHandled
      /// Forward the event unchanged.
      case passThrough
      /// Drop the event.
      case suppress
  }

  public enum MenuFeedback: Sendable, Equatable {
      case none
      /// Open or switch to a submenu; the panel is centered on `anchor`.
      case show(MenuScreen, anchor: GesturePoint)
      /// Highlight changed (`nil` = none).
      case highlight(MenuDirection?)
      case hide
  }

  public struct MenuOutcome: Sendable, Equatable {
      public let disposition: MenuEventDisposition
      public let feedback: MenuFeedback
      /// Set only on the release that selected an entry; the menu is already closed.
      public let selection: MenuAction?
      public static let notHandled: MenuOutcome
      public init(disposition: MenuEventDisposition, feedback: MenuFeedback = .none, selection: MenuAction? = nil)
  }

  /// Platform-independent app-menu state machine (issues #21, #24). O(1), no allocation per event.
  public struct MenuTracker: Sendable {
      public let layout: MenuLayout
      public let classifier: MenuDirectionClassifier
      public init(layout: MenuLayout, classifier: MenuDirectionClassifier = MenuDirectionClassifier())
      public var isOpen: Bool { get }
      /// Open, or a swallowed button press / cancel key has not been released yet.
      public var isEngaged: Bool { get }
      public var highlightedDirection: MenuDirection? { get }
      public var currentScreen: MenuScreen? { get }
      /// Opens the root page at `anchor`. `.none` and stays closed if the layout is empty or `anchor` is non-finite.
      public mutating func open(at anchor: GesturePoint) -> MenuFeedback
      /// Any button.
      public mutating func handle(_ event: PointerEvent) -> MenuOutcome
      /// Platform cancel key (macOS: Escape without ⌘⌥⌃).
      public mutating func handleCancelKey(isDown: Bool) -> MenuOutcome
      /// Closes (app switch) but keeps swallowing held buttons and keys until released. `.hide` if it was open.
      public mutating func dismiss() -> MenuFeedback
      /// Drops everything (hook disabled or stopped). `.hide` if it was open. Later events are `.notHandled`.
      public mutating func cancel() -> MenuFeedback
  }
  ```
  Private Zustand: `screen: ScreenID?` (`private enum ScreenID { case root; case submenu(MenuDirection) }`), `anchor: GesturePoint`, `dragOrigin: GesturePoint?`, `highlighted: MenuDirection?`, `heldButtons: UInt8` (ein Bit je `PointerButton`; exakte Cases aus `PointerEvent.swift` lesen), `isCancelKeyHeld: Bool`. `isEngaged = screen != nil || heldButtons != 0 || isCancelKeyHeld`.
- **Zustandstabelle `handle(_:)`:**
  1. Nicht engagiert → `.notHandled`.
  2. Sekundär-Down bei offenem Menü: `dragOrigin = point`, `highlighted = nil`, Bit setzen → `.suppress` (Feedback `.highlight(nil)` nur, wenn vorher eine Hervorhebung bestand). Down mit nicht endlichem Punkt → `.suppress`, kein Ursprung.
  3. Sekundär-Drag bei offenem Menü mit Ursprung: `classifier.classify(from:to:previous: highlighted)`; ändert sich das Ergebnis → `.highlight(neu)`, sonst `.none`; immer `.suppress`. Nicht endlicher Punkt → `.suppress`, keine Änderung.
  4. Sekundär-Up bei offenem Menü: Bit löschen, letzte Klassifikation mit `previous: highlighted`:
     - `nil` → schließen, `.hide`, keine Auswahl, `.suppress`.
     - Lücke → offen bleiben, `.highlight(nil)`, `.suppress`.
     - Eintrag → schließen, `.hide`, `selection = entry.action`, `.suppress`.
     - Untermenü (nur auf Root) → `screen = .submenu(dir)`, `.show(.submenu(s), anchor: anchor)`, `.suppress`.
  5. Primär- oder Andere-Down bei offenem Menü → schließen, `.hide`, Bit setzen, `.suppress`. Ihre Drags/Ups bei gesetztem Bit → `.suppress`, Up löscht Bit.
  6. Primär-/Andere-Up ohne eigenes Down bei offenem Menü → `.passThrough`.
  7. Geschlossen, aber Bit der Taste gesetzt (z. B. nach Escape mitten im Zug) → Drags `.suppress`, Up `.suppress` und Bit löschen.
  8. Geschlossen, Bit der Taste nicht gesetzt → `.notHandled`.
  9. Zweites Sekundär-Down mitten im Zug (verlorenes Up) → neu beginnen, Hervorhebung löschen.
- **`handleCancelKey`:** Down bei offenem Menü → schließen, `.hide`, `isCancelKeyHeld = true`, `.suppress`. Down bei gehaltener Taste (Autorepeat) → `.suppress`. Up bei gehaltener Taste → `.suppress`, freigeben. Sonst → `.notHandled`. Escape mitten im Zug: schließen; der Sekundär-Bit bleibt gesetzt, Rest des Zugs wird nach Regel 7 geschluckt.
- **Tests:** Öffnen bei leerem Layout → `.none`, nicht offen; nicht endlicher Anker → `.none`; Öffnen → `.show(.root, anchor)`, offen und engagiert; Drag unter 20 pt → kein Feedback, über 20 pt nach oben → `.highlight(.up)`, gleiche Richtung → `.none`, Wechsel → `.highlight(.upRight)`, zurück in den Radius → `.highlight(nil)`; Ursprung ist Druckpunkt, nicht Anker (Anker weit weg); Hysterese im 5°-Band hält beim Loslassen; Loslassen auf Eintrag → Auswahl, `.hide`, nicht engagiert; auf Untermenü → `.show(.submenu)`, offen, zweiter Zug wählt darin; Lücke im Untermenü → offen, `.highlight(nil)`; unter Minimum → `.hide`, keine Auswahl; zweites Down mitten im Zug; nicht endlicher Drag; Escape Down/Autorepeat/Up; Escape nicht engagiert → `.notHandled`; Escape mitten im Zug → `.hide`, Rest geschluckt ohne Feedback, danach nicht engagiert; Primär-Down → `.hide`, Drag/Up geschluckt, nicht engagiert; gleiches für `.other`; Primär-Up ohne Down → `.passThrough`; geschlossen → `.notHandled`; `cancel()` mitten im Zug → `.hide`, folgendes Up `.notHandled`; `dismiss()` mitten im Zug → `.hide`, folgendes Up `.suppress`.
- **Verifikation:** CORE.
- **Commit:** `Add MenuTracker state machine (#24)`

### Task 8: Performance-Budget `MenuTracker`

- **Betroffene Dateien:** Erstellen `GestoCore/Tests/GestoCoreTests/MenuTrackerPerformanceTests.swift` (XCTest, Muster `MenuDirectionPerformanceTests.swift`).
- **Logik:** Menü öffnen, Sekundär-Down, 200 Drag-Punkte auf Kreisbogen, Up auf Lücke (bleibt offen) – 1.000 Durchläufe, `ContinuousClock`, `XCTAssertLessThan(elapsed / iterations, .milliseconds(1))`; zusätzlich Plausibilitätstest des Endzustands.
- **Verifikation:** CORE.
- **Commit:** `Add MenuTracker performance budget test`

### Task 9: Standardbelegung im Bundle und Dateizugriff

- **Betroffene Dateien:** Erstellen `Menus/default.json` (Inhalt oben), `GestoMac/Sources/GestoMac/MenuFileStorage.swift`, `GestoMac/Tests/GestoMacTests/MenuFileStorageTests.swift`, `GestoMac/Tests/GestoMacTests/ShippedMenuTests.swift`; Ändern `GestoMac/project.yml`.
- **project.yml:** Im Target `Gesto` unter `sources` nach dem `../Profiles`-Eintrag (`project.yml:20-22`):
  ```yaml
  - path: ../Menus
    type: folder
    buildPhase: resources
  ```
  Im Target `GestoMacTests` unter `sources` die neue Quelle `Sources/GestoMac/MenuFileStorage.swift` im selben Format wie die vorhandenen Einträge (`project.yml:53-86`) ergänzen.
- **Schnittstelle:**
  ```swift
  struct MenuFileStorage {
      static let bundledDirectoryName = "Menus"
      static let bundledFileName = "default.json"
      static let userFileName = "menu.json"
      let bundledFileURL: URL?
      let userFileURL: URL?
      /// bundle Menus/default.json; ~/Library/Application Support/Gesto/menu.json
      init(bundle: Bundle = .main, fileManager: FileManager = .default)
      init(bundledFileURL: URL?, userFileURL: URL?)
      /// Always returns a file; data nil if missing or unreadable (reported as .unreadableFile).
      func loadBundledFile() -> ProfileFile
      /// nil if the user file does not exist; data nil if it exists but cannot be read. Never creates it.
      func loadUserFile() -> ProfileFile?
  }
  ```
  Bundle-URL wie `BundleProfileStorage.swift:13-15`. Application-Support-URL über `fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("Gesto/menu.json")`. Nie Verzeichnisse oder Dateien anlegen.
- **Tests:** `ShippedMenuTests` (Repo-Kopie über `#filePath` wie `ShippedProfilesTests.swift:10-17`): lädt ohne Fehler; Root ↑/→/↓/← sind Untermenüs „File“/„Edit“/„View“/„System“; Root-Diagonalen sind Lücken; „System“ enthält jede `SystemFunction` genau einmal; kein Eintrag nutzt `closeWindow`; jedes eigene Kürzel hat ⌘ oder ⌃. `MenuFileStorageTests` (temporäres Verzeichnis): Nutzerdatei fehlt → `nil`; vorhanden → Daten; Verzeichnis namens `menu.json` → `data == nil`; Standarddatei fehlt → `ProfileFile(name: "default.json", data: nil)`.
- **Verifikation:** GEN, MACTEST.
- **Commit:** `Add bundled default menu and menu file storage`

### Task 10: Präsentation und Geometrie des Panels (rein)

- **Betroffene Dateien:** Erstellen `GestoMac/Sources/GestoMac/MenuPresentation.swift`, `MenuPanelLayout.swift`; Ändern `OverlayGeometry.swift`; Tests `MenuPresentationTests.swift`, `MenuPanelLayoutTests.swift`, Ergänzung in `OverlayGeometryTests.swift`; `project.yml` Testquellen ergänzen.
- **Schnittstellen:**
  ```swift
  enum MenuPresentation {
      static let rootTitle = "Gesto"
      static let submenuMarker = " ›"
      /// "Lauter", "Leiser", "Ton aus/an", "Heller", "Dunkler", "Mission Control"
      static func name(for function: SystemFunction) -> String
      /// entry.title ?? (bound builtIn: ActionPresentation.title(for:), custom: CustomAction.title, system: name(for:))
      static func title(for entry: MenuEntry) -> String
      static func content(for screen: MenuScreen) -> MenuPanelContent
  }
  struct MenuPanelCell: Equatable, Sendable {
      let text: String      // "\(direction.symbol) \(title)" (+ submenuMarker); empty slot → ""
      let isSubmenu: Bool
      let isEmpty: Bool
  }
  struct MenuPanelContent: Equatable, Sendable {
      let centerTitle: String   // rootTitle or submenu title
      let cells: [MenuPanelCell] // 8, slot order
  }

  enum MenuPanelLayout {
      static let cellSize = CGSize(width: 150, height: 36)
      static let spacing: CGFloat = 6
      static let padding: CGFloat = 10
      static var panelSize: CGSize { get } // 3*150 + 2*6 + 2*10 = 482 × 3*36 + 2*6 + 2*10 = 140
      /// column 0...2 left→right, row 0...2 top→bottom; (1,1) is the center (title).
      static func gridPosition(for direction: MenuDirection) -> (column: Int, row: Int)
      /// AppKit coordinates inside the panel content (origin bottom-left).
      static func cellFrame(column: Int, row: Int) -> CGRect
      static func cellFrame(for direction: MenuDirection) -> CGRect
      static var centerFrame: CGRect { get }
  }

  // OverlayGeometry.swift
  /// Frame of `size` centered on `point`, shifted to lie fully inside `visibleFrame` (if it fits), integral.
  static func menuFrame(size: CGSize, centeredAt point: CGPoint, in visibleFrame: CGRect) -> CGRect
  ```
  Raster: up (1,0), upRight (2,0), right (2,1), downRight (2,2), down (1,2), downLeft (0,2), left (0,1), upLeft (0,0).
- **Tests:** deutscher Name je `SystemFunction`; Titel-Rückfallreihenfolge; Zelltext „↑ File ›“; leere Zelle; Mitteltitel „Gesto“ und Untermenütitel; alle 8 Richtungen eindeutige Zellen, keine (1,1); up = (1,0), downLeft = (0,2); `cellFrame(.up).minY > cellFrame(.down).minY`; `panelSize == 482×140`; `menuFrame` zentriert wenn passend, an allen vier Rändern geklemmt, ganzzahlig.
- **Verifikation:** GEN, MACTEST.
- **Commit:** `Add menu panel presentation and layout`

### Task 11: Panel-Controller und AppKit-Oberfläche (#24, Optik)

- **Betroffene Dateien:** Erstellen `GestoMac/Sources/GestoMac/MenuPresenter.swift`, `MenuPanelController.swift`, `AppKitMenuPanelSurface.swift`; Tests `MenuPanelControllerTests.swift`, `AppKitMenuPanelSurfaceTests.swift`, `MenuTestDoubles.swift` (enthält `RecordingMenuPresenter`, `RecordingMenuPanelSurface`, `RecordingSystemFunctionPerformer`); `project.yml` Testquellen.
- **Schnittstellen:**
  ```swift
  @MainActor protocol MenuPresenter: AnyObject { func present(_ feedback: MenuFeedback) }

  @MainActor protocol MenuPanelSurface: AnyObject {
      func show(_ content: MenuPanelContent, at anchor: GesturePoint)
      func setHighlight(_ direction: MenuDirection?)
      func hide()
  }

  @MainActor final class MenuPanelController: MenuPresenter {
      init(surface: any MenuPanelSurface)
      func present(_ feedback: MenuFeedback)
      private(set) var isVisible: Bool
  }

  @MainActor final class AppKitMenuPanelSurface: MenuPanelSurface {
      private(set) var panel: OverlayPanel? // created on the first show only
      func show(_ content: MenuPanelContent, at anchor: GesturePoint)
      func setHighlight(_ direction: MenuDirection?)
      func hide()
  }
  ```
- **Logik Controller:** `.show` → `surface.show(MenuPresentation.content(for:), at:)` dann `setHighlight(nil)`, `isVisible = true`; `.highlight(d)` → `setHighlight(d)`; `.hide` → nur wenn sichtbar `hide()`; `.none` → nichts.
- **Logik Oberfläche:** Bildschirm über `OverlayGeometry.appKitPoint` und `indexOfScreen` wählen; Rahmen `OverlayGeometry.menuFrame(size: MenuPanelLayout.panelSize, centeredAt:, in: screen.visibleFrame)`; Panel `OverlayPanel.make` einmalig, Inhalt `NSVisualEffectView` (`.hudWindow`) mit Rundungsmaske wie `AppKitGestureFeedbackSurface.swift:129-162`, darin 9 layer-backed `NSView`-Zellen mit je einem `NSTextField`, Rahmen einmal gesetzt. `show` setzt Texte und `orderFrontRegardless()`. `setHighlight` ändert nur die Hintergrundfarbe der alten und neuen Zelle (`NSColor.controlAccentColor.withAlphaComponent(0.35)`) innerhalb `CATransaction.setDisableActions(true)`. `hide` → `orderOut(nil)`. Keine Animationen, keine Timer.
- **Tests:** Controller mit Fake-Oberfläche: `.show` → `show` dann `setHighlight(nil)`; `.highlight` wird durchgereicht; `.hide` ohne Sichtbarkeit → kein Aufruf; `.none` → kein Aufruf; Untermenü-`.show` ersetzt Inhalt. Oberfläche (Muster `OverlayPanelTests.swift:33-39`): vor dem ersten `show` kein Panel; `hide` und `setHighlight` im Leerlauf sicher; nach `show` ist das Panel ein `OverlayPanel` mit `ignoresMouseEvents`, `animationBehavior == .none` und Größe `panelSize`.
- **Verifikation:** GEN, MACTEST.
- **Commit:** `Add menu panel controller and AppKit surface (#24)`

### Task 12: Systemfunktionen und Menü-Performer (#25)

- **Betroffene Dateien:** Erstellen `GestoMac/Sources/GestoMac/MacSystemFunctionPerformer.swift`, `MacMenuActionPerformer.swift`; Tests `MacSystemFunctionPerformerTests.swift`, `MacMenuActionPerformerTests.swift`; `project.yml` Testquellen.
- **Imports:** `import AppKit`, `import IOKit.hidsystem`, `import OSLog`, `import GestoCore`.
- **Schnittstellen:**
  ```swift
  @MainActor protocol SystemFunctionPerformer: AnyObject { func perform(_ function: SystemFunction) }

  @MainActor final class MacSystemFunctionPerformer: SystemFunctionPerformer {
      /// Defers posting via Task like MacShortcutActionPerformer.swift:14-16.
      func perform(_ function: SystemFunction)
      /// NX_KEYTYPE_* for media keys; nil for .missionControl.
      nonisolated static func mediaKeyType(for function: SystemFunction) -> Int32?
      /// (keyType << 16) | ((isDown ? NX_KEYDOWN : NX_KEYUP) << 8)
      nonisolated static func mediaKeyData1(keyType: Int32, isDown: Bool) -> Int
      /// systemDefined / NX_SUBTYPE_AUX_CONTROL_BUTTONS event, marked with syntheticEventMarker; nil if creation fails.
      static func mediaKeyEvent(keyType: Int32, isDown: Bool) -> CGEvent?
      static let missionControlBundleIdentifier = "com.apple.exposelauncher"
      static let missionControlFallbackPath = "/System/Applications/Mission Control.app"
  }

  @MainActor final class MacMenuActionPerformer: MenuActionPerformer {
      init(shortcuts: any GestureActionPerformer, system: any SystemFunctionPerformer)
      /// .bound → shortcuts.perform; .system → system.perform
      func perform(_ action: MenuAction)
  }
  ```
- **Logik:** Medientaste: beide Events zuerst erzeugen (siehe A7), Marker setzen wie `CGEventBridge.swift:9,64-66`, dann Down und Up an `.cghidEventTap` posten. Erzeugung fehlgeschlagen → `Logger(subsystem:category: "menu").error`, nichts posten. Mission Control: URL über Bundle-ID, sonst Rückfallpfad, `NSWorkspace.shared.openApplication(at:configuration: .init())`, Fehler im Completion-Handler loggen.
- **Tests:** `mediaKeyType`: volumeUp 0, volumeDown 1, toggleMute 7, brightnessUp 2, brightnessDown 3, missionControl `nil`; `mediaKeyData1(0, down) == 0x0A00`, `(0, up) == 0x0B00`, `(3, down) == 0x30A00`; `mediaKeyEvent` nicht `nil`, `type.rawValue == 14`, trägt den Marker; nie posten in Tests. Routing: `.bound` → Fake-`GestureActionPerformer`, `.system` → `RecordingSystemFunctionPerformer`.
- **Verifikation:** GEN, MACTEST.
- **Commit:** `Add media key and Mission Control performer (#25)`

### Task 13: Menü im Event-Tap (Escape, Klicks, Hilfs-Tap)

- **Betroffene Dateien:** Ändern `GestoMac/Sources/GestoMac/CGEventBridge.swift`, `MacGestureEventTap.swift`; Tests `CGEventBridgeTests.swift` (ergänzen), `MacGestureEventTapMenuTests.swift` (neu, in `project.yml` aufnehmen falls Testdateien einzeln gelistet sind).
- **Schnittstellen:**
  ```swift
  // CGEventBridge.swift
  /// Escape (kVK_Escape 0x35) key-down → true, key-up → false; nil for other keys, other types,
  /// or when ⌘, ⌥ or ⌃ is held.
  static func cancelKeyPhase(type: CGEventType, keyCode: Int64, flags: CGEventFlags) -> Bool?
  /// leftMouse and otherMouse Down/Dragged/Up, keyDown, keyUp. No right-button events.
  static let menuEventMask: CGEventMask

  // MacGestureEventTap.swift – neue Init (alle neuen Parameter mit Default, onGesture bleibt letzter):
  init(
      trigger: GestureTrigger = .secondaryButtonDrag,
      configuration: RecognizerConfiguration = .default,
      feedback: (any GestureFeedbackPresenter)? = nil,
      menu: MenuTracker = MenuTracker(layout: .empty),
      menuPresenter: (any MenuPresenter)? = nil,
      opensMenu: @escaping @MainActor (Gesture) -> Bool = { _ in false },
      onMenuSelection: @escaping @MainActor (MenuAction) -> Void = { _ in },
      onGesture: @escaping @MainActor (Gesture) -> Void
  )
  var isMenuOpen: Bool { get }
  var isMenuTapInstalled: Bool { get } // for tests
  func processCancelKey(isDown: Bool) -> Bool // true = swallow
  func dismissMenu()
  // private: menuPort: CFMachPort?, menuRunLoopSource: CFRunLoopSource?,
  // syncMenuTap(), installMenuTap(), removeMenuTap(), C callback menuEventTapCallback
  ```
- **Logik:**
  1. `process(_:)`: Ist `menu.isEngaged`, zuerst `menu.handle(event)`. Bei `.notHandled` weiter an `StrokeTracker` wie bisher. Sonst Feedback an `menuPresenter`, bei `selection` `onMenuSelection(action)`, Disposition auf `StrokeDecision` abbilden (`.suppress` → `.suppress`, `.passThrough` → `.passThrough`), danach `syncMenuTap()`.
  2. Liefert der `StrokeTracker` `.deliver(g)`: bestehende Reihenfolge beibehalten (Feedback, Recorder-Prüfung zuerst – im Debug öffnet während der Aufnahme nichts). Dann `if opensMenu(g)`: `menuPresenter?.present(menu.open(at: upPoint))`, `syncMenuTap()`, `onGesture` **nicht** aufrufen. Sonst `onGesture(g)`.
  3. `syncMenuTap()`: installiert nur, wenn `machPort != nil` (Unit-Tests erzeugen nie echte Taps) und `menu.isEngaged`; entfernt, sobald `!menu.isEngaged`.
  4. `installMenuTap()`: `CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: CGEventBridge.menuEventMask, callback: menuEventTapCallback, userInfo: <wie Haupt-Tap>)`, Run-Loop-Source auf Main-Run-Loop in `.commonModes`. Fehlschlag → Log-Fehler, Menü funktioniert weiter (schließt dann nur per Rechtsklick oder Auswahl).
  5. `menuEventTapCallback`: Events mit Synthetik-Marker durchlassen. `tapDisabledByTimeout`/`ByUserInput` → `recoverFromDisabledTap()`. Tasten: `CGEventBridge.cancelKeyPhase` → `processCancelKey(isDown:)` → bei `true` schlucken (`nil` zurückgeben), sonst durchlassen. Maus: über `CGEventBridge` in `PointerEvent` wandeln, `process(_:)`, Entscheidung abbilden. Callback in `MainActor.assumeIsolated` wie der Haupt-Callback.
  6. `recoverFromDisabledTap()`: zusätzlich `menuPresenter?.present(menu.cancel())`, `removeMenuTap()`.
  7. `stop()`: `menu.cancel()` präsentieren und `removeMenuTap()` **vor** dem Freigeben von `retainedSelf`.
  8. `dismissMenu()`: `menuPresenter?.present(menu.dismiss())`, `syncMenuTap()`.
- **Randfälle:** Entfernen des Hilfs-Taps aus seinem eigenen Callback heraus muss auf echtem Mac geprüft werden. Falls instabil: nur das Entfernen per `Task { @MainActor in … }` mit erneuter Prüfung `!menu.isEngaged` verzögern.
- **Tests:** `CGEventBridgeTests`: `cancelKeyPhase` true für keyDown 53 ohne Flags, false für keyUp, `nil` mit `.maskCommand`, `nil` für keyCode 0, `nil` für Maustypen; `menuEventMask` enthält Links-, Andere- und Tasten-Bits, keine Rechts-Bits. `MacGestureEventTapMenuTests`: ↓-Strich mit `opensMenu = { $0 == Gesture(.down) }` → `isMenuOpen`, Presenter erhielt `.show(.root, anchor: upPoint)`, `onGesture` nicht aufgerufen; `opensMenu` false → `onGesture` aufgerufen; Eintrag wählen → `onMenuSelection` genau einmal, letztes Feedback `.hide`; Untermenü dann Eintrag; `processCancelKey(isDown: true)` → `true` und verborgen, nicht engagiert → `false`; Primärklick schließt, beide Events geschluckt; `recoverFromDisabledTap` mitten im Menü → `.hide`, späteres Sekundär-Up geht durch; `stop()` bei offenem Menü → `.hide`; `dismissMenu()` → `.hide`; `isMenuTapInstalled` bleibt ohne `start()` false; im Debug während Aufnahme öffnet ↓ nicht. Bestehende `MacGestureEventTapFeedbackTests`, LostUp- und Recording-Tests unverändert grün.
- **Verifikation:** GEN (falls nötig), MACTEST.
- **Commit:** `Route pointer and Escape events to the app menu`

### Task 14: Verdrahtung in `AppDelegate`

- **Betroffene Dateien:** Ändern `GestoMac/Sources/GestoMac/AppDelegate.swift`.
- **Logik:**
  1. `loadMenu() -> MenuLayout`: `MenuFileStorage()` → `MenuLoader.load(bundled: storage.loadBundledFile(), user: storage.loadUserFile())`. Jeden Fehler mit `Logger(subsystem: <wie bestehend>, category: "menu")` als `.error` und `privacy: .public` loggen, plus `.info` „Menu layout: user|bundled|none, N slots“ (N = `root.occupiedCount`).
  2. Lazy `menuPanel = MenuPanelController(surface: AppKitMenuPanelSurface())`.
  3. Eine gemeinsame `MacShortcutActionPerformer`-Instanz für Dispatcher und `MacMenuActionPerformer(shortcuts:system: MacSystemFunctionPerformer())`.
  4. Tap-Init: `menu: MenuTracker(layout: loadMenu())`, `menuPresenter: menuPanel`, `opensMenu: { [dispatcher] in dispatcher.resolver.resolve($0).opensMenu }` (exakten Zugriff auf den Resolver aus dem bestehenden Code übernehmen), `onMenuSelection: { menuPerformer.perform($0) }` mit Debug-Log `action.description` (`privacy: .private`).
  5. Am Anfang von `activateProfile(for:)` (`AppDelegate.swift:148`): `eventTap?.dismissMenu()`.
- **Tests:** keine (nur Verdrahtung).
- **Verifikation:** MACBUILD, MACTEST.
- **Commit:** `Wire the app menu into AppDelegate`

### Task 15: Dokumentation

- **Betroffene Dateien:** `README.md`, `gesto_features.md`.
- **README (Englisch):** Statuszeile (`:9`) nennt das App-Menü; „Available now“ ergänzen, aus „Planned“ entfernen; Liste der Kernaktionen (`:83`) um `openAppMenu`; Satz zu Standardbindungen (`:100`) um „↓ open app menu (no shortcut)“; neuer Abschnitt `## App menu` mit: Bedienung (↓, dann Rechts-Zug in eine Richtung, Loslassen; kurzer Klick, anderer Klick oder Escape schließt; Lücke lässt offen), Tabelle der Standardbelegung, `menu.json` (Ort, Schema, Beispiel; ersetzt Standard vollständig; Gesto legt sie nie an; nach Änderung neu starten; Fehler in der Konsole: `log show --predicate 'subsystem == "<Subsystem aus AppDelegate>" AND category == "menu"' --last 5m`), Systemfunktionen mit Umsetzung und Grenzen je Funktion (A7), Schalter „App-Menü öffnen“ (Menüeinträge ignorieren die übrigen Schalter). Projektstruktur um `Menus/`.
- **gesto_features.md (Deutsch):**
  - „Globale Gesten“: „App-Menü öffnen“ → „App-Menü öffnen (↓)“.
  - Abschnitt „App-Menü“ anhängen: „Bedienung: ↓ öffnet das Menü am Zeiger. Der nächste Rechts-Zug wählt per Richtung (vom Druckpunkt aus, 8 Sektoren), Loslassen löst aus oder öffnet das Untermenü (eine Ebene). Kurzer Klick, Klick mit anderer Taste oder Escape schließt. Leerer Slot: Menü bleibt offen.“ und „Belegung als JSON im App-Bundle (`Menus/default.json`), eigene Datei `~/Library/Application Support/Gesto/menu.json` ersetzt sie vollständig. Fehlerhafte Einträge werden im Log gemeldet; eine unbrauchbare eigene Datei fällt auf die Standardbelegung zurück.“
  - „Offene Entscheidungen“ neuer Punkt: „**App-Menü (entschieden, Issues #23–#25):** Öffnen mit ↓ (abschaltbar), Standardbelegung Datei (↑), Bearbeiten (→), Ansicht (↓), System (←), Diagonalen frei. Lautstärke und Helligkeit über simulierte Medientasten (Helligkeit nur eingebautes Display und Apple-Displays), Mission Control durch Öffnen der App. Menüeinträge ignorieren die Gesten-Schalter.“
- **Verifikation:** CORE, MACTEST, MACBUILD (alle grün, keine Warnungen).
- **Commit:** `Document the app menu`

### Task 16: Abschlussprüfung und manueller Test

- **Automatisch:** CORE, GEN, MACTEST, MACBUILD grün ohne Warnungen; Testanzahl notieren. `git status --porcelain` sauber außer `Gesto.xcscheme`.
- **Manuell auf echtem Mac (Pflicht laut CLAUDE.md, durch den Nutzer):**
  1. ↓ öffnet das Panel am Zeiger, auf dem richtigen Bildschirm, an Rändern geklemmt.
  2. Rechts-Zug in alle 8 Richtungen hebt live hervor; Loslassen löst in der vordersten App aus (TextEdit: Copy, Paste, Select All, Find, Save; Safari ⌃⌘F).
  3. Untermenü ersetzt den Inhalt, Lücke lässt offen.
  4. Kurzer Rechtsklick schließt ohne Kontextmenü; Linksklick schließt, App erhält keinen Klick; Escape schließt, App erhält kein Escape; ⌥⌘⎋ öffnet weiterhin „Sofort beenden“.
  5. Escape mitten im Zug: keine hängende rechte Taste.
  6. ⌘Tab bei offenem Menü schließt es.
  7. Lauter/Leiser/Stumm zeigen das System-HUD (eingebaute Lautsprecher, Bluetooth-Kopfhörer); Helligkeit ändert das eingebaute Display; externer Fremdmonitor bleibt unverändert; Mission Control öffnet.
  8. Sichere Eingabe (Passwortfeld) bei offenem Menü bricht das Menü ab; danach Tippen und Klicken normal.
  9. Schalter „App-Menü öffnen“ aus: ↓ zeigt „(aus)“ und tut nichts.
  10. `menu.json`: gültige Datei ersetzt Standard; kaputtes JSON fällt zurück und loggt; Eintragsfehler lassen Lücken und loggen.
  11. Aktivitätsanzeige: keine messbare CPU im Leerlauf; Hilfs-Tap nach dem Schließen weg.
  12. Gesten pausieren und fortsetzen bei offenem Menü: Panel verschwindet.
- **Commit:** `Record app menu final checks` (nur `tasks/todo.md`, `tasks/plan.md`).
- **Ship-Hinweis:** Das neue Panel, seine Optik und die Zeile „App-Menü öffnen“ im Tab „Gesten“ sind nutzersichtbar. Bei `/ship` vor dem Merge Zusammenfassung vorlegen und Freigabe einholen.
