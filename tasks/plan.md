# Plan: Issue #27 – Mögliche nächste Gesten in der Anzeige am unteren Rand

## Ziel

Während des Zeichnens zeigt die Anzeige am unteren Bildschirmrand wie bisher die Pfeile und den Aktionsnamen (z. B. `→ · Vorwärts`). **Zusätzlich** stehen darunter bis zu **drei mögliche nächste Gesten** mit ihrer Aktion. Das sind die Gesten der gerade wirksamen Belegung (aktives App-Profil über den globalen Gesten samt Systemfunktionen), die mit den bisher gezeichneten Richtungen beginnen und länger sind. Ausgewählt wird nicht nach Häufigkeit, sondern nach Nähe: kürzeste Fortsetzung zuerst.

Beispiel VS Code, nach `→`:

```
      → · Go Forward
  →↑ Duplicate Workspace
  →↓ Run in Terminal
```

Beispiel global, nach `↑`:

```
         ↑
  ↑↓ Einstellungen öffnen
  ↑← Rückgängig
  ↑→ Wiederholen
```

Akzeptanzkriterien aus dem Issue sind damit erfüllt: Die Logik „Profil → Liste aus Geste und Aktion“ liegt rein in `GestoCore` (`ActionResolver.continuations(of:limit:)`). Ohne Profil liefert der Resolver die globalen Gesten, weil `ProfileSwitcher` dann `catalog.globalBindings` einsetzt ([ProfileSwitcher.swift:33](../GestoCore/Sources/GestoCore/ProfileSwitcher.swift)).

## Entschiedene Regeln

| Punkt | Entscheidung | Begründung |
|---|---|---|
| Kandidaten | Gesten mit `directions.count > prefix.count` und gleichem Anfang | Die aktuelle Geste steht schon in der Hauptzeile |
| Abgeschaltete Aktionen | ausgeschlossen (nur `.builtIn` kann aus sein) | Ein Vorschlag, der nichts tut, führt in die Irre |
| Reihenfolge | 1. weniger Richtungen zuerst, 2. lexikografisch nach ↑ < ↓ < ← < → | Total und deterministisch. `ActionBindings.actions` ist ein Dictionary, die JSON-Reihenfolge ist verloren |
| Anzahl | höchstens 3 (`GestureFeedbackController.maximumHints`) | Vorgabe des Nutzers |
| Ungebundene aktuelle Geste (z. B. `↑`) | Hinweise werden trotzdem gezeigt | Gerade dort sind sie am nützlichsten |
| Zu viele Richtungen | nur `Zu viele Richtungen`, keine Hinweise | Es gibt keine Fortsetzung |
| Nach dem Loslassen (0,6 s) | nur Pfeile und Name, keine Hinweise | Die Geste ist fertig |
| Verworfen | sofort ausblenden (wie bisher) | unverändert |
| Aufnahme in den Einstellungen (`gestureCapture.isCapturing`) | keine Hinweise, Hauptzeile bleibt „Aufnahme“ | Es wird keine Aktion ausgelöst |
| Hinweistext | `"<Pfeile> <Titel>"`, z. B. `→↓ Run in Terminal` | Profiltitel bleiben wie im JSON (englisch), eingebaute Aktionen deutsch über `ActionPresentation` |
| Layout | Hauptzeile oben zentriert (28 pt), darunter die Hinweise (15 pt, monospaced, sekundäre Farbe), gemeinsam linksbündig, im selben HUD-Panel | Keine neuen Fenster, kein Timer, keine Animation |

Vom Beispiel des Nutzers weicht nur die Reihenfolge ab: In VS Code steht `→↑` vor `→↓` (feste Richtungsreihenfolge statt JSON-Reihenfolge).

## Performance

- Die Hinweise werden nur berechnet, **wenn eine Richtung hinzukommt** (höchstens 8 pro Strich), nicht bei jedem Mausereignis und nicht am Strichende.
- Pro Aufruf läuft eine lineare Suche über etwa 7 bis 15 Belegungen mit Präfixvergleich, danach wird eine Handvoll Treffer sortiert. Das kostet so viel wie die bestehende Erzeugung von `Gesture(directions)` und Label-String.
- AppKit: Die drei Hinweis-Labels entstehen einmal mit dem Panel. Pro neuer Richtung kommen höchstens 3 `stringValue`- und `intrinsicContentSize`-Aufrufe dazu.
- Es gibt keinen Cache. Der Resolver wird live gelesen, deshalb wirken Profilwechsel und Schalter sofort.
- Kein Logging der Hinweise, keine Koordinaten. Der Datenschutz ist nicht berührt.

## Abgelehnte Alternativen

- **Index Präfix → Hinweise im `ProfileSwitcher`:** Er müsste auch bei Schalteränderungen neu gebaut werden. Bei rund 15 Einträgen ist die lineare Suche billiger als die Pflege.
- **Logik auf `ActionBindings`:** Dort fehlt `disabledActions`.
- **Surface-API mit `HUDContent`-Struct:** bringt mehr Umbau in den Tests als ein zusätzlicher Parameter.
- **Hinweise auch während des Nachlaufs:** Die Geste ist dann schon abgeschlossen.

## Branch und Konventionen

- Neuer Branch `feat/27-gesture-hints` von `origin/feat/21-app-menu` (PR #81 ist dort gemerged, `main` noch nicht). PR nach `feat/21-app-menu`, Text mit `Closes #27`.
- Vor dem ersten Commit prüfen: `git config user.email` ist die GitHub-noreply-Adresse.
- Dateien einzeln adden. `GestoMac/Signing.xcconfig`, `Gesto.xcscheme` sowie die unversionierten Dateien `Gestura-settings.json`, `gesten-auswahl.md` und `gesten-standard-vorschlag.md` nie committen. `CLAUDE.md` nicht ändern.
- Ein Commit pro Task, Nachricht im Imperativ auf Englisch, Abschluss mit der Co-Authored-By-Zeile.
- Code, Kommentare und Tests auf Englisch, Einrückung 4 Leerzeichen, Swift Testing.
- Der alte Plan für #25 liegt in `tasks/archive/`.

## Verifikationsbefehle

```bash
# Core
cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test

# Mac (Tests, ohne Signierung)
cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test

# Mac (Build)
cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

`project.yml` muss nicht geändert werden. Alle geänderten Mac-Quelldateien außer `AppDelegate.swift` stehen bereits im Test-Target ([project.yml:83-103](../GestoMac/project.yml)), und es entsteht keine neue Mac-Datei. Die neue Core-Datei wird von SwiftPM automatisch erfasst.

---

### Task 1: Fortsetzungen im Core (`ActionResolver.continuations`) [erledigt]

- **Zweck & Ziel:** Aus der wirksamen Belegung die aktiven Gesten liefern, die einen Präfix verlängern, sortiert und begrenzt.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/GestureContinuations.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/GestureContinuationsTests.swift`
- **Imports & Abhängigkeiten:** Quelle ohne Import (nur Swift-Standardbibliothek). Test: `import Testing` und `@testable import GestoCore`.
- **Exakte Schnittstellen (vollständiger Dateiinhalt):**

```swift
/// One gesture with the action it triggers, for hint and help lists (issue #27).
public struct GestureBinding: Sendable, Equatable {
    public let gesture: Gesture
    public let action: BoundAction

    public init(gesture: Gesture, action: BoundAction) {
        self.gesture = gesture
        self.action = action
    }
}

extension ActionResolver {
    /// Enabled bindings whose gesture strictly extends `prefix`: more directions and the same
    /// leading directions. `prefix` itself and bindings of disabled built-in actions are left
    /// out. Ordered by direction count, then lexicographically with ↑ < ↓ < ← < →; at most
    /// `limit` entries. `prefix == .empty` lists every enabled binding. `limit <= 0` returns `[]`.
    ///
    /// Linear in the number of bindings plus a sort of the matches. The platform layer calls it
    /// at most once per added direction, never per pointer event.
    public func continuations(of prefix: Gesture, limit: Int) -> [GestureBinding] {
        guard limit > 0 else { return [] }
        let prefixDirections = prefix.directions
        var matches: [GestureBinding] = []
        for (gesture, action) in bindings.actions {
            guard gesture.directions.count > prefixDirections.count,
                  gesture.directions.starts(with: prefixDirections) else { continue }
            if case .builtIn(let builtIn) = action, disabledActions.contains(builtIn) { continue }
            matches.append(GestureBinding(gesture: gesture, action: action))
        }
        matches.sort { Gesture.precedesInHints($0.gesture, $1.gesture) }
        return Array(matches.prefix(limit))
    }
}

extension Gesture {
    /// Fixed order of hint lists: fewer directions first, then lexicographically by
    /// `Direction.hintRank`. Total for distinct gestures, so dictionary order never leaks.
    static func precedesInHints(_ lhs: Gesture, _ rhs: Gesture) -> Bool {
        if lhs.directions.count != rhs.directions.count {
            return lhs.directions.count < rhs.directions.count
        }
        return lhs.directions.lexicographicallyPrecedes(rhs.directions) { $0.hintRank < $1.hintRank }
    }
}

extension Direction {
    /// Position in hint lists: up 0, down 1, left 2, right 3.
    var hintRank: Int {
        switch self {
        case .up: 0
        case .down: 1
        case .left: 2
        case .right: 3
        }
    }
}
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. Zuerst die Testdatei schreiben (Red), `swift test` muss mit Kompilierfehler scheitern.
  2. Quelldatei mit exakt obigem Inhalt anlegen (Green).
  3. `swift build && swift test`, alles grün.
- **Zu behandelnde Randfälle:** `limit <= 0` → `[]`. Leerer Präfix → alle aktiven Belegungen. `Gesture.empty` kommt in `ActionBindings` nie vor ([ActionBindings.swift:4-10](../GestoCore/Sources/GestoCore/ActionBindings.swift)). `.custom` und `.system` sind nie abgeschaltet.
- **Konkrete Test-Spezifikation** (`@Suite("Gesture continuations") struct GestureContinuationsTests`). Hilfsfunktion in der Datei:

```swift
private func custom(_ title: String) -> BoundAction {
    .custom(CustomAction(title: title, keys: KeyCombination(/* siehe unten */)))
}
```

  Vorher in `GestoCore/Sources/GestoCore/KeyCombination.swift` den öffentlichen Initializer nachlesen und eine gültige Kombination verwenden (z. B. wie in `CustomBindingResolutionTests.swift`). Nichts an `KeyCombination` ändern. Testfälle:
  1. `globalRightHasNoContinuations`: `ActionResolver(map: .globalDefaults).continuations(of: Gesture(.right), limit: 3) == []`.
  2. `globalUpListsSettingsUndoRedo`: Präfix `Gesture(.up)`, limit 3 → `[GestureBinding(gesture: Gesture(.up, .down), action: .builtIn(.openSettings)), GestureBinding(gesture: Gesture(.up, .left), action: .builtIn(.undo)), GestureBinding(gesture: Gesture(.up, .right), action: .builtIn(.redo))]`.
  3. `globalDownListsCloseWindow`: Präfix `Gesture(.down)` → `[GestureBinding(gesture: Gesture(.down, .right), action: .builtIn(.closeWindow))]`. Das eigene ↓ (`openAppMenu`) ist nicht enthalten.
  4. `exactGestureIsExcluded`: Präfix `Gesture(.up, .left)` → `[]`.
  5. `disabledBuiltInIsExcluded`: `ActionResolver(map: .globalDefaults, disabledActions: [.undo])`, Präfix `↑` → Gesten `[↑↓, ↑→]`.
  6. `customAndSystemAreIncludedShortestFirst`: `ActionResolver(bindings: ActionBindings([Gesture(.right): custom("Go Forward"), Gesture(.right, .down): custom("Run in Terminal"), Gesture(.right, .up): custom("Duplicate Workspace"), Gesture(.right, .down, .left): .system(.volumeUp)]))`, Präfix `→`, limit 3 → Gesten `[→↑, →↓, →↓←]` mit den passenden Aktionen.
  7. `limitCapsResult`: Belegungen `↑↓, ↑←, ↑→, ↑↓←, ↑←↓` (alle `.builtIn(.undo)`, Aktion egal), Präfix `↑`, limit 3 → `[↑↓, ↑←, ↑→]`. Zusätzlich `limit: 0` → `[]` und `limit: -1` → `[]`.
  8. `orderIsIndependentOfInsertionOrder`: Dieselben 5 Einträge aus Fall 7 einmal vorwärts und einmal rückwärts in ein Dictionary einfügen (Schleife über 20 Durchläufe, jedes Mal neu bauen). Jedes Ergebnis mit `limit: 5` ist identisch.
  9. `emptyPrefixListsAllEnabledInOrder`: `ActionResolver(map: .globalDefaults).continuations(of: .empty, limit: .max).map(\.gesture) == [↓, ←, →, ↑↓, ↑←, ↑→, ↓→]`.
  10. `nonPrefixMatchIsExcluded`: Belegung `[Gesture(.down, .right): custom("X")]`, Präfix `→` → `[]`.
  11. `profileOverlayIsUsed`: `let profile = ActionProfile(bundleIdentifier: "com.example.app", source: "test.json", bindings: ActionBindings([Gesture(.right, .down): custom("Run")]))`, `let catalog = ProfileCatalog(global: .globalDefaults, profiles: [profile])`. `ActionResolver(bindings: catalog.bindings(forBundleIdentifier: "com.example.app")).continuations(of: Gesture(.right), limit: 3)` enthält `→↓ custom("Run")`. Mit `forBundleIdentifier: nil` ergibt sich `[]`.
  12. `precedesInHintsRanksDirections` (parametrisiert oder als Einzeltest): `Gesture.precedesInHints(Gesture(.up), Gesture(.down))`, `(.down, .left)`, `(.left, .right)` sind `true`, umgekehrt `false`. `Gesture(.right)` vor `Gesture(.up, .down)`.
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Commit:** `Add gesture continuations to ActionResolver`
- **Akzeptanzkriterien:**
  - [ ] Signatur `continuations(of:limit:) -> [GestureBinding]` exakt wie oben
  - [ ] Alle 12 Testfälle existieren und sind grün, bestehende Tests grün
  - [ ] Kein Import von AppKit/SwiftUI (`PlatformPurityTests` grün), keine Warnungen

---

### Task 2: Controller reicht Hinweise an die Surface weiter

- **Zweck & Ziel:** `GestureFeedbackController` fragt bei jeder neuen Richtung die Hinweise ab und übergibt sie, höchstens 3, an die Surface. Bei Überlauf und Strichende übergibt er keine Hinweise.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/GestureFeedbackController.swift`
  - Ändern (nur Signatur): `GestoMac/Sources/GestoMac/AppKitGestureFeedbackSurface.swift`
  - Ändern: `GestoMac/Tests/GestoMacTests/FeedbackTestDoubles.swift`
  - Ändern: `GestoMac/Tests/GestoMacTests/OverlayPanelTests.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/GestureFeedbackControllerTests.swift`
  - Die Protokolländerung erzwingt alle fünf Dateien in einem Commit.
- **Imports:** unverändert (`import GestoCore`, `import Testing`).
- **Exakte Änderungen:**
  1. Protokoll `GestureFeedbackSurface`: Die Zeile `func setHUDText(_ text: String)` samt Doc-Kommentar wird ersetzt durch:
     ```swift
     /// Shows the HUD at the bottom of the stroke's screen: `text` on top and below it up to
     /// `GestureFeedbackController.maximumHints` hint lines (possible next gestures, issue #27).
     /// `hints == []` shows `text` alone.
     func setHUDText(_ text: String, hints: [String])
     ```
  2. In `GestureFeedbackController` nach `overflowText`:
     ```swift
     /// Most hint lines shown below the arrows (issue #27).
     static let maximumHints = 3
     ```
  3. Neue Property nach `label`:
     ```swift
     /// Lines for the possible next gestures below the arrows (issue #27). Called only when a
     /// direction is added, never per pointer event and not at the end of a stroke.
     private let hints: @MainActor (Gesture) -> [String]
     ```
  4. `init` bekommt nach `label` den Parameter `hints: @escaping @MainActor (Gesture) -> [String] = { _ in [] }` und setzt `self.hints = hints`.
  5. Überlauf (bisher `surface.setHUDText(Self.overflowText)`): `surface.setHUDText(Self.overflowText, hints: [])`.
  6. Neue Richtung (bisher `directions.append(direction)` und `surface.setHUDText(hudText(for: Gesture(directions)))`):
     ```swift
     directions.append(direction)
     let gesture = Gesture(directions)
     surface.setHUDText(hudText(for: gesture), hints: Array(hints(gesture).prefix(Self.maximumHints)))
     ```
  7. `.recognized` in `finish`: `surface.setHUDText(hudText(for: gesture), hints: [])`.
  8. `AppKitGestureFeedbackSurface.setHUDText(_ text: String)` wird umbenannt in `func setHUDText(_ text: String, hints: [String])`. Der Rumpf bleibt in diesem Task unverändert, `hints` wird noch ignoriert (Task 3 baut sie ein).
  9. `FeedbackTestDoubles.swift`: `case setHUDText(String)` wird zu `case setHUDText(String, hints: [String] = [])`. Die Methode wird zu `func setHUDText(_ text: String, hints: [String]) { calls.append(.setHUDText(text, hints: hints)) }`. Durch den Default-Wert kompilieren alle bestehenden Erwartungen `.setHUDText("→")` unverändert und bedeuten „ohne Hinweise“. Das ist korrekt, denn der Standard-Closure liefert `[]`.
  10. `OverlayPanelTests.swift`, Test `hidingAndDrawingIdleSurfaceIsSafe`: `surface.setHUDText("→")` wird zu `surface.setHUDText("→", hints: ["→↓ Test"])`. Die Erwartungen (`hudPanel == nil`) bleiben.
- **Randfälle:** Liefert der Closure mehr als 3 Zeilen, wird gekürzt. Bei Überlauf wird der Closure nicht aufgerufen. Bei Updates ohne neue Richtung wird er ebenfalls nicht aufgerufen.
- **Konkrete Test-Spezifikation** (neue Tests in `GestureFeedbackControllerTests`, im Suite-Struct `GestureFeedbackControllerTests`. Nicht in `TaskOneShotTimerTests` einfügen, dort stehen die Label-Tests. Bestehende Tests nicht ändern). Für die Aufrufzählung eine kleine Klasse in der Testdatei:
  ```swift
  @MainActor
  private final class HintRecorder {
      private(set) var queried: [Gesture] = []
      var lines: [String] = []
      func hints(for gesture: Gesture) -> [String] {
          queried.append(gesture)
          return lines
      }
  }
  ```
  Controller bauen mit `GestureFeedbackController(surface: surface, timer: ManualOneShotTimer(), hints: { recorder.hints(for: $0) })`.
  1. `addedDirectionShowsHints`: `recorder.lines = ["→↓ A"]`, erstes Update `→` → `surface.calls.last == .setHUDText("→", hints: ["→↓ A"])`.
  2. `hintsAreCappedAtMaximum`: `lines = ["a", "b", "c", "d", "e"]` → letzter Aufruf hat `hints: ["a", "b", "c"]`.
  3. `hintsReceiveMergedGesture`: Updates `→` (isFirst) und `↓` → `recorder.queried == [Gesture(.right), Gesture(.right, .down)]`.
  4. `hintsNotQueriedWithoutAddedDirection`: nach dem ersten Update ein Update ohne Richtung → `recorder.queried.count == 1`.
  5. `overflowShowsNoHints`: `lines = ["x"]`, Update `→`, dann Überlauf-Update → `surface.calls` enthält `.setHUDText(GestureFeedbackController.overflowText, hints: [])`, und `recorder.queried.count == 1`.
  6. `recognizedEndDropsHints`: `lines = ["x"]`, Update `→`, `calls.removeAll()`, `.end(.recognized(Gesture(.right)))` → `surface.calls == [.hideTrail, .setHUDText("→", hints: [])]` und `recorder.queried.count == 1`.
- **Verifikationsbefehl:** Mac-Test-Befehl (siehe oben), danach Core `swift test` (unverändert grün).
- **Commit:** `Pass gesture hints from the feedback controller to the HUD`
- **Akzeptanzkriterien:**
  - [ ] Protokoll und Controller-Init exakt wie spezifiziert
  - [ ] 6 neue Tests grün, alle bestehenden Feedback-Tests unverändert grün
  - [ ] Build ohne Warnungen

---

### Task 3: HUD-Layout mit Hinweiszeilen

- **Zweck & Ziel:** Eine reine Layoutfunktion berechnet Panelgröße und Labelrahmen. Die AppKit-Surface zeigt die Hinweise unter den Pfeilen an.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/OverlayGeometry.swift`
  - Ändern: `GestoMac/Sources/GestoMac/AppKitGestureFeedbackSurface.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/OverlayGeometryTests.swift`
- **Imports:** unverändert (`CoreGraphics` bzw. `AppKit`).
- **Exakte Schnittstellen**, in `OverlayGeometry.swift`: Das Struct steht auf Dateiebene vor `enum OverlayGeometry`, die Funktion im Enum direkt nach `hudFrame`.

```swift
/// Panel-local frames (AppKit, y up) of the bottom HUD: the title on top and the hint lines
/// below it (issue #27). All values are whole points.
struct HUDLayout: Equatable {
    let contentSize: CGSize
    let titleFrame: CGRect
    /// One frame per hint size, top to bottom.
    let hintFrames: [CGRect]
}
```

```swift
    /// Layout of the HUD content. Label sizes and paddings are rounded up, `maximumWidth` down.
    /// Width: the widest label plus `2 * paddingX`, at least `minimumWidth`, at most
    /// `maximumWidth`. Labels wider than the inner width are clamped (they truncate). The title
    /// is centered at the top; the hints follow below, `hintSpacing` apart, sharing one left edge
    /// so their monospaced arrows line up, the block centered but never left of `paddingX`.
    static func hudLayout(
        titleSize: CGSize,
        hintSizes: [CGSize],
        paddingX: CGFloat,
        paddingY: CGFloat,
        hintSpacing: CGFloat,
        minimumWidth: CGFloat,
        maximumWidth: CGFloat
    ) -> HUDLayout {
        let padX = paddingX.rounded(.up)
        let padY = paddingY.rounded(.up)
        let spacing = hintSpacing.rounded(.up)
        let titleWidth = titleSize.width.rounded(.up)
        let titleHeight = titleSize.height.rounded(.up)
        let hintWidths = hintSizes.map { $0.width.rounded(.up) }
        let hintHeights = hintSizes.map { $0.height.rounded(.up) }
        let widestHint = hintWidths.max() ?? 0

        let naturalWidth = max(minimumWidth.rounded(.up), max(titleWidth, widestHint) + 2 * padX)
        let width = max(0, min(naturalWidth, maximumWidth.rounded(.down)))
        let innerWidth = max(0, width - 2 * padX)
        let height = 2 * padY + titleHeight + hintHeights.reduce(0) { $0 + spacing + $1 }

        let clampedTitleWidth = min(titleWidth, innerWidth)
        let titleY = height - padY - titleHeight
        let titleFrame = CGRect(
            x: ((width - clampedTitleWidth) / 2).rounded(.down),
            y: titleY,
            width: clampedTitleWidth,
            height: titleHeight
        )

        let blockWidth = min(widestHint, innerWidth)
        let hintX = max(padX, ((width - blockWidth) / 2).rounded(.down))
        var y = titleY
        var hintFrames: [CGRect] = []
        hintFrames.reserveCapacity(hintSizes.count)
        for index in hintSizes.indices {
            y -= spacing + hintHeights[index]
            hintFrames.append(CGRect(x: hintX, y: y, width: min(hintWidths[index], innerWidth), height: hintHeights[index]))
        }
        return HUDLayout(
            contentSize: CGSize(width: width, height: height),
            titleFrame: titleFrame,
            hintFrames: hintFrames
        )
    }
```

- **Änderungen in `AppKitGestureFeedbackSurface.swift`:**
  1. Neue Konstanten bei den anderen `hud…`-Konstanten:
     ```swift
     private static let hudHintFontSize: CGFloat = 15
     private static let hudHintSpacing: CGFloat = 4
     ```
  2. Neue Property nach `hudLabel`:
     ```swift
     /// Hint lines below the arrows (issue #27), created once with the HUD panel.
     private var hudHintLabels: [NSTextField] = []
     ```
  3. In `makeHUDPanel()`: Nach `label.setAccessibilityElement(false)` die Zeile `label.lineBreakMode = .byTruncatingTail` ergänzen. Nach `effect.addSubview(label)` folgt:
     ```swift
     var hintLabels: [NSTextField] = []
     for _ in 0..<GestureFeedbackController.maximumHints {
         let hint = NSTextField(labelWithString: "")
         hint.font = .monospacedSystemFont(ofSize: Self.hudHintFontSize, weight: .regular)
         hint.textColor = .secondaryLabelColor
         hint.lineBreakMode = .byTruncatingTail
         hint.setAccessibilityElement(false)
         hint.isHidden = true
         effect.addSubview(hint)
         hintLabels.append(hint)
     }
     ```
     Danach, neben `hudLabel = label`, die Zeile `hudHintLabels = hintLabels`.
  4. Der Rumpf von `setHUDText(_ text: String, hints: [String])` wird komplett ersetzt:
     ```swift
     func setHUDText(_ text: String, hints: [String]) {
         guard hudVisibleFrame != .zero else { return }
         let panel = hudPanel ?? makeHUDPanel()
         guard let label = hudLabel else { return }
         label.stringValue = text
         var hintSizes: [CGSize] = []
         hintSizes.reserveCapacity(hudHintLabels.count)
         for (index, hintLabel) in hudHintLabels.enumerated() {
             if index < hints.count {
                 hintLabel.stringValue = hints[index]
                 hintLabel.isHidden = false
                 hintSizes.append(hintLabel.intrinsicContentSize)
             } else {
                 hintLabel.isHidden = true
             }
         }
         let layout = OverlayGeometry.hudLayout(
             titleSize: label.intrinsicContentSize,
             hintSizes: hintSizes,
             paddingX: Self.hudPaddingX,
             paddingY: Self.hudPaddingY,
             hintSpacing: Self.hudHintSpacing,
             minimumWidth: Self.hudMinimumWidth,
             maximumWidth: hudVisibleFrame.width
         )
         label.frame = layout.titleFrame
         for (index, frame) in layout.hintFrames.enumerated() {
             hudHintLabels[index].frame = frame
         }
         panel.setFrame(
             OverlayGeometry.hudFrame(contentSize: layout.contentSize, in: hudVisibleFrame, bottomMargin: Self.hudBottomMargin),
             display: true
         )
         if !panel.isVisible {
             panel.orderFrontRegardless()
         }
     }
     ```
     `hintFrames.count == hintSizes.count <= hudHintLabels.count`, der Indexzugriff ist also sicher.
  5. `hudFrame(contentSize:in:bottomMargin:)` bleibt unverändert.
- **Randfälle:** Mehr Hinweise als Labels → der Rest wird ignoriert. Ist der sichtbare Bereich schmaler als der Inhalt, wird gekürzt (Label mit Ellipse). Ohne Hinweise ist das Layout identisch mit dem bisherigen.
- **Konkrete Test-Spezifikation** (in `OverlayGeometryTests`, neuer Abschnitt `// MARK: - hudLayout`). Gemeinsame Parameter: `paddingX: 16, paddingY: 10, hintSpacing: 4, minimumWidth: 64`.
  1. `hudLayoutWithoutHintsMatchesSingleLine`: title 100×34, keine Hinweise, max 1000 → `contentSize == 132×54`, `titleFrame == (16, 10, 100, 34)`, `hintFrames == []`.
  2. `hudLayoutStacksHintsBelowTitle`: title 60×34, hints [200×18, 150×18], max 1000 → `contentSize == 232×98`, `titleFrame == (86, 54, 60, 34)`, `hintFrames == [(16, 32, 200, 18), (16, 10, 150, 18)]`.
  3. `hudLayoutClampsToMaximumWidth`: title 60×34, hints [200×18], max 120 → `contentSize == 120×76`, `hintFrames[0] == (16, 10, 88, 18)`, `titleFrame.minX == 30`.
  4. `hudLayoutAppliesMinimumWidth`: title 20×34, keine Hinweise, max 1000 → `contentSize == 64×54`, `titleFrame == (22, 10, 20, 34)`.
  5. `hudLayoutIsWholePoints`: title 60.4×33.2, hints [150.6×17.5], max 999.7 → `contentSize == 183×76`, `titleFrame == titleFrame.integral`, jeder Hinweisrahmen `== .integral`, `titleFrame == (61, 32, 61, 34)`, `hintFrames == [(16, 10, 151, 18)]`.
  6. `hudLayoutCentersNarrowHintBlock`: title 300×34, hints [100×18], max 1000 → `contentSize.width == 332`, `hintFrames[0].minX == 116`.
- **Verifikationsbefehl:** Mac-Test-Befehl, dazu der Build-Befehl.
- **Commit:** `Lay out gesture hints below the HUD arrows`
- **Akzeptanzkriterien:**
  - [ ] `HUDLayout` und `hudLayout(...)` exakt wie spezifiziert
  - [ ] 6 Layout-Tests grün, `OverlayPanelTests` grün (kein Panel auf leerer Surface)
  - [ ] Bestehende `hudFrame`-Tests unverändert grün

---

### Task 4: Hinweistext und Verdrahtung im AppDelegate

- **Zweck & Ziel:** Die Hinweiszeilen aus `ActionResolver.continuations` formatieren und an den Feedback-Controller anschließen.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/ActionPresentation.swift`
  - Ändern: `GestoMac/Sources/GestoMac/AppDelegate.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/ActionPresentationTests.swift`
- **Imports:** unverändert.
- **Exakte Schnittstellen:**
  1. In `ActionPresentation`, nach `title(for action: BoundAction)`:
     ```swift
     /// One hint line of the bottom HUD (issue #27): the arrows, a space, the action title,
     /// e.g. "→↓ Run in Terminal" or "↑← Rückgängig".
     static func hintText(for binding: GestureBinding) -> String {
         "\(binding.gesture.description) \(title(for: binding.action))"
     }
     ```
  2. In `AppDelegate`, im `lazy var gestureFeedback` nach `label:`:
     ```swift
     label: { [weak self] gesture in self?.feedbackLabel(for: gesture) },
     hints: { [weak self] gesture in self?.feedbackHints(for: gesture) ?? [] }
     ```
     Den Doc-Kommentar der Property um „and up to three possible next gestures (issue #27)“ ergänzen, nichts löschen.
  3. Neue Methode direkt nach `feedbackLabel(for:)`:
     ```swift
     /// Possible next gestures for the bottom HUD (issue #27): enabled bindings of the active
     /// profile, or of the globals without a profile, that extend `gesture`. Empty while the
     /// settings wait for a gesture to record.
     private func feedbackHints(for gesture: Gesture) -> [String] {
         if gestureCapture.isCapturing { return [] }
         guard let resolver = actionDispatcher?.resolver else { return [] }
         return resolver.continuations(of: gesture, limit: GestureFeedbackController.maximumHints)
             .map(ActionPresentation.hintText(for:))
     }
     ```
- **Randfälle:** Vor `applicationDidFinishLaunching` gibt es keinen Dispatcher, das Ergebnis ist dann `[]`. Während einer Aufnahme ist es ebenfalls `[]`.
- **Konkrete Test-Spezifikation** (`ActionPresentationTests`): Test `hintTextJoinsArrowsAndTitle`.
  - `GestureBinding(gesture: Gesture(.up, .left), action: .builtIn(.undo))` ergibt `"↑← Rückgängig"`.
  - `GestureBinding(gesture: Gesture(.down, .up), action: .system(.volumeUp))` ergibt `"↓↑ Lautstärke erhöhen"`.
  - Ein Custom-Binding mit Titel `"Run in Terminal"` auf `→↓` ergibt `"→↓ Run in Terminal"`. Die `CustomAction` wird so gebaut wie im bestehenden Test `boundActionTitles` derselben Datei.

  `AppDelegate` ist nicht im Test-Target. Seine Logik besteht nur aus den getesteten Bausteinen und wird manuell geprüft (Task 6).
- **Verifikationsbefehl:** Mac-Test-Befehl und Mac-Build-Befehl.
- **Commit:** `Show possible next gestures in the feedback HUD`
- **Akzeptanzkriterien:**
  - [ ] `hintText(for:)` und `feedbackHints(for:)` exakt wie spezifiziert
  - [ ] Test grün, Build ohne Warnungen

---

### Task 5: Dokumentation

- **Zweck & Ziel:** Produktumfang und README beschreiben die Hinweise.
- **Betroffene Dateien:**
  - Ändern: `gesto_features.md` (Deutsch)
  - Ändern: `README.md` (der Abschnitt ist englisch, also englisch bleiben)
- **Exakte Änderungen:**
  1. `gesto_features.md`, Abschnitt `## Design`: Direkt nach dem Punkt „Live-Rückmeldung beim Zeichnen: …“ einen neuen Punkt einfügen:
     „- Mögliche nächste Gesten (Issue #27): Während des Zeichnens stehen unter den Pfeilen bis zu drei Gesten, die die bisherige Richtungsfolge fortsetzen, jeweils mit ihrer Aktion. Quelle ist die wirksame Belegung (aktives App-Profil über den globalen Gesten samt Systemfunktionen, ohne Profil nur die globalen). Kürzeste Fortsetzung zuerst, bei gleicher Länge in der Reihenfolge ↑, ↓, ←, →. Abgeschaltete Aktionen erscheinen nicht. Nach dem Loslassen, bei zu vielen Richtungen und während einer Aufnahme in den Einstellungen gibt es keine Vorschläge. Berechnet wird nur, wenn eine Richtung hinzukommt.“
     Den Punkt „Hilfeleiste am unteren Bildschirmrand, sobald die App aktiviert wird …“ nicht ändern. Er gehört zu #29 und bleibt eine eigene, spätere Leiste.
  2. `README.md:18`: An den Satz „…shows the recognized directions as arrows plus the bound action“ wird „, and below it up to three possible next gestures from the active profile“ angehängt. Die Zeilen 27 und 230 bleiben unverändert.
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto && git diff --stat` (nur die zwei Doku-Dateien). Danach noch einmal Core `swift test` und Mac `test`, als Gesamtlauf vor der Übergabe.
- **Commit:** `Document the gesture hints`
- **Akzeptanzkriterien:**
  - [ ] Beide Dateien geändert, nichts gelöscht
  - [ ] Gesamtlauf Core und Mac grün

---

### Task 6: Manuelle Prüfung am signierten Build (Nutzer)

Mit Xcode signiert bauen und starten, Accessibility-Berechtigung muss aktiv sein:

- [ ] In VS Code `→` zeichnen und halten: Unter `→ · Go Forward` stehen `→↑ Duplicate Workspace` und `→↓ Run in Terminal`.
- [ ] In einer App ohne Profil (z. B. TextEdit) `↑` zeichnen: drei Hinweise `↑↓ Einstellungen öffnen`, `↑← Rückgängig`, `↑→ Wiederholen`.
- [ ] Im Tab „Gesten“ „Rückgängig“ abschalten: `↑←` verschwindet aus den Hinweisen.
- [ ] Eine Systemfunktion auf eine Geste mit drei Richtungen legen und deren erste Richtungen zeichnen: Der Hinweis erscheint.
- [ ] Während „Aufnehmen“ in den Einstellungen: Es erscheint nur „Aufnahme“, keine Hinweise.
- [ ] Mehr als 8 Richtungen kritzeln: nur „Zu viele Richtungen“.
- [ ] Nach dem Loslassen: 0,6 s nur eine Zeile, danach verschwindet die Anzeige.
- [ ] Kein spürbarer Verzug beim Zeichnen. In der Aktivitätsanzeige keine erhöhte CPU im Leerlauf.

## Risiken

- Das Panel ändert mitten im Strich seine Größe (z. B. von 3 auf 0 Hinweise). Es gibt keine Animation (`animationBehavior == .none`), das Springen ist nur optisch. Bei Störung kann später eine feste Höhe nachgezogen werden.
- `↓` öffnet beim Loslassen das App-Menü. Ein aktives `openAppMenu` erscheint auch dann als Hinweis, wenn keine App im Menü liegt. Das entspricht der Auflösung des Resolvers und wird bewusst nicht gesondert behandelt.

## Rollback

Jeder Task ist ein eigener Commit. `git revert` von Task 4 entfernt die Hinweise aus der App. Die Tasks 1 bis 3 sind ohne Verdrahtung wirkungslos (der Standard-Closure liefert `[]`).
