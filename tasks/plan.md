# Plan: Live-Rückmeldung beim Zeichnen (Spur + Richtungsanzeige)

Branch: `feat/gesture-trail-overlay` (von `origin/feat/4-macos-layer`, ohne Upstream). PR später gegen `feat/4-macos-layer`.
Vor dem ersten Commit: `git config user.email` = noreply-Adresse. `GestoMac/Signing.xcconfig` nie committen, nie `git add -A`.

## Ziel

1. **Spur:** Sobald die rechte Taste gehalten und die Maus aus dem Klickradius bewegt wird, folgt eine Linie dem Zeiger, beginnend am Down-Punkt. Beim Loslassen oder Abbruch verschwindet sie sofort. Ein reiner Rechtsklick zeigt nichts.
2. **Anzeige unten:** Ein kleines Panel unten mittig auf dem Bildschirm des Strichs zeigt live die erkannten Richtungen als Pfeile (`Direction.symbol`, wie `Gesture.description`). Nach einer erkannten Geste bleibt es 0,6 s mit der fertigen Geste stehen (ein One-Shot, keine Wiederholung), sonst verschwindet es sofort. Bei Overflow (> `maximumDirections`) zeigt es „Zu viele Richtungen“.

Nicht enthalten: Einstellungsschalter (kommt nach PR #58, um Konflikte in `GestoSettings` zu vermeiden), Aktionsname in der Anzeige, Liquid Glass (offene Produktentscheidung, Issues #37–#40). Issue #28 (Hilfeleiste) ist ein anderes Feature.

## Architekturentscheidungen

- **D1 Core liefert die Rückmeldung.** `StrokeTracker.handleWithFeedback(_:) -> StrokeOutcome` (Entscheidung + `StrokeFeedback`), O(1), ohne Allokation. `handle(_:)` delegiert, eine Codepfad, bestehende Tests unverändert.
- **D2 Richtungen als Delta** (`addedDirection: Direction?`, `isOverflowed`), kein Array-Export: verhindert Copy-on-Write pro Event.
- **D3 Begrenzte Spur** `StrokeTrail` in Core (nur `GesturePoint`/`Double`): Mindestabstand 3 pt, max. 512 Punkte; bei voll jede zweite behalten und Mindestabstand verdoppeln. Amortisiert O(1), Speicher begrenzt, Form bleibt erhalten.
- **D4 Mac-Naht:** optionaler `GestureFeedbackPresenter` im Init von `MacGestureEventTap` (Default `nil`). `.none` wird nicht weitergereicht. `stop()`, `recoverFromDisabledTap`, `stopRecording()` senden `.end(.discarded)`.
- **D5 Logik getrennt von Fenstern:** `GestureFeedbackController` gegen die Protokolle `GestureFeedbackSurface` und `OneShotTimer`, voll unit-testbar.
- **D6 Fenster:** zwei `OverlayPanel` (NSPanel, borderless, nonactivating, klickdurchlässig, `.screenSaver`, alle Spaces, über Vollbild), lazy beim ersten sichtbaren Strich erzeugt, danach nur `orderOut`. Beide auf dem Bildschirm des Down-Punkts; Teile der Spur auf anderen Bildschirmen werden abgeschnitten.
- **D7 Zeichnen:** `CAShapeLayer`, 4 pt, Akzentfarbe 85 %, runde Enden, implizite Animationen aus. Pfad nur bei akzeptiertem Spurpunkt neu bauen (≤ 512 Segmente).
- **D8 Anzeige unten:** reines AppKit (`NSVisualEffectView` `.hudWindow` + `NSTextField`, monospaced 28 pt semibold), 24 pt über `visibleFrame.minY` (über dem Dock). Kein SwiftUI. Nicht für VoiceOver sichtbar (rein visuell).
- **D9 Kein Logging** von Punkten, Gesten oder Text in der Rückmeldung.

Verworfen: Rückgabetyp von `handle` ändern; zweiter Recognizer; Array-Export; ein Fenster über alle Bildschirme; SwiftUI-HUD; CADisplayLink; `DispatchQueue.main.async` pro Event.

## Befehle

- **Core:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Mac:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && sleep 2 && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test 2>&1 | grep -E "Test run with|TEST (SUCCEEDED|FAILED)|✘|: error:|swift.*: warning:"`
- Nach neuer Testdatei prüfen, dass die Testanzahl steigt (veraltete Builds).

---

### Task 1: Live-Zugriffe im GestureRecognizer

- **Zweck & Ziel:** Der Tracker kann Richtungsänderungen und Overflow pro Event ablesen, ohne zu allozieren.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/GestureRecognizer.swift`
  - Test: `GestoCore/Tests/GestoCoreTests/GestureRecognizerTests.swift` (anhängen)
- **Imports & Abhängigkeiten:** keine neuen.
- **Schnittstellen:**
  ```swift
  /// Number of merged directions of the current stroke; 0 after overflow, `reset()` and `finish()`.
  public var directionCount: Int { directions.count }
  /// Last merged direction of the current stroke, `nil` if none.
  public var lastDirection: Direction? { directions.last }
  /// `true` once the current stroke exceeded `maximumDirections`. (bestehender Docstring bleibt)
  public private(set) var isOverflowed: Bool
  ```
- **Logik:** nur die drei Zugriffe; bestehende Docstrings unverändert lassen.
- **Randfälle:** nach `reset()`/`finish()` → 0 / `nil` / `false`.
- **Tests:**
  1. rechts dann runter → `directionCount == 2`, `lastDirection == .down`.
  2. nach `reset()` und nach `finish()` → 0 und `nil`.
  3. `RecognizerConfiguration(maximumDirections: 2)`, Strich rechts, runter, links → `isOverflowed == true`, `directionCount == 0`.
  4. danach `reset()` → `isOverflowed == false`.
- **Verifikation:** Core-Befehl.
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] 4 Tests grün, bestehende unverändert grün
  - [ ] keine Warnungen

### Task 2: StrokeFeedback-Typen und handleWithFeedback

- **Zweck & Ziel:** Core liefert pro Pointer-Event zusätzlich zur Entscheidung die sichtbare Rückmeldung.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/StrokeFeedback.swift`
  - Ändern: `GestoCore/Sources/GestoCore/StrokeTracker.swift`
  - Test: `GestoCore/Tests/GestoCoreTests/StrokeTrackerFeedbackTests.swift` (neu), `StrokeTrackerPerformanceTests.swift` (anhängen)
- **Schnittstellen (StrokeFeedback.swift):**
  ```swift
  /// Visual feedback for the platform layer, produced by `StrokeTracker.handleWithFeedback(_:)`.
  public enum StrokeFeedback: Sendable, Equatable {
      /// Nothing visible changes (pass-through, click inside the radius, non-finite point, replayed click).
      case none
      /// The pointer moved during a stroke that has left the click radius.
      case update(StrokeFeedbackUpdate)
      /// The stroke ended. Emitted for every stroke end that may have been visible.
      case end(StrokeFeedbackEnd)
  }

  public struct StrokeFeedbackUpdate: Sendable, Equatable {
      /// `true` only on the event that first left the click radius. The trail starts at `origin`.
      public let isFirst: Bool
      /// Down point of the stroke.
      public let origin: GesturePoint
      /// Current pointer position (always finite).
      public let point: GesturePoint
      /// Set when this event appended a new merged direction; `nil` otherwise and after overflow.
      public let addedDirection: Direction?
      /// `true` once the stroke exceeded `maximumDirections`; it will not deliver a gesture.
      public let isOverflowed: Bool

      public init(isFirst: Bool, origin: GesturePoint, point: GesturePoint, addedDirection: Direction?, isOverflowed: Bool)
  }

  public enum StrokeFeedbackEnd: Sendable, Equatable {
      case recognized(Gesture)
      /// Overflow on up, lost up (new down) or platform cancel.
      case discarded
  }

  public struct StrokeOutcome: Sendable, Equatable {
      public let decision: StrokeDecision
      public let feedback: StrokeFeedback
      public init(decision: StrokeDecision, feedback: StrokeFeedback)
  }
  ```
- **StrokeTracker:** neue Methode `public mutating func handleWithFeedback(_ event: PointerEvent) -> StrokeOutcome` enthält den bisherigen Körper von `handle`; `public mutating func handle(_ event: PointerEvent) -> StrokeDecision { handleWithFeedback(event).decision }`. Typ-Docstring um einen Satz zur Rückmeldung ergänzen. `cancel()` unverändert.
- **Logik (Regeln):**
  1. Trigger passt nicht → `(.passThrough, .none)`.
  2. **down:** nicht endlich → `(.passThrough, .none)`. Sonst vor dem Reset `let endsVisible = downPoint != nil && hasLeftClickRadius`, dann bestehende Reset-Logik, Rückgabe `(.suppress, endsVisible ? .end(.discarded) : .none)`.
  3. **dragged:** kein aktiver Strich → `(.passThrough, .none)`. Sonst `let wasVisible = hasLeftClickRadius`, `let before = recognizer.directionCount`, dann `updateClickRadius` + `recognizer.append`. Wenn `!hasLeftClickRadius` oder Punkt nicht endlich → `(.suppress, .none)`. Sonst `(.suppress, .update(StrokeFeedbackUpdate(isFirst: !wasVisible, origin: down, point: point, addedDirection: recognizer.directionCount > before ? recognizer.lastDirection : nil, isOverflowed: recognizer.isOverflowed)))`.
  4. **up:** kein aktiver Strich → `(.passThrough, .none)`. Klick → `(.replayClick(at: down), .none)`. Leere Geste (Overflow) → `(.suppress, .end(.discarded))`. Sonst `(.deliver(g), .end(.recognized(g)))` (auch wenn der Radius erst beim Up verlassen wurde; der Controller ignoriert Enden ohne sichtbaren Strich).
- **Randfälle:** Lost-Up (Issue #9) über Regel 2; Overflow über Regel 3/4; nicht endliche Punkte → `.none`.
- **Tests (StrokeTrackerFeedbackTests, Swift Testing, `@testable import GestoCore`):**
  1. Klick (Down/Up am selben Punkt, Drags < 20 pt) → alle `.none`, Up-Entscheidung `.replayClick`.
  2. erster Drag ≥ 20 pt nach rechts → `.update(isFirst: true, origin: Down-Punkt, addedDirection: .right, isOverflowed: false)`.
  3. weiterer Drag nach rechts → `isFirst: false`, `addedDirection: nil`.
  4. Wende nach unten → `addedDirection: .down`.
  5. Up → `(.deliver(Gesture(.right, .down)), .end(.recognized(Gesture(.right, .down))))`.
  6. `maximumDirections: 2`, Strich rechts/runter/links → Update mit `isOverflowed: true`, `addedDirection: nil`; Up → `(.suppress, .end(.discarded))`.
  7. Down während sichtbarem Strich → `(.suppress, .end(.discarded))`; Down während unsichtbarem Strich → `(.suppress, .none)`.
  8. andere Taste / nicht endlicher Drag → Feedback `.none`.
  9. nach `cancel()` → Drag `(.passThrough, .none)`.
  10. Up springt aus dem Radius → `.end(.recognized(_))`.
  11. Konsistenz: für alle vorhandenen Fixtures (wie in `StrokeTrackerTests`) sind die Entscheidungen von `handle` und `handleWithFeedback(_:).decision` gleich.
- **Performance:** in `StrokeTrackerPerformanceTests` `func testStrokeWithFeedbackPerformance()` mit `measure` analog `testStrokePerformance`, ohne harte Grenze.
- **Verifikation:** Core-Befehl; bestehende Tracker-Tests unverändert grün.
- **Akzeptanzkriterien:**
  - [ ] Typen/Signaturen exakt wie oben
  - [ ] 11 Testfälle + Performance-Test grün
  - [ ] `PlatformPurityTests` grün, keine Warnungen

### Task 3: StrokeTrail-Puffer

- **Zweck & Ziel:** begrenzter, ausgedünnter Punktpuffer zum Zeichnen der Spur.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/StrokeTrail.swift`
  - Test: `GestoCore/Tests/GestoCoreTests/StrokeTrailTests.swift`, `StrokeTrackerPerformanceTests.swift` (anhängen)
- **Schnittstellen:**
  ```swift
  /// Bounded, decimated point buffer for drawing a stroke trail. No allocation after `init`.
  public struct StrokeTrail: Sendable {
      public static let defaultMaximumPoints = 512
      public static let defaultMinimumDistance: Double = 3
      /// Clamped to >= 4 and rounded down to an even number.
      public let maximumPoints: Int
      /// Clamped to >= 0; non-finite falls back to `defaultMinimumDistance`.
      public let minimumDistance: Double
      /// Accepted points in drawing order, never more than `maximumPoints`. Callers must not keep
      /// a reference across `append(_:)`, or the next append copies the buffer.
      public private(set) var points: [GesturePoint]

      public init(maximumPoints: Int = defaultMaximumPoints, minimumDistance: Double = defaultMinimumDistance)
      /// Returns `true` if `point` was stored. Ignores non-finite points. The first point is always
      /// stored. When full, keeps every second point (index 0, 2, 4, …) and doubles the active
      /// minimum distance before storing. Amortized O(1).
      @discardableResult public mutating func append(_ point: GesturePoint) -> Bool
      /// Empties the buffer, keeps capacity, restores `minimumDistance`.
      public mutating func reset()
  }
  ```
- **Logik:**
  1. `init`: `maximumPoints = max(4, maximumPoints) & ~1`; `minimumDistance = minimumDistance.isFinite ? max(0, minimumDistance) : defaultMinimumDistance`; privat `currentMinimumDistanceSquared = minimumDistance²`; `points.reserveCapacity(self.maximumPoints)`.
  2. `append`: nicht endlich → `false`. Leer → anhängen, `true`. Abstand² zum letzten Punkt `< currentMinimumDistanceSquared` → `false`. Wenn `points.count == maximumPoints`: auf Indizes 0, 2, 4, … verdichten (in place, `removeLast` bis halbe Länge, keine neue Allokation), `currentMinimumDistanceSquared *= 4`. Dann anhängen, `true`.
  3. `reset`: `removeAll(keepingCapacity: true)`, Mindestabstand zurücksetzen.
- **Tests:**
  1. erster Punkt angenommen.
  2. Punkt < 3 pt abgelehnt, genau 3 pt angenommen.
  3. NaN/∞ abgelehnt.
  4. 10 000 angenommene Punkte (Schritt 10 pt): Anzahl nie > `maximumPoints`, erster Punkt bleibt, letzter angehängter Punkt ist letztes Element.
  5. nach Verdichtung ist der Mindestabstand verdoppelt (Punkt in 3 pt Abstand abgelehnt, 6 pt angenommen) — mit `maximumPoints: 4`.
  6. `reset()` leert, stellt Mindestabstand wieder her, `points.capacity >= maximumPoints`.
  7. Init-Klammerung: `maximumPoints: 1` → 4, `7` → 6, `minimumDistance: .nan` → 3, `-1` → 0.
- **Performance:** `func testTrailAppendPerformance()` mit `measure` (100 000 Punkte), ohne harte Grenze.
- **Verifikation:** Core-Befehl.
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt
  - [ ] 7 Tests + Performance grün
  - [ ] `PlatformPurityTests` grün

### Task 4: Presenter-Naht im MacGestureEventTap

- **Zweck & Ziel:** Der Tap reicht die Rückmeldung an einen optionalen Presenter weiter und beendet sie bei jedem Abbruch.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/GestureFeedbackPresenter.swift`
  - Ändern: `GestoMac/Sources/GestoMac/MacGestureEventTap.swift`, `GestoMac/project.yml` (`GestureFeedbackPresenter.swift` in `GestoMacTests.sources`)
  - Test: `GestoMac/Tests/GestoMacTests/FeedbackTestDoubles.swift` (neu, nur `RecordingFeedbackPresenter`), `GestoMac/Tests/GestoMacTests/MacGestureEventTapFeedbackTests.swift` (neu)
- **Schnittstellen:**
  ```swift
  import GestoCore
  /// Receives live stroke feedback on the main actor, from inside the event-tap callback.
  /// Implementations must return quickly and must treat `.end` while idle as a no-op.
  @MainActor
  protocol GestureFeedbackPresenter: AnyObject {
      func present(_ feedback: StrokeFeedback)
  }
  ```
  `MacGestureEventTap`: `private let feedback: (any GestureFeedbackPresenter)?`; Init `init(trigger: GestureTrigger = .secondaryButtonDrag, configuration: RecognizerConfiguration = .default, feedback: (any GestureFeedbackPresenter)? = nil, onGesture: @escaping @MainActor (Gesture) -> Void)`.
- **Logik:**
  1. `process(_:)`: `let outcome = tracker.handleWithFeedback(event)`; `if outcome.feedback != .none { feedback?.present(outcome.feedback) }` **vor** dem DEBUG-Aufnahme-Zweig; alle weiteren Stellen nutzen `outcome.decision`; Rückgabe `outcome.decision`.
  2. `stop()`: nach `tracker.cancel()` `feedback?.present(.end(.discarded))`.
  3. `recoverFromDisabledTap(timedOut:)`: nach `tracker.cancel()` (vor dem `machPort`-Guard) `feedback?.present(.end(.discarded))`.
  4. `stopRecording()` (DEBUG): im Zweig `if recorder != nil { tracker.cancel() }` zusätzlich `feedback?.present(.end(.discarded))`.
  5. Docstrings von `process` und Init um den Presenter ergänzen.
- **Randfälle:** ohne Presenter verhält sich alles wie bisher; `stop()` ohne laufenden Tap emittiert nichts (bestehender Guard, im Test dokumentieren).
- **Tests (Stil wie `MacGestureEventTapLostUpTests`, `@MainActor @Suite`):**
  1. Strich nach rechts → Log: ein Update mit `isFirst`, weitere Updates, dann `.end(.recognized(Gesture(.right)))`; `onGesture` wird weiter aufgerufen.
  2. Klick → Log leer.
  3. `recoverFromDisabledTap(timedOut: true)` mitten im Strich → letztes Log-Element `.end(.discarded)`.
  4. `stop()` ohne laufenden Tap → kein Absturz, Log leer.
  5. DEBUG: während Aufnahme wird Feedback gesendet; `stopRecording()` mitten im Strich → `.end(.discarded)`.
  6. Tap ohne `feedback` (nur Trailing-Closure) → bestehende Suites grün.
- **Verifikation:** Mac-Befehl.
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt, bestehende Aufrufer kompilieren unverändert
  - [ ] 6 Tests grün
  - [ ] keine Warnungen

### Task 5: OneShotTimer und GestureFeedbackController

- **Zweck & Ziel:** Fensterunabhängige Logik für Spur, Anzeige und Nachlauf.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/OneShotTimer.swift`, `GestoMac/Sources/GestoMac/GestureFeedbackController.swift`
  - Ändern: `GestoMac/project.yml` (beide in `GestoMacTests.sources`)
  - Test: `GestoMac/Tests/GestoMacTests/FeedbackTestDoubles.swift` (ergänzen: `RecordingFeedbackSurface` mit Call-Log-Enum `SurfaceCall { beginStroke(GesturePoint), setTrail([GesturePoint]), setHUDText(String), hideTrail, hideHUD }`, `ManualOneShotTimer` mit `pendingDelay: Duration?`, `cancelCount`, `fire()`), `GestureFeedbackControllerTests.swift` (neu)
- **Schnittstellen:**
  ```swift
  @MainActor
  protocol OneShotTimer: AnyObject {
      /// Runs `action` once after `delay`. Replaces any pending action.
      func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void)
      func cancel()
  }

  /// `OneShotTimer` on a structured `Task`; no repeating timer, no run-loop source.
  @MainActor
  final class TaskOneShotTimer: OneShotTimer {
      private var task: Task<Void, Never>?
      func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void)
      func cancel()
  }

  @MainActor
  protocol GestureFeedbackSurface: AnyObject {
      /// Shows the trail window on the screen containing `origin` (GesturePoint coordinates).
      func beginStroke(at origin: GesturePoint)
      /// Redraws the trail. Must not keep `points` (copy-on-write on the next append).
      func setTrail(_ points: [GesturePoint])
      /// Shows the HUD (if hidden) with `text` at the bottom of the stroke's screen.
      func setHUDText(_ text: String)
      func hideTrail()
      func hideHUD()
  }

  @MainActor
  final class GestureFeedbackController: GestureFeedbackPresenter {
      static let lingerDuration: Duration = .milliseconds(600)
      static let overflowText = "Zu viele Richtungen"
      private(set) var isStrokeVisible = false
      init(surface: any GestureFeedbackSurface, timer: any OneShotTimer, trail: StrokeTrail = StrokeTrail())
      func present(_ feedback: StrokeFeedback)
  }
  ```
- **Logik `TaskOneShotTimer`:** `schedule`: `task?.cancel()`; `task = Task { @MainActor in do { try await Task.sleep(for: delay) } catch { return }; action() }`. `cancel`: `task?.cancel(); task = nil`.
- **Logik `present`:** private Zustände `trail`, `hudText: String` (`reserveCapacity(32)` im Init), `isOverflowShown: Bool`.
  1. `.none` → return.
  2. `.update(u)`: wenn `u.isFirst || !isStrokeVisible`: `timer.cancel()`, `trail.reset()`, `trail.append(u.origin)`, `hudText.removeAll(keepingCapacity: true)`, `isOverflowShown = false`, `isStrokeVisible = true`, `surface.beginStroke(at: u.origin)`. Dann `if trail.append(u.point) { surface.setTrail(trail.points) }`. Dann: `if u.isOverflowed { if !isOverflowShown { isOverflowShown = true; surface.setHUDText(Self.overflowText) } } else if let d = u.addedDirection { hudText.append(d.symbol); surface.setHUDText(hudText) }`.
  3. `.end(e)`: `guard isStrokeVisible else return`; `isStrokeVisible = false`; `trail.reset()`; `surface.hideTrail()`. `.recognized(g)`: `surface.setHUDText(g.description)`; `timer.schedule(after: Self.lingerDuration) { [weak self] in self?.surface.hideHUD() }` (dafür `surface` als `private let`). `.discarded`: `timer.cancel()`; `surface.hideHUD()`.
- **Tests:**
  1. erstes Update → Calls in Reihenfolge `beginStroke(origin)`, `setTrail([origin, point])`, `setHUDText("→")`.
  2. Update < 3 pt vom letzten Spurpunkt → kein `setTrail`.
  3. Richtungswechsel → `setHUDText("→↓")`.
  4. Overflow → `setHUDText("Zu viele Richtungen")` genau einmal; Spur aktualisiert sich weiter.
  5. `.end(.recognized(g))` → `hideTrail`, `setHUDText(g.description)`, `pendingDelay == .milliseconds(600)`; `fire()` → `hideHUD`.
  6. `.end(.discarded)` → `hideTrail`, Timer-`cancel`, `hideHUD`.
  7. `.end` im Leerlauf → keine Calls.
  8. neuer Strich während des Nachlaufs → Timer-`cancel`, Anzeige beginnt wieder mit einem Pfeil.
  9. Update ohne `isFirst` im Leerlauf → beginnt trotzdem einen Strich.
  10. `TaskOneShotTimer`: `schedule(after: .milliseconds(10))` → Aktion läuft (mit `await` bis zu 1 s warten); `cancel()` vor Ablauf → Aktion läuft nicht; zweites `schedule` ersetzt das erste.
- **Verifikation:** Mac-Befehl.
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt
  - [ ] 10 Tests grün
  - [ ] keine Warnungen, kein `@unchecked Sendable`

### Task 6: OverlayGeometry

- **Zweck & Ziel:** reine, getestete Koordinaten- und Rahmenrechnung.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/OverlayGeometry.swift` (`import CoreGraphics`, `import GestoCore`)
  - Ändern: `GestoMac/project.yml`
  - Test: `GestoMac/Tests/GestoMacTests/OverlayGeometryTests.swift`
- **Schnittstellen:**
  ```swift
  enum OverlayGeometry {
      /// GesturePoint (global, origin top-left of the primary screen, y down) to AppKit global
      /// (origin bottom-left of the primary screen, y up).
      static func appKitPoint(_ point: GesturePoint, primaryScreenHeight: CGFloat) -> CGPoint
      /// Same point relative to a window whose AppKit frame is `frame`.
      static func localPoint(_ point: GesturePoint, primaryScreenHeight: CGFloat, in frame: CGRect) -> CGPoint
      /// Index of the first frame containing `point`; otherwise the frame nearest to it; `nil` if empty.
      static func indexOfScreen(containing point: CGPoint, in frames: [CGRect]) -> Int?
      /// HUD frame centered in `visibleFrame`, `bottomMargin` above its bottom, width clamped to
      /// `visibleFrame.width`, rounded to whole points.
      static func hudFrame(contentSize: CGSize, in visibleFrame: CGRect, bottomMargin: CGFloat) -> CGRect
  }
  ```
- **Logik:** `appKitPoint` = `(x, primaryScreenHeight - y)`; `localPoint` = `appKitPoint - frame.origin`; `indexOfScreen`: erst `contains`, sonst minimaler Abstand Punkt→Rechteck (dx = max(minX - x, 0, x - maxX), dy analog); `hudFrame`: `width = min(contentSize.width, visibleFrame.width)`, `x = visibleFrame.midX - width/2`, `y = visibleFrame.minY + bottomMargin`, `.integral`.
- **Tests:** (100, 0) → (100, 1080) und (100, 1080) → (100, 0) bei Höhe 1080; Bildschirm über dem primären (negatives y) → y > 1080; links (negatives x) behält x; `localPoint` zieht Ursprung ab; `indexOfScreen`: enthaltender, nächster, `nil` bei leer; `hudFrame`: zentriert, 24 pt über `visibleFrame.minY` bei Dock-Offset, auf Breite begrenzt, ganzzahlig.
- **Verifikation:** Mac-Befehl.
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt
  - [ ] alle Tests grün

### Task 7: OverlayPanel und AppKitGestureFeedbackSurface

- **Zweck & Ziel:** echte Fenster für Spur und Anzeige, lazy erzeugt.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/OverlayPanel.swift`, `GestoMac/Sources/GestoMac/AppKitGestureFeedbackSurface.swift`
  - Ändern: `GestoMac/project.yml`
  - Test: `GestoMac/Tests/GestoMacTests/OverlayPanelTests.swift`
- **Schnittstellen:**
  ```swift
  /// Click-through, non-activating overlay panel.
  final class OverlayPanel: NSPanel {
      override var canBecomeKey: Bool { false }
      override var canBecomeMain: Bool { false }
      /// Borderless, non-activating, clear, click-through, on all Spaces and over full-screen apps.
      @MainActor static func make(contentRect: CGRect) -> OverlayPanel
  }

  @MainActor
  final class AppKitGestureFeedbackSurface: GestureFeedbackSurface {
      private(set) var trailPanel: OverlayPanel?
      private(set) var hudPanel: OverlayPanel?
  }
  ```
- **`make` setzt:** `styleMask: [.borderless, .nonactivatingPanel]`, `backing: .buffered`, `defer: true`, `isOpaque = false`, `backgroundColor = .clear`, `hasShadow = false`, `ignoresMouseEvents = true`, `hidesOnDeactivate = false` (Pflicht: Gesto ist nie aktiv), `isReleasedWhenClosed = false`, `level = .screenSaver`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle, .transient]`, `animationBehavior = .none`, `isExcludedFromWindowsMenu = true`, `contentView?.wantsLayer = true`, `setAccessibilityElement(false)`.
- **Surface-Logik:**
  1. Zustand: `trailLayer: CAShapeLayer?`, `hudLabel: NSTextField?`, je Strich `primaryScreenHeight: CGFloat`, `trailFrame: CGRect`, `hudVisibleFrame: CGRect`.
  2. `beginStroke`: `let screens = NSScreen.screens`; leer → return. `primaryScreenHeight = screens[0].frame.height`; Bildschirm über `OverlayGeometry.indexOfScreen(containing: appKitPoint(origin), in: screens.map(\.frame))`. Panel + Layer lazy erzeugen (Layer: `lineWidth 4`, `lineCap .round`, `lineJoin .round`, `fillColor nil`, `actions` = `["path", "bounds", "position", "strokeColor", "contentsScale"]` → `NSNull()`). `setFrame(screen.frame, display: false)` nur bei Änderung. In `CATransaction` mit `setDisableActions(true)`: `layer.frame = contentView.bounds`, `contentsScale = screen.backingScaleFactor`, `strokeColor = NSColor.controlAccentColor.withAlphaComponent(0.85).cgColor`. `orderFrontRegardless()`. `hudVisibleFrame = screen.visibleFrame`.
  3. `setTrail`: ohne Panel → return. Ein `CGMutablePath` aus `OverlayGeometry.localPoint`, Zuweisung in `CATransaction` ohne Aktionen.
  4. `setHUDText`: ohne `hudVisibleFrame` (`.zero`) → return. HUD lazy: `NSVisualEffectView` (`material .hudWindow`, `blendingMode .behindWindow`, `state .active`, `maskImage` mit Radius 12 einmal per Cap-Insets-`NSImage`), Label `NSTextField(labelWithString:)`, `.monospacedSystemFont(ofSize: 28, weight: .semibold)`, `.labelColor`, `setAccessibilityElement(false)`. `stringValue` setzen, Größe = `intrinsicContentSize` + 16 pt horizontal / 10 pt vertikal je Seite, min. Breite 64; `setFrame(OverlayGeometry.hudFrame(contentSize:in: hudVisibleFrame, bottomMargin: 24), display: true)`; `orderFrontRegardless()` wenn nicht sichtbar.
  5. `hideTrail`: `trailLayer?.path = nil` (ohne Aktionen), `trailPanel?.orderOut(nil)`. `hideHUD`: `hudPanel?.orderOut(nil)`.
- **Tests (ohne `beginStroke`, nichts erscheint auf dem Bildschirm; `_ = NSApplication.shared` im Init):**
  1. `OverlayPanel.make` → `ignoresMouseEvents`, `!isOpaque`, `backgroundColor == .clear`, `!hidesOnDeactivate`, `level == .screenSaver`, Collection Behavior enthält `.canJoinAllSpaces` und `.fullScreenAuxiliary`, `!canBecomeKey`, `!canBecomeMain`, `!isReleasedWhenClosed`, `animationBehavior == .none`.
  2. neue Surface → `trailPanel == nil`, `hudPanel == nil`.
  3. `hideTrail()`, `hideHUD()`, `setTrail([...])`, `setHUDText("→")` auf neuer Surface → kein Absturz, Panels bleiben `nil`.
- **Verifikation:** Mac-Befehl.
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt
  - [ ] Tests grün, keine Warnungen

### Task 8: Verdrahtung im AppDelegate

- **Zweck & Ziel:** Rückmeldung in der laufenden App aktivieren.
- **Betroffene Dateien:** Ändern `GestoMac/Sources/GestoMac/AppDelegate.swift`.
- **Logik:** Property `private let gestureFeedback = GestureFeedbackController(surface: AppKitGestureFeedbackSurface(), timer: TaskOneShotTimer())` (Property hält den Controller; Tap hält ihn ebenfalls stark — kein Zyklus). `MacGestureEventTap(feedback: gestureFeedback) { gesture in … }` — Closure-Inhalt unverändert.
- **Tests:** keine neuen (Naht in Task 4 abgedeckt). Release-Build zusätzlich: `xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Release -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build`.
- **Akzeptanzkriterien:**
  - [ ] Mac-Tests grün, Release-Build grün, keine Warnungen

### Task 9: Doku

- **Betroffene Dateien:** `gesto_features.md` (Deutsch, **CRLF erhalten**: mit Python `open(..., newline="")` lesen/schreiben, danach `git diff --stat` = 1 Zeile hinzugefügt).
- **Änderung:** nach Zeile 101 („Einfache, schnelle Darstellung…“) neuer Punkt: `- Live-Rückmeldung beim Zeichnen: Eine Spur folgt dem Zeiger, eine kleine Anzeige am unteren Bildschirmrand zeigt die erkannten Richtungen als Pfeile und bleibt nach dem Loslassen kurz (0,6 s) stehen. Ein reiner Rechtsklick zeigt nichts.`
- **Akzeptanzkriterien:**
  - [ ] Diff genau eine Zeile, CRLF erhalten

### Task 10: Abschlussprüfung und manueller Test auf echtem Mac

- **Automatisch:** Core-Befehl, Mac-Befehl, Mac-Befehl mit `-enableAddressSanitizer YES`, Release-Build; null Warnungen.
- **Manuell (Nutzer, signierter Build):**
  - M1 Rechtsklick ohne Bewegung → nichts sichtbar, Kontextmenü öffnet sich.
  - M2 Rechts ziehen → Spur ab Startpunkt, Pfeile unten live.
  - M3 Loslassen → Spur sofort weg, Anzeige ca. 0,6 s mit fertiger Geste.
  - M4 Kritzeln (> Richtungsgrenze) → „Zu viele Richtungen“, beim Loslassen sofort weg.
  - M5 über Vollbild-App, auf zweitem Bildschirm, in anderem Space.
  - M6 sicheres Textfeld (Passwort) fokussiert → nichts bleibt hängen.
  - M7 CPU in der Aktivitätsanzeige bei schnellen Kreisen; Speicher im Leerlauf, während und nach einem Strich (`footprint` oder Aktivitätsanzeige). Bleibt Fensterspeicher nach `orderOut` belegt → melden.
  - M8 Klicks gehen durch die Spur hindurch, Fokus der aktiven App bleibt.
- **Akzeptanzkriterien:**
  - [ ] Automatische Prüfungen grün
  - [ ] M1–M8 bestanden

## Risiken

1. Ein bildschirmgroßes transparentes Panel kostet während des Strichs Fensterspeicher (5K bis ~59 MB). Im Leerlauf ausgeblendet; in M7 messen.
2. Erste Panel-Erzeugung im Tap-Callback kostet einmalig wenige ms (weit unter dem Tap-Timeout), akzeptiert.
3. Vollbild/Spaces/Mission Control nur manuell prüfbar (M5).
4. Sichere Eingabe deaktiviert den Tap → `.end(.discarded)` → alles verschwindet (M6).
