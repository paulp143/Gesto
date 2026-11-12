# Plan: Issue #8 – Mausbahnen aufzeichnen für Testfixtures

## 1. Kontext und Entscheidungen

**Ziel:** Echte Mausbahnen lassen sich lokal aufzeichnen und als JSON im Format der bestehenden Fixtures exportieren.

**Akzeptanzkriterien (Issue #8):**
1. Aufnahme ist nur nach ausdrücklichem Start durch den Nutzer aktiv.
2. Export als JSON im Format der bestehenden Fixtures, lokal, ohne Netzwerkzugriff.
3. Absolute Bildschirmkoordinaten werden vor dem Export entfernt.

**Vom Nutzer entschieden (2026-11-12):**
- Aufnahme **nur in Debug-Builds**. Alles in GestoMac steht hinter `#if DEBUG`. Das Release-Binary hat weder Menüeintrag noch Aufnahmepfad.
- Start/Stopp über einen **Umschalter im Statusmenü** („Mausbahnen aufzeichnen“ mit Häkchen) plus Zeile mit der Anzahl.
- `expected`/`expectedAction` werden aus dem **Erkennerergebnis vorbelegt**. Bei Fehlerkennung korrigiert der Entwickler die JSON-Datei von Hand.
- Beim Stopp wählt ein **Ordner-Dialog** (`NSOpenPanel`) das Ziel. Jeder Strich wird eine eigene Datei `recording_001.json`, `recording_002.json`, …

**Vom Planer entschieden:**
- Während der Aufnahme lösen erkannte Gesten **keine Aktion** aus (sonst feuert z. B. ⌘W beim Üben). Einfache Rechtsklicks werden weiter nachgespielt, Kontextmenüs funktionieren.
- **Abbrechen im Ordner-Dialog verwirft die Aufnahme.** Mausbahnen sind Verhaltensdaten; Verwerfen ist der datensparsame Standard, Neuaufnahme ist billig.
- Anonymisierung: Bounding-Box-Minimum wird auf (0, 0) verschoben (alle Werte ≥ 0 wie in den bestehenden Fixtures, kein `-0`). Zeitstempel relativ zum ersten Punkt (entfernt die Zeit seit Systemstart aus `CGEventBridge.swift:61`). Runden auf 2 (x/y) bzw. 3 (Zeit) Nachkommastellen wie `generate_fixtures.swift:42-45`.
- `expected`/`expectedAction` werden aus den **exportierten, gerundeten** Punkten berechnet. Jede exportierte Datei besteht `FixtureTests` damit per Konstruktion.
- Grenzen: `maximumStrokes = 50`, `maximumPointsPerStroke = 4096`. Ein zu langer Strich wird ganz verworfen; bei 50 Strichen werden weitere ignoriert und das Menü zeigt „(Maximum erreicht)“.
- Dateien werden mit `.withoutOverwriting` geschrieben. Nummerierung setzt nach der höchsten vorhandenen `recording_NNN` fort. Bestehende Dateien werden nie überschrieben.
- Der Test-Typ `PathFixture` wird durch den öffentlichen Core-Typ `GestureFixture` ersetzt. Tests und Recorder teilen damit ein Format. Ein Byte-Identitätstest sichert das Format gegen alle eingecheckten Fixtures ab.

**Architektur (Blueprint `code-architect`):**
- **GestoCore** (immer kompiliert, reine Datentransformation, läuft auf Linux):
  - `GestureFixture`: öffentlicher Codable-Fixture-Typ mit Anonymisierung und JSON-Kodierung.
  - `FixtureFileNaming`: reine Funktion für Dateinamen.
  - `StrokeRecorder`: Wertetyp-Puffer, gefüttert mit `(PointerEvent, StrokeDecision)`.
- **GestoMac** (alles `#if DEBUG`):
  - `MacGestureEventTap` hält ein optionales `StrokeRecorder` und füttert es in `process(_:)` nach `tracker.handle`. Kosten ohne Aufnahme: Release null, Debug ein Nil-Check.
  - `FixtureDirectoryWriter`: Datei-I/O.
  - `StrokeRecordingController`: `@Observable`, Zustand, Ordner-Dialog, Fehler-Alert.
  - `StrokeRecordingMenuSection`: Menü-UI in `StatusMenu.swift`.
- Die App ist nicht sandboxed (kein Entitlements-File in `project.yml`). `NSOpenPanel`-URLs brauchen keine Security-Scoped Bookmarks.

**Verworfen:** Recorder in `StrokeTracker` (Kosten im Kern-Hot-Path für alle); Beobachter-Objekt pro Event (Weak-Load + dynamischer Dispatch); Aufnahmezustand in `GestureStatusModel` (ändert Release-Modell); erster Punkt als Ursprung (negative Werte, `-0`); Zeitstempel-Dateinamen (verraten Aufnahmezeit); Lücken in der Nummerierung füllen; Writer im Kern (Dateisystem-Seiteneffekte); Puffer bei Abbrechen behalten.

**Bekannte Risiken:**
- Byte-Identität des JSON auf Linux (CI-Job `core-linux`, `swift:6.0`). Erwartet grün. Falls der Byte-Vergleich **nur auf Linux** fehlschlägt: Decode-Gleichheit bleibt unbedingt, nur der Byte-Vergleich bekommt `#if canImport(Darwin)` mit erklärendem Kommentar. Export läuft nur auf macOS.
- `NSOpenPanel` in einer `LSUIElement`-App: braucht `NSApp.activate()` und muss nach Ende des Menü-Trackings laufen (`Task { @MainActor }`).

**Branch:** PR #45 (#7) ist in `feat/4-macos-layer` gemergt. `feat/8-record-strokes` wird von `origin/feat/4-macos-layer` erstellt, der PR geht dorthin.

```bash
cd /Users/paul/projects/Gesto
git fetch origin
git checkout -b feat/8-record-strokes origin/feat/4-macos-layer
git config user.email   # muss 283554802+paulp143@users.noreply.github.com sein
```

**Konventionen:** Swift 6, strikte Concurrency, keine Warnungen, kein `@unchecked Sendable`/`nonisolated(unsafe)`. Code, Kommentare, Bezeichner Englisch; Menütexte Deutsch (wie `StatusMenu.swift`); Doku Deutsch (README Englisch). 4 Leerzeichen. Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`). **Nie Koordinaten loggen**, nur Anzahlen. Commits im Imperativ mit Suffix `(#8)`, ein Commit pro Task, Trailer `Co-Authored-By` laut Harness.

**Befehle:**

```bash
# Core
cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test
# App (XB-Kürzel unten)
cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate
xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test
```

Im Folgenden: `XB` = `xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO`.

`build/` ist in `.gitignore`. Nach `xcodegen generate` immer `project.pbxproj` und ggf. `xcshareddata/xcschemes/Gesto.xcscheme` mit committen.

**Hinweis zur Shell (zsh):** `echo ===` schlägt fehl (`=`-Expansion). Trenner als `echo '---'` schreiben.

## 2. Tasks

### Task 1: `GestureFixture` und Umstellung der Fixture-Tests

- **Zweck & Ziel:** Ein öffentlicher Core-Typ beschreibt das Fixture-Format, anonymisiert Rohpunkte und kodiert byte-identisch zu den eingecheckten Dateien.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/GestureFixture.swift`
  - Ändern: `GestoCore/Tests/GestoCoreTests/FixtureTests.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/GestureFixtureTests.swift`
- **Imports & Abhängigkeiten:**
  - `GestureFixture.swift`: `import Foundation // JSONEncoder/JSONDecoder and Data; available on Linux via swift-corelibs-foundation.` (Foundation ist im Purity-Test erlaubt, Vorbild `RecognizerConfiguration.swift:1`.)
  - Tests: `import Foundation`, `import Testing`, `@testable import GestoCore`.
- **Exakte Schnittstellen:**

```swift
import Foundation // JSONEncoder/JSONDecoder and Data; available on Linux via swift-corelibs-foundation.

/// A recorded or synthetic stroke with its expected recognition result. One JSON file per
/// fixture under Tests/GestoCoreTests/Fixtures. Exported recordings use relative coordinates
/// (bounding-box minimum at 0, 0) and timestamps starting at 0.
public struct GestureFixture: Codable, Sendable, Equatable {
    public var name: String
    public var expected: [Direction]
    /// Omitted from JSON when `nil` (synthesized `encodeIfPresent`).
    public var expectedAction: GestureAction?
    public var points: [GesturePoint]

    /// Multiplier for rounding x/y to 2 decimal places.
    public static let coordinateScale: Double = 100
    /// Multiplier for rounding timestamps to 3 decimal places.
    public static let timestampScale: Double = 1000

    public init(name: String, expected: [Direction], expectedAction: GestureAction?, points: [GesturePoint])

    /// Builds an anonymized fixture from raw screen points. `expected` and `expectedAction` are
    /// computed from the anonymized, rounded points, so the fixture is self-consistent.
    public init(
        name: String,
        recordedPoints: [GesturePoint],
        configuration: RecognizerConfiguration = .default,
        actionMap: ActionMap = .globalDefaults
    )

    /// Drops non-finite points, translates the bounding-box minimum to (0, 0), makes timestamps
    /// relative to the first remaining point (clamped to >= 0), rounds x/y to 2 and timestamps
    /// to 3 decimal places and normalizes -0 to 0. Empty input gives empty output.
    public static func anonymized(_ points: [GesturePoint]) -> [GesturePoint]

    /// Pretty-printed, key-sorted JSON identical to the committed fixtures (no trailing newline).
    public func encodedJSON() throws -> Data

    /// Decodes a fixture file.
    public static func decoded(from data: Data) throws -> GestureFixture
}
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. Memberwise-`init` setzt die vier Felder.
  2. `private static func rounded(_ value: Double, scale: Double) -> Double`: `let r = (value * scale).rounded() / scale; return r == 0 ? 0 : r` (entfernt `-0`).
  3. `anonymized`:
     1. `let finite = points.filter { $0.x.isFinite && $0.y.isFinite && $0.timestamp.isFinite }`.
     2. `guard let first = finite.first else { return [] }`.
     3. `minX = finite.map(\.x).min()!`, `minY` analog (sicher, da nicht leer; alternativ in einer Schleife ohne Force-Unwrap: Startwert `first.x`/`first.y`, dann `min`). **Schleife verwenden**, kein `!`.
     4. `t0 = first.timestamp`.
     5. Für jeden Punkt: `GesturePoint(x: rounded(p.x - minX, scale: coordinateScale), y: rounded(p.y - minY, scale: coordinateScale), timestamp: rounded(max(0, p.timestamp - t0), scale: timestampScale))`.
  4. `init(name:recordedPoints:configuration:actionMap:)`:
     1. `let points = Self.anonymized(recordedPoints)`.
     2. `let gesture = GestureRecognizer.recognize(points, configuration: configuration)`.
     3. `self.init(name: name, expected: gesture.directions, expectedAction: actionMap.action(for: gesture), points: points)`.
  5. `encodedJSON()`: `let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; return try encoder.encode(self)`. Keine Zeilenumbrüche anhängen (Dateien enden mit `}` ohne `\n`).
  6. `decoded(from:)`: `try JSONDecoder().decode(GestureFixture.self, from: data)`.
  7. Kein eigenes `encode(to:)` schreiben; die synthetisierte Implementierung lässt `nil` weg.
- **Änderungen in `FixtureTests.swift`:**
  1. `PathFixture` (Zeilen 5-11) löschen.
  2. `Fixtures.load` gibt `GestureFixture` zurück und nutzt `GestureFixture.decoded(from: data)`.
  3. Neue Hilfsfunktion `static func data(_ name: String) throws -> Data` (liest die Datei); `load` nutzt sie.
  4. Neuer Test in `FixtureTests`:

```swift
/// Guards the shared format: re-encoding a committed fixture reproduces its bytes exactly.
@Test(arguments: Fixtures.names)
func reencodingMatchesCommittedBytes(name: String) throws {
    let data = try Fixtures.data(name)
    let fixture = try GestureFixture.decoded(from: data)
    #expect(try fixture.encodedJSON() == data)
}
```

  5. Doc-Kommentar über `Fixtures` bzw. dem ehemaligen `PathFixture` sinngemäß erhalten: „JSON fixtures (synthetic or recorded) are decoded as `GestureFixture`.“
- **Randfälle:** leere Eingabe → `[]`; NaN/∞ → Punkt verworfen (JSONEncoder würde sonst werfen); leicht fallende Zeitstempel → 0; Koordinaten nahe 0 → nie `-0`.
- **Konkrete Test-Spezifikation** (`GestureFixtureTests.swift`, `@Suite("Gesture fixture") struct GestureFixtureTests`):
  1. `anonymizedMovesBoundingBoxMinimumToOrigin`: `[(500, 800, 0), (700, 600, 0.008)]` → `[(0, 200, 0), (200, 0, 0.008)]`.
  2. `anonymizedMakesTimestampsRelativeToFirstPoint`: Zeitstempel `12345.678, 12345.686, 12345.694` → `0, 0.008, 0.016`.
  3. `anonymizedRoundsCoordinatesToTwoAndTimestampsToThreePlaces`: `(10.123456, 20.987654, 1.0)`, `(0, 0, 1.0123456)` → `(10.12, 20.99, 0)`, `(0, 0, 0.012)`.
  4. `anonymizedDropsNonFinitePoints`: Eingabe mit `.nan` in x und `.infinity` in y → nur die endlichen Punkte bleiben.
  5. `anonymizedNeverProducesNegativeZero`: zweiter Zeitstempel kleiner als der erste → `0`; `#expect(p.timestamp.sign == .plus)`; kodiertes JSON enthält nicht `"-0"`.
  6. `anonymizedEmptyInputGivesEmptyOutput`.
  7. `recordedInitPrefillsExpectedAndAction`: Strich hoch-dann-links (z. B. Wegpunkte `(3300, 2300) → (3300, 2150) → (3150, 2150)`, 30 Punkte je Bein, 8 ms) → `expected == [.up, .left]`, `expectedAction == .undo`.
  8. `recordedInitOmitsNilExpectedAction`: Strich nach rechts → `expectedAction == nil`; `String(decoding: try f.encodedJSON(), as: UTF8.self)` enthält nicht `expectedAction`.
  9. `recordedFixtureIsSelfConsistent`: `GestureRecognizer.recognize(f.points).directions == f.expected`.
  10. `encodeDecodeRoundTrip`: `GestureFixture.decoded(from: f.encodedJSON()) == f`.
  - Plus `reencodingMatchesCommittedBytes` (15 Fälle) in `FixtureTests.swift`.
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Commit:** `Add GestureFixture as shared fixture format (#8)`
- **Akzeptanzkriterien:**
  - [ ] Schnittstelle entspricht exakt der Signatur
  - [ ] Alle Testfälle existieren und sind grün, inklusive Byte-Identität für alle 15 Fixtures
  - [ ] Keine Warnungen; `PlatformPurityTests` grün

### Task 2: `FixtureFileNaming`

- **Zweck & Ziel:** Liefert fortlaufende, kollisionsfreie Dateinamen für exportierte Aufnahmen.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/FixtureFileNaming.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/FixtureFileNamingTests.swift`
- **Imports:** keine im Quelltext (kein Foundation nötig). Tests: `import Testing`, `@testable import GestoCore`.
- **Exakte Schnittstelle:**

```swift
/// File names (without extension) for exported recordings: recording_001, recording_002, ...
public enum FixtureFileNaming {
    public static let recordingPrefix = "recording_"

    /// `count` new names continuing after the highest `recording_<digits>` in `existing`
    /// (file names without extension). Never returns a name contained in `existing`.
    /// Numbers are zero-padded to 3 digits and grow beyond 999.
    public static func nextRecordingNames(count: Int, existing: Set<String>) -> [String]
}
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. `guard count > 0 else { return [] }`.
  2. `var highest = 0`. Für jeden Namen in `existing` mit `hasPrefix(recordingPrefix)`: `let suffix = name.dropFirst(recordingPrefix.count)`; nur wenn `!suffix.isEmpty && suffix.allSatisfy(\.isASCII) && suffix.allSatisfy(\.isNumber)`, dann `if let n = Int(suffix) { highest = max(highest, n) }`.
  3. `var names: [String] = []; names.reserveCapacity(count); var next = highest + 1`.
  4. Solange `names.count < count`: `let name = recordingPrefix + padded(next)`; `if !existing.contains(name) { names.append(name) }`; `next += 1`.
  5. `private static func padded(_ n: Int) -> String { let digits = String(n); return String(repeating: "0", count: max(0, 3 - digits.count)) + digits }`.
- **Randfälle:** `count <= 0` → `[]`; `recording_abc` und `recording_` ignoriert; Überlauf nicht relevant (max. 50 pro Export).
- **Konkrete Test-Spezifikation** (`@Suite("Fixture file naming")`):
  1. `emptyDirectoryStartsAtOne`: `count: 3, existing: []` → `["recording_001", "recording_002", "recording_003"]`.
  2. `continuesAfterHighestRecording`: `{"recording_001", "recording_007"}`, `count: 1` → `["recording_008"]`.
  3. `ignoresUnrelatedNames`: `{"right", "recording_abc", "recording_"}`, `count: 1` → `["recording_001"]`.
  4. `growsBeyondThreeDigits`: `{"recording_999"}`, `count: 2` → `["recording_1000", "recording_1001"]`.
  5. `zeroCountGivesNoNames`: `count: 0` und `count: -1` → `[]`.
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Commit:** `Add file naming for exported recordings (#8)`
- **Akzeptanzkriterien:**
  - [ ] Signatur exakt
  - [ ] 5 Tests grün
  - [ ] Keine Warnungen

### Task 3: `StrokeRecorder`

- **Zweck & Ziel:** Sammelt die rohen Punkte von Trigger-Strichen, die als Geste oder Überlauf enden, mit festen Speichergrenzen.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/StrokeRecorder.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/StrokeRecorderTests.swift`
- **Imports:** keine im Quelltext. Tests: `import Testing`, `@testable import GestoCore`.
- **Exakte Schnittstelle:**

```swift
/// Collects the raw points of trigger strokes for fixture export (issue #8).
///
/// Fed with every pointer event and the `StrokeDecision` that `StrokeTracker` returned for it.
/// Records only strokes whose up decision is `.deliver` or `.suppress` (overflow); clicks and
/// pass-through events are ignored. Appending does not allocate (buffer reserved once);
/// committing allocates once per stroke.
public struct StrokeRecorder: Sendable {
    /// Memory bounds of a recording.
    public struct Limits: Sendable, Equatable {
        /// Clamped to >= 1.
        public let maximumStrokes: Int
        /// Clamped to >= 2.
        public let maximumPointsPerStroke: Int

        public init(maximumStrokes: Int = 50, maximumPointsPerStroke: Int = 4096)

        public static let `default` = Limits()
    }

    public let limits: Limits
    /// Committed strokes with raw screen points. Never longer than `limits.maximumStrokes`.
    public private(set) var strokes: [[GesturePoint]]
    /// `true` between an accepted trigger down and the matching up or `cancelStroke()`.
    public private(set) var isStrokeActive: Bool

    /// Points of the active stroke. Capacity reserved once in `init`.
    private var current: [GesturePoint]
    /// `true` once the active stroke hit `maximumPointsPerStroke`; it is then discarded on up.
    private var currentExceededLimit: Bool

    public init(limits: Limits = .default)

    public var strokeCount: Int { strokes.count }
    public var isFull: Bool { strokes.count >= limits.maximumStrokes }

    /// Feeds one event and its decision. Returns `true` only when this event committed a stroke.
    @discardableResult
    public mutating func observe(_ event: PointerEvent, decision: StrokeDecision) -> Bool

    /// Discards the active stroke. Call wherever `StrokeTracker.cancel()` is called.
    public mutating func cancelStroke()
}
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. `Limits.init`: `self.maximumStrokes = max(1, maximumStrokes)`, `self.maximumPointsPerStroke = max(2, maximumPointsPerStroke)`.
  2. `init(limits:)`: `strokes = []`, `strokes.reserveCapacity(limits.maximumStrokes)`, `current = []`, `current.reserveCapacity(limits.maximumPointsPerStroke)`, `isStrokeActive = false`, `currentExceededLimit = false`.
  3. `observe` – `switch event.phase`:
     - `.down`: `guard case .suppress = decision else { return false }` (andere Tasten dürfen einen aktiven Strich nicht stören). `if isFull { isStrokeActive = false; return false }`. Sonst `current.removeAll(keepingCapacity: true)`, `currentExceededLimit = false`, `isStrokeActive = true`, `append(event.point)`, `return false`.
     - `.dragged`: `if isStrokeActive, case .suppress = decision { append(event.point) }`; `return false`.
     - `.up`: `guard isStrokeActive else { return false }`; `isStrokeActive = false`. `switch decision`: bei `.deliver` und `.suppress`: `append(event.point)`; `defer { current.removeAll(keepingCapacity: true) }`; `guard !currentExceededLimit, current.count >= 2 else { return false }`; `strokes.append(Array(current))`; `return true`. `default`: `current.removeAll(keepingCapacity: true)`; `return false`.
  4. `private mutating func append(_ point: GesturePoint)`: `guard point.x.isFinite, point.y.isFinite, point.timestamp.isFinite else { return }`; `guard current.count < limits.maximumPointsPerStroke else { currentExceededLimit = true; return }`; `current.append(point)`.
  5. `cancelStroke()`: `current.removeAll(keepingCapacity: true)`, `currentExceededLimit = false`, `isStrokeActive = false`.
  6. Entscheidungen immer per `switch`/`if case` prüfen, nie mit `==` (vergleicht sonst `Gesture`-Arrays).
  7. `strokes.append(Array(current))` kopiert explizit, damit `current` eindeutig besessen bleibt und seine Kapazität behält.
- **Randfälle:** Down nach verlorenem Up startet neu (Puffer geleert); NaN-Punkte übersprungen; Up ohne aktiven Strich ignoriert; voller Recorder ignoriert neue Downs.
- **Konkrete Test-Spezifikation** (`@Suite("Stroke recorder")`). Private Helfer `event(...)` und `stroke(_:steps:)` aus `StrokeTrackerTests.swift:4-30` kopieren. Zusätzlich:

```swift
/// Feeds `events` through a real tracker and the recorder; returns how many commits happened.
@discardableResult
private func feed(_ events: [PointerEvent], tracker: inout StrokeTracker, recorder: inout StrokeRecorder) -> Int
```

  1. `recordsDeliveredStrokeWithAllRawPoints`: `stroke([(100, 100), (300, 100)])` (11 Events) → 1 Strich mit 11 Punkten, Punkte gleich den Eingabepunkten.
  2. `recordsOverflowedStroke`: Zickzack mit > `maximumDirections` Richtungswechseln (z. B. 10 Wegpunkte rechts/links im Abstand 60 px) → Up-Entscheidung `.suppress`, 1 Strich.
  3. `ignoresClick`: Down und Up am selben Punkt → `.replayClick`, 0 Striche, `isStrokeActive == false`.
  4. `ignoresPassThroughEvents`: Primärtasten-Strich (`button: .primary`) und sekundäre Drags ohne Down → 0 Striche.
  5. `downDuringActiveStrokeRestartsStroke`: Down, Drags, erneutes Down an anderer Stelle, dann vollständiger Strich nach rechts → 1 Strich, dessen erster Punkt das zweite Down ist.
  6. `cancelStrokeDiscardsActiveStroke`: Down, Drags, `cancelStroke()` + `tracker.cancel()`, dann Up → 0 Striche.
  7. `stopsAtMaximumStrokes`: `Limits(maximumStrokes: 2)`, drei Striche → 2 Striche, `isFull == true`.
  8. `discardsStrokeExceedingPointLimit`: `Limits(maximumPointsPerStroke: 5)`, Strich mit 11 Punkten → 0 Striche; danach Strich mit 5 Punkten (`steps: 4`, ein Bein von 200 px) → 1 Strich.
  9. `observeReturnsTrueOnlyOnCommit`: `feed` liefert 1 für einen Gesten-Strich, 0 für einen Klick.
  10. `limitsAreClamped`: `Limits(maximumStrokes: 0, maximumPointsPerStroke: 1)` → `1` und `2`.
  11. `defaultLimits`: `Limits.default` → `50` und `4096`.
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Commit:** `Add StrokeRecorder for fixture recording (#8)`
- **Akzeptanzkriterien:**
  - [ ] Signatur exakt
  - [ ] 11 Tests grün
  - [ ] Keine Warnungen

### Task 4: `FixtureDirectoryWriter` (macOS)

- **Zweck & Ziel:** Schreibt aufgenommene Striche als anonymisierte Fixture-Dateien in einen Ordner, ohne bestehende Dateien zu überschreiben.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/FixtureDirectoryWriter.swift` (ganze Datei in `#if DEBUG … #endif`)
  - Ändern: `GestoMac/project.yml` (Test-Target-Quellen)
  - Testdatei: `GestoMac/Tests/GestoMacTests/FixtureDirectoryWriterTests.swift` (ganze Datei in `#if DEBUG … #endif`)
- **Imports:** `import Foundation`, `import GestoCore`. Tests: `import Foundation`, `import GestoCore`, `import Testing`, `@testable import Gesto` **nicht** verwenden (kein Host); die Quelldatei wird direkt in das Test-Bundle kompiliert, Vorbild `ActionShortcutTests.swift`.
- **Exakte Schnittstelle:**

```swift
#if DEBUG
import Foundation
import GestoCore

/// Failure while exporting recordings. `writtenFiles` lists files written before the failure;
/// they are kept, nothing is deleted.
struct FixtureExportError: Error {
    let writtenFiles: [URL]
    let underlying: any Error
}

/// Writes recorded strokes as anonymized fixture JSON files, one file per stroke (issue #8).
enum FixtureDirectoryWriter {
    /// Lists `*.json` in `directory`, picks names via `FixtureFileNaming`, encodes each stroke
    /// with `GestureFixture(name:recordedPoints:)` and writes it with `.withoutOverwriting`.
    /// Stops at the first failure. Returns the written URLs in stroke order.
    static func write(
        _ strokes: [[GesturePoint]],
        to directory: URL,
        configuration: RecognizerConfiguration = .default,
        actionMap: ActionMap = .globalDefaults
    ) throws(FixtureExportError) -> [URL]
}
#endif
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. `let existing: Set<String>`: `do { try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }.map { $0.deletingPathExtension().lastPathComponent } } catch { throw FixtureExportError(writtenFiles: [], underlying: error) }` → in `Set`.
  2. `let names = FixtureFileNaming.nextRecordingNames(count: strokes.count, existing: existing)`.
  3. `var written: [URL] = []; written.reserveCapacity(strokes.count)`.
  4. Für `(stroke, name)` in `zip(strokes, names)`: `let url = directory.appendingPathComponent(name).appendingPathExtension("json")`; `do { let fixture = GestureFixture(name: name, recordedPoints: stroke, configuration: configuration, actionMap: actionMap); try fixture.encodedJSON().write(to: url, options: .withoutOverwriting); written.append(url) } catch { throw FixtureExportError(writtenFiles: written, underlying: error) }`.
  5. `return written`.
- **`project.yml`:** unter `GestoMacTests.sources` ergänzen: `- path: Sources/GestoMac/FixtureDirectoryWriter.swift`. Danach `xcodegen generate`.
- **Randfälle:** fehlender Ordner → Fehler mit `writtenFiles == []`; vorhandene Datei gleichen Namens (Race) → Fehler statt Überschreiben; leere `strokes` → `[]`, keine Datei.
- **Konkrete Test-Spezifikation** (`@Suite("Fixture directory writer")`). Temp-Ordner je Test: `FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)`, anlegen, im `defer` löschen. Strich-Helfer: Rechts-Strich mit Offset (2000, 1500), 30 Punkte, 8 ms, Zeitstempel ab 5000.
  1. `writesOneFilePerStroke`: 2 Striche → `recording_001.json`, `recording_002.json` existieren, Rückgabe in dieser Reihenfolge.
  2. `writtenFileIsAnonymizedFixture`: Datei dekodiert per `GestureFixture.decoded`; `name == "recording_001"`; `min x == 0`, `min y == 0`; erster Zeitstempel `0`; `expected == [.right]`.
  3. `neverOverwritesExistingFiles`: vorher `recording_001.json` mit Bytes `"keep"` anlegen → nach Export unverändert, neue Datei ist `recording_002.json`.
  4. `missingDirectoryThrowsWithNoWrittenFiles`: nicht existierender Pfad → `#expect(throws: FixtureExportError.self)`; per `do/catch` prüfen, dass `writtenFiles.isEmpty`.
  5. `emptyStrokesWriteNothing`: `[]` → Rückgabe leer, Ordner leer.
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && XB build && XB test`
- **Commit:** `Add fixture directory writer for recordings (#8)` (inkl. regeneriertem `Gesto.xcodeproj`)
- **Akzeptanzkriterien:**
  - [ ] Signatur exakt, Datei komplett in `#if DEBUG`
  - [ ] 5 Tests grün, bestehende App-Tests grün
  - [ ] Keine Warnungen

### Task 5: Aufnahme-Hook in `MacGestureEventTap`

- **Zweck & Ziel:** Der Event-Tap füttert während einer Aufnahme den `StrokeRecorder` und unterdrückt Aktionen; ohne Aufnahme bleibt der Hot Path unverändert.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/MacGestureEventTap.swift`
  - Ändern: `GestoMac/project.yml` (Test-Target-Quellen: `Sources/GestoMac/MacGestureEventTap.swift`, `Sources/GestoMac/CGEventBridge.swift`)
  - Testdatei: `GestoMac/Tests/GestoMacTests/MacGestureEventTapRecordingTests.swift` (ganze Datei in `#if DEBUG`)
- **Imports:** unverändert (`CoreGraphics`, `GestoCore`, `os`). Tests: `import GestoCore`, `import Testing`.
- **Exakte Schnittstellen (neu, im Klassenkörper):**

```swift
#if DEBUG
/// Active fixture recording (issue #8). `nil` when not recording, which is the only cost on
/// the hot path in Debug builds.
private var recorder: StrokeRecorder?
/// Called once per committed stroke while recording.
private var onRecordingProgress: (@MainActor (_ strokeCount: Int, _ isFull: Bool) -> Void)?

/// `true` while a fixture recording runs.
var isRecording: Bool { recorder != nil }

/// Starts recording trigger strokes. While recording, recognized gestures do not call
/// `onGesture`; click replay is unaffected. `onProgress` fires once per committed stroke.
/// No-op while already recording.
func startRecording(
    limits: StrokeRecorder.Limits = .default,
    onProgress: @escaping @MainActor (_ strokeCount: Int, _ isFull: Bool) -> Void
)

/// Ends the recording and returns the committed strokes (raw screen points, never logged).
/// Returns `[]` when not recording.
func stopRecording() -> [[GesturePoint]]
#endif
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. Properties und Methoden oben in einem `#if DEBUG`-Block nach `retainedSelf` (Zeile 20) einfügen.
  2. `startRecording`: `guard recorder == nil else { return }`; `recorder = StrokeRecorder(limits: limits)`; `onRecordingProgress = onProgress`.
  3. `stopRecording`: `let strokes = recorder?.strokes ?? []`; `recorder = nil`; `onRecordingProgress = nil`; `return strokes`.
  4. `process(_:)` ersetzen durch:

```swift
func process(_ event: PointerEvent) -> StrokeDecision {
    let decision = tracker.handle(event)
    #if DEBUG
    if recorder != nil {
        record(event, decision: decision)
        // While recording, gestures are captured but never trigger actions (issue #8).
        return decision
    }
    #endif
    if case .deliver(let gesture) = decision {
        onGesture(gesture)
    }
    return decision
}

#if DEBUG
/// Feeds the recorder and reports progress once per committed stroke.
private func record(_ event: PointerEvent, decision: StrokeDecision) {
    guard recorder?.observe(event, decision: decision) == true, let recorder else { return }
    onRecordingProgress?(recorder.strokeCount, recorder.isFull)
}
#endif
```

  5. Doc-Kommentar von `process` (Zeilen 77-78) ergänzen: „In Debug builds, delivery is skipped while a fixture recording runs.“ Bestehenden Text nicht kürzen.
  6. In `stop()` direkt nach `tracker.cancel()` und in `recoverFromDisabledTap` direkt nach `tracker.cancel()`: `#if DEBUG` / `recorder?.cancelStroke()` / `#endif`.
  7. `project.yml`: unter `GestoMacTests.sources` `Sources/GestoMac/MacGestureEventTap.swift` und `Sources/GestoMac/CGEventBridge.swift` ergänzen; `xcodegen generate`.
- **Randfälle:** `stop()` ohne laufenden Tap kehrt früh zurück (Zeile 64) – der Recorder bleibt dann unberührt, das ist korrekt. `start()` wird in Tests nie aufgerufen (kein Event-Tap, keine Berechtigung).
- **Konkrete Test-Spezifikation** (`@MainActor @Suite("Event tap recording")`). Tap: `MacGestureEventTap { gesture in delivered.append(gesture) }` mit einer lokalen `final class GestureLog { var gestures: [Gesture] = [] }` (`@MainActor`). Events über eigenen `stroke(_:)`-Helfer (wie in Task 3) erzeugen und mit `tap.process(_:)` füttern.
  1. `deliversGestureWhenNotRecording`: Rechts-Strich → 1 Geste geliefert.
  2. `doesNotDeliverGestureWhileRecording`: `startRecording` mit Fortschritts-Log; Rechts-Strich → 0 Gesten, Fortschritt `[(1, false)]`, Up-Entscheidung ist `.deliver`.
  3. `returnsReplayClickWhileRecording`: Klick (Down/Up am selben Punkt) → Up liefert `.replayClick`, Fortschritt leer.
  4. `stopRecordingReturnsStrokesAndRestoresDelivery`: aufnehmen, Strich, `stopRecording()` → 1 Strich, `isRecording == false`; weiterer Strich → 1 Geste geliefert.
  5. `disabledTapDiscardsRecordedStroke`: Down und Drags, `recoverFromDisabledTap(timedOut: true)`, Up → `stopRecording()` gibt `[]`.
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && XB build && XB test`
- **Commit:** `Record strokes in the event tap without triggering actions (#8)`
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt, Aufnahmecode nur in `#if DEBUG`
  - [ ] 5 Tests grün, bestehende Tests grün
  - [ ] Keine Warnungen, keine Logs im Hot Path

### Task 6: Controller, Menü und Verdrahtung

- **Zweck & Ziel:** Der Nutzer startet und stoppt die Aufnahme im Statusmenü; beim Stopp wählt er einen Ordner und bekommt die Dateien im Finder gezeigt.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/StrokeRecordingController.swift` (ganze Datei `#if DEBUG`)
  - Ändern: `GestoMac/Sources/GestoMac/StatusMenu.swift`, `GestoMac/Sources/GestoMac/AppDelegate.swift`, `GestoMac/Sources/GestoMac/GestoApp.swift`
  - Testdatei: keine (AppKit-Panel und Menü; manuelle Prüfung in Task 8)
- **Imports:** Controller: `import AppKit`, `import GestoCore`, `import Observation`, `import os`.
- **Exakte Schnittstelle Controller:**

```swift
#if DEBUG
import AppKit
import GestoCore
import Observation
import os

/// Debug-only owner of the fixture recording (issue #8): start, stop, folder choice, export.
@MainActor
@Observable
final class StrokeRecordingController {
    private(set) var isRecording = false
    private(set) var recordedStrokeCount = 0
    private(set) var isFull = false

    @ObservationIgnored private var tap: MacGestureEventTap?
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "recording")

    /// Menu binding target: setting `true` starts, setting `false` stops and exports.
    var isRecordingRequested: Bool {
        get { isRecording }
        set { newValue ? startRecording() : stopRecording() }
    }

    /// Connects the event tap once it exists (after launch). Toggling before that is a no-op.
    func attach(_ tap: MacGestureEventTap)

    private func startRecording()
    /// Stops the tap recording, resets the counters and, if strokes exist, schedules
    /// `export(_:)` on the next main-actor turn so it runs after menu tracking ended.
    private func stopRecording()
    /// Activates the app, asks for a folder, writes on OK, discards on Cancel.
    private func export(_ strokes: [[GesturePoint]])
    private func presentFailure(_ error: FixtureExportError, total: Int)
}
#endif
```

- **Schritt-für-Schritt-Implementierungslogik Controller:**
  1. `attach`: `self.tap = tap`.
  2. `startRecording`: `guard !isRecording else { return }`; `guard let tap else { Self.logger.error("Recording requested before the event tap exists"); return }`; `recordedStrokeCount = 0`; `isFull = false`; `tap.startRecording { [weak self] count, full in self?.recordedStrokeCount = count; self?.isFull = full }`; `isRecording = true`; `Self.logger.info("Recording started")`.
  3. `stopRecording`: `guard isRecording, let tap else { return }`; `let strokes = tap.stopRecording()`; `isRecording = false`; `recordedStrokeCount = 0`; `isFull = false`; `Self.logger.info("Recording stopped with \(strokes.count, privacy: .public) strokes")`; `guard !strokes.isEmpty else { return }`; `Task { @MainActor [weak self] in self?.export(strokes) }`.
  4. `export`: `NSApp.activate()`; `let panel = NSOpenPanel()`; `canChooseFiles = false`, `canChooseDirectories = true`, `canCreateDirectories = true`, `allowsMultipleSelection = false`, `prompt = "Speichern"`, `message = "Ordner für \(strokes.count) aufgezeichnete Mausbahnen wählen"`; `guard panel.runModal() == .OK, let directory = panel.url else { Self.logger.info("Recording discarded"); return }`; `do { let urls = try FixtureDirectoryWriter.write(strokes, to: directory); Self.logger.info("Exported \(urls.count, privacy: .public) fixtures"); NSWorkspace.shared.activateFileViewerSelecting(urls) } catch { presentFailure(error, total: strokes.count) }` (typed throws: `error` ist `FixtureExportError`).
  5. `presentFailure`: `Self.logger.error("Export failed after \(error.writtenFiles.count, privacy: .public) of \(total, privacy: .public) files")`; `let alert = NSAlert()`; `alert.alertStyle = .warning`; `alert.messageText = "Mausbahnen konnten nicht gespeichert werden"`; `alert.informativeText = "\(error.underlying.localizedDescription)\n\(error.writtenFiles.count) von \(total) Dateien wurden geschrieben."`; `alert.runModal()`.
- **`StatusMenu.swift`:**
  1. In `StatusMenuContent` zwischen `model` und `openSettings`: `#if DEBUG` / `let recording: StrokeRecordingController` / `#endif` (Trailing Closure in `GestoApp` bleibt gültig).
  2. In `body` direkt vor dem letzten `Divider()` (vor „Beenden“):

```swift
#if DEBUG
Divider()
StrokeRecordingMenuSection(controller: recording, canStart: model.status == .running)
#endif
```

  3. Neue View am Dateiende:

```swift
#if DEBUG
/// Debug-only menu section for recording test fixtures (issue #8).
struct StrokeRecordingMenuSection: View {
    @Bindable var controller: StrokeRecordingController
    /// Starting needs a running event tap; stopping is always possible.
    let canStart: Bool

    var body: some View {
        Toggle("Mausbahnen aufzeichnen", isOn: $controller.isRecordingRequested)
            .disabled(!canStart && !controller.isRecording)
        if controller.isRecording {
            Text(Self.countText(controller.recordedStrokeCount, isFull: controller.isFull))
        }
    }

    /// "1 Mausbahn aufgezeichnet", "3 Mausbahnen aufgezeichnet", plus " (Maximum erreicht)".
    static func countText(_ count: Int, isFull: Bool) -> String {
        let base = count == 1 ? "1 Mausbahn aufgezeichnet" : "\(count) Mausbahnen aufgezeichnet"
        return isFull ? base + " (Maximum erreicht)" : base
    }
}
#endif
```

- **`AppDelegate.swift`:**
  1. Nach `let statusModel = GestureStatusModel()` (Zeile 11): `#if DEBUG` / `/// Debug-only fixture recording (issue #8). Created with the delegate so the menu can bind before launch.` / `let strokeRecording = StrokeRecordingController()` / `#endif`.
  2. Direkt nach der Erzeugung von `source` (Zeilen 17-24): `#if DEBUG` / `strokeRecording.attach(source)` / `#endif`.
- **`GestoApp.swift`:** `StatusMenuContent(...)`-Aufruf (Zeilen 9-11) einrahmen:

```swift
#if DEBUG
StatusMenuContent(model: appDelegate.statusModel, recording: appDelegate.strokeRecording) {
    appDelegate.openAccessibilitySettings()
}
#else
StatusMenuContent(model: appDelegate.statusModel) {
    appDelegate.openAccessibilitySettings()
}
#endif
```

- **Randfälle:** Toggle vor Launch-Ende → No-op mit Log; Status nicht `.running` → Start deaktiviert, Stopp weiter möglich; 0 Striche → kein Dialog; Abbrechen → verworfen; Schreibfehler → Alert, geschriebene Dateien bleiben.
- **Verifikationsbefehle:**

```bash
cd /Users/paul/projects/Gesto/GestoMac
xcodegen generate
XB build && XB test
xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Release -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
# Release-Beweis: beide Befehle müssen Exit 0 liefern
! strings build/Build/Products/Release/Gesto.app/Contents/MacOS/Gesto | grep -q "Mausbahnen aufzeichnen"
! nm build/Build/Products/Release/Gesto.app/Contents/MacOS/Gesto | grep -q StrokeRecordingController
```

  Übrig gebliebene Core-Symbole (`StrokeRecorder`, `GestureFixture`) im Release sind zulässig.
- **Commit:** `Add debug menu to record and export strokes (#8)`
- **Akzeptanzkriterien:**
  - [ ] Debug- und Release-Build ohne Warnungen
  - [ ] Release-Binary enthält weder Menütext noch Controller-Symbol
  - [ ] Alle App- und Core-Tests grün

### Task 7: Doku

- **Zweck & Ziel:** README, Produktdoku und Generator-Kommentar beschreiben die Aufnahme.
- **Betroffene Dateien:**
  - Ändern: `README.md` (Englisch), `gesto_features.md` (Deutsch), `GestoCore/Scripts/generate_fixtures.swift` (nur Kopfkommentar Zeile 3)
- **Schritt-für-Schritt:**
  1. `README.md`: Absatz „Test paths live in … currently synthetic …“ samt Codeblock ersetzen durch einen Abschnitt „Test paths“: Fixtures liegen in `GestoCore/Tests/GestoCoreTests/Fixtures/`, synthetische werden mit dem bestehenden Befehl erzeugt (Codeblock behalten). Darunter Unterabschnitt „Recording real strokes (Debug builds only)“:
     - Menüeintrag „Mausbahnen aufzeichnen“ im Statusmenü, nur in Debug-Builds, nur nach ausdrücklichem Start.
     - Während der Aufnahme lösen Gesten keine Aktionen aus; Rechtsklicks funktionieren.
     - Beim Ausschalten Ordner wählen; je Strich eine Datei `recording_NNN.json`; nichts wird überschrieben; Abbrechen verwirft die Aufnahme.
     - Export ist lokal, ohne Netzwerk. Koordinaten relativ (Minimum 0, 0), Zeitstempel ab 0.
     - Grenzen: 50 Striche, 4096 Punkte pro Strich.
     - `expected`/`expectedAction` kommen aus dem Erkenner; bei Fehlerkennung von Hand korrigieren.
     - Übernehmen: Dateien nach `Fixtures/` kopieren, Namen in `Fixtures.names` (`FixtureTests.swift`) ergänzen, `swift test`.
  2. `gesto_features.md` unter Zeile 23 („Gestenerkennung testbar …“) Unterpunkt: „  - Aufzeichnung echter Mausbahnen nur in Debug-Builds: per Menü gestartet, lokal als JSON exportiert, ohne absolute Bildschirmkoordinaten (Issue #8).“
  3. `generate_fixtures.swift` Zeile 3 ersetzen durch: `// Real recordings come from the Debug-only recorder in GestoMac (menu item "Mausbahnen aufzeichnen"); see README.`
  4. `CLAUDE.md` **nicht** ändern (Zeile 25 „Geplant … `Tests/`“ ist nur ein Vorschlag an den Nutzer, siehe Abschnitt 4).
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Commit:** `Document stroke recording (#8)`
- **Akzeptanzkriterien:**
  - [ ] README Englisch, `gesto_features.md` Deutsch
  - [ ] Tests weiter grün

### Task 8: Manuelle Prüfung auf echtem Mac

Siehe Abschnitt 3. Ergebnisse in `tasks/todo.md` abhaken. Echte Aufnahmen als Fixtures einchecken ist Teil dieses Tasks (Schritt 10), Commit: `Add recorded stroke fixtures (#8)`.

## 3. Manuelle Prüfung (signierter Debug-Build mit Bedienungshilfen-Berechtigung)

1. Release-Build starten: Menü hat keinen Aufnahme-Eintrag.
2. Debug-Build: Eintrag ist beim Start aus. ↓→ schließt ein Fenster (⌘W wirkt).
3. Eintrag einschalten. In TextEdit ↓→ zeichnen: Fenster bleibt offen, Menü zeigt „1 Mausbahn aufgezeichnet“. Rechtsklick öffnet weiter das Kontextmenü, Zähler steigt nicht.
4. Kritzelei mit mehr als 8 Richtungswechseln: Zähler steigt.
5. Ausschalten: Ordner-Dialog erscheint im Vordergrund. Abbrechen: keine Dateien, ⌘W per Geste wirkt wieder.
6. Erneut aufnehmen, ausschalten, neuen Ordner wählen: `recording_001…N.json` erscheinen, Finder markiert sie. JSON prüfen: Koordinaten ≥ 0 mit Minimum 0, erster Zeitstempel 0, `expectedAction` fehlt bei ungebundenen Gesten.
7. Nochmals in denselben Ordner exportieren: Nummerierung läuft weiter, nichts überschrieben.
8. Schreibgeschützten Ordner wählen: Alert erscheint.
9. `log stream --predicate 'subsystem == "com.paulp143.gesto"'` während der Aufnahme: keine Koordinaten, nur Anzahlen.
10. Mindestens 5 echte Striche (left, up_left, up_right, down_right, up_down) als Fixtures übernehmen, sinnvoll umbenennen (z. B. `recorded_up_left.json`, `name`-Feld anpassen), in `Fixtures.names` eintragen, `swift test`. Die synthetischen Fixtures bleiben, weil sie deterministische Schwellen abdecken (`diagonal_ambiguous*`, `jitter`).

## 4. Offen für den Nutzer (nicht Teil des Plans)

- `CLAUDE.md` Zeile 25 sagt, `Tests/` für aufgezeichnete Mausbahnen sei noch nicht angelegt. Die Fixtures liegen in `GestoCore/Tests/GestoCoreTests/Fixtures/`. Anpassung nur nach ausdrücklicher Freigabe.
