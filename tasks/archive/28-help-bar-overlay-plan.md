# Plan: Issue #28 – Overlay am unteren Bildschirmrand (Hilfeleiste)

## Ziel

Ein rahmenloses `NSPanel` am unteren Rand des Bildschirms mit dem Mauszeiger zeigt die wirksame Gestenbelegung der App (Profil über den globalen Gesten samt Systemfunktionen, ohne Profil nur die globalen). Es aktiviert sich nie, lässt Klicks durch und schließt sich nach einer einstellbaren Zeit (Standard 4 s, 1–15 s im Tab „Allgemein“) oder bei einem Links- oder Andere-Taste-Klick irgendwo, bei Rechtsklick/Gestenbeginn oder wenn Gesten pausieren.

Beispiel VS Code (3 Zeilen je Spalte, spaltenweise gefüllt):

```
  ← Go Back            ↑↓ Einstellungen öffnen   ↓→ Fenster schließen
  → Go Forward         ↑← Rückgängig
  ↓ App-Menü öffnen    ↑→ Wiederholen
```

Nicht in diesem Issue: automatisches Einblenden bei App-Aktivierung (#29), Messung (#30). Für #29 gibt es den Einstiegspunkt `AppDelegate.showHelpBar(for:)`. Zum manuellen Testen gibt es im Debug-Build den Menüpunkt „Hilfeleiste zeigen“.

## Entschiedene Regeln (Nutzer + Architektur)

| Punkt | Entscheidung | Begründung |
|---|---|---|
| Dauer | `GestoSettings.helpBarDurationSeconds: Int`, Standard 4, Bereich 1…15, beim Dekodieren/Init/Setzen geklemmt. UI: Stepper „Hilfeleiste: 4 Sekunden“ in „Allgemein“ | Nutzerentscheidung „einstellbar“. Int vermeidet Finite-Prüfung ([GestoSettings.swift:9-11](../GestoCore/Sources/GestoCore/GestoSettings.swift)) |
| Dauer ändern bei sichtbarer Leiste | gilt ab dem nächsten Einblenden | kein zusätzlicher Codepfad |
| Inhalt | `ProfileCatalog.helpBarBindings`: aktivierte Belegung, **Profileinträge zuerst**, dann übrige globale; je Gruppe Reihenfolge aus #27 (`Gesture.precedesInHints`). Abgeschaltete eingebaute Aktionen fehlen | Profilgesten sind der Zweck der Leiste und würden sonst hinter die Grenze rutschen |
| Anzahl | höchstens 12 (`HelpBarController.maximumEntries`) | 7 globale + 5 VS-Code-Einträge passen; 3 Zeilen × 4 Spalten |
| Zeilentext | `ActionPresentation.hintText(for:)`, z. B. `→↓ Run in Terminal` | wie #27 |
| Layout | 3 Zeilen je Spalte, spaltenweise von oben nach unten, max. 4 Spalten; Spaltenbreite = breitester Eintrag; Spaltenabstand 24, Zeilenabstand 4, Rand 16/10; 15 pt monospaced regular, `labelColor`; `.hudWindow`-Material, Radius 12; kein Titel | gleiche Optik wie HUD |
| Bildschirm | der mit dem Mauszeiger (`NSEvent.mouseLocation` einmal je Einblenden + `OverlayGeometry.indexOfScreen`), `visibleFrame`, zentriert, 24 pt über dem unteren Rand (`OverlayGeometry.hudFrame`) | Gesto ist nie aktiv, `NSScreen.main` ist unzuverlässig |
| Klick erkennen | **zweiter Tap** nur solange die Leiste sichtbar ist, Maske `leftMouseDown \| otherMouseDown`, Option `.defaultTap`, gibt das Ereignis **immer unverändert** zurück | Haupt-Tap-Maske ist beim Erzeugen fix ([MacGestureEventTap.swift:129](../GestoMac/Sources/GestoMac/MacGestureEventTap.swift), `:427-434`); App-Menü macht es genauso (`MenuTapDriver`, `:503-534`). `.listenOnly` bräuchte die Berechtigung „Eingabeüberwachung“ |
| Rechte Taste | neuer Parameter `MacGestureEventTap(onTriggerPress:)`, aufgerufen bei jedem Trigger-Down am Anfang von `process(_:)` | Der Haupt-Tap schluckt Rechts-Down; Reihenfolge zweier Taps ist nicht garantiert |
| Klick auf die Leiste | Panel bleibt click-through; **jeder** Links/Andere-Klick schließt, der Klick erreicht die App darunter | reine Info-Anzeige |
| Während Geste/App-Menü/Pause | Rechts-Down blendet aus. `showHelpBar` tut nichts bei Status ≠ `.running`, sichtbarem Strich oder offenem App-Menü. Statuswechsel weg von `.running` blendet aus | Leiste und HUD teilen sich den unteren Rand |
| Escape | nicht behandelt | bräuchte Tastenereignisse in der Maske |
| Bildschirmwechsel während sichtbar | nicht beobachtet | max. 15 s, kein Beobachter |

## Performance

- Ausgeblendet: kein zweiter Tap, kein Timer-Task, Panel `orderOut`. Panel und 12 Labels entstehen erst beim ersten Einblenden.
- Sichtbar: ein schlafender `Task`, ein Tap ohne `mouseMoved` → keine Arbeit pro Mausbewegung.
- Haupt-Tap: ein Vergleich je Rechtsklick-Ereignis + ein Closure-Aufruf je Rechts-Down; `hide()` kehrt bei ausgeblendeter Leiste sofort zurück.
- Pro Einblenden: ein linearer Durchlauf über ≤ ~20 Bindungen + Sortierung, ≤ 12 Label-Updates, ein `setFrame`. Keine Animation, kein Logging im Hot Path.

## Branch, Commits, Build

- Vorher: `git fetch`. Der #27-Code (`GestureBinding`, `continuations`) liegt **nur** auf `origin/feat/26-help-bar` (PR #82 dorthin gemergt), nicht auf `main`.
- Branch: `git switch -c feat/28-help-bar-overlay origin/feat/26-help-bar`. PR nach `feat/26-help-bar` mit `Closes #28`.
- Vor dem ersten Commit: `git config user.email` muss `283554802+paulp143@users.noreply.github.com` sein.
- Dateien einzeln adden. Nie committen: `GestoMac/Signing.xcconfig`, `Gesto.xcscheme`, `Gestura-settings.json`, `gesten-auswahl.md`, `gesten-standard-vorschlag.md`, `tasks/*`. `CLAUDE.md` nicht ändern. `GestoMac/Gesto.xcodeproj/project.pbxproj` wird nach `xcodegen generate` mit committet.
- **Test-Target listet Quellen explizit** ([project.yml:62-94](../GestoMac/project.yml)). Jede neue getestete Quelldatei unter `targets.GestoMacTests.sources` als `- path: Sources/GestoMac/<Datei>.swift` am Ende der Liste ergänzen (nach `UserDefaultsSettingsStorage.swift`… bzw. am Listenende), danach `xcodegen generate`.
- Befehle:
  - Core: `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
  - Mac-Tests: `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test`
  - Mac-Build: `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build`
- Swift 6, strict concurrency: kein `@unchecked Sendable`, kein `nonisolated(unsafe)`, keine Warnungen.

---

### Task 1: Einstellung `helpBarDurationSeconds` in `GestoSettings`

- **Zweck & Ziel:** Die Anzeigedauer der Hilfeleiste wird als geklemmter Int gespeichert und tolerant dekodiert.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/GestoSettings.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/GestoSettingsTests.swift`
- **Imports & Abhängigkeiten:** keine neuen.
- **Exakte Schnittstellen:**

```swift
// in struct GestoSettings
/// Default seconds the help bar stays visible (issue #28).
public static let defaultHelpBarDurationSeconds = 4
/// Allowed seconds for the help bar duration. Values outside are clamped.
public static let helpBarDurationRange: ClosedRange<Int> = 1...15

/// Seconds the help bar at the bottom of the screen stays visible (issue #28). Default 4,
/// clamped to `helpBarDurationRange`. Stored as an integer; a missing, `null` or non-integer
/// value takes the default, an out-of-range value is clamped.
public var helpBarDurationSeconds: Int

public init(
    gesturesEnabled: Bool = true,
    disabledActions: Set<GestureAction> = [],
    launcherApps: MenuSlots<LauncherApp> = .empty,
    systemFunctionGestures: [SystemFunction: Gesture] = [:],
    helpBarDurationSeconds: Int = GestoSettings.defaultHelpBarDurationSeconds
)

/// Sets the help bar duration, clamped to `helpBarDurationRange`.
public mutating func setHelpBarDuration(seconds: Int)

private static func clampedHelpBarDuration(_ seconds: Int) -> Int
```

- **Logik:**
  1. `clampedHelpBarDuration`: `min(max(seconds, helpBarDurationRange.lowerBound), helpBarDurationRange.upperBound)`.
  2. `init`: `self.helpBarDurationSeconds = Self.clampedHelpBarDuration(helpBarDurationSeconds)`.
  3. `setHelpBarDuration`: `helpBarDurationSeconds = Self.clampedHelpBarDuration(seconds)`.
  4. `CodingKeys`: `case helpBarDurationSeconds` anhängen.
  5. `init(from:)` nach `systemFunctionGestures`: `helpBarDurationSeconds = (try? container.decodeIfPresent(Int.self, forKey: .helpBarDurationSeconds)).flatMap { $0 }.map(Self.clampedHelpBarDuration) ?? defaults.helpBarDurationSeconds` (Achtung: `try? decodeIfPresent` liefert `Int??`; mit `flatMap { $0 }` auf `Int?` reduzieren).
  6. `encode(to:)`: `try container.encode(helpBarDurationSeconds, forKey: .helpBarDurationSeconds)`.
- **Randfälle:** `"4"` (String), `4.5`, `true`, `[]`, `null` → Standard 4, andere Felder bleiben. JSONDecoder dekodiert `4.0` als Int 4 – das ist ok, nicht testen.
- **Tests (Swift Testing, in bestehender Suite ergänzen):**
  - `defaultsAreDocumented` erweitern: `#expect(GestoSettings.default.helpBarDurationSeconds == 4)`.
  - `encodedJSONIsStable` ersetzen durch Erwartung `{"disabledActions":[],"gesturesEnabled":true,"helpBarDurationSeconds":4,"launcherApps":{},"systemFunctionGestures":{}}` (Kommentar/Name nicht ändern).
  - `@Test("help bar duration round-trips") helpBarDurationRoundTrips`: `GestoSettings(helpBarDurationSeconds: 9)` encode/decode gleich.
  - `@Test("out-of-range help bar duration is clamped on decode", arguments: [(0, 1), (-3, 1), (16, 15), (1000, 15)]) outOfRangeHelpBarDurationIsClampedOnDecode(_ stored: Int, _ expected: Int)`: JSON `{"helpBarDurationSeconds":<stored>}`.
  - `@Test("mistyped help bar duration takes the default and keeps siblings", arguments: [#""4""#, "4.5", "null", "true", "[]"]) ...`: JSON `{"gesturesEnabled":false,"helpBarDurationSeconds":<value>}` → Dauer 4, `gesturesEnabled == false`.
  - `@Test("stored data without help bar duration keeps the other fields")`: `{"gesturesEnabled":false}` → Dauer 4, `gesturesEnabled == false`.
  - `@Test("setHelpBarDuration clamps", arguments: [(0, 1), (20, 15), (7, 7)])`.
  - `@Test("init clamps help bar duration")`: `GestoSettings(helpBarDurationSeconds: 99).helpBarDurationSeconds == 15`.
- **Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Commit:** `Add help bar duration setting`
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] Alle Tests grün, keine Warnungen

### Task 2: Auswahl der Hilfeleisten-Einträge im Core

- **Zweck & Ziel:** Reine Funktion, die aus Katalog, Bundle-ID und abgeschalteten Aktionen die Liste für die Leiste erzeugt.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/HelpBarSelection.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/HelpBarSelectionTests.swift`
- **Imports:** keine (nur Typen aus GestoCore). Tests: `import Testing`, `@testable import GestoCore`.
- **Schnittstelle:**

```swift
extension ProfileCatalog {
    /// Enabled bindings for the help bar (issue #28): the effective bindings of `bundleIdentifier`
    /// (the profile overlaid on the globals, or the globals alone). Entries the profile defines
    /// come first, then the remaining globals; each group in hint order (fewer directions first,
    /// then ↑ < ↓ < ← < →). Disabled built-in actions are left out. At most `limit` entries;
    /// `limit <= 0` gives `[]`. Linear in the number of bindings plus a sort; called once per show.
    public func helpBarBindings(
        forBundleIdentifier bundleIdentifier: String?,
        disabledActions: Set<GestureAction>,
        limit: Int
    ) -> [GestureBinding]
}
```

- **Logik:**
  1. `guard limit > 0 else { return [] }`
  2. `let resolver = ActionResolver(bindings: bindings(forBundleIdentifier: bundleIdentifier), disabledActions: disabledActions)` – **vorher prüfen**, welcher `ActionResolver`-Init existiert ([ActionResolver.swift](../GestoCore/Sources/GestoCore/ActionResolver.swift)); falls `disabledActions` nur über eine Methode gesetzt wird (z. B. `apply`), diese nutzen. Nichts am Resolver ändern.
  3. `let all = resolver.continuations(of: .empty, limit: .max)`
  4. `let own = profile(forBundleIdentifier: bundleIdentifier)?.bindings.actions ?? [:]`
  5. `let ordered = all.filter { own[$0.gesture] != nil } + all.filter { own[$0.gesture] == nil }`
  6. `return Array(ordered.prefix(limit))`
- **Randfälle:** `nil`-Bundle-ID → globale; unbekannte Bundle-ID → globale; Groß-/Kleinschreibung egal (macht `ProfileCatalog`); vom Profil gebundene, abgeschaltete eingebaute Aktion fehlt.
- **Tests (`@Suite("Help bar selection") struct HelpBarSelectionTests`):** Katalog mit `ProfileCatalog.load(...)` oder dem Init, den bestehende `ProfileCatalogTests` verwenden (dort nachsehen und gleich bauen), global = `ActionMap.globalDefaults`.
  - `globalCatalogListsEnabledGlobalsInHintOrder`: unbekannte Bundle-ID → Gesten genau in der Reihenfolge, die `ActionResolver(map: .globalDefaults).continuations(of: .empty, limit: .max)` liefert; Erwartung als ausgeschriebene Gestenliste (aus dem Default-Map ablesen: ↓, ←, →, ↑↓, ↑←, ↑→, ↓→ – vor dem Schreiben gegen `ActionMap.globalDefaults` prüfen).
  - `nilBundleIdentifierGivesGlobals`
  - `profileEntriesComeFirst`: Profil `com.example.editor` mit `←` → Shortcut „Go Back“, `→↓` → Shortcut „Run in Terminal“ → Ergebnis beginnt mit `←`, `→↓`, danach die übrigen globalen in Hinweisreihenfolge; `←` kommt genau einmal vor.
  - `profileLookupIsCaseInsensitive`: `COM.EXAMPLE.EDITOR` liefert dasselbe.
  - `disabledBuiltInIsExcluded`: `[.undo]` → keine `↑←`.
  - `disabledBuiltInBoundByProfileIsExcluded`: Profil bindet eine eingebaute Aktion, die abgeschaltet ist → fehlt.
  - `systemFunctionGlobalsAreIncluded`: Katalog mit `replacingGlobal(ActionBindings.global(defaults: .globalDefaults, systemFunctions: [.volumeUp: Gesture([.up, .right, .down])]))` → enthält `.system(.volumeUp)` nach allen Zwei-Richtungs-Einträgen.
  - `limitCutsGlobalsBeforeProfileEntries`: Limit 3, Profil mit 2 Einträgen → beide + erste globale.
  - `@Test(arguments: [0, -1]) nonPositiveLimitGivesEmpty`.
- **Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test` (inkl. Plattform-Reinheitstest: kein AppKit-Import).
- **Commit:** `Select help bar bindings in GestoCore`
- **Akzeptanzkriterien:**
  - [ ] Signatur exakt
  - [ ] Tests grün

### Task 3: Reines Layout und Ereignismaske

- **Zweck & Ziel:** Fensterlose Layoutberechnung der Spalten und die Maske des Klick-Taps.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/HelpBarLayout.swift`
  - Ändern: `GestoMac/Sources/GestoMac/CGEventBridge.swift`
  - Ändern: `GestoMac/project.yml` (Test-Quelle `Sources/GestoMac/HelpBarLayout.swift`)
  - Testdateien: `GestoMac/Tests/GestoMacTests/HelpBarLayoutTests.swift` (neu), `GestoMac/Tests/GestoMacTests/CGEventBridgeTests.swift` (ergänzen)
- **Imports:** `HelpBarLayout.swift`: nur `import CoreGraphics`.
- **Schnittstellen:**

```swift
/// Panel-local frames (AppKit, y up) of the help bar entries (issue #28), filled column by
/// column, top to bottom. All values are whole points.
struct HelpBarLayout: Equatable {
    let contentSize: CGSize
    /// One frame per entry size, in input order.
    let entryFrames: [CGRect]

    static let rowsPerColumn = 3

    /// Entry i goes to column i / rowsPerColumn, row i % rowsPerColumn (row 0 on top). Column width
    /// is the widest entry of that column (rounded up), capped at
    /// floor((maximumWidth - 2 * paddingX - (columns - 1) * columnSpacing) / columns). Row height is
    /// the tallest entry (rounded up). Empty input gives a size of 2 * padding and no frames.
    static func make(
        entrySizes: [CGSize],
        rowsPerColumn: Int = HelpBarLayout.rowsPerColumn,
        paddingX: CGFloat,
        paddingY: CGFloat,
        columnSpacing: CGFloat,
        rowSpacing: CGFloat,
        maximumWidth: CGFloat
    ) -> HelpBarLayout
}
```

```swift
// in enum CGEventBridge
/// Event types of the help bar tap (issue #28): left and other button downs only. No moves, no
/// keys, no right button (the main tap reports trigger presses through `onTriggerPress`).
static let helpBarDismissEventMask: CGEventMask = {
    let types: [CGEventType] = [.leftMouseDown, .otherMouseDown]
    return types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
}()
```

- **Logik `make`:**
  1. `padX = ceil(paddingX)`, `padY = ceil(paddingY)`, `rows = max(1, rowsPerColumn)`.
  2. Leer → `HelpBarLayout(contentSize: CGSize(width: 2*padX, height: 2*padY), entryFrames: [])`.
  3. `columns = (count + rows - 1) / rows`; `usedRows = min(count, rows)`.
  4. `rowHeight = ceil(max height)`; `columnWidths[c] = ceil(max width der Einträge der Spalte c)`.
  5. `cap = floor((maximumWidth - 2*padX - CGFloat(columns - 1) * columnSpacing) / CGFloat(columns))`, `cap = max(cap, 0)`; `columnWidths[c] = min(columnWidths[c], cap)`.
  6. `height = 2*padY + CGFloat(usedRows)*rowHeight + CGFloat(usedRows - 1)*rowSpacing`; `width = 2*padX + sum(columnWidths) + CGFloat(columns - 1)*columnSpacing`.
  7. Frame i: `c = i / rows`, `r = i % rows`, `x = padX + sum(columnWidths[0..<c]) + CGFloat(c)*columnSpacing`, `y = height - padY - CGFloat(r+1)*rowHeight - CGFloat(r)*rowSpacing`, Breite `columnWidths[c]`, Höhe `rowHeight`.
- **Tests (`@Suite("Help bar layout")`):** Parameter in Tests: padding 16/10, columnSpacing 24, rowSpacing 4, maximumWidth 2000 (außer Kappungstest).
  - `singleEntryIsPadded`: (100×18) → size (132, 38), frame (16, 10, 100, 18).
  - `sevenEntriesFillThreeColumnsTopToBottom`: Frames 0–2 gleiches x, 3–5 gleiches größeres x, 6 drittes x und gleiches y wie 0; y(0) > y(1) > y(2).
  - `columnWidthIsTheWidestEntryOfItsColumn`: Spalte 0 Breiten [50, 80, 60] → Frames 0–2 Breite 80; Frame 3 x = 16 + 80 + 24.
  - `contentHeightIsThreeRowsForMoreThanTwoEntries`: 5 Einträge Höhe 18 → 10+3*18+2*4+10 = 82.
  - `contentHeightIsOneRowForOneEntry`.
  - `columnsAreCappedToTheMaximumWidth`: 6 Einträge Breite 500, maximumWidth 600 → `contentSize.width <= 600`, alle `frame.maxX <= contentSize.width - 16`.
  - `valuesAreWholePoints`: Größen 99.3×17.6 → alle Werte ganzzahlig.
  - `emptyInputGivesPaddingOnly`.
  - In `CGEventBridgeTests`: `helpBarMaskHasOnlyLeftAndOtherDown`: Bits für `.leftMouseDown`, `.otherMouseDown` gesetzt; nicht gesetzt für `.rightMouseDown`, `.rightMouseUp`, `.leftMouseUp`, `.leftMouseDragged`, `.otherMouseUp`, `.mouseMoved`, `.keyDown`, `.keyUp`.
- **Verifikation:** Mac-Tests-Befehl (siehe oben).
- **Commit:** `Add help bar layout and dismiss event mask`

### Task 4: `HelpBarController` mit Protokollen und Testdoubles

- **Zweck & Ziel:** Fensterloser Controller: Einblenden, Timer, Klick-Monitor, Ausblenden.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/HelpBarController.swift`
  - Erstellen: `GestoMac/Tests/GestoMacTests/HelpBarTestDoubles.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/HelpBarControllerTests.swift`
  - Ändern: `GestoMac/project.yml` (Test-Quelle `Sources/GestoMac/HelpBarController.swift`)
- **Imports:** `import GestoCore` (für `GestoSettings.defaultHelpBarDurationSeconds`). Kein AppKit.
- **Schnittstellen:**

```swift
/// Window side of the help bar. Implemented by the AppKit surface; faked in tests.
@MainActor
protocol HelpBarSurface: AnyObject {
    /// Shows `lines` (1...HelpBarController.maximumEntries) at the bottom of the screen with the pointer.
    func show(_ lines: [String])
    func hide()
}

/// Watches left and other mouse-button downs anywhere, without swallowing them. Exists only while started.
@MainActor
protocol MouseDownMonitor: AnyObject {
    /// Starts watching. `onMouseDown` runs on the main actor for every left/other down and when
    /// macOS disables the tap. Already started: only the handler is replaced. `false` if the tap
    /// could not be created.
    @discardableResult
    func start(_ onMouseDown: @escaping @MainActor () -> Void) -> Bool
    /// Stops watching. Safe inside the callback (removal is deferred). Idempotent.
    func stop()
}

/// Help bar at the bottom of the screen (issue #28): shows lines, hides after `displayDuration`
/// or on any left/other click. Owns no windows; no timer and no tap while hidden.
@MainActor
final class HelpBarController {
    static let maximumEntries = 12
    /// Applied on the next `show`; a visible bar keeps its timer.
    var displayDuration: Duration = .seconds(GestoSettings.defaultHelpBarDurationSeconds)
    private(set) var isVisible = false

    init(surface: any HelpBarSurface, timer: any OneShotTimer, mouseDownMonitor: any MouseDownMonitor)

    /// Empty `lines` hides. Otherwise shows the first `maximumEntries`, (re)starts the timer with
    /// `displayDuration` and starts the monitor if the bar was hidden.
    func show(_ lines: [String])
    /// No-op while hidden. Cancels the timer, stops the monitor, hides the surface.
    func hide()
}
```

- **Logik `show`:**
  1. `guard !lines.isEmpty else { hide(); return }`
  2. `surface.show(Array(lines.prefix(Self.maximumEntries)))`
  3. `if !isVisible { isVisible = true; mouseDownMonitor.start { [weak self] in self?.hide() } }` (Rückgabe ignorieren; Monitor loggt selbst).
  4. `timer.schedule(after: displayDuration) { [weak self] in self?.hide() }`
- **Logik `hide`:** `guard isVisible else { return }`; `isVisible = false`; `timer.cancel()`; `mouseDownMonitor.stop()`; `surface.hide()`.
- **Testdoubles (`HelpBarTestDoubles.swift`):**

```swift
@MainActor
final class RecordingHelpBarSurface: HelpBarSurface {
    enum Call: Equatable { case show([String]); case hide }
    var calls: [Call] = []
    func show(_ lines: [String]) { calls.append(.show(lines)) }
    func hide() { calls.append(.hide) }
}

@MainActor
final class FakeMouseDownMonitor: MouseDownMonitor {
    private(set) var starts = 0
    private(set) var stops = 0
    var failsToStart = false
    private var handler: (@MainActor () -> Void)?
    func start(_ onMouseDown: @escaping @MainActor () -> Void) -> Bool {
        starts += 1; handler = onMouseDown; return !failsToStart
    }
    func stop() { stops += 1; handler = nil }
    /// Calls the current handler, if any.
    func simulateMouseDown() { handler?() }
}
```

`ManualOneShotTimer` aus `FeedbackTestDoubles.swift` wiederverwenden.
- **Tests (`@MainActor @Suite("Help bar controller")`):**
  - `showPassesLinesStartsMonitorAndSchedulesDefaultDuration`: `calls == [.show(["a","b"])]`, `starts == 1`, `pendingDelay == .seconds(4)`, `isVisible`.
  - `emptyLinesShowNothing`: `calls == []`, `starts == 0`, `pendingDelay == nil`.
  - `emptyLinesHideAVisibleBar`: show, dann `show([])` → letzter Call `.hide`, `stops == 1`.
  - `linesAreCappedAtTwelve`: 15 Zeilen → `.show` mit 12.
  - `timerHidesTheBarAndStopsTheMonitor`: `fire()` → `.hide`, `stops == 1`, `!isVisible`.
  - `mouseDownHidesTheBarAndCancelsTheTimer`: `simulateMouseDown()` → `.hide`, `cancelCount >= 1`, `pendingDelay == nil`.
  - `secondShowReplacesContentRestartsTimerKeepsMonitor`: zwei `.show`, `starts == 1`, `pendingDelay` gesetzt.
  - `hideWhileHiddenIsANoOp`: `calls == []`, `stops == 0`.
  - `durationChangeAppliesToTheNextShow`: show, `displayDuration = .seconds(9)` → `pendingDelay == .seconds(4)`; hide, show → `.seconds(9)`.
  - `monitorFailureStillShowsAndTheTimerHides`: `failsToStart = true`, show → `.show`, `fire()` → `.hide`.
  - `staleMouseDownAfterHideDoesNothing`: show, hide, `simulateMouseDown()` → genau ein `.hide`.
- **Verifikation:** Mac-Tests-Befehl.
- **Commit:** `Add the help bar controller`

### Task 5: `SystemMouseDownMonitor` (zweiter Event-Tap)

- **Zweck & Ziel:** Echter Tap für Links/Andere-Down, nur zwischen `start` und `stop`, schluckt nie.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/SystemMouseDownMonitor.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/SystemMouseDownMonitorTests.swift`
  - Ändern: `GestoMac/project.yml` (Test-Quelle `Sources/GestoMac/SystemMouseDownMonitor.swift`)
- **Imports:** `import CoreGraphics`, `import os`.
- **Schnittstellen:**

```swift
/// Creates and removes the help bar tap. A seam so the lifecycle is testable without a real tap.
/// The token returned by `install` is opaque to the caller.
struct MouseDownTapDriver {
    let install: @MainActor (_ userInfo: UnsafeMutableRawPointer) -> AnyObject?
    let remove: @MainActor (AnyObject) -> Void
    /// Session tap, head insert, `.defaultTap` (Accessibility suffices; `.listenOnly` would need
    /// Input Monitoring), mask `CGEventBridge.helpBarDismissEventMask`, main run loop, common modes.
    static let system: MouseDownTapDriver
}

/// `MouseDownMonitor` on a session event tap that exists only while started (issue #28).
@MainActor
final class SystemMouseDownMonitor: MouseDownMonitor {
    init(driver: MouseDownTapDriver = .system)
    /// `true` while a tap is installed (also during a deferred removal).
    var isInstalled: Bool { tap != nil }
    func start(_ onMouseDown: @escaping @MainActor () -> Void) -> Bool
    func stop()
    /// Body of the C callback. Calls the handler for left/other down and for
    /// `tapDisabledByTimeout`/`tapDisabledByUserInput`; ignores everything else. Never swallows.
    func process(type: CGEventType)
}
```

- **Private Zustände:** `driver`, `tap: AnyObject?`, `handler: (@MainActor () -> Void)?`, `retainedSelf: Unmanaged<SystemMouseDownMonitor>?`, `isInCallback = false`, `static let logger = Logger(subsystem: "com.paulp143.gesto", category: "helpBar")`.
- **Logik:**
  - `start`: `handler = onMouseDown`; `if tap != nil { return true }`; `let retained = Unmanaged.passRetained(self)`; `tap = driver.install(retained.toOpaque())`; bei `nil`: `retained.release()`, `handler = nil`, `logger.error("Help bar event tap could not be created")`, `return false`; sonst `retainedSelf = retained`, `return true`.
  - `stop`: `handler = nil`; `if isInCallback { Task { [weak self] in self?.removeIfStopped() } } else { removeTap() }`.
  - `removeIfStopped`: `if handler == nil { removeTap() }` (ein `start` vor der verzögerten Entfernung behält den Tap).
  - `removeTap`: `guard let tap else { return }`; `self.tap = nil`; `driver.remove(tap)`; `retainedSelf?.release()`; `retainedSelf = nil`.
  - `process(type:)`: `switch type { case .leftMouseDown, .otherMouseDown, .tapDisabledByTimeout, .tapDisabledByUserInput: isInCallback = true; defer { isInCallback = false }; handler?() default: break }`.
  - C-Callback `private func mouseDownMonitorCallback(proxy:type:event:refcon:) -> Unmanaged<CGEvent>?`: `guard let refcon else { return passUnretained(event) }`; Monitor per `Unmanaged.fromOpaque(...).takeUnretainedValue()`; `MainActor.assumeIsolated { monitor.process(type: type) }` (nur `CGEventType` überquert die Grenze); immer `Unmanaged.passUnretained(event)` zurück. Synthetische Ereignisse nicht gesondert behandeln (ein synthetischer Links-Klick schließt ebenfalls; harmlos).
  - `.system`: wie `MenuTapDriver.system` ([MacGestureEventTap.swift:513-534](../GestoMac/Sources/GestoMac/MacGestureEventTap.swift)), aber Maske `CGEventBridge.helpBarDismissEventMask`, Callback `mouseDownMonitorCallback`, eigener privater Token-Typ `@MainActor private final class SystemMouseDownTap { let port: CFMachPort; let source: CFRunLoopSource }`.
- **Randfälle:** Entfernen im eigenen Callback nie synchron; doppeltes `stop` harmlos; Refcon bleibt gültig, weil `retainedSelf` erst beim tatsächlichen Entfernen freigegeben wird.
- **Tests (`@MainActor @Suite("System mouse-down monitor")`, Fake-Driver wie `FakeMenuTapDriver` in [MacGestureEventTapMenuTapTests.swift:6-22](../GestoMac/Tests/GestoMacTests/MacGestureEventTapMenuTapTests.swift)):**
  - `startInstallsOnce`: `installs == 1`, `isInstalled`.
  - `startTwiceInstallsOnceAndReplacesTheHandler`: zweiter Handler wird bei `process(type: .leftMouseDown)` aufgerufen, erster nicht.
  - `stopRemovesTheTap`: `removes == 1`, `!isInstalled`.
  - `stopWhileStoppedDoesNothing`: `removes == 0`.
  - `failedInstallReturnsFalse`: `start` → `false`, `!isInstalled`; `process(type: .leftMouseDown)` ruft nichts.
  - `@Test(arguments: [CGEventType.leftMouseDown, .otherMouseDown]) leftAndOtherDownCallTheHandler`.
  - `@Test(arguments: [CGEventType.rightMouseDown, .mouseMoved, .keyDown, .leftMouseUp]) otherEventsAreIgnored`.
  - `@Test(arguments: [CGEventType.tapDisabledByTimeout, .tapDisabledByUserInput]) tapDisabledCallsTheHandler`.
  - `stopInsideTheCallbackIsDeferred` (async): Handler ruft `monitor.stop()`; nach `process` → `removes == 0`; nach zwei `await Task.yield()` → `removes == 1`.
  - `restartBeforeTheDeferredRemovalKeepsTheTap` (async): Handler ruft `stop()`, danach sofort `start {}`; nach zwei Yields `removes == 0`, `installs == 1`.
- **Verifikation:** Mac-Tests-Befehl.
- **Commit:** `Add the mouse-down monitor for the help bar`

### Task 6: Haupt-Tap meldet Trigger-Druck (`onTriggerPress`)

- **Zweck & Ziel:** Jeder Rechts-Down (Geste, Aufnahme, App-Menü, Kontextmenü) kann die Leiste schließen.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/MacGestureEventTap.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/MacGestureEventTapTriggerPressTests.swift` (neu; liegt in `Tests/GestoMacTests`, wird per Ordner erfasst)
- **Änderung:**
  - Stored property: `/// Called for every trigger-button down, before the menu and the tracker see it. Must return quickly.` `private let onTriggerPress: @MainActor () -> Void`
  - Init-Parameter direkt **vor** `onGesture`: `onTriggerPress: @escaping @MainActor () -> Void = {},`; im Init zuweisen.
  - Erste Zeile in `process(_ event: PointerEvent)`: `if event.phase == .down, tracker.trigger.matches(event) { onTriggerPress() }` – vor `if menu.isEngaged`. Bestehenden Kommentar dort nicht entfernen.
- **Tests (`@MainActor @Suite("Event tap trigger press")`):** Tap mit `MacGestureEventTap(onTriggerPress: { count += 1 }, onGesture: { _ in })` (Zähler in einer `@MainActor final class Counter`), Events via `PointerEvent(.down, button: .secondary, at: GesturePoint(...))` an `process`.
  - `rightDownCallsOnTriggerPressOnce`.
  - `rightDragAndUpDoNotCall`.
  - `leftAndOtherDownDoNotCall`.
  - `triggerPressIsReportedWhileTheMenuIsOpen`: Menü öffnen wie in `MacGestureEventTapMenuTests` (dort Helper nachsehen und gleich aufbauen), danach Rechts-Down → Zähler erhöht.
  - `defaultIsANoOp`: Tap ohne `onTriggerPress`, Rechts-Down → kein Absturz, Entscheidung wie bisher (`.suppress`).
- **Verifikation:** Mac-Tests-Befehl; alle bestehenden `MacGestureEventTap*Tests` grün.
- **Commit:** `Report trigger presses from the event tap`

### Task 7: AppKit-Oberfläche der Hilfeleiste

- **Zweck & Ziel:** Panel, Labels und Platzierung auf dem Bildschirm mit dem Zeiger.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/OverlayPanel.swift` (Masken-Helfer)
  - Ändern: `GestoMac/Sources/GestoMac/AppKitGestureFeedbackSurface.swift` (`hudMaskImage` nutzt Helfer, Verhalten gleich, Doc-Kommentar behalten)
  - Erstellen: `GestoMac/Sources/GestoMac/AppKitHelpBarSurface.swift`
  - Testdateien: `GestoMac/Tests/GestoMacTests/AppKitHelpBarSurfaceTests.swift` (neu), `GestoMac/Tests/GestoMacTests/OverlayPanelTests.swift` (ergänzen)
  - Ändern: `GestoMac/project.yml` (Test-Quelle `Sources/GestoMac/AppKitHelpBarSurface.swift`)
- **Schnittstellen:**

```swift
// OverlayPanel
/// Black rounded rectangle for `NSVisualEffectView.maskImage`, stretchable through cap insets.
static func roundedMaskImage(cornerRadius: CGFloat) -> NSImage
```

Rumpf = bisheriger Closure-Rumpf aus [AppKitGestureFeedbackSurface.swift:183-194](../GestoMac/Sources/GestoMac/AppKitGestureFeedbackSurface.swift); dort danach `private static let hudMaskImage: NSImage = OverlayPanel.roundedMaskImage(cornerRadius: hudCornerRadius)`.

```swift
import AppKit

/// AppKit side of the help bar (issue #28): one click-through overlay panel with up to
/// `HelpBarController.maximumEntries` labels. Created on the first show, then only ordered out.
@MainActor
final class AppKitHelpBarSurface: HelpBarSurface {
    static let fontSize: CGFloat = 15
    static let paddingX: CGFloat = 16
    static let paddingY: CGFloat = 10
    static let columnSpacing: CGFloat = 24
    static let rowSpacing: CGFloat = 4
    static let bottomMargin: CGFloat = 24
    static let cornerRadius: CGFloat = 12

    private(set) var panel: OverlayPanel?
    private(set) var entryLabels: [NSTextField] = []

    func show(_ lines: [String])
    func hide()

    /// Visible frame of the screen with `pointer` (or the nearest one); `nil` without screens.
    static func visibleFrame(pointer: CGPoint, screenFrames: [CGRect], visibleFrames: [CGRect]) -> CGRect?
}
```

- **Logik `show`:**
  1. `let screens = NSScreen.screens`; `guard let visible = Self.visibleFrame(pointer: NSEvent.mouseLocation, screenFrames: screens.map(\.frame), visibleFrames: screens.map(\.visibleFrame)) else { return }`.
  2. `let panel = self.panel ?? makePanel()`.
  3. Für `i in entryLabels.indices`: `i < lines.count` → `stringValue = lines[i]`, `isHidden = false`; sonst `isHidden = true`.
  4. `let layout = HelpBarLayout.make(entrySizes: lines.indices.map { entryLabels[$0].intrinsicContentSize }, paddingX: Self.paddingX, paddingY: Self.paddingY, columnSpacing: Self.columnSpacing, rowSpacing: Self.rowSpacing, maximumWidth: visible.width)`; Frames zuweisen.
  5. `panel.setFrame(OverlayGeometry.hudFrame(contentSize: layout.contentSize, in: visible, bottomMargin: Self.bottomMargin), display: true)`.
  6. `if !panel.isVisible { panel.orderFrontRegardless() }`.
- **`makePanel`:** `OverlayPanel.make(contentRect: .zero)`; `NSVisualEffectView` mit `.hudWindow`, `.behindWindow`, `.active`, `maskImage = OverlayPanel.roundedMaskImage(cornerRadius: Self.cornerRadius)`, `autoresizingMask = [.width, .height]`; `HelpBarController.maximumEntries` Labels: `NSTextField(labelWithString: "")`, `.monospacedSystemFont(ofSize: Self.fontSize, weight: .regular)`, `.labelColor`, `.byTruncatingTail`, `setAccessibilityElement(false)`, `isHidden = true`; `panel.contentView = effect`; Felder speichern.
- **`hide`:** `panel?.orderOut(nil)`.
- **`visibleFrame`:** `guard let i = OverlayGeometry.indexOfScreen(containing: pointer, in: screenFrames), i < visibleFrames.count else { return nil }; return visibleFrames[i]`.
- **Tests:**
  - `OverlayPanelTests.roundedMaskStretchesWithCapInsets`: Radius 12 → `capInsets == NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)` (Felder einzeln vergleichen), `resizingMode == .stretch`.
  - `AppKitHelpBarSurfaceTests` (`@MainActor`, `NSApplication.shared` wie in [OverlayPanelTests.swift:8-11](../GestoMac/Tests/GestoMacTests/OverlayPanelTests.swift)):
    - `surfaceCreatesNothingBeforeTheFirstShow`: `panel == nil`, `entryLabels.isEmpty`.
    - `hidingAnIdleSurfaceIsSafe`.
    - `visibleFrameIsThatOfTheScreenWithThePointer`: zwei Bildschirme nebeneinander, Zeiger auf dem rechten → rechter visibleFrame.
    - `visibleFrameFallsBackToTheNearestScreen`.
    - `visibleFrameIsNilWithoutScreens`.
    - `showCreatesANonActivatingClickThroughPanelWithTwelveLabels`: `show(["a","b"])`; wenn `NSScreen.screens.isEmpty` → `panel == nil`, sonst `ignoresMouseEvents`, `!canBecomeKey`, `styleMask.contains(.nonactivatingPanel)`, `entryLabels.count == 12`, Labels 2…11 `isHidden`; am Ende `hide()`. Kein Test überspringen, nur verzweigte Erwartung.
- **Verifikation:** Mac-Tests-Befehl.
- **Commit:** `Add the AppKit help bar surface`

### Task 8: Einstellung im Tab „Allgemein“

- **Zweck & Ziel:** Stepper für die Anzeigedauer.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/SettingsModel.swift`
  - Ändern: `GestoMac/Sources/GestoMac/GeneralSettingsPane.swift`
  - Testdateien: `GestoMac/Tests/GestoMacTests/SettingsModelTests.swift` (ergänzen), `GestoMac/Tests/GestoMacTests/GeneralSettingsPaneTests.swift` (neu)
- **Schnittstellen:**

```swift
// SettingsModel
/// Binding target for the help bar duration in seconds (issue #28). Writing clamps and persists.
var helpBarDurationSeconds: Int {
    get { settings.helpBarDurationSeconds }
    set { store.update { $0.setHelpBarDuration(seconds: newValue) } }
}
```

```swift
// GeneralSettingsPane
static let helpBarHint = "So lange bleibt die Hilfeleiste am unteren Bildschirmrand stehen. Ein Klick schließt sie früher."
/// "Hilfeleiste: 1 Sekunde", "Hilfeleiste: 4 Sekunden".
static func durationText(seconds: Int) -> String {
    seconds == 1 ? "Hilfeleiste: 1 Sekunde" : "Hilfeleiste: \(seconds) Sekunden"
}
```

Neue `Section` **zwischen** „Gesten erkennen“ und „Bei Anmeldung starten“:

```swift
Section {
    Stepper(value: $settings.helpBarDurationSeconds, in: GestoSettings.helpBarDurationRange) {
        Text(Self.durationText(seconds: settings.helpBarDurationSeconds))
    }
    Text(Self.helpBarHint)
        .font(.callout)
        .foregroundStyle(.secondary)
}
```

`GeneralSettingsPane.swift` braucht dafür `import GestoCore` (prüfen, ob schon vorhanden). Doc-Kommentar des Structs um „help bar duration (issue #28)“ ergänzen, nicht kürzen.
- **Tests:**
  - `SettingsModelTests` (bestehende Doubles aus `SettingsTestDoubles.swift` nutzen): `helpBarDurationDefaultsToFour`; `writingHelpBarDurationPersistsAndClamps` (20 → Modell und Speicher 15); `helpBarDurationChangeIsForwardedOnce` (`onChange` genau einmal mit Dauer 7).
  - `GeneralSettingsPaneTests` (`@Suite("General settings pane")`): `durationTextUsesSingularForOne`; `@Test(arguments: [4, 15]) durationTextUsesPluralOtherwise`.
- **Verifikation:** Mac-Tests-Befehl.
- **Commit:** `Add the help bar duration to the General tab`

### Task 9: Verdrahtung im AppDelegate und Debug-Menüpunkt

- **Zweck & Ziel:** Einstiegspunkt für #29 und manueller Auslöser.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/AppDelegate.swift`
  - Ändern: `GestoMac/Sources/GestoMac/StatusMenu.swift`
  - Ändern: `GestoMac/Sources/GestoMac/GestoApp.swift`
- **AppDelegate:**

```swift
/// Help bar at the bottom of the screen (issue #28). Its window is created on the first show;
/// while hidden it has no timer and no event tap.
private lazy var helpBar = HelpBarController(
    surface: AppKitHelpBarSurface(),
    timer: TaskOneShotTimer(),
    mouseDownMonitor: SystemMouseDownMonitor()
)

/// Shows the effective gestures of `bundleIdentifier` in the help bar. Entry point for #29.
/// Does nothing while gestures are not running, a stroke is visible or the app menu is open.
func showHelpBar(for bundleIdentifier: String?) {
    guard statusModel.status == .running,
          !gestureFeedback.isStrokeVisible,
          eventTap?.isMenuOpen != true,
          let catalog = profileSwitcher?.catalog else { return }
    let settings = settingsModel.settings
    helpBar.displayDuration = .seconds(settings.helpBarDurationSeconds)
    helpBar.show(catalog.helpBarBindings(
        forBundleIdentifier: bundleIdentifier,
        disabledActions: settings.disabledActions,
        limit: HelpBarController.maximumEntries
    ).map(ActionPresentation.hintText(for:)))
}

/// Manual trigger (Debug status menu): on the next main-actor turn, after the menu closed,
/// for the frontmost app.
func showHelpBarForFrontmostApp() {
    Task { @MainActor [weak self] in
        self?.showHelpBar(for: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
    }
}
```

  - Im `MacGestureEventTap(...)`-Aufruf direkt vor `onGesture:` einfügen: `// Any right-button press (gesture, capture, app menu, context menu) closes the help bar.` `onTriggerPress: { [weak self] in self?.helpBar.hide() },`
  - In `controller.onStatusChange` ergänzen: `if status != .running { self?.helpBar.hide() }`.
  - Vorher prüfen: Name/Sichtbarkeit von `GestureFeedbackController.isStrokeVisible`, `MacGestureEventTap.isMenuOpen`, `ProfileSwitcher.catalog`, `GestureInputStatus.running`. Falls ein Symbol `private` ist, nur die Sichtbarkeit auf `internal`/`private(set)` anheben, keine Logik ändern.
- **StatusMenu:** in `StatusMenuContent` unter `let recording` (innerhalb `#if DEBUG`): `/// Shows the help bar for the frontmost app (issue #28, manual test until #29).` `let showHelpBar: () -> Void`. Im DEBUG-Block nach `StrokeRecordingMenuSection(...)`: `Button("Hilfeleiste zeigen", action: showHelpBar).disabled(model.status != .running)`.
- **GestoApp:** im `#if DEBUG`-Initialisierer nach `recording:` ergänzen: `showHelpBar: { appDelegate.showHelpBarForFrontmostApp() },`. Release-Zweig unverändert.
- **Tests:** keine neuen Unit-Tests (Verdrahtung); bestehende müssen grün bleiben.
- **Verifikation:** Mac-Tests-Befehl **und** Mac-Build-Befehl.
- **Commit:** `Wire the help bar into the app delegate`

### Task 10: Dokumentation

- **Betroffene Dateien:** `gesto_features.md` (Deutsch), `README.md` (bleibt Englisch, wie die Datei bisher ist).
- **`gesto_features.md`, Abschnitt „Design“** nach dem Punkt zu #27 einen Punkt ergänzen:
  „Hilfeleiste (Issue #28): Ein rahmenloses Fenster am unteren Rand des Bildschirms mit dem Mauszeiger zeigt bis zu 12 Gesten der wirksamen Belegung, Gesten des App-Profils zuerst, danach die globalen, jeweils in der Reihenfolge aus #27. Abgeschaltete Aktionen erscheinen nicht. Das Fenster wird nie aktiv und lässt Klicks durch. Es schließt sich nach der eingestellten Zeit (Standard 4 s, 1–15 s im Tab „Allgemein“), bei jedem Links- oder Mittelklick, bei einem Rechtsklick oder Gestenbeginn und wenn Gesten pausieren. Klicks sieht Gesto nur, solange die Leiste sichtbar ist, Mausbewegungen nie. Das automatische Einblenden kommt mit #29.“
- **`README.md`:** den Eintrag „help bar“ unter „Planned“ anpassen: Overlay vorhanden (Debug-Menüpunkt „Hilfeleiste zeigen“), automatisches Einblenden folgt (#29); in den Einstellungen die Dauer nennen. Bestehende Sätze nicht kürzen.
- **Verifikation:** Core- und Mac-Tests-Befehl erneut grün.
- **Commit:** `Document the help bar overlay`

### Task 11: Manuelle Prüfung am signierten Build (Nutzer)

Pflicht laut CLAUDE.md (neuer Event-Tap). In Xcode signiert starten, Accessibility erteilt:

- [X] Debug-Menü „Hilfeleiste zeigen“ in Finder, VS Code und einer App ohne Profil: richtige Zeilen, Profilgesten zuerst.
- [X] Schließt nach 4 s; Stepper auf 8 → nächstes Einblenden 8 s.
- [X] Schließt bei Linksklick (auch auf der Leiste; Klick erreicht die App darunter), Mittelklick, Rechtsklick, Gestenbeginn.
- [X] Mausbewegung lässt die Leiste stehen; Aktivitätsanzeige zeigt im Leerlauf keine CPU-Last.
- [X] Vordere App behält den Fokus (Tippen geht weiter).
- [X] Vollbild-App und Wechsel des Spaces; zweiter Bildschirm (Leiste auf dem mit dem Zeiger).
- [X] Pause im Menü blendet aus; bei offener Leiste pausieren → weg.

## Hinweis für #29 (kein Blocker)

Zeigt #29 die Leiste direkt nach einer Geste, die die App wechselt, kann sie die 0,6-s-Nachanzeige des HUD überlappen (`isStrokeVisible` ist dann schon `false`). #29 entscheidet, ob gewartet wird.
