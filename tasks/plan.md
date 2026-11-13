# Plan: Achtrichtungs-Erkennung im Menü (Issue #22, Teil von #21)

Branch: `feat/22-eight-direction-menu` (von `main`). Vor dem ersten Commit: `git config user.email` muss `283554802+paulp143@users.noreply.github.com` sein. `GestoMac/Signing.xcconfig` nie committen, nie `git add -A`, Dateien einzeln adden. `Gesto.xcscheme` nie stagen. `CLAUDE.md` nicht ändern.
Commit-Trailer: `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.
Alle Quelltexte, Tests und Kommentare auf Englisch. `gesto_features.md` auf Deutsch.

## Ziel

`GestoCore` erkennt für das App-Menü einen Vektor (Menümitte → Zeiger) in einem von acht 45°-Sektoren mit Toleranzband. Die vier Hauptrichtungen im normalen Modus bleiben unverändert.

Akzeptanzkriterien aus #22:
- Acht Sektoren à 45° mit Toleranzband, wie bei vier Richtungen.
- Die vier Hauptrichtungen bleiben im normalen Modus unverändert.
- Testpfade für alle acht Richtungen und Ecken.

Nicht Teil dieses Issues: Menü-Oberfläche (#24), Slot-Konfiguration (#23), Haltung der Auswahl über Zeit (Ursprung, Abwählen im Totbereich, gehört zu #24).

## Architekturentscheidung

**Option B: getrenntes Typ-Trio, keine bestehende Datei ändert sich.** Neu: `MenuDirection` (Enum, 8 Cases), `MenuDirectionConfiguration`, `MenuDirectionClassifier` (zustandslos, `previous` für Hysterese vom Aufrufer).

Begründung gegen Option A (Diagonalen als Cases in `Direction`):
- `ProfileDecoder.swift:111` würde `"upRight"` in App-Profilen akzeptieren und tote Bindungen erzeugen. `ProfileLoadError.swift:54` würde acht „bekannte“ Richtungen nennen.
- `GestureTests.swift:35` nagelt die vier Rohwerte fest. Ein Ändern widerspräche AK 2.
- `Gesture` und die Action-Map könnten Diagonalen enthalten, die Invariante „4 Richtungen im Normalmodus“ ginge im Typsystem verloren.
- Exhaustive Switches im Mac-Target brechen: `GesturePresentation.swift:6-11`, `GestureFeedbackController.swift:30,84-86`, `StrokeFeedback.swift:20`.
- Ein Modus-Zweig in `GestureRecognizer.swift:47-52,98` ändert genau den Hot Path, den AK 2 unverändert lassen will.

Weitere Entscheidungen:
- **D1** `MenuDirection` ohne `Codable`. Das Slot-Format legt #23 fest. Rohwerte sind trotzdem per Test festgenagelt.
- **D2** Case-Reihenfolge = Slot-Index, im Uhrzeigersinn ab `up`: `allCases[i].slotIndex == i`.
- **D3** Standard-Toleranz **5°** (Band/Halbsektor = 10/45 = 5/22,5, also proportional zu 4 Richtungen), Maximum **22°**. Mindestlänge 20 pt (eigene Konstante, nicht an `RecognizerConfiguration` gekoppelt).
- **D4** Exakter Gleichstand auf einer 22,5°-Grenze geht an die Hauptrichtung (analog zu `GestureRecognizer.swift:107`, dort horizontal).
- **D5** Keine Trigonometrie im Hot Path: `tan` nur in `MenuDirectionConfiguration.init`, Vergleich per vorberechneten Verhältnissen und Multiplikation.
- **D6** Testpfade werden deterministisch im Testcode erzeugt, keine JSON-Fixtures. Grund: `GestureFixture.expected` ist `[Direction]` (`GestureFixture.swift:8`), echte Menü-Aufnahmen gibt es erst mit #24. Abweichung von der CLAUDE.md-Regel „Fixtures mit aufgezeichneten Mausbahnen“ ist bewusst und im Abschlussbericht zu nennen. Ein `MenuFixture`-Typ wäre eine Scope-Erweiterung.
- **D7** `PlatformPurityTests.swift:52-70` prüft neue Dateien automatisch, kein neuer Reinheitstest nötig. GestoMac bindet GestoCore lokal ein (`project.yml:11-13`), kein `xcodegen generate` nötig.
- Verworfen: `atan2` mit Sektor-Index (Trigonometrie im Hot Path, ±π-Grenzfälle), generisches N-Richtungen-Enum, zustandsbehafteter Tracker (gehört zu #24).

## Algorithmus (verbindlich)

Statischer Kern, `a = |dx|`, `b = |dy|`:

```
h = dx >= 0 ? .right : .left
v = dy >= 0 ? .down  : .up
d = diagonal(h, v)                        // upRight, downRight, downLeft, upLeft per switch
if b <= a * cardinalRatio { return h }
if a <= b * cardinalRatio { return v }
if b >= a * diagonalRatio && a >= b * diagonalRatio { return d }
// Band um 22,5° (b < a) oder 67,5° (b >= a); Kandidaten (main, d)
let main = b < a ? h : v
if let previous, previous == main || previous == d { return previous }
return b < a ? (b <= a * boundaryRatio ? h : d)
             : (a <= b * boundaryRatio ? v : d)
```

Öffentlich vorgeschaltet: `guard dx.isFinite, dy.isFinite else { return nil }`, dann `guard dx*dx + dy*dy >= minimumLengthSquared else { return nil }` (positiv formuliert). Unter der Mindestlänge ist das Ergebnis `nil`, `previous` wird ignoriert.

Konstanten: `cardinalRatio = tan(22.5° − tol)`, `diagonalRatio = tan(22.5° + tol)`, `boundaryRatio = 2.0.squareRoot() - 1`. Für tol ≤ 22 ist `diagonalRatio < 1`, die Bänder liegen immer in einem Quadranten. Bei tol = 0 sind beide Verhältnisse gleich `boundaryRatio`, `previous` wirkt nicht.

## Befehle

- **CORE:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test 2>&1 | tail -15`
- **Filter:** `cd /Users/paul/projects/Gesto/GestoCore && swift test --filter MenuDirection 2>&1 | tail -15`
- **MAC:** `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build 2>&1 | tail -5`

Tests mit Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`, `@testable import GestoCore`). Der Performance-Test ist XCTest wie `RecognizerPerformanceTests.swift`. Winkelkonvention in Tests: θ mathematisch gegen den Uhrzeigersinn ab „rechts“, `dx = 100·cos θ`, `dy = −100·sin θ`. Tests dürfen `import Foundation`.

---

### Task 1: Typ `MenuDirection`

- **Zweck & Ziel:** Enum der acht Menürichtungen in Slot-Reihenfolge.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/MenuDirection.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/MenuDirectionTests.swift`
- **Imports & Abhängigkeiten:** keine Imports in der Quelldatei. Tests: `import Testing`, `@testable import GestoCore`.
- **Exakte Schnittstellen:**
  ```swift
  /// One of the eight menu directions (45° sectors). Screen coordinates, `y` grows downward.
  /// Case order equals slot order: clockwise starting at `up`.
  public enum MenuDirection: String, Sendable, CaseIterable {
      case up, upRight, right, downRight, down, downLeft, left, upLeft
      /// Slot position 0...7, clockwise from `up`. Equals the index in `allCases`.
      public var slotIndex: Int
      /// Arrow symbol: ↑ ↗ → ↘ ↓ ↙ ← ↖
      public var symbol: Character
      /// `true` for the four in-between directions.
      public var isDiagonal: Bool
      /// The main direction with the same name.
      public init(_ direction: Direction)
  }
  ```
- **Implementierungslogik:**
  1. Cases exakt in der angegebenen Reihenfolge.
  2. `slotIndex`, `symbol`, `isDiagonal` je als exhaustiver `switch` ohne `default`.
  3. `init(_ direction: Direction)`: exhaustiver `switch` über `Direction` (`.up → .up`, `.down → .down`, `.left → .left`, `.right → .right`).
- **Randfälle:** keine Arrays, kein Zugriff per Index. Kein `Codable` (D1).
- **Tests:**
  - `allCases.map(\.rawValue) == ["up","upRight","right","downRight","down","downLeft","left","upLeft"]`.
  - Für alle i: `allCases[i].slotIndex == i`.
  - Symbole `String(allCases.map(\.symbol)) == "↑↗→↘↓↙←↖"`.
  - `isDiagonal` genau für `upRight`, `downRight`, `downLeft`, `upLeft`.
  - Für jedes `d` in `Direction.allCases`: `MenuDirection(d).rawValue == d.rawValue` und `!MenuDirection(d).isDiagonal`.
- **Verifikationsbefehl:** Filter, dann CORE.
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] Alle Testfälle existieren und sind grün
  - [ ] Keine Warnungen, `Direction.swift` unverändert

### Task 2: `MenuDirectionConfiguration`

- **Zweck & Ziel:** Parameter Mindestlänge und Toleranzband mit vorberechneten Verhältnissen.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/MenuDirectionConfiguration.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/MenuDirectionConfigurationTests.swift`
- **Imports:** Quelle: `import Foundation // \`tan\` only. Available on all platforms via swift-corelibs-foundation.` (Wortlaut wie `RecognizerConfiguration.swift:1`). Tests: `import Foundation`, `import Testing`, `@testable import GestoCore`.
- **Exakte Schnittstellen:**
  ```swift
  public struct MenuDirectionConfiguration: Sendable, Equatable {
      public static let defaultMinimumLength: Double = 20
      public static let defaultBoundaryTolerance: Double = 5
      /// Largest accepted tolerance. 22.5° would shrink the main-direction core to the axis itself.
      public static let maximumBoundaryTolerance: Double = 22
      public static let `default` = MenuDirectionConfiguration()

      public let minimumLength: Double
      public let boundaryTolerance: Double
      let minimumLengthSquared: Double
      let cardinalRatio: Double      // tan(22.5° − tol)
      let diagonalRatio: Double      // tan(22.5° + tol)
      static let boundaryRatio: Double = 2.0.squareRoot() - 1   // tan(22.5°)

      public init(minimumLength: Double = MenuDirectionConfiguration.defaultMinimumLength,
                  boundaryTolerance: Double = MenuDirectionConfiguration.defaultBoundaryTolerance)
  }
  ```
- **Implementierungslogik:** Muster von `RecognizerConfiguration.swift:41-51`.
  1. `minimumLength` nicht endlich → 20, sonst `max(1, value)`.
  2. `boundaryTolerance` nicht endlich → 5, sonst auf `0...22` begrenzt.
  3. `minimumLengthSquared = length * length`.
  4. `cardinalRatio = tan((22.5 - tol) * .pi / 180)`, `diagonalRatio = tan((22.5 + tol) * .pi / 180)`.
- **Randfälle:** NaN, ±∞, negative Werte, 0.
- **Tests:**
  - Standardwerte: 20, 5, `minimumLengthSquared == 400`.
  - `cardinalRatio` ≈ 0,3152987888789835, `diagonalRatio` ≈ 0,5205670505517462, `boundaryRatio` ≈ 0,4142135623730951, jeweils Differenz `< 1e-12`.
  - Toleranz −1 → 0, 30 → 22, NaN und ∞ → 5.
  - Länge 0 → 1, −5 → 1, NaN und ∞ → 20.
  - Toleranz 0: beide Verhältnisse ≈ `boundaryRatio`.
  - `.default == MenuDirectionConfiguration()`.
- **Verifikationsbefehl:** Filter, dann CORE.
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] Alle Testfälle grün
  - [ ] Keine Warnungen

### Task 3: `MenuDirectionClassifier`

- **Zweck & Ziel:** Zustandslose Klassifikation eines Vektors in acht Sektoren mit Hysterese über `previous`.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/MenuDirectionClassifier.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/MenuDirectionClassificationTests.swift`
- **Imports:** Quelle keine. Tests: `import Foundation`, `import Testing`, `@testable import GestoCore`.
- **Exakte Schnittstellen:**
  ```swift
  public struct MenuDirectionClassifier: Sendable, Equatable {
      public let configuration: MenuDirectionConfiguration
      public init(configuration: MenuDirectionConfiguration = .default)
      /// `nil` if a component is non-finite or the vector is shorter than `minimumLength`.
      public func classify(dx: Double, dy: Double, previous: MenuDirection?) -> MenuDirection?
      /// Vector from `origin` to `point` (e.g. menu center to pointer).
      public func classify(from origin: GesturePoint, to point: GesturePoint, previous: MenuDirection?) -> MenuDirection?
      static func classify(dx: Double, dy: Double, previous: MenuDirection?,
                           cardinalRatio: Double, diagonalRatio: Double) -> MenuDirection
  }
  ```
- **Implementierungslogik:** Algorithmus aus Abschnitt „Algorithmus“. `from:to:` ruft `classify(dx: point.x - origin.x, dy: point.y - origin.y, previous:)`. Kein `sqrt`, kein `tan`, keine Allokation, kein Import.
- **Randfälle:** NaN, ±∞, Nullvektor, `-0.0`, sehr große endliche Werte (Überlauf `dx*dx → ∞` besteht die positive Längenprüfung korrekt), `previous` ignoriert unter Mindestlänge.
- **Tests (Standardkonfiguration, `previous = nil`, sofern nicht anders genannt):**

  | Fall | Eingabe | Erwartet |
  |---|---|---|
  | 8 Richtungen | (0,−100) (100,−100) (100,0) (100,100) (0,100) (−100,100) (−100,0) (−100,−100) | up upRight right downRight down downLeft left upLeft |
  | Sektormitten | θ = 0,45,…,315 | right upRight up upLeft left downLeft down downRight |
  | Band 22,5° | θ=20 bei prev nil/right/upRight/up/downRight | right/right/upRight/right/right |
  | | θ=25 bei prev nil/right/upRight/up/downRight | upRight/right/upRight/upRight/upRight |
  | Band 67,5° | θ=65 bei prev nil/right/upRight/up/downRight | upRight/upRight/upRight/up/upRight |
  | | θ=70 bei prev nil/right/upRight/up/downRight | up/up/upRight/up/up |
  | Alle 8 Grenzen (parametrisiert; A = Sektor bei c, B = bei c+45, g = c+22,5) | g−2 / g+2 ohne prev | A / B |
  | | g−2 prev B; g+2 prev A | B; A |
  | | g−6 prev B; g+6 prev A | A; B |
  | Exakte Grenze 22,5° | dx=100, dy=−(100·boundaryRatio) | right |
  | Exakte Grenze 67,5° | dx=100·boundaryRatio, dy=−100 | up |
  | Bandkante inklusiv | dx=100, dy=−(100·cardinalRatio), prev upRight | right |
  | | dx=100, dy=−(100·diagonalRatio), prev right | upRight |
  | Achsennähe | (1,−100) (−1,−100) (100,1e−4) (100,−1e−4) (−0.0,50) (50,−0.0) | up up right right down right |
  | prev kein Kandidat | (100,30) prev upRight / (100,40) prev upRight | right / right |
  | Mindestlänge | (19.99,0) (20,0) (12,16) (12,15.99) (15,−15) (14,−14) | nil right downRight nil upRight nil |
  | | Konfiguration minimumLength 50: (40,0) (50,0) | nil right |
  | Länge schlägt prev | (5,0) prev right | nil |
  | Null/NaN/∞ | (0,0) (.nan,0) (0,.nan) (.nan,.nan) (.infinity,0) (0,−.infinity) (.infinity,.infinity) (−.infinity,.nan) | jeweils nil |
  | Groß, endlich | (1e200,−1e200) (.greatestFiniteMagnitude,0) | upRight right |
  | Toleranz 0 | (100,−41) prev upRight / (100,−42) prev right / (41,−100) prev upRight / (42,−100) prev up | right / upRight / up / upRight |
  | `from:to:` | origin (10,10), point (110,−90) | upRight |
  | AK 2 | θ ∈ {−17,−10,0,10,17}+k·90, k=0…3, prev nil | gleich `MenuDirection(GestureRecognizer.classify(dx:dy:previous:nil, unambiguousRatio: RecognizerConfiguration.default.unambiguousRatio))` |

  Hinweis zur Tabelle „Toleranz 0“: Konfiguration `MenuDirectionConfiguration(boundaryTolerance: 0)`.
- **Verifikationsbefehl:** Filter, dann CORE.
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben, kein `import` in der Quelldatei
  - [ ] Alle Tabellenfälle als Tests, grün
  - [ ] Keine Warnungen

### Task 4: Pfadtests für alle acht Richtungen und Ecken

- **Zweck & Ziel:** AK 3: deterministische Pfade (D6) über Sektorwechsel, Ecken und Wackeln.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Tests/GestoCoreTests/MenuDirectionPathTests.swift`
- **Imports:** `import Foundation`, `import Testing`, `@testable import GestoCore`.
- **Hilfsfunktion im Test:** `func selections(along points: [GesturePoint], classifier: MenuDirectionClassifier = MenuDirectionClassifier()) -> [MenuDirection?]`. Der erste Punkt ist der Ursprung, für jeden weiteren Punkt wird `classify(from: origin, to: point, previous: letztes nicht-nil-Ergebnis)` aufgerufen. Hinweis: „previous“ ist das zuletzt zurückgegebene Ergebnis (auch `nil`), so wie es ein Aufrufer hält. Verwende das letzte Ergebnis unverändert.
- **Tests (Radius 100, Punkte in 1°-Schritten, Timestamp = Index · 0,008):**
  1. **Sweep gegen den Uhrzeigersinn**, θ = 0…360: Wechselpunkte (θ, neue Richtung): (0,right) (28,upRight) (73,up) (118,upLeft) (163,left) (208,downLeft) (253,down) (298,downRight) (343,right).
  2. **Sweep im Uhrzeigersinn**, θ = 0…−360: (0,right) (−28,downRight) (−73,down) (−118,downLeft) (−163,left) (−208,upLeft) (−253,up) (−298,upRight) (−343,right).
  3. **Pendeln:** 0→25→0 bleibt durchgehend `right`. 0→30→0: (0,right), (28,upRight), auf dem Rückweg (17,right), `upRight` hält bis 18°.
  4. **Ecke rechts, dann runter** (Ursprung (0,0), 10-pt-Schritte): x = 10 → nil (Länge 10), ab x = 20 `right` bis (100,50) (Winkel 26,6° im Band, Hysterese hält), ab (100,60) `downRight`, Endpunkt `downRight`.
  5. **Ecke links, dann hoch:** gespiegelt, `left` bis (−100,−50), ab (−100,−60) `upLeft`.
  6. **Strahlen mit Wackeln für alle 8 Richtungen:** r = 5…150 in Schritten von 5, senkrecht ±3 pt im Wechsel (gerade Indizes +3, ungerade −3). Unter r = 20 nil, danach immer die Zielrichtung, kein einziger Wechsel.
- **Randfälle:** Die Wechselpunkte in 1 und 2 liegen bei Grenze + Toleranz in Laufrichtung. Tests prüfen die Folge der Sektorwechsel (zusammengefasste Liste) und die θ des ersten Auftretens.
- **Verifikationsbefehl:** Filter `MenuDirectionPath`, dann CORE. Weicht ein Erwartungswert ab, ist zuerst der Test auf Rundungsfehler zu prüfen (z. B. Grenzen mit ±0,5° Spielraum), nie der Algorithmus ohne Rücksprache.
- **Akzeptanzkriterien:**
  - [ ] Alle sechs Pfadtests existieren und sind grün
  - [ ] Alle acht Richtungen und mindestens zwei Ecken sind abgedeckt

### Task 5: Performance-Test und Doku

- **Zweck & Ziel:** Budget < 1 ms pro 200-Punkte-Pfad, Doku der Parameter.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Tests/GestoCoreTests/MenuDirectionPerformanceTests.swift`
  - Ändern: `gesto_features.md` (Abschnitt „Erkennung“, Deutsch)
- **Imports:** `import XCTest`, `@testable import GestoCore`.
- **Logik Performance-Test (Muster `RecognizerPerformanceTests.swift:34-45`):** `final class MenuDirectionPerformanceTests: XCTestCase`. Kreis-Sweep mit 200 Punkten (vorberechnet, Radius 100, θ von 0 bis 360), `previous` durchgereicht. Test 1: Endergebnis stimmt (`right` bei θ ≈ 360 und `previous`-Kette), Punktzahl 200. Test 2: 1.000 Durchläufe, `ContinuousClock().measure`, `XCTAssertLessThan(elapsed / iterations, .milliseconds(1))`. Kein `measure`-Baseline-Test.
- **Doku:** In `gesto_features.md` unter „### Erkennung“ nach der Zeile „8 Richtungen im Menü.“ eine Zeile einfügen: „  - Menü: 8 Sektoren à 45°, Toleranzband ±5° (proportional zu ±10° bei 4 Richtungen), Mindestlänge 20 pt, Gleichstand an der Grenze geht an die Hauptrichtung. Umsetzung: `MenuDirectionClassifier` im Core (Issue #22).“ Keine anderen Zeilen ändern.
- **Verifikationsbefehl:** Filter `MenuDirectionPerformance`, dann CORE.
- **Akzeptanzkriterien:**
  - [ ] Beide Performance-Tests grün
  - [ ] Genau eine Zeile in `gesto_features.md` ergänzt

### Task 6: Abschlussprüfung

- **Zweck & Ziel:** Nachweis AK 2 und grüne Gesamtläufe.
- **Schritte:**
  1. CORE: `swift build` ohne Warnungen, `swift test` komplett grün (vorher 298 Tests, jetzt mehr).
  2. Nachweis AK 2: `cd /Users/paul/projects/Gesto && git diff --stat main -- GestoCore/Sources/GestoCore/Direction.swift GestoCore/Sources/GestoCore/GestureRecognizer.swift GestoCore/Sources/GestoCore/RecognizerConfiguration.swift GestoMac` muss leer sein. Bestehende Testdateien dürfen nicht verändert sein: `git diff --stat main -- GestoCore/Tests` zeigt nur die neuen `MenuDirection*`-Dateien.
  3. MAC-Build grün ohne Warnungen.
  4. Bericht: Testanzahl, D6-Abweichung (synthetische statt aufgezeichnete Pfade) und die Übergabe an #24 (Haltung der Auswahl, ggf. größerer Totbereich über `MenuDirectionConfiguration(minimumLength:)`) nennen.
- **Akzeptanzkriterien:**
  - [ ] Core- und Mac-Build ohne Warnungen, alle Tests grün
  - [ ] Diff-Nachweis AK 2 leer bzw. nur neue Dateien
  - [ ] Nur committen, wenn darum gebeten
