# Plan: Issue #9 – Mouse-up verloren: Stroke sauber zurücksetzen

## 1. Kontext & Ergebnis der Analyse

**Ziel (Issue #9):** Deaktiviert macOS den Event-Tap oder fehlt ein Mouse-up, darf der nächste Strich nicht am alten hängen bleiben.

**Akzeptanzkriterien:**
- [ ] Bei deaktiviertem oder neu aktiviertem Tap wird der Strich zurückgesetzt (`reset()` im Issue = `StrokeTracker.cancel()` + `StrokeRecorder.cancelStroke()`)
- [ ] Ein Mouse-down bei laufendem Strich startet einen neuen Strich
- [ ] Test für beide Fälle in der macOS-Schicht

**Befund: Das Verhalten existiert bereits, es fehlen Tests in der macOS-Schicht.**
- `StrokeTracker.handle` `.down` setzt den Recognizer zurück und startet neu (`GestoCore/Sources/GestoCore/StrokeTracker.swift`, `case .down`, Kommentar verweist auf #9). Core-Tests: `secondDownRestartsStroke`, `downAfterDownReplaysAtSecondDown`, `cancelDiscardsStroke`, `strayDragAndUpPassThrough` in `StrokeTrackerTests.swift`.
- `StrokeRecorder.observe` startet bei unterdrücktem Down neu (`StrokeRecorder.swift:51-62`), Test `downDuringActiveStrokeRestartsStroke`.
- `MacGestureEventTap.recoverFromDisabledTap(timedOut:)` (`GestoMac/Sources/GestoMac/MacGestureEventTap.swift:142`) ruft `tracker.cancel()` und (DEBUG) `recorder?.cancelStroke()` **vor** `guard let port = machPort` auf. Damit ist die Methode ohne echten Tap testbar. Doc-Kommentar (:140-141) endet mit „Further lost-up handling is issue #9.“ → veraltet.
- `process(_:)` ist `internal`, nicht DEBUG-only → direkt testbar.
- Einziger bestehender Recovery-Test: `disabledTapDiscardsRecordedStroke` (nur Aufnahmemodus).

## 2. Architekturentscheidungen

1. **Keine Verhaltensänderung im Code.** Nur Tests, Doc-Kommentar und Doku.
2. **Nachlaufende Drag-/Up-Events eines verworfenen Strichs laufen weiter durch** (kein Verschlucken). Grund: Während der Tap aus ist (sichere Eingabe), kann ein Down die App ungefiltert erreichen. Würde Gesto danach das Up verschlucken, bliebe die Taste in der App „gedrückt“. Ein verwaistes `rightMouseUp` ist in AppKit harmlos (Kontextmenüs öffnen beim Down). Entspricht der bestehenden Doku von `StrokeTracker.cancel()`.
3. **Kein Reset in `start()`:** unerreichbar mit aktivem Strich (`init` ist idle, `stop()` ruft `cancel()`).
4. **`tapDisabledByUserInput` und `tapDisabledByTimeout` gleich behandeln:** sofort wieder aktivieren (Apple-Empfehlung), `timedOut` ändert nur den Logtext.
5. **Kein `reset()`-Rename, kein Timer, keine Fake-Quelle-Protokoll:** `process` und `recoverFromDisabledTap` sind am echten Typ ohne Port testbar.
6. **Neue Testdatei statt geteilter Helfer:** Die Recording-Testdatei ist komplett `#if DEBUG`; die ca. 15 Zeilen privater Helfer werden dupliziert (alle `private`, daher kein Namenskonflikt).

## 3. Vorbereitung (vor Task 1)

```bash
cd /Users/paul/projects/Gesto
git fetch origin
git checkout -b fix/9-lost-mouse-up origin/feat/4-macos-layer
git config user.email   # muss 283554802+paulp143@users.noreply.github.com sein
```

PR #46 (Issue #8) ist in den Stack-Branch `feat/4-macos-layer` gemergt (nicht `main`); dieser enthält `MacGestureEventTapRecordingTests.swift`. PR-Basis ist `feat/4-macos-layer`.

Commit-Nachrichten enden mit:
```
Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

---

### Task 1: Tap-Tests für verlorenes Mouse-up (außerhalb des Aufnahmemodus)

- **Zweck & Ziel:** Beweisen, dass der Tap nach Deaktivierung und bei Down während eines laufenden Strichs keinen alten Strich mitschleppt.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Tests/GestoMacTests/MacGestureEventTapLostUpTests.swift`
  - Regeneriert: `GestoMac/Gesto.xcodeproj/project.pbxproj` (via `xcodegen generate`, nicht von Hand ändern)
- **Imports & Abhängigkeiten:** `import GestoCore`, `import Testing`. **Kein** `#if DEBUG` um die Datei. Kein `@testable` (der Tap-Quelltext wird direkt ins Test-Bundle kompiliert, siehe `project.yml`).
- **Exakter Dateiinhalt (vollständig übernehmen):**

```swift
import GestoCore
import Testing

/// Collects the gestures the tap delivers, on the main actor.
@MainActor
private final class GestureLog {
    var gestures: [Gesture] = []
}

private func event(_ phase: PointerEvent.Phase, _ x: Double, _ y: Double, t: Double = 0) -> PointerEvent {
    PointerEvent(phase, button: .secondary, at: GesturePoint(x: x, y: y, timestamp: t))
}

/// Right-going secondary-button stroke from (100, 100) to (300, 100): down, drags, up.
private func rightStroke() -> [PointerEvent] {
    var events = [event(.down, 100, 100)]
    for index in 1..<10 {
        events.append(event(.dragged, 100 + Double(index) * 20, 100, t: Double(index) * 0.008))
    }
    events.append(event(.up, 300, 100, t: 0.08))
    return events
}

/// Upward secondary-button stroke from (500, 500) to (500, 300): down, drags, up.
/// Screen convention: decreasing `y` is `.up`.
private func upStroke() -> [PointerEvent] {
    var events = [event(.down, 500, 500)]
    for index in 1..<10 {
        events.append(event(.dragged, 500, 500 - Double(index) * 20, t: Double(index) * 0.008))
    }
    events.append(event(.up, 500, 300, t: 0.08))
    return events
}

/// Lost mouse-up handling at the tap level (issue #9). The tap has no mach port in unit tests,
/// so `recoverFromDisabledTap(timedOut:)` only resets the stroke state and does not touch Core
/// Graphics.
@MainActor
@Suite("Event tap lost mouse-up")
struct MacGestureEventTapLostUpTests {
    private func makeTap(_ log: GestureLog) -> MacGestureEventTap {
        MacGestureEventTap { gesture in log.gestures.append(gesture) }
    }

    @discardableResult
    private func feed(_ events: [PointerEvent], into tap: MacGestureEventTap) -> StrokeDecision {
        var last: StrokeDecision = .passThrough
        for event in events { last = tap.process(event) }
        return last
    }

    /// Down and two drags to the right, no up.
    private func startedRightStroke() -> [PointerEvent] {
        [event(.down, 100, 100), event(.dragged, 150, 100), event(.dragged, 200, 100)]
    }

    @Test(arguments: [true, false])
    func disabledTapDiscardsActiveStroke(timedOut: Bool) {
        let log = GestureLog()
        let tap = makeTap(log)
        feed(startedRightStroke(), into: tap)
        tap.recoverFromDisabledTap(timedOut: timedOut)
        #expect(tap.process(event(.dragged, 250, 100)) == .passThrough)
        #expect(tap.process(event(.up, 300, 100)) == .passThrough)
        #expect(log.gestures.isEmpty)
    }

    @Test func strokeAfterRecoveryIsNotJoinedToOldStroke() {
        let log = GestureLog()
        let tap = makeTap(log)
        feed(startedRightStroke(), into: tap)
        tap.recoverFromDisabledTap(timedOut: true)
        #expect(feed(upStroke(), into: tap) == .deliver(Gesture(.up)))
        #expect(log.gestures == [Gesture(.up)])
    }

    @Test func downDuringActiveStrokeStartsNewStroke() {
        let log = GestureLog()
        let tap = makeTap(log)
        feed(startedRightStroke(), into: tap)
        #expect(tap.process(event(.down, 500, 500)) == .suppress)
        #expect(feed(Array(upStroke().dropFirst()), into: tap) == .deliver(Gesture(.up)))
        #expect(log.gestures == [Gesture(.up)])
    }

    @Test func downDuringActiveStrokeThenClickReplaysAtNewDown() {
        let log = GestureLog()
        let tap = makeTap(log)
        feed([event(.down, 100, 100), event(.dragged, 200, 100), event(.down, 500, 500)], into: tap)
        #expect(tap.process(event(.up, 500, 500)) == .replayClick(at: GesturePoint(x: 500, y: 500, timestamp: 0)))
        #expect(log.gestures.isEmpty)
    }

    @Test func recoveryWhileIdleKeepsDeliveryWorking() {
        let log = GestureLog()
        let tap = makeTap(log)
        tap.recoverFromDisabledTap(timedOut: false)
        tap.recoverFromDisabledTap(timedOut: true)
        feed(rightStroke(), into: tap)
        #expect(log.gestures == [Gesture(.right)])
    }

    @Test func orphanUpAfterRecoveryLeavesNoState() {
        let log = GestureLog()
        let tap = makeTap(log)
        feed([event(.down, 100, 100), event(.dragged, 200, 100)], into: tap)
        tap.recoverFromDisabledTap(timedOut: true)
        #expect(tap.process(event(.up, 300, 100)) == .passThrough)
        #expect(feed([event(.down, 10, 10), event(.up, 10, 10)], into: tap)
            == .replayClick(at: GesturePoint(x: 10, y: 10, timestamp: 0)))
        #expect(log.gestures.isEmpty)
    }
}
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. Datei mit obigem Inhalt anlegen.
  2. `cd GestoMac && xcodegen generate` ausführen (nimmt die neue Datei ins pbxproj auf).
  3. Testlauf (siehe Verifikationsbefehl). Erwartung: alle grün, da das Verhalten existiert (Charakterisierungstests).
  4. **Gegenprobe (nicht committen):** In `MacGestureEventTap.swift` die Zeile `tracker.cancel()` in `recoverFromDisabledTap` temporär auskommentieren, Tests laufen lassen. `disabledTapDiscardsActiveStroke` (beide Argumente) und `orphanUpAfterRecoveryLeavesNoState` müssen rot werden. (`strokeAfterRecoveryIsNotJoinedToOldStroke` bleibt grün, weil der neue Down ohnehin neu startet – das ist korrekt.) Danach Zeile wiederherstellen, `git diff GestoMac/Sources` muss leer sein.
  5. Commit: `Test lost mouse-up handling in event tap (#9)` mit `MacGestureEventTapLostUpTests.swift` und `project.pbxproj`.
- **Zu behandelnde Randfälle & Fehler:** Recovery im Leerlauf (Test 5), mehrfache Recovery (Test 5), verwaistes Up (Test 6), Klick nach Neustart (Test 4). Helfer bleiben `private`, sonst Namenskonflikt mit `MacGestureEventTapRecordingTests.swift` (`event`, `rightStroke`).
- **Konkrete Test-Spezifikation:** 6 Testfunktionen wie oben (7 Testfälle durch `arguments: [true, false]`).
- **Verifikationsbefehl:**
  ```bash
  cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
  ```
- **Akzeptanzkriterien:**
  - [x] Datei entspricht exakt dem obigen Inhalt
  - [x] Alle 6 Tests grün, Gegenprobe wie in Schritt 4 rot
  - [x] Keine Warnungen im xcodebuild-Lauf

---

### Task 2: Aufnahme-Tests nach Recovery und Neustart

- **Zweck & Ziel:** Beweisen, dass im Aufnahmemodus nach Deaktivierung bzw. Down-Neustart nur der neue Strich aufgezeichnet wird.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Tests/GestoMacTests/MacGestureEventTapRecordingTests.swift`
- **Imports & Abhängigkeiten:** keine neuen. Bestehende Helfer der Datei nutzen (`TapLog`, `event`, `rightStroke`, `makeTap`, `feed`).
- **Exakte Änderung:** Die folgenden zwei Tests **innerhalb** von `struct MacGestureEventTapRecordingTests`, direkt nach `disabledTapDiscardsRecordedStroke()` (vor der schließenden `}` der Struct) einfügen. Bestehende Tests nicht ändern.

```swift
    @Test func strokeAfterDisabledTapIsRecorded() {
        let log = TapLog()
        let tap = makeTap(log)
        tap.startRecording { count, full in log.progress.append([count, full ? 1 : 0]) }
        feed([event(.down, 0, 0), event(.dragged, 50, 0)], into: tap)
        tap.recoverFromDisabledTap(timedOut: true)
        feed(rightStroke(), into: tap)
        let strokes = tap.stopRecording()
        #expect(strokes.count == 1)
        #expect(strokes.first?.first == GesturePoint(x: 100, y: 100, timestamp: 0))
        #expect(strokes.first?.count == 11)
        #expect(log.progress == [[1, 0]])
        #expect(log.gestures.isEmpty)
    }

    @Test func downDuringRecordedStrokeRecordsOnlyNewStroke() {
        let log = TapLog()
        let tap = makeTap(log)
        tap.startRecording { _, _ in }
        feed([event(.down, 0, 0), event(.dragged, 50, 0)], into: tap)
        feed(rightStroke(), into: tap)
        let strokes = tap.stopRecording()
        #expect(strokes.count == 1)
        #expect(strokes.first?.first == GesturePoint(x: 100, y: 100, timestamp: 0))
        #expect(strokes.first?.count == 11)
    }
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. Tests einfügen (Einrückung 4 Leerzeichen, Methoden auf Ebene 1 in der Struct).
  2. Testlauf. `xcodegen generate` ist nicht nötig (keine neue Datei), schadet aber nicht.
  3. Commit: `Test recording after tap recovery and restarted stroke (#9)`.
- **Zu behandelnde Randfälle & Fehler:** `strokes.first?` statt `strokes[0]`, damit ein Fehlschlag nicht crasht. 11 Punkte = 1 Down + 9 Drags + 1 Up von `rightStroke()`.
- **Konkrete Test-Spezifikation:** 2 neue Tests wie oben; alle bestehenden Tests der Datei bleiben grün.
- **Verifikationsbefehl:**
  ```bash
  cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
  ```
- **Akzeptanzkriterien:**
  - [x] Beide Tests existieren innerhalb der bestehenden Suite und sind grün
  - [x] Bestehende Tests unverändert
  - [x] Keine Warnungen

---

### Task 3: Doc-Kommentar und Doku zur Lost-up-Policy

- **Zweck & Ziel:** Veralteten Hinweis auf #9 ersetzen und das Verhalten dokumentieren.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/MacGestureEventTap.swift` (nur Kommentar)
  - Ändern: `README.md` (Englisch)
  - Ändern: `gesto_features.md` (Deutsch)
- **Imports & Abhängigkeiten:** keine.
- **Exakte Änderungen:**
  1. `MacGestureEventTap.swift`, Doc-Kommentar über `func recoverFromDisabledTap(timedOut: Bool)` ersetzen.
     Alt:
     ```swift
         /// macOS disables a tap whose callback was too slow or during secure input. Discard the
         /// active stroke and re-enable the tap. Further lost-up handling is issue #9.
     ```
     Neu:
     ```swift
         /// macOS disables a tap whose callback was too slow (`timedOut`) or during secure input.
         /// Discards the active stroke (tracker and, in Debug builds, the recorder) and re-enables
         /// the tap. Drag and up events of the discarded stroke then pass through to the app: its
         /// down may have reached the app while the tap was off, so swallowing the up could leave
         /// the button stuck there. A lost up without a disabled tap is handled by `StrokeTracker`:
         /// the next trigger down starts a new stroke (issue #9).
     ```
     Funktionsrumpf unverändert.
  2. `README.md`: direkt nach der Zeile `Non-finite parameter values fall back to the defaults.` eine Leerzeile und dann diesen Absatz einfügen:
     ```
     If macOS disables the event tap during a stroke (timeout or secure input), or a mouse-up gets lost, the stroke is discarded and triggers no action. The next right-button press starts a new stroke.
     ```
  3. `gesto_features.md`: an das Ende der Zeile `  - **Bekannte Eigenschaften:** … Apps, die Rechts-Ziehen selbst nutzen, verlieren diese Funktion.` (gleiche Zeile, mit Leerzeichen getrennt) anhängen:
     ```
     Deaktiviert macOS den Event-Tap mitten in einem Strich (Zeitüberschreitung, sichere Eingabe) oder geht ein Loslassen verloren, wird der Strich verworfen und löst keine Aktion aus; das nächste Drücken beginnt einen neuen Strich (Issue #9).
     ```
- **Schritt-für-Schritt-Implementierungslogik:**
  1. Drei Änderungen wie oben.
  2. Core- und App-Build/Test laufen lassen.
  3. Commit: `Document lost mouse-up policy (#9)`.
- **Zu behandelnde Randfälle & Fehler:** Keine Codeänderung außer Kommentar; `git diff` in `MacGestureEventTap.swift` darf nur `///`-Zeilen betreffen.
- **Konkrete Test-Spezifikation:** keine neuen Tests; alle bestehenden grün.
- **Verifikationsbefehl:**
  ```bash
  cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test
  cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
  ```
- **Akzeptanzkriterien:**
  - [x] Kommentar, README und gesto_features.md exakt wie angegeben
  - [x] `swift test` und xcodebuild `build`/`test` grün, keine Warnungen

---

### Task 4: Manuelle Prüfung auf echtem Mac (Nutzer)

- **Zweck & Ziel:** Echten Tap-Pfad (C-Callback, `CGEvent.tapEnable`) prüfen, den Unit-Tests nicht abdecken (CLAUDE.md verlangt das für Event-Tap-Änderungen).
- **Ablauf (Debug-Build aus Xcode, Accessibility-Berechtigung erteilt):**
  1. Rechts-Ziehen beginnen, währenddessen per ⌘-Tab oder Klick in ein Passwortfeld (z. B. Safari-Login oder Terminal mit „Secure Keyboard Entry“) sichere Eingabe auslösen, dann loslassen. Erwartung: keine Aktion, kein hängendes Kontextmenü. In Console.app (Subsystem `com.paulp143.gesto`, Kategorie `eventTap`) erscheint ggf. „Event tap was disabled … and re-enabled“.
  2. Danach einen neuen Strich ↓→ ziehen: nur dessen Aktion (⌘W) wird ausgelöst, nicht eine Kombination mit dem alten Strich.
  3. Normaler Rechtsklick öffnet weiterhin das Kontextmenü.
- **Akzeptanzkriterien:**
  - [ ] Schritte 1–3 vom Nutzer bestätigt
  - [ ] Ergebnis in `tasks/todo.md` abgehakt

## 4. PR-Hinweise

- Titel: `Reset stroke state on lost mouse-up (#9)`
- Im Body erwähnen: Das `reset()` aus dem Issue erledigen `StrokeTracker.cancel()` und `StrokeRecorder.cancelStroke()`; das Verhalten existierte bereits, der PR fügt Tests in der macOS-Schicht hinzu. Verwaiste Drag/Up-Events werden bewusst durchgereicht (Begründung siehe Abschnitt 2.2).
- Body endet mit `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
