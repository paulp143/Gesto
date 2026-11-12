# Plan: Issue #7 – Tastenkürzel an die aktive App senden

## 1. Kontext und Entscheidungen

**Ziel:** Abstrakte Aktionen aus `GestureAction` werden in der macOS-Schicht in Tastenkürzel übersetzt und an die aktive App gesendet.

**Akzeptanzkriterien (Issue #7):**
- Mapping Aktion → Tastenkürzel liegt in GestoMac, nicht in GestoCore.
- Alle fünf Kernaktionen sind belegt.
- Unbekannte oder nicht gemappte Gesten/Aktionen erzeugen keine Ausgabe und keinen Absturz.

**Vom Nutzer entschieden (2026-11-11):**

| Aktion | Kürzel |
|---|---|
| `back` | ⌘[ |
| `undo` | ⌘Z |
| `redo` | ⌘⇧Z |
| `closeWindow` | ⌘W (nicht ⌘H; ⌘H blendet die App aus) |
| `openSettings` | ⌘, |

- **Neuladen ist keine globale Aktion.** Es kommt später über App-Profile (z. B. VS Code). Nicht anlegen.
- „App schließen“ (⌘Q) wird in diesem Issue nicht angelegt und bleibt offen.

**Architektur (Blueprint `code-architect`):**
- GestoCore bekommt nur die Plattformschnittstelle `GestureActionPerformer` (Protokoll, keine Logik). CLAUDE.md nennt „Aktionsausführung“ ausdrücklich als Protokoll-Schnittstelle.
- GestoMac:
  - `ActionShortcut`: Tabelle Aktion → Zeichen + Fallback-Keycode + Modifier.
  - `KeyboardLayoutResolver`: findet per `UCKeyTranslate` die Taste, die das Zeichen mit gedrücktem ⌘ im aktuellen Layout tippt.
  - `CGEventBridge.postKeystroke`: postet Key-Down/Key-Up mit Flags und Synthetic-Marker.
  - `MacShortcutActionPerformer`: verbindet beides und postet verzögert per `Task`, damit der Tap-Callback zuerst zurückkehrt.
- **Warum Layout-Auflösung:** Feste US-Keycodes senden auf deutscher Tastatur ⌘Y statt ⌘Z (Z/Y vertauscht). Geprüft per Probe: US z=6, Deutsch z=16; „[“ gibt es im deutschen Layout nicht → Fallback US-Keycode 33.
- Auflösung bei jeder Geste, kein Cache, kein Observer: maximal 2×128 `UCKeyTranslate`-Aufrufe pro Geste, nie bei Mausbewegungen. Layoutwechsel wirkt ohne Neustart.
- **Test-Target:** Neues Unit-Test-Target `GestoMacTests` ohne Host-App (sonst startet die App samt Event-Tap und Berechtigungsdialog). Es kompiliert `ActionShortcut.swift` und `KeyboardLayoutResolver.swift` direkt mit. macOS liefert alle Layouts mit, daher laufen die Layout-Tests auch auf dem CI-Runner.

**Verworfen:** feste US-Keycodes; `keyboardSetUnicodeString` (Apps dürfen den String ignorieren); Cache mit Layout-Observer; Mapping-Typ in GestoCore (verletzt Kriterium 1); Test-Target mit Host-App; synchrones Posten im Tap-Callback.

**Bekanntes Risiko:** ⌘[ auf deutscher Tastatur. Seit macOS 12 lokalisiert AppKit Menükürzel, die ein Layout nicht erreicht. Welche Taste Safari/Finder auf Deutsch erwarten, ist nur manuell prüfbar (Abschnitt 3). Eine Korrektur ist eine Zeile in `ActionShortcut.swift`.

**Branch:** PR #42 ist in `feat/4-macos-layer` gemergt. `feat/7-send-shortcuts` wird von `origin/feat/4-macos-layer` erstellt, der PR geht dorthin.

```bash
cd /Users/paul/projects/Gesto
git fetch origin
git checkout -b feat/7-send-shortcuts origin/feat/4-macos-layer
git config user.email   # muss 283554802+paulp143@users.noreply.github.com sein
```

**Konventionen:** Swift 6, strikte Concurrency, keine Warnungen, kein `@unchecked Sendable`/`nonisolated(unsafe)`. Code und Kommentare Englisch, Doku Deutsch (README ist Englisch). 4 Leerzeichen. Commits im Imperativ mit Suffix `(#7)`, ein Commit pro Task, Trailer `Co-Authored-By` laut Harness.

**Befehle:**

```bash
# Core
cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test
# App: Projekt erzeugen, bauen, testen (eigener DerivedData-Pfad, überschreibt nicht das Xcode-Produkt)
cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate
xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test
```

`build/` ist in `.gitignore`. Nach `xcodegen generate` immer `project.pbxproj` und ggf. `xcshareddata/xcschemes/Gesto.xcscheme` mit committen (CI baut aus dem eingecheckten Projekt).

## 2. Tasks

### Task 1: Plattformschnittstelle `GestureActionPerformer`

- **Zweck & Ziel:** GestoCore definiert, wie eine Aktion ausgeführt wird, ohne Plattformwissen.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/GestureActionPerformer.swift`
  - Testdatei: keine (Protokoll ohne Verhalten). `PlatformPurityTests` prüft die neue Datei automatisch.
- **Imports & Abhängigkeiten:** keine Imports.
- **Exakte Schnittstelle:**

```swift
/// Platform seam: executes a `GestureAction` in the frontmost app (macOS: a keyboard shortcut).
@MainActor
public protocol GestureActionPerformer: AnyObject {
    /// Executes `action`. Called synchronously from the input hook, so it must return quickly;
    /// implementations may defer the platform work. Actions the platform cannot perform are
    /// ignored silently. Never throws.
    func perform(_ action: GestureAction)
}
```

- **Logik:** nur die Deklaration oben.
- **Randfälle:** keine.
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Commit:** `Add GestureActionPerformer seam (#7)`
- **Akzeptanzkriterien:**
  - [ ] Datei enthält exakt die Signatur oben
  - [ ] `swift build` ohne Warnungen, alle Tests grün (inkl. `PlatformPurityTests`)

### Task 2: Kürzeltabelle `ActionShortcut` und Test-Target `GestoMacTests`

- **Zweck & Ziel:** Jede `GestureAction` hat ein macOS-Kürzel, getestet in einem neuen Test-Target.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/project.yml`
  - Erstellen: `GestoMac/Sources/GestoMac/ActionShortcut.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/ActionShortcutTests.swift`
  - Regeneriert: `GestoMac/Gesto.xcodeproj/project.pbxproj`, `GestoMac/Gesto.xcodeproj/xcshareddata/xcschemes/Gesto.xcscheme`
- **`project.yml`:**
  1. Im Target `Gesto` (nach `settings:` des Targets, gleiche Einrückung wie `settings:`) hinzufügen:

```yaml
    scheme:
      testTargets:
        - GestoMacTests
```

  2. Unter `targets:` nach dem Target `Gesto` ein neues Target anlegen. In diesem Task nur `ActionShortcut.swift` als Quelle eintragen (der Resolver kommt in Task 3):

```yaml
  GestoMacTests:
    type: bundle.unit-test
    platform: macOS
    # No host app: launching Gesto would start the event tap and the permission prompt.
    # The tested sources are compiled directly into the bundle.
    sources:
      - path: Tests/GestoMacTests
      - path: Sources/GestoMac/ActionShortcut.swift
    dependencies:
      - package: GestoCore
    settings:
      base:
        GENERATE_INFOPLIST_FILE: YES
        PRODUCT_BUNDLE_IDENTIFIER: com.paulp143.gesto.tests
        ENABLE_HARDENED_RUNTIME: NO
        CODE_SIGN_IDENTITY: "-"
```

- **Imports (`ActionShortcut.swift`):** `import Carbon.HIToolbox`, `import CoreGraphics`, `import GestoCore`.
- **Imports (Test):** `import Carbon.HIToolbox`, `import CoreGraphics`, `import GestoCore`, `import Testing`. Kein `@testable import` (Quellen liegen im Bundle).
- **Exakte Schnittstelle:** Name nicht `KeyboardShortcut` (kollidiert mit SwiftUI).

```swift
/// macOS keyboard shortcut of a `GestureAction`, identified by the character its key types
/// while ⌘ is held, so it can be resolved on any keyboard layout before posting.
struct ActionShortcut: Equatable {
    /// UTF-16 code unit the key types with ⌘ held, e.g. "z" for both ⌘Z and ⌘⇧Z.
    let character: UniChar
    /// Virtual key code on the US ANSI layout. Used when no key of the current layout types
    /// `character` (e.g. "[" on German).
    let fallbackKeyCode: CGKeyCode
    /// Shortcut modifiers. Only `.maskCommand` and `.maskShift` are used.
    let modifiers: CGEventFlags

    /// Shortcut for `action`, or `nil` if the action has no keyboard shortcut on macOS.
    /// Exhaustive switch without `default`, so every new `GestureAction` needs an explicit decision.
    static func shortcut(for action: GestureAction) -> ActionShortcut?
}
```

- **Logik:** `switch action` ohne `default`, je Fall ein `ActionShortcut(...)`:

| Fall | `character` | `fallbackKeyCode` | `modifiers` |
|---|---|---|---|
| `.back` | `UniChar(UInt8(ascii: "["))` | `CGKeyCode(kVK_ANSI_LeftBracket)` | `[.maskCommand]` |
| `.undo` | `UniChar(UInt8(ascii: "z"))` | `CGKeyCode(kVK_ANSI_Z)` | `[.maskCommand]` |
| `.redo` | `UniChar(UInt8(ascii: "z"))` | `CGKeyCode(kVK_ANSI_Z)` | `[.maskCommand, .maskShift]` |
| `.closeWindow` | `UniChar(UInt8(ascii: "w"))` | `CGKeyCode(kVK_ANSI_W)` | `[.maskCommand]` |
| `.openSettings` | `UniChar(UInt8(ascii: ","))` | `CGKeyCode(kVK_ANSI_Comma)` | `[.maskCommand]` |

  Kein Neuladen, kein ⌘Q. Rückgabetyp bleibt optional für künftige Aktionen ohne Kürzel.
- **Randfälle:** keine Laufzeitfehler möglich; neue Enum-Fälle erzwingen per Compiler eine Entscheidung.
- **Test-Spezifikation** (`@Suite("ActionShortcut") struct ActionShortcutTests`), zuerst schreiben (RED):
  1. `@Test(arguments:)` über die fünf Tabellenzeilen `(GestureAction, Character, Int, CGEventFlags)`: `shortcut(for:)` liefert genau diese Werte (Keycodes 33, 6, 6, 13, 43).
  2. `everyActionHasAShortcut`: `GestureAction.allCases.allSatisfy { ActionShortcut.shortcut(for: $0) != nil }`.
  3. `noShortcutUsesOptionControlOrFn`: kein Kürzel enthält `.maskAlternate`, `.maskControl`, `.maskSecondaryFn`.
  4. `undoAndRedoDifferOnlyInShift`: gleiches Zeichen und gleicher Keycode; nur `redo` enthält `.maskShift`.
- **Verifikationsbefehl:**

```bash
cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test
```

  Falls das unsignierte Test-Bundle nicht lädt: Ursache im Log suchen und im Chat melden, nicht `CODE_SIGNING_ALLOWED=NO` stillschweigend entfernen.
- **Commit:** `Map global actions to keyboard shortcuts (#7)`
- **Akzeptanzkriterien:**
  - [ ] Signatur und Tabelle exakt wie oben
  - [ ] 4 Testfälle existieren und sind grün
  - [ ] App-Build und Test-Lauf ohne Warnungen

### Task 3: `KeyboardLayoutResolver`

- **Zweck & Ziel:** Für ein Zeichen die Taste finden, die es mit gedrücktem ⌘ im aktuellen Layout tippt; sonst Fallback.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/KeyboardLayoutResolver.swift`
  - Ändern: `GestoMac/project.yml` (Quelle `- path: Sources/GestoMac/KeyboardLayoutResolver.swift` im Target `GestoMacTests` ergänzen)
  - Testdatei: `GestoMac/Tests/GestoMacTests/KeyboardLayoutResolverTests.swift`
- **Imports:** `import Carbon.HIToolbox`, `import CoreGraphics`. Test zusätzlich `import GestoCore`, `import Testing`.
- **Exakte Schnittstelle und Implementierung:**

```swift
/// Resolves the virtual key code that types a character on a keyboard layout. Runs only when a
/// gesture fires, never on mouse events.
enum KeyboardLayoutResolver {
    /// Lowest key code in 0..<128 whose key types exactly `character` while ⌘ is held on the
    /// layout in `layoutData` ('uchr' data). `nil` if no key does or the data is empty.
    static func keyCode(for character: UniChar, in layoutData: CFData, keyboardType: UInt32) -> CGKeyCode? {
        guard CFDataGetLength(layoutData) > 0, let bytes = CFDataGetBytePtr(layoutData) else { return nil }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        // ⌘ held: some layouts (e.g. Russian) switch to Latin letters only with Command.
        let modifierState = UInt32((cmdKey >> 8) & 0xFF)
        var buffer = [UniChar](repeating: 0, count: 4)
        var length = 0
        for code in 0..<128 {
            var deadKeyState: UInt32 = 0
            let status = UCKeyTranslate(
                layout,
                UInt16(code),
                UInt16(kUCKeyActionDown),
                modifierState,
                keyboardType,
                OptionBits(kUCKeyTranslateNoDeadKeysMask),
                &deadKeyState,
                buffer.count,
                &length,
                &buffer
            )
            if status == noErr, length == 1, buffer[0] == character {
                return CGKeyCode(code)
            }
        }
        return nil
    }

    /// Key code for `shortcut`: the first match in `layouts` (in order), otherwise
    /// `shortcut.fallbackKeyCode`. Never fails.
    static func keyCode(for shortcut: ActionShortcut, in layouts: [CFData], keyboardType: UInt32) -> CGKeyCode {
        for layout in layouts {
            if let code = keyCode(for: shortcut.character, in: layout, keyboardType: keyboardType) {
                return code
            }
        }
        return shortcut.fallbackKeyCode
    }

    /// 'uchr' data of the current keyboard layout, then of the current ASCII-capable layout.
    /// Entries without layout data are skipped; may be empty. Main actor only (Text Input Sources).
    @MainActor static func currentLayouts() -> [CFData] {
        let sources = [
            TISCopyCurrentKeyboardLayoutInputSource(),
            TISCopyCurrentASCIICapableKeyboardLayoutInputSource(),
        ]
        return sources.compactMap { unmanaged -> CFData? in
            guard let source = unmanaged?.takeRetainedValue(),
                  let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
            else { return nil }
            // Strong reference keeps the data alive after `source` is released.
            return Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue()
        }
    }

    /// Hardware keyboard type for `UCKeyTranslate`.
    static var currentKeyboardType: UInt32 { UInt32(LMGetKbdType()) }
}
```

  Wichtig: `kUCKeyTranslateNoDeadKeysMask` (Maske), nicht `...Bit`. Falls der Compiler bei einer Zeile einen Typfehler meldet, den Typ an der Stelle konvertieren, nicht die Logik ändern.
- **Randfälle:** leere Layoutdaten → `nil`; Zeichen auf keiner Taste → `nil` → Fallback; keine Layouts → Fallback.
- **Test-Spezifikation** (`@MainActor @Suite("KeyboardLayoutResolver") struct KeyboardLayoutResolverTests`), zuerst schreiben (RED). Hilfsfunktion:

```swift
private func layout(_ id: String) throws -> CFData {
    let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
    let list = try #require(TISCreateInputSourceList(filter, true)?.takeRetainedValue())
    try #require(CFArrayGetCount(list) > 0)
    let source = unsafeBitCast(CFArrayGetValueAtIndex(list, 0), to: TISInputSource.self)
    let pointer = try #require(TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData))
    return Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue()
}
private func char(_ c: Unicode.Scalar) -> UniChar { UniChar(c.value) }
private let keyboardType = KeyboardLayoutResolver.currentKeyboardType
```

  Testfälle:
  1. `@Test(arguments:)` US-Layout `com.apple.keylayout.US`: z→6, w→13, ,→43, [→33.
  2. `@Test(arguments:)` Deutsch `com.apple.keylayout.German`: z→16, w→13, ,→43, [→`nil`.
  3. `russianLayoutUsesCommandState`: `com.apple.keylayout.Russian`, z→6.
  4. `untypableCharacterReturnsNil`: U+2603 im US-Layout → `nil`.
  5. `emptyLayoutDataReturnsNil`: `Data() as CFData` → `nil`.
  6. `germanUndoResolvesToPhysicalZ`: `keyCode(for: ActionShortcut.shortcut(for: .undo)!, in: [German], ...)` → 16. (Statt `!` `try #require(...)` verwenden.)
  7. `germanBackFallsBackToUSKeyCode`: back, `[German]` → 33.
  8. `secondLayoutIsUsedWhenFirstHasNoMatch`: back, `[German, US]` → 33.
  9. `noLayoutsUseFallback`: closeWindow, `[]` → 13.
  10. `currentLayoutsIsNotEmpty`: `KeyboardLayoutResolver.currentLayouts()` liefert mindestens einen Eintrag.
- **Verifikationsbefehl:** wie Task 2 (`xcodegen generate && xcodebuild ... test`).
- **Commit:** `Resolve shortcut key codes for the current keyboard layout (#7)`
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] 10 Testfälle existieren und sind grün
  - [ ] Keine Warnungen

### Task 4: Kürzel posten und im `AppDelegate` verdrahten

- **Zweck & Ziel:** Eine erkannte Geste sendet ihr Kürzel an die aktive App.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/CGEventBridge.swift`
  - Erstellen: `GestoMac/Sources/GestoMac/MacShortcutActionPerformer.swift`
  - Ändern: `GestoMac/Sources/GestoMac/AppDelegate.swift`
  - Testdatei: keine (Seiteneffekt; manuelle Prüfung in Abschnitt 3)
- **`CGEventBridge.swift`:**
  1. Doc-Kommentar von `syntheticEventMarker` (Zeile 8–9) ändern zu: `/// Value written to `.eventSourceUserData` of every synthetic mouse and key event Gesto posts`, zweite Zeile unverändert lassen.
  2. Neue Funktion im Enum ergänzen:

```swift
    /// Posts a marked key-down and key-up for `keyCode` carrying exactly `flags`. Creates both
    /// events before posting either, so a key is never left pressed. Posts no separate modifier
    /// events, so the system modifier state is never changed.
    static func postKeystroke(keyCode: CGKeyCode, flags: CGEventFlags) {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false)
        else {
            logger.error("Could not create synthetic key event")
            return
        }
        for event in [down, up] {
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
        }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
```

- **`MacShortcutActionPerformer.swift`:**

```swift
import GestoCore
import os

/// macOS `GestureActionPerformer`: sends the action's keyboard shortcut to the frontmost app.
@MainActor
final class MacShortcutActionPerformer: GestureActionPerformer {
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "action")

    func perform(_ action: GestureAction) {
        guard let shortcut = ActionShortcut.shortcut(for: action) else {
            Self.logger.debug("No shortcut for \(action.rawValue, privacy: .private)")
            return
        }
        // Deferred so the event-tap callback returns first and the mouse-up is handled
        // before the shortcut arrives. The task inherits the main actor.
        Task { Self.post(shortcut) }
    }

    private static func post(_ shortcut: ActionShortcut) {
        let keyCode = KeyboardLayoutResolver.keyCode(
            for: shortcut,
            in: KeyboardLayoutResolver.currentLayouts(),
            keyboardType: KeyboardLayoutResolver.currentKeyboardType
        )
        CGEventBridge.postKeystroke(keyCode: keyCode, flags: shortcut.modifiers)
    }
}
```

- **`AppDelegate.swift`, `applicationDidFinishLaunching`:** Vor `let source = ...` einfügen:

```swift
        let performer: any GestureActionPerformer = MacShortcutActionPerformer()
```

  Closure ersetzen durch:

```swift
        let source = MacGestureEventTap { gesture in
            // Unknown gestures produce no output. Only symbols and action names are logged,
            // never coordinates.
            let action = ActionMap.globalDefaults.action(for: gesture)
            Self.logger.info("Gesture \(gesture.description, privacy: .private) -> \(action?.rawValue ?? "none", privacy: .private)")
            guard let action else { return }
            performer.perform(action)
        }
```

  Den lokalen `performer` capturen, nicht `self`.
- **Randfälle:** `nil`-Aktion → kein Event; `nil`-Kürzel → Debug-Log; Event-Erzeugung schlägt fehl → Error-Log, nichts gepostet; ohne Berechtigung läuft der Tap nicht (#6). Der Tap hört nur Maus-Events, die geposteten Key-Events erreichen ihn nicht.
- **Verifikationsbefehl:**

```bash
cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate \
  && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build \
  && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test \
  && cd ../GestoCore && swift test
```

- **Commit:** `Send action shortcuts to the frontmost app (#7)`
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] Build, App-Tests und Core-Tests grün, keine Warnungen

### Task 5: App-Tests in CI und VS Code

- **Zweck & Ziel:** `GestoMacTests` laufen automatisch.
- **Betroffene Dateien:**
  - Ändern: `.github/workflows/ci.yml` (Job `app-macos`)
  - Ändern: `.vscode/tasks.json`
- **`ci.yml`:** Nach dem Schritt „Build app without signing“ ergänzen:

```yaml
      - name: Run app unit tests without signing
        working-directory: GestoMac
        run: |
          xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug \
            -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

- **`tasks.json`:** Nach „GestoMac: build (no signing)“ ergänzen:

```json
    {
      "label": "GestoMac: test (no signing)",
      "type": "shell",
      "command": "xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test",
      "options": { "cwd": "${workspaceFolder}/GestoMac" },
      "group": "test",
      "problemMatcher": "$gcc"
    }
```

- **Verifikationsbefehl:** lokal `xcodebuild ... test` (wie Task 2), `python3 -m json.tool .vscode/tasks.json > /dev/null`. CI läuft nach dem Push.
- **Commit:** `Run GestoMac unit tests in CI (#7)`
- **Akzeptanzkriterien:**
  - [ ] YAML und JSON gültig
  - [ ] Lokaler Test-Lauf grün

### Task 6: Doku

- **Zweck & Ziel:** Entscheidungen und Kürzel sind dokumentiert.
- **Betroffene Dateien:** `README.md` (Englisch), `gesto_features.md` (Deutsch), `CLAUDE.md` (Deutsch).
- **`README.md`:**
  1. Zeile „Default bindings“ ersetzen durch: `Default bindings (`ActionMap.globalDefaults`) and the shortcuts GestoMac sends to the frontmost app: ← back (⌘[), ↑← undo (⌘Z), ↑→ redo (⌘⇧Z), ↓→ close window (⌘W), ↑↓ open settings (⌘,). Unbound gestures do nothing.`
  2. Darunter: `Shortcuts are resolved for the current keyboard layout, so ⌘Z hits the Z key on German (QWERTZ) keyboards too. Characters that the layout cannot type (e.g. "[" on German) fall back to the US key position.`
  3. Im Entwicklungsabschnitt (bei den Build-Befehlen) den Test-Befehl aus Task 5 ergänzen.
- **`gesto_features.md`:**
  1. Zeile „App neu laden“ (Globale Gesten) ändern zu: `App neu laden: nicht global, kommt über App-Profile (z. B. VS Code)`.
  2. Unter „Globale Gesten“ nach „Fenster schließen“ nichts ändern; ⌘W steht dort schon.
  3. „**Klärung:**“ in „Offene Entscheidungen“ ersetzen durch:
     `- **Globale Kernaktionen (entschieden, Issue #7):** Zurück ⌘[, Rückgängig ⌘Z, Wiederholen ⌘⇧Z, Fenster schließen ⌘W, Einstellungen ⌘,. Neuladen ist app-spezifisch und kommt über Profile. Offen bleibt „App schließen“ (⌘Q). ⌘[ auf deutscher Tastatur wird manuell geprüft.`
- **`CLAUDE.md`, „Offene Entscheidungen“:** Punkt „Globale Aktionen …“ ersetzen durch:
  `- **„App schließen“ (⌘Q)** als globale Aktion: ob und wie. Entschieden sind die Kernaktionen (⌘[, ⌘Z, ⌘⇧Z, ⌘W, ⌘,); Neuladen ist nicht global, sondern kommt über App-Profile.`
- **Verifikationsbefehl:** geänderte Stellen lesen: `git diff README.md gesto_features.md CLAUDE.md`
- **Commit:** `Document global action shortcuts (#7)`
- **Akzeptanzkriterien:**
  - [ ] Alle drei Dateien angepasst, Sprache je Datei eingehalten

## 3. Manuelle Prüfung auf echtem Mac (Nutzer, deutsche Tastatur)

In Xcode mit stabiler Signatur (`Signing.local.xcconfig`) bauen und starten. Logs: `log stream --predicate 'subsystem == "com.paulp143.gesto"' --level debug`.

1. **Vorher:** Finder → Menü „Gehe zu“ und Safari → Menü „Verlauf“: angezeigtes Kürzel für „Zurück“ notieren. Weicht es von ⌘[ ab (z. B. ⌘ö), melden.
2. **Undo ↑←** in TextEdit nach Tippen: Text wird rückgängig gemacht. In Safari darf ↑← nicht den Verlauf öffnen (das wäre ⌘Y).
3. **Redo ↑→:** Text kommt zurück.
4. **Back ←** in Safari (nach zwei Seitenaufrufen), Finder (nach Ordnerwechsel), Chrome: jeweils zurück.
5. **Fenster schließen ↓→:** zweites TextEdit-Fenster schließt, App läuft weiter.
6. **Einstellungen ↑↓:** Einstellungen der aktiven App öffnen sich.
7. **Kein hängender Modifier:** nach jeder Geste normale Buchstaben tippen; nichts verhält sich wie mit gedrücktem ⌘.
8. **Layoutwechsel:** US-Eingabequelle hinzufügen, umschalten, Undo wiederholen: funktioniert ohne Neustart.
9. **Unbekannte Geste:** einzelnes ↓ tut nichts, Log zeigt „none“.
10. **Keine Regression:** reiner Rechtsklick öffnet weiter das Kontextmenü.

## 4. Abschluss

Nach Task 6: Gesamtlauf (Core-Tests, App-Build, App-Tests). Push und PR nach `feat/4-macos-layer` nur auf Anweisung.
