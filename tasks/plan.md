# Plan: Issue #25 – Systemfunktionen mit eigenen Gesten (global, in den Einstellungen belegbar)

Branch: `git switch -c feat/25-system-functions origin/feat/21-app-menu` (neu; PR #69 ist in `feat/21-app-menu` gemerged). PR-Ziel: `feat/21-app-menu`.
Vor dem ersten Commit: `git config user.email` = `283554802+paulp143@users.noreply.github.com`. `GestoMac/Signing.xcconfig` und `Gesto.xcscheme` nie committen, nie `git add -A`, Dateien einzeln adden, `CLAUDE.md` nicht ändern.
Commit-Trailer: `Co-Authored-By: <aktives Modell> <noreply@anthropic.com>`.
Code, Tests, Kommentare, JSON auf Englisch; UI-Texte Deutsch; `gesto_features.md` Deutsch; `README.md` englisch.
Core: `cd GestoCore && swift build && swift test`.
Mac: `cd GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test` (nach jedem Hinzufügen/Löschen von Dateien zuerst `xcodegen generate`; neue Quellen für Tests in `GestoMac/project.yml` unter `GestoMacTests.sources` eintragen). Nach jedem Slice Core und Mac laufen lassen (der Mac-Lauf zeigt auch, dass die App kompiliert; zusätzlich `xcodebuild … build` an den Slices, die `AppDelegate` betreffen).

## Entscheidungen des Nutzers (fest, 2026-11-14)

1. Die sechs Systemfunktionen `volumeUp`, `volumeDown`, `toggleMute`, `brightnessUp`, `brightnessDown`, `missionControl` sind **globale Aktionen**, die in den Einstellungen mit **eigenen Gesten** belegt werden (nicht mehr als Menüeinträge; #25 wurde dafür wieder geöffnet).
2. Die Geste wird **vorgezeichnet**: Button „Aufnehmen“, dann die Geste mit der rechten Maustaste zeichnen; die erkannte Richtungsfolge wird übernommen.
3. Alle sechs Funktionen, global. App-Profile überschreiben sie wie jede globale Belegung.
4. **Konflikt:** Ist die Geste schon belegt, wird sie abgelehnt mit Hinweis „bereits belegt mit …“. Nichts wird still überschrieben.

Vom Architekten festgelegt (bei Einwand ändern):
- Keine Standardgesten, „Entfernen“ ersetzt den Schalter; die Aktions-Schalter gelten nicht für Systemfunktionen.
- Neue Section „Systemfunktionen“ im bestehenden Tab „Gesten“ (zwischen „Global“ und „Geplant“), kein neuer Tab.
- Ein einzelnes ↑ ist als Geste erlaubt (Mindestlänge 1 Richtung, Höchstlänge 8).
- Ein reiner Klick während der Aufnahme wird verschluckt (nicht als Kontextmenü-Klick nachgespielt).
- Das Aufnehmen ist ein einmaliger Modus: die nächste endende Rechts-Taste-Bewegung (Geste, Klick oder Überlauf) geht an den Aufnahme-Handler und löst keine Aktion und kein Menü aus.
- Profile werden beim Aufnehmen nicht geprüft (in der App mit eigenem Profil gilt dort die Geste des Profils; ein Hinweistext sagt das).
- Escape bricht nur ab, solange das Einstellungsfenster Schlüsselfenster ist (`.cancelAction`-Button); sonst „Abbrechen“. Der Hilfs-Tap wird nicht erweitert.

## Architektur

- **Typmodell:** neuer Fall `BoundAction.system(SystemFunction)`, keine neuen `GestureAction`-Fälle. `GestureAction` bleibt „Aktion mit Standardgeste und Schalter“ (Invariante `ActionMapTests`: globale Defaults decken jeden Fall ab), `disabledActions` und `LossyAction` bleiben unberührt. Der Resolver behandelt Nicht-`builtIn`-Aktionen schon als „immer aktiv“ (`ActionResolver.swift:50-56`), `opensMenu` und der Dispatcher brauchen keine Änderung. Nur drei exhaustive Switches bekommen den neuen Fall: `BoundAction.swift`, `ActionPresentation.swift`, `ActionShortcut.swift`.
- **Speicherung:** `GestoSettings.systemFunctionGestures: [SystemFunction: Gesture]`, JSON-Schlüssel `"systemFunctionGestures"`, Objekt mit `SystemFunction`-Rohwert als Schlüssel und Array von `Direction`-Rohwerten als Wert (Format wie in Profilen, z. B. `{"volumeUp":["up","right"]}`). Immer geschrieben, auch leer (wie `launcherApps`). Tolerantes Decodieren pro Eintrag.
- **Zusammenführen:** reine Core-Funktion `ActionBindings.global(defaults:systemFunctions:)`. Defaults gewinnen immer; unter Systemfunktionen gewinnt die erste in `SystemFunction.allCases`-Reihenfolge (schützt vor manipuliertem Speicher). `ProfileCatalog` bekommt `init(global: ActionBindings, …)` und `replacingGlobal(_:)`, `ProfileSwitcher` bekommt `replaceGlobalBindings(_:)` (nur bei Änderung der Belegung, nie pro Ereignis). Der Hot Path bleibt ein Dictionary-Lookup.
- **Aufnahme:** einmaliger `captureHandler` in `MacGestureEventTap`; `GestureCaptureController` (spät angehängt wie `StrokeRecordingController`) entkoppelt das Ergebnis per `Task` aus dem Tap-Callback. Kein Timer. Trail und HUD laufen weiter, das HUD-Label heißt „Aufnahme“.
- **Ausführen:** `MacSystemFunctionPerformer` (aus der Git-Historie wiederhergestellt, Closure-Seam für Tests) und `RoutingActionPerformer`, der `.system` an ihn und alles andere an den Tastenkürzel-Performer gibt.
- **Bleibt unverändert:** `GestureAction`, `ActionMap`, `ActionResolver`, `GestureActionDispatcher`, `GestureActionPerformer`, `ProfileDecoder`, `PlannedAction` (dessen Medien-Einträge `mediaPlayPause`/`mediaNextTrack` gehören nicht zu #25), `openAppMenu`/App-Menü.

## Schnittstellen (Referenz für alle Tasks)

Core (`GestoCore/Sources/GestoCore`, kein AppKit):

```swift
// SystemFunction.swift (Text aus `git show 801a70d^:GestoCore/Sources/GestoCore/SystemFunction.swift`, Doku neu)
/// Global system functions the user binds to own gestures in the settings (issue #25). No default
/// gestures. Raw values are stable keys in `GestoSettings.systemFunctionGestures`; never rename.
public enum SystemFunction: String, Sendable, CaseIterable, Hashable {
    case volumeUp, volumeDown, toggleMute, brightnessUp, brightnessDown, missionControl
}

// BoundAction.swift (ändern): neuer Fall, description "system(volumeUp)"
case system(SystemFunction)

// GestureCapture.swift
public enum GestureCapture: Equatable, Sendable {
    case gesture(Gesture)   // non-empty
    case click              // never left the click radius
    case overflow           // more than maximumDirections
    case interrupted        // input stopped before a stroke ended
    /// The ending stroke of `outcome`, or nil if the event does not end a stroke.
    /// .deliver(g) -> .gesture(g); .replayClick -> .click;
    /// .suppress with phase == .up and feedback == .end(.discarded) -> .overflow; else nil.
    public init?(stroke outcome: StrokeOutcome, phase: PointerEvent.Phase)
}

// SystemFunctionBindings.swift
extension ActionBindings {
    /// Defaults wrapped as .builtIn plus each system function's gesture as .system. Empty gestures,
    /// gestures already bound by a default and later duplicates (SystemFunction.allCases order) are dropped.
    public static func global(defaults: ActionMap, systemFunctions: [SystemFunction: Gesture]) -> ActionBindings
}
public enum GestureAssignment: Equatable, Sendable {
    case accepted(Gesture)
    case noGesture
    case tooManyDirections
    case conflict(gesture: Gesture, with: BoundAction)
    case interrupted
    /// .click / empty gesture -> .noGesture; .overflow -> .tooManyDirections; .interrupted -> .interrupted;
    /// .gesture(g): conflict if globalBindings.action(for: g) is non-nil and != .system(function), else .accepted(g).
    public static func evaluate(_ capture: GestureCapture, for function: SystemFunction, globalBindings: ActionBindings) -> GestureAssignment
}

// ProfileCatalog.swift (ändern)
public init(global: ActionBindings, profiles: [ActionProfile] = [])   // Rumpf des bisherigen Inits
public init(global: ActionMap, profiles: [ActionProfile] = [])       // ruft self.init(global: ActionBindings(global), profiles:)
public func replacingGlobal(_ global: ActionBindings) -> ProfileCatalog

// ProfileSwitcher.swift (ändern): `public private(set) var catalog`
/// Re-overlays every profile on `global` and rewrites the dispatcher's bindings for the active
/// profile. Before the first `activate` only the catalog changes.
public func replaceGlobalBindings(_ global: ActionBindings)

// GestoSettings.swift (ändern)
public var systemFunctionGestures: [SystemFunction: Gesture]          // default [:]
init(..., systemFunctionGestures: [SystemFunction: Gesture] = [:])
public mutating func setGesture(_ gesture: Gesture?, for function: SystemFunction)  // nil or empty removes
// Tolerant decode via `[String: LossyGesture]` (private): drops unknown function keys, non-arrays, non-string
// items, unknown directions, [], consecutive repeats, > RecognizerConfiguration.defaultMaximumDirections.
// A non-object / null takes [:] and keeps the other fields. Encode `[String: [String]]` (sorted keys).
```

Mac (`GestoMac/Sources/GestoMac`, alles `@MainActor`, Logger `Logger(subsystem: "com.paulp143.gesto", category: "action")`, Namen nur `.public`, Gesten nur `.private`):

```swift
// MacSystemFunctionPerformer.swift: `git show 50d50ca^:GestoMac/Sources/GestoMac/MacSystemFunctionPerformer.swift`,
// nur Logger-Kategorie "action" und Doku ("global system functions (issue #25)") anpassen.
//   protocol SystemFunctionPerformer: AnyObject { func perform(_ function: SystemFunction) }
//   init(postMediaKey:openMissionControl:) mit Closure-Seam; mediaKeyType(for:), mediaKeyData1(keyType:isDown:),
//   mediaKeyEvent(keyType:isDown:) (syntheticEventMarker); down und up werden vor dem Posten erzeugt; Posten per Task;
//   Mission Control: com.apple.exposelauncher, Fallback /System/Applications/Mission Control.app.

// RoutingActionPerformer.swift
@MainActor final class RoutingActionPerformer: GestureActionPerformer {
    init(shortcuts: any GestureActionPerformer, systemFunctions: any SystemFunctionPerformer)
    func perform(_ action: BoundAction)   // .system(f) -> systemFunctions.perform(f); else shortcuts.perform(action)
}

// GestureCaptureController.swift
@MainActor protocol GestureCaptureSource: AnyObject {
    var canCapture: Bool { get }      // running and (DEBUG) no fixture recording
    var isCapturing: Bool { get }
    func beginCapture(_ completion: @escaping @MainActor (GestureCapture) -> Void)  // dismisses an open menu; replaces a pending capture silently; completion runs synchronously inside the tap callback
    func cancelCapture()              // drops a pending capture without calling its completion
}
@MainActor final class GestureCaptureController {
    static let hudLabel = "Aufnahme"
    func attach(_ source: any GestureCaptureSource)   // stored weak
    var isCapturing: Bool { get }
    /// false (nothing armed) if no source or !canCapture. The completion runs once via Task on the main actor.
    func beginCapture(_ completion: @escaping @MainActor (GestureCapture) -> Void) -> Bool
    func cancelCapture()
}

// MacGestureEventTap.swift (ändern)
private var captureHandler: (@MainActor (GestureCapture) -> Void)?
extension MacGestureEventTap: GestureCaptureSource   // canCapture = isRunning && !isRecording (DEBUG), else isRunning
// process(): nach dem DEBUG-Recorder-Block, vor `if case .deliver`:
//   if captureHandler != nil, let capture = GestureCapture(stroke: outcome, phase: event.phase) {
//       let handler = captureHandler; captureHandler = nil; handler?(capture); return .suppress }
// stop(): ein gesetzter Handler wird genommen und mit .interrupted aufgerufen. DEBUG startRecording unterbricht eine Aufnahme.
// recoverFromDisabledTap: Aufnahme bleibt scharf.

// ActionPresentation.swift: static func title(for function: SystemFunction) -> String
//   volumeUp "Lautstärke erhöhen", volumeDown "Lautstärke verringern", toggleMute "Ton aus/ein",
//   brightnessUp "Helligkeit erhöhen", brightnessDown "Helligkeit verringern", missionControl "Mission Control"
//   plus `case .system(let f): title(for: f)` im BoundAction-Switch.
// ActionShortcut.swift: `case .system: nil` (performed by SystemFunctionPerformer, no shortcut).
// SettingsModel: var systemFunctionGestures { settings.systemFunctionGestures }; func setGesture(_:for:)

// SystemFunctionsSettingsSection.swift
@MainActor @Observable final class SystemFunctionSettingsModel {
    struct Hint: Equatable { let function: SystemFunction; let text: String; let isError: Bool }
    private(set) var recordingFunction: SystemFunction?
    private(set) var hint: Hint?
    init(settings: SettingsModel, defaults: ActionMap, capture: GestureCaptureController)
    func gesture(for function: SystemFunction) -> Gesture?
    /// Title of the default/other function that hides a stored gesture, nil if effective.
    func shadowingTitle(for function: SystemFunction) -> String?
    func toggleRecording(for function: SystemFunction)   // starts, or cancels if it is the one recording
    func cancelRecording()
    func clearGesture(for function: SystemFunction)
}
struct SystemFunctionsSection: View { let model: SystemFunctionSettingsModel }
// Privates `session: Int` wird bei jedem Start und Abbruch erhöht; ein Ergebnis mit alter Session wird ignoriert.
// Ergebnis: evaluate(...) gegen ActionBindings.global(defaults:, systemFunctions: aktuell gespeichert) beim Abschluss;
//   .accepted -> setGesture + Erfolgstext; sonst Fehlertext; recordingFunction danach immer nil.
// beginCapture == false -> unavailableHint, nichts nimmt auf.
// Texte (static let): title "Systemfunktionen", recordButton "Aufnehmen", cancelButton "Abbrechen", clearButton "Entfernen",
//   unbound "Nicht belegt",
//   recordingHint "Zeichne jetzt die Geste mit gedrückter rechter Maustaste. Escape bricht ab.",
//   conflictHint(gesture:actionTitle:) "\(g) ist bereits belegt mit „\(title)“. Nichts wurde geändert.",
//   noGestureHint "Keine Geste erkannt. Halte die rechte Maustaste gedrückt und ziehe in mindestens eine Richtung.",
//   tooManyHint "Zu viele Richtungen (höchstens 8).",
//   interruptedHint "Aufnahme abgebrochen, weil die Gestenerkennung gestoppt wurde.",
//   unavailableHint "Aufnehmen geht nur, während Gesten erkannt werden (Allgemein) und die Berechtigung erteilt ist.",
//   savedHint(gesture:functionTitle:) "Gespeichert: \(g) für „\(title)“.",
//   shadowedCaption(title:) "wird von „\(title)“ überdeckt",
//   footer "Systemfunktionen haben keine Standardgeste. Eine bereits belegte Geste wird abgelehnt. In Apps mit eigenem Profil (z. B. VS Code, Finder) gilt dort die Geste des Profils."
// Zeile je SystemFunction.allCases: Badge mit Geste oder „Nicht belegt“, Titel, Überdeckt-Hinweis, Spacer, ein Button
//   „Aufnehmen“ (in der aufnehmenden Zeile „Abbrechen“ mit .keyboardShortcut(.cancelAction)), „Entfernen“ wenn belegt;
//   die Buttons der anderen Zeilen sind .disabled, solange irgendeine Zeile aufnimmt; Hinweiszeile unter der Zeile
//   von hint.function (rot bei isError), recordingHint unter der aufnehmenden Zeile; kein Timer, keine Animation.

// GesturesSettingsPane.swift: init(settings:, actionMap:, capture: GestureCaptureController, planned:), @State systemFunctions,
//   Reihenfolge: Pausenhinweis, sections.prefix(1), SystemFunctionsSection, sections.dropFirst(); .onDisappear { cancelRecording() }.
// SettingsView.swift: SettingsDependencies bekommt `let gestureCapture: GestureCaptureController`.
// AppDelegate.swift: siehe Task S12.
```

## Tasks

Jeder Task endet grün (Core und Mac), Test zuerst (Red-Green), ein atomarer Commit je Task, `tasks/todo.md` abhaken.

### Task S1: `SystemFunction`
- **Dateien:** `GestoCore/Sources/GestoCore/SystemFunction.swift`, `GestoCore/Tests/GestoCoreTests/SystemFunctionTests.swift`.
- **Tests:** Rohwerte fest `["volumeUp","volumeDown","toggleMute","brightnessUp","brightnessDown","missionControl"]`; `allCases.count == 6`.
- **Verifikation:** Core.

### Task S2: `BoundAction.system` und Mac-Switches
- **Dateien:** `BoundAction.swift`, `GestoMac/Sources/GestoMac/ActionPresentation.swift`, `GestoMac/Sources/GestoMac/ActionShortcut.swift`, Tests dazu (`GestureActionDispatcherTests`, `ActionPresentationTests`, `ActionShortcutTests`).
- **Tests:** `description == "system(volumeUp)"`; `.system` erreicht den Performer und `resolve` liefert `.enabled(.system)` auch bei `disabledActions == Set(GestureAction.allCases)`; alle 6 Titel exakt, nicht leer, eindeutig, verschieden von den `GestureAction`-Titeln; `shortcut(for: .system(f)) == nil` für alle f.
- **Verifikation:** Core + Mac.

### Task S3: `GestureCapture`
- **Dateien:** `GestureCapture.swift`, `GestureCaptureTests.swift` (mit echtem `StrokeTracker`).
- **Tests:** rechter Strich → `.gesture(→)`; Klick → `.click`; 9-Richtungs-Zickzack → `.overflow`; Drags und Downs → nil, auch ein Down während eines laufenden Strichs.
- **Verifikation:** Core.

### Task S4: Globale Belegung und Konfliktprüfung
- **Dateien:** `SystemFunctionBindings.swift`, `SystemFunctionBindingsTests.swift`.
- **Tests:** `global` enthält alle Defaults und die Systemeinträge; Default-Kollision verwirft den Systemeintrag; Duplikat zwischen Funktionen behält die erste in `allCases`-Reihenfolge; leere Gesten entfallen. `evaluate`: frei (↑, ←↑) → accepted; eigene Geste erneut aufnehmen → accepted; ← → Konflikt mit `.builtIn(.back)`; ↓ → Konflikt mit `.builtIn(.openAppMenu)`; Geste einer anderen Funktion → `.system(other)`; Präfix ist kein Konflikt (←↑ gegen ←); `.click` → noGesture; `.overflow` → tooManyDirections; `.interrupted` → interrupted.
- **Verifikation:** Core.

### Task S5: Katalog und Switcher neu aufbauen
- **Dateien:** `ProfileCatalog.swift`, `ProfileSwitcher.swift`, `ProfileCatalogTests.swift`, `ProfileSwitcherTests.swift`.
- **Tests:** `replacingGlobal` behält die Profile, ein Profil überschreibt weiter eine Systemgeste mit gleichem Schlüssel; `replaceGlobalBindings` bei aktivem Profil schreibt die Dispatcher-Bindings neu (Systemgeste wirkt, Profil gewinnt); vor dem ersten `activate` bleibt der Dispatcher unberührt; `disabledActions` bleiben unberührt.
- **Verifikation:** Core.

### Task S6: Einstellungsfeld
- **Dateien:** `GestoSettings.swift`, `GestoSettingsTests.swift` (vier festgenagelte JSON-Strings an den Zeilen ~32, 89, 103, 134 um `"systemFunctionGestures":{}` ergänzen, sortiert zuletzt).
- **Tests:** Default leer; Round-Trip; exaktes JSON `"systemFunctionGestures":{"missionControl":["up","down","up"],"volumeUp":["up"]}`; `setGesture(nil)` und `setGesture(.empty)` entfernen; tolerantes Decodieren verwirft unbekannte Funktion, Nicht-Array, Nicht-String-Element, unbekannte Richtung, `[]`, `["up","up"]`, 9 Richtungen; Nicht-Objekt/`null` → `[:]`, andere Felder bleiben.
- **Verifikation:** Core + Mac.

### Task S7: Performer
- **Dateien:** `MacSystemFunctionPerformer.swift` (wiederhergestellt), `RoutingActionPerformer.swift`, `MacSystemFunctionPerformerTests.swift` (aus `git show 50d50ca^:GestoMac/Tests/GestoMacTests/MacSystemFunctionPerformerTests.swift`, an den neuen Seam anpassen), `RoutingActionPerformerTests.swift`, `GestoMac/project.yml` (beide Quellen in `GestoMacTests.sources`).
- **Tests:** die alten Performer-Tests (Medientasten-Typen, `data1`, Event-Marker, `perform` mit Sinks); `.system` geht nur an den Systemperformer, `.builtIn` und `.custom` nur an den Tastenkürzel-Performer.
- **Verifikation:** Mac.

### Task S8: Aufnahme im Event-Tap
- **Dateien:** `MacGestureEventTap.swift`, `MacGestureEventTapCaptureTests.swift`.
- **Tests:** laufende Aufnahme: Strich ergibt `.gesture(→)` im Handler, `onGesture` wird nicht gerufen, Entscheidung `.suppress`, einmalig (nächster Strich wird normal geliefert); Klick → `.click` und `.suppress` (nicht `.replayClick`); Überlauf → `.overflow`; ↓ während der Aufnahme mit `opensMenu == true` öffnet das Menü nicht; `beginCapture` schließt ein offenes Menü; `cancelCapture` → kein Handler-Aufruf, normale Lieferung; `stop()` während der Aufnahme → genau einmal `.interrupted`; `canCapture` ist false ohne gestarteten Tap; DEBUG: `startRecording` unterbricht die Aufnahme, `canCapture` ist false während einer Fixture-Aufnahme.
- **Verifikation:** Mac.

### Task S9: `GestureCaptureController`
- **Dateien:** `GestureCaptureController.swift`, `GestoMac/project.yml`, `GestoMac/Tests/GestoMacTests/SettingsTestDoubles.swift` (`FakeGestureCaptureSource`), `GestureCaptureControllerTests.swift`.
- **Tests:** false ohne Quelle oder bei `!canCapture`; Completion ist verzögert (leer vor dem Abwarten, danach ein Wert); `cancelCapture` und `isCapturing` reichen an die Quelle durch; Quelle wird schwach gehalten.
- **Verifikation:** Mac.

### Task S10: Einstellungsmodell
- **Dateien:** `SettingsModel.swift`, `SystemFunctionsSettingsSection.swift` (Modell plus minimale View), `GestoMac/project.yml`, `SystemFunctionSettingsModelTests.swift`, `SettingsModelTests.swift`.
- **Tests:** angenommen speichert und zeigt den Erfolgshinweis; Konflikt mit ← speichert nichts und liefert „← ist bereits belegt mit „Zurück“. Nichts wurde geändert.“; Konflikt mit anderer Funktion nennt deren Titel; Klick → `noGestureHint`; `.interrupted` → `interruptedHint`; nicht verfügbar → `unavailableHint`, `recordingFunction` bleibt nil; erneutes Umschalten derselben Funktion bricht ab; veraltetes Ergebnis nach Abbruch wird ignoriert; `clearGesture` entfernt die Geste; `shadowingTitle` meldet eine gespeicherte, von einem Default überdeckte Geste; `SettingsModel.setGesture` löst `onChange` aus.
- **Verifikation:** Mac.

### Task S11: Section in den Gesten-Tab einbauen
- **Dateien:** `GesturesSettingsPane.swift`, `SettingsView.swift`, `SystemFunctionsSettingsSection.swift` (vollständige View), `SettingsTestDoubles.swift` (`makeTestSettingsDependencies()` mit `gestureCapture: GestureCaptureController()`), `GesturesSettingsPaneTests.swift` (die vier Init-Aufrufe mit `capture: GestureCaptureController()`).
- **Tests:** Layout mit 0 und mit 6 belegten Funktionen und während der Aufnahme; `SettingsWindowTests` bleibt grün mit der neuen Abhängigkeit.
- **Verifikation:** Mac.

### Task S12: `AppDelegate` verdrahten
- **Datei:** `AppDelegate.swift`.
- **Logik:** `let gestureCapture = GestureCaptureController()` und in die `SettingsDependencies`; Performer wird `RoutingActionPerformer(shortcuts: MacShortcutActionPerformer(), systemFunctions: MacSystemFunctionPerformer())`; `private var appliedSystemFunctionGestures`; in `startProfiles` zuerst aus den Einstellungen setzen, dann `catalog = result.catalog.replacingGlobal(.global(defaults: actionMap, systemFunctions: applied))` vor `ProfileSwitcher(...)`; `gestureCapture.attach(source)` direkt nach `eventTap = source`; in `onWindowPresenceChange` bei geschlossenem Fenster `gestureCapture.cancelCapture()`; in `settingsModel.onChange` `applySystemFunctionGestures(...)`, das bei unveränderter Belegung früh zurückkehrt, sonst `applied` setzt und `profileSwitcher?.replaceGlobalBindings(.global(...))` ruft; `feedbackLabel`: erste Zeile `if gestureCapture.isCapturing { return GestureCaptureController.hudLabel }`; Aufnahmeergebnis loggen (`Recorded \(g) for \(function.rawValue)`: Gesten `.private`, Namen `.public`).
- **Tests:** kein Unit-Test (`AppDelegate` ist nicht im Testtarget); `xcodebuild … build` ohne Warnungen und manuelle Checkliste unten.
- **Verifikation:** Mac (Test und Build).

### Task S13: Dokumentation
- **Dateien:** `README.md` (englisch, neuer Abschnitt „System functions“ nach „App menu“: Belegen, Konflikte, Profile gewinnen, Hardware-Grenzen, Datenschutz), `gesto_features.md` (deutsch: Zeile ~139 neu, die Systemfunktionen sind jetzt globale Nutzergesten (#25); Liste bei ~45 ergänzen), `tasks/todo.md`.
- **Verifikation:** `grep -rn "nicht als globale Gesten" /Users/paul/projects/Gesto --include='*.md'` findet außerhalb `tasks/` nichts; Core + Mac grün. Issue #25 danach umbenennen/aktualisieren (Titel „Systemfunktionen mit eigenen Gesten belegbar“, Text), wenn der Nutzer zustimmt.

## Randfälle (Auswahl)

- Aufnahme bei gestopptem Tap (pausiert, keine Berechtigung): `beginCapture` liefert false, Hinweis `unavailableHint`.
- Fenster schließt oder Tab wechselt während der Aufnahme: Aufnahme wird abgebrochen (`onDisappear`, `onWindowPresenceChange(false)`); ein spätes Ergebnis wird durch die Session-Zählung ignoriert.
- Einstellungen ändern sich während der Aufnahme: Konflikte werden beim Abschluss gegen die dann gespeicherten Belegungen geprüft.
- Aufnahme bei offenem App-Menü: `beginCapture` schließt das Menü.
- Aufnahme und Debug-Fixture-Aufnahme schließen sich aus.
- Gespeicherte Geste, die ein künftiger Default überdeckt: bleibt gespeichert, zeigt „wird von … überdeckt“, wirkt nicht.
- Ein Profil mit derselben Geste gewinnt in seiner App (gewollt, Hinweis im Footer).
- Protokoll: nur Pfeilsymbole (`.private`) und Rohwert-Namen; keine Koordinaten.

## Risiken / Prüfung auf echtem Mac (blockiert GO, nicht den Plan)

- Medientasten verhalten sich je nach Hardware verschieden: Helligkeit wirkt nur auf eingebaute und Apple-Displays, Lautstärke nicht auf Ausgaben ohne Software-Lautstärke (HDMI, DisplayPort, manche USB-Interfaces → macOS zeigt „nicht verfügbar“). Gesto kann das nicht erkennen und loggt es nicht; README erklärt es.
- Die Aufnahme schluckt einen Rechtsklick, wenn der Nutzer vergisst, dass er aufnimmt; begrenzt auf einen Strich.
- Sichtbare UI-Änderung (neue Section) braucht die Freigabe des Nutzers bei `/ship`.
- Manuelle Checkliste: Lautstärke lauter/leiser/stumm, Helligkeit (eingebautes Display), Mission Control je mit eigener Geste; Aufnahme innerhalb und außerhalb des Einstellungsfensters; Escape bei aktivem Fenster; Fenster schließen während der Aufnahme; Pause über den Schalter in der Menüleiste während der Aufnahme (zeigt `interruptedHint`); Rechtsklick während der Aufnahme wird verschluckt und meldet `noGestureHint`; Konflikt mit ←, ↓ und einer anderen Funktion wird abgelehnt; belegte Geste in VS Code wird nur dort überschrieben, wo das Profil sie bindet; Entfernen; Neustart behält die Belegung.
