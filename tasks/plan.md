# Plan: Issue #29 – Hilfeleiste bei App-Aktivierung einblenden

> **Status:** Aktiv. Plan für /build (Tasks 1–7). #28-Plan liegt in `tasks/archive/28-help-bar-overlay-plan.md`.

## Ziel

Bei jeder App-Aktivierung (⌘Tab, Dock, Klick, App-Menü-Starter) erscheint die Hilfeleiste aus #28 mit den Gesten der neuen App. Auslöser ist `NSWorkspace.didActivateApplicationNotification`, kein Timer und keine Abfrageschleife. Nur solange Gesten laufen (`GestureInputStatus.running`). Abschaltbar im Tab „Allgemein“, Standard an.

## Abhängigkeit

Setzt #28 Tasks 3–9 voraus (`HelpBarController`, `AppDelegate.helpBar`, `AppDelegate.showHelpBar(for:)`, Hilfeleisten-Section in `GeneralSettingsPane`, `GeneralSettingsPaneTests.swift`, Debug-Menüpunkt). Spezifikation dazu: `tasks/plan.md` (Task 9 ab Zeile ~522). Tasks 2–4 hier hängen nicht von #28-Code ab, laufen aber erst nach Task 0, damit keine Konflikte mit offenen #28-Änderungen entstehen (`GestoSettingsTests.swift` ist aktuell im #28-Branch uncommitted geändert).

## Nutzerentscheidungen (2026-11-14)

| Punkt | Entscheidung |
|---|---|
| Auslöser | Jede App-Aktivierung, nicht nur durch Gesto |
| Häufigkeit | Bei jeder Aktivierung, keine Deduplizierung |
| Schalter | Toggle „Hilfeleiste beim App-Wechsel zeigen“ in „Allgemein“, Standard an |
| „Gesto-Gestenmodus“ | = Status `.running`. Pausiert, keine Berechtigung, nicht verfügbar → keine Leiste |

## Architekturentscheidungen

| Punkt | Entscheidung | Begründung |
|---|---|---|
| Beobachter | Den vorhandenen `WorkspaceActivationObserver` weiterverwenden ([AppDelegate.swift:225-227](../GestoMac/Sources/GestoMac/AppDelegate.swift)); seine Closure ruft neu `handleAppActivation(bundleIdentifier:)` | Ein zweiter Beobachter garantiert keine Reihenfolge zu `dismissMenu()` |
| Reihenfolge | Erst `activateProfile(for:)` (schließt das App-Menü, [AppDelegate.swift:231-236](../GestoMac/Sources/GestoMac/AppDelegate.swift)), dann Entscheidung zur Leiste | `showHelpBar` verweigert bei offenem Menü (tasks/plan.md:542-546) |
| Entscheidungslogik | Reine Funktion `HelpBarActivationPolicy.decision(...)` in **GestoCore** → `.show` / `.hide` / `.ignore` | Testbar mit `swift test`, nutzt nur `GestureInputStatus` (Core); Windows braucht dieselbe Regel |
| Gesto selbst wird aktiv (Einstellungsfenster) | `.hide` | Leiste würde sonst die vorherige App beschreiben; bei ⌘Tab gibt es keinen Klick, der sie schließt |
| `nil`-Bundle-ID | `.show` (globale Gesten) | `showHelpBar(for: nil)` liefert die globalen |
| HUD-Nachanzeige (0,6 s) nach einer Geste, die die App wechselt | Leiste gewinnt: `GestureFeedbackController.endLinger()` blendet die Nachanzeige sofort aus | Warten bräuchte Timer und Zustand |
| Strich sichtbar | #28-Guard bleibt, Aktivierung wird verworfen | Selten, kein Aufschub-Zustand |
| Leiste schon sichtbar | Erneut `show` → neuer Inhalt, Zeit beginnt neu | Verhalten von `HelpBarController.show` aus #28 (tasks/plan.md:274-286) |
| App-Start | Keine Leiste (nur spätere Aktivierungen melden sich) | Kein Rauschen bei Anmeldung |
| Toggle aus bei sichtbarer Leiste | Leiste läuft normal aus | Kein zusätzlicher Pfad |
| Toggle-Prüfung | In `handleAppActivation`, **nicht** in `showHelpBar` | Debug-Menüpunkt soll auch bei abgeschaltetem Toggle funktionieren |
| Stepper „Hilfeleiste: N Sekunden“ | `.disabled(!settings.showsHelpBarOnActivation)` | Im Release erscheint die Leiste nur über Aktivierung |
| Debug-Menüpunkt „Hilfeleiste zeigen“ | Bleibt, nur Doc-Kommentar anpassen | Manueller Test ohne App-Wechsel |
| Einstellung lesen | Bei jeder Aktivierung aus `settingsModel.settings`; `onChange` unverändert | Wie die Dauer in `showHelpBar` |
| Bundle-ID-Vergleich | Exaktes `==`, Gesto-ID einmal aus `Bundle.main.bundleIdentifier` (`com.paulp143.gesto`, project.yml:42) | Keine Allokation pro Aktivierung |

## Performance

- Pro Aktivierung: ein Struct-Lesen, ein Enum-Vergleich, höchstens ein String-`==`, bevor Bindungen berechnet werden. Bindungen nur bei `.show` (gleiche Kosten wie #28 pro Einblenden).
- Kein neuer Timer, nichts pro Mausbewegung. `endLinger()` bricht nur einen vorhandenen Timer ab.
- Keine Logs der Bundle-ID in diesem Pfad, kein Netzwerk.

## Gemeinsame Befehle

- Core: `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- Mac-Tests: `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test`
- Mac-Build: `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build`

`project.yml` ändert sich nicht (keine neue Mac-Quelldatei; neue Dateien nur in GestoCore, das SwiftPM selbst findet).

## Git-Regeln

Dateien einzeln adden. `Signing.xcconfig`, `Gesto.xcscheme`, `tasks/*` und unversionierte Notizdateien nie committen, `CLAUDE.md` nicht ändern. Vor dem ersten Commit `git config user.email` = noreply-Adresse prüfen. Jede Commit-Nachricht endet mit der Zeile `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

---

### Task 0: Plan aktivieren und Branch anlegen (nach Abschluss von #28)

- **Zweck & Ziel:** #28-Plan archivieren, diesen Plan für `/build` aktivieren, Branch erzeugen.
- **Vorbedingung:** Alle Tasks 1–10 in `tasks/todo.md` (#28) sind `[x]`, der Arbeitsbaum ist sauber (`git status --porcelain` zeigt höchstens `tasks/*`). Sonst **stoppen und nachfragen**.
- **Schritte:**
  1. `cd /Users/paul/projects/Gesto`
  2. `mv tasks/plan.md tasks/archive/28-help-bar-overlay-plan.md && mv tasks/todo.md tasks/archive/28-help-bar-overlay-todo.md` (Namensschema wie `tasks/archive/25-system-functions-*.md`)
  3. `mv tasks/plan-29.md tasks/plan.md && mv tasks/todo-29.md tasks/todo.md`
  4. Prüfen, dass der #28-PR-Stand gepusht ist; dann `git switch -c feat/29-help-bar-on-activation feat/28-help-bar-overlay`
  5. PR-Ziel später: `feat/28-help-bar-overlay` (bzw. `feat/26-help-bar`, falls #28 schon gemergt ist), Text mit `Closes #29`.
- **Kein Commit** (nur `tasks/*`).
- **Akzeptanzkriterien:**
  - [ ] `tasks/plan.md` beginnt mit „# Plan: Issue #29“
  - [ ] `tasks/archive/28-help-bar-overlay-plan.md` existiert
  - [ ] Branch `feat/29-help-bar-on-activation` ist ausgecheckt

---

### Task 1: Einstellung `showsHelpBarOnActivation` in `GestoSettings`

- **Zweck & Ziel:** Neue persistierte Bool-Einstellung, Standard `true`, tolerant dekodiert.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/GestoSettings.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/GestoSettingsTests.swift`
- **Imports:** keine neuen.
- **Schnittstelle:**

```swift
/// `true`: the help bar appears whenever another app is activated (issue #29). `false`: it
/// appears only on manual request. Default: `true`. A missing, `null` or non-boolean value
/// takes the default.
public var showsHelpBarOnActivation: Bool

public init(
    gesturesEnabled: Bool = true,
    disabledActions: Set<GestureAction> = [],
    launcherApps: MenuSlots<LauncherApp> = .empty,
    systemFunctionGestures: [SystemFunction: Gesture] = [:],
    helpBarDurationSeconds: Int = GestoSettings.defaultHelpBarDurationSeconds,
    showsHelpBarOnActivation: Bool = true
)
```

- **Implementierungslogik:**
  1. Property mit obigem Doc-Kommentar direkt nach `helpBarDurationSeconds` (nach Zeile ~46) einfügen.
  2. Init-Parameter als letzten Parameter ergänzen, im Rumpf `self.showsHelpBarOnActivation = showsHelpBarOnActivation` nach der Dauer-Zuweisung.
  3. `CodingKeys`: `case showsHelpBarOnActivation` nach `case helpBarDurationSeconds` (Zeile ~104).
  4. `init(from:)` nach der Dauer (Zeile ~145): `showsHelpBarOnActivation = (try? container.decodeIfPresent(Bool.self, forKey: .showsHelpBarOnActivation)) ?? defaults.showsHelpBarOnActivation` – gleiches Muster wie `gesturesEnabled`.
  5. `encode(to:)` nach Zeile ~153: `try container.encode(showsHelpBarOnActivation, forKey: .showsHelpBarOnActivation)`.
  6. Vorhandene Kommentare nicht kürzen.
- **Randfälle:** fehlender Schlüssel, `null`, Zahl, String, Array, Objekt → `true`; Geschwisterfelder bleiben erhalten.
- **Tests (zuerst schreiben, RED):**
  - `defaultsAreDocumented`: Zeile `#expect(GestoSettings.default.showsHelpBarOnActivation == true)` ergänzen.
  - `encodedJSONIsStable`: Erwartung ersetzen durch `#"{"disabledActions":[],"gesturesEnabled":true,"helpBarDurationSeconds":4,"launcherApps":{},"showsHelpBarOnActivation":true,"systemFunctionGestures":{}}"#`. Name und Kommentar unverändert.
  - `@Test("help bar on activation round-trips") func helpBarOnActivationRoundTrips() throws`: `let settings = GestoSettings(showsHelpBarOnActivation: false)`; `#expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)`; `#expect(settings.showsHelpBarOnActivation == false)`.
  - `@Test("stored data without showsHelpBarOnActivation keeps it on and the other fields") func missingHelpBarOnActivationTakesDefault()`: Daten `{"gesturesEnabled":false}` → `showsHelpBarOnActivation == true`, `gesturesEnabled == false`.
  - `@Test("non-boolean showsHelpBarOnActivation takes the default and keeps siblings", arguments: ["0", "1", #""false""#, "null", "[]", "{}"]) func nonBooleanHelpBarOnActivationTakesDefault(_ raw: String)`: JSON `{"helpBarDurationSeconds":9,"showsHelpBarOnActivation":\(raw)}` → `showsHelpBarOnActivation == true`, `helpBarDurationSeconds == 9`.
  - Dekodieren über `GestoSettings.decoded(from: Data(json.utf8))` wie in den bestehenden Tests.
- **Verifikation:** Core-Befehl.
- **Commit:** `Add help bar on activation setting`
- **Akzeptanzkriterien:**
  - [ ] Signatur wie oben
  - [ ] 3 neue Tests + 2 angepasste grün
  - [ ] Keine Warnungen

---

### Task 2: `HelpBarActivationPolicy` in GestoCore

- **Zweck & Ziel:** Reine O(1)-Entscheidung, was eine App-Aktivierung mit der Leiste macht.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/HelpBarActivationPolicy.swift`
  - Testdatei (neu): `GestoCore/Tests/GestoCoreTests/HelpBarActivationPolicyTests.swift`
- **Imports:** Quelle: keine (kein `import Foundation` nötig). Test: `import Testing` und `@testable import GestoCore` (wie die übrigen Core-Tests; prüfen).
- **Schnittstelle (vollständige Datei):**

```swift
/// What an app activation does with the help bar (issue #29).
public enum HelpBarActivationDecision: Sendable, Equatable {
    /// Show the help bar for the activated app. A visible bar gets the new content and a fresh timer.
    case show
    /// Hide a visible bar: Gesto itself became active, so the bar would describe the previous app.
    case hide
    /// Leave the bar alone: automatic showing is off or gestures are not running.
    case ignore
}

/// Pure rule for the automatic help bar (issue #29). O(1), no allocation; called once per app
/// activation, before any bindings are computed.
public enum HelpBarActivationPolicy {
    /// `.ignore` if `showsOnActivation` is off or `status` is not `.running`; otherwise `.hide` if
    /// `bundleIdentifier` equals `ownBundleIdentifier` (both non-nil, exact match, as both come from
    /// the system); otherwise `.show` (also for a `nil` identifier: the globals apply there).
    public static func decision(
        forActivatedBundleIdentifier bundleIdentifier: String?,
        ownBundleIdentifier: String?,
        showsOnActivation: Bool,
        status: GestureInputStatus
    ) -> HelpBarActivationDecision {
        guard showsOnActivation, status == .running else { return .ignore }
        if let bundleIdentifier, bundleIdentifier == ownBundleIdentifier { return .hide }
        return .show
    }
}
```

- **Randfälle:** beide IDs `nil` → `.show`; eigene App bei Toggle aus oder Status ≠ running → `.ignore` (nicht `.hide`; die Leiste ist dann ohnehin aus bzw. läuft aus).
- **Tests** (`@Suite("Help bar activation policy") struct HelpBarActivationPolicyTests`, `private let own = "com.paulp143.gesto"`, `private let finder = "com.apple.finder"`):
  - `showsForAnotherAppWhileRunning`: Finder, on, `.running` → `.show`
  - `showsForANilBundleIdentifier`: `nil`, own, on, `.running` → `.show`
  - `hidesWhenGestoItselfIsActivated`: own, own, on, `.running` → `.hide`
  - `nilOwnIdentifierNeverHides`: `nil`, `nil`, on, `.running` → `.show`
  - `ignoresWhenTheToggleIsOff`: Finder → `.ignore`; own → `.ignore` (beide mit `showsOnActivation: false`, `.running`)
  - `@Test(arguments: [GestureInputStatus.inactive, .paused, .permissionMissing, .unavailable]) func ignoresUnlessRunning(_ status: GestureInputStatus)`: Finder → `.ignore`; own → `.ignore`. Vorher in [GestureInputStatus.swift](../GestoCore/Sources/GestoCore/GestureInputStatus.swift) die exakten Case-Namen prüfen und ggf. alle Nicht-`.running`-Cases aufnehmen.
- **Verifikation:** Core-Befehl (inkl. `PlatformPurityTests`).
- **Commit:** `Add the help bar activation policy`
- **Akzeptanzkriterien:**
  - [ ] Datei exakt wie oben
  - [ ] Alle 6 Tests grün, Purity-Test grün

---

### Task 3: `GestureFeedbackController.endLinger()`

- **Zweck & Ziel:** Die 0,6-s-Nachanzeige des HUD sofort beenden können, ohne einen sichtbaren Strich zu berühren.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/GestureFeedbackController.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/GestureFeedbackControllerTests.swift`
- **Schnittstelle:**

```swift
/// `true` between a recognized end and the linger timer (the HUD shows the final gesture).
private var isLingering = false

/// Ends the HUD linger after a recognized gesture right away (issue #29: the help bar takes the
/// bottom of the screen). No-op unless lingering; never touches a visible stroke.
func endLinger() {
    guard isLingering else { return }
    isLingering = false
    timer.cancel()
    surface.hideHUD()
}
```

- **Implementierungslogik:**
  1. `isLingering` bei den übrigen privaten Zustandsvariablen einfügen.
  2. `present(_:)`, im Zweig `if update.isFirst || !isStrokeVisible {` direkt nach `timer.cancel()`: `isLingering = false`.
  3. `finish(_:)`, Fall `.recognized`: vor `timer.schedule` `isLingering = true`; Closure ändern zu `{ [weak self, surface] in self?.isLingering = false; surface.hideHUD() }` (HUD wird auch ohne `self` ausgeblendet). Mehrzeilig formatieren.
  4. `finish(_:)`, Fall `.discarded`: vor `timer.cancel()` `isLingering = false`.
  5. `endLinger()` als internal Methode nach `finish` bzw. bei den öffentlichen Methoden einfügen.
  6. Bestehende Kommentare unverändert lassen.
- **Concurrency:** Klasse ist `@MainActor`; der Timer-Closure-Typ von `OneShotTimer.schedule` vorher prüfen (`@MainActor`-Closure?). Falls die Closure nicht main-actor-isoliert ist, `self?.isLingering` nicht direkt setzen, sondern stattdessen in `endLinger()`/neuem Strich ausreichend: dann **stoppen und nachfragen**, keine `@unchecked`-Lösung.
- **Tests** (bestehende Helfer `makeController()`, `update(...)`, `point(...)`, Doubles `RecordingFeedbackSurface`, `ManualOneShotTimer` mit `pendingDelay`, `cancelCount`, `fire()`; Aufruf-Liste leeren wie in den vorhandenen Linger-Tests, ca. Zeilen 81–120):
  - `endLingerHidesTheLingeringHUD`: Strich, `.end(.recognized(Gesture(.right)))`, Aufrufe leeren, `endLinger()` → `surface.calls == [.hideHUD]`, `timer.pendingDelay == nil`, `timer.cancelCount >= 1`
  - `endLingerWhileIdleDoesNothing`: frischer Controller → `surface.calls.isEmpty`, `timer.cancelCount == 0`
  - `endLingerDuringAStrokeDoesNothing`: Strich sichtbar, Aufrufe leeren, `endLinger()` → kein `.hideHUD` in `surface.calls`, `controller.isStrokeVisible == true`
  - `endLingerAfterTheLingerFiredDoesNothing`: recognized, `timer.fire()`, leeren, `endLinger()` → `surface.calls.isEmpty`
  - `endLingerAfterADiscardedEndDoesNothing`: discarded, leeren, `endLinger()` → `surface.calls.isEmpty`
  - `endLingerTwiceHidesOnce`: recognized, leeren, `endLinger()` zweimal → `surface.calls == [.hideHUD]`
  - Bestehende Tests (`recognizedEndShowsGestureAndLingers`, `newStrokeDuringLingerCancelsItAndRestartsText`) bleiben grün.
- **Verifikation:** Mac-Tests-Befehl.
- **Commit:** `Let the help bar end the HUD linger`
- **Akzeptanzkriterien:**
  - [ ] 6 neue Tests grün, alte unverändert grün
  - [ ] Keine Concurrency-Warnungen

---

### Task 4: Toggle im Tab „Allgemein“

- **Zweck & Ziel:** Nutzer kann das automatische Einblenden abschalten.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/SettingsModel.swift`, `GestoMac/Sources/GestoMac/GeneralSettingsPane.swift`
  - Testdateien: `GestoMac/Tests/GestoMacTests/SettingsModelTests.swift`, `GestoMac/Tests/GestoMacTests/GeneralSettingsPaneTests.swift` (von #28 angelegt)
- **SettingsModel** (nach `helpBarDurationSeconds` aus #28, Muster wie `gesturesEnabled`, [SettingsModel.swift:26-30](../GestoMac/Sources/GestoMac/SettingsModel.swift)):

```swift
/// Binding target for "Hilfeleiste beim App-Wechsel zeigen" (issue #29). Writing persists; the
/// app delegate reads the value on every app activation.
var showsHelpBarOnActivation: Bool {
    get { settings.showsHelpBarOnActivation }
    set { store.update { $0.showsHelpBarOnActivation = newValue } }
}
```

- **GeneralSettingsPane:**
  1. Bei den anderen `static let`-Texten: `static let helpBarOnActivationTitle = "Hilfeleiste beim App-Wechsel zeigen"`
  2. In der #28-Hilfeleisten-Section als erste Zeile: `Toggle(Self.helpBarOnActivationTitle, isOn: $settings.showsHelpBarOnActivation)`
  3. An den #28-`Stepper(...)` anhängen: `.disabled(!settings.showsHelpBarOnActivation)`
  4. Hinweistext der Section unverändert.
  5. Doc-Kommentar des Structs um „, help bar on app activation (issue #29)“ ergänzen, nichts kürzen.
  6. Name der Binding-Variable (`settings`) an die tatsächliche Pane anpassen (vorher lesen).
- **Tests:**
  - `@Test("help bar on activation defaults to on") func helpBarOnActivationDefaultsToOn()`: `model.showsHelpBarOnActivation == true`
  - `@Test("writing help bar on activation persists and mirrors") func writingHelpBarOnActivationPersists()`: auf `false` setzen → `model.settings.showsHelpBarOnActivation == false` und `GestoSettings.decoded(from: storage.data).showsHelpBarOnActivation == false`
  - `@Test("help bar on activation change is forwarded once") func helpBarOnActivationChangeIsForwardedOnce()`: zweimal `false` setzen → `recorder.values == [GestoSettings(showsHelpBarOnActivation: false)]`
  - In `GeneralSettingsPaneTests`: `@Test func activationToggleTitleIsGerman()`: `GeneralSettingsPane.helpBarOnActivationTitle == "Hilfeleiste beim App-Wechsel zeigen"`
  - Setup (`InMemorySettingsStorage`, `ModelChangeRecorder`) wie in den bestehenden Tests ([SettingsModelTests.swift:5-38](../GestoMac/Tests/GestoMacTests/SettingsModelTests.swift)); Namen der Recorder-Eigenschaft vorher prüfen.
- **Verifikation:** Mac-Tests-Befehl.
- **Commit:** `Add the help bar on activation toggle to the General tab`
- **Akzeptanzkriterien:**
  - [ ] 4 neue Tests grün
  - [ ] Stepper ist bei ausgeschaltetem Toggle deaktiviert

---

### Task 5: Verdrahtung im AppDelegate

- **Zweck & Ziel:** App-Aktivierung → Profilwechsel → Policy → Leiste zeigen/ausblenden.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/AppDelegate.swift`, `GestoMac/Sources/GestoMac/StatusMenu.swift`
- **Imports:** keine neuen (`GestoCore` ist in AppDelegate bereits importiert; prüfen).
- **AppDelegate:**
  1. Neue Property bei den übrigen privaten Properties:

```swift
/// Gesto's own bundle identifier, read once. Activating Gesto hides the help bar (issue #29).
private let ownBundleIdentifier = Bundle.main.bundleIdentifier
```

  2. Neue Methode direkt vor `activateProfile(for:)`:

```swift
/// One app activation (issues #12, #29). The profile switch runs first because it closes the app
/// menu, which `showHelpBar` would otherwise refuse; then the help bar is shown or hidden.
private func handleAppActivation(bundleIdentifier: String?) {
    activateProfile(for: bundleIdentifier)
    switch HelpBarActivationPolicy.decision(
        forActivatedBundleIdentifier: bundleIdentifier,
        ownBundleIdentifier: ownBundleIdentifier,
        showsOnActivation: settingsModel.settings.showsHelpBarOnActivation,
        status: statusModel.status
    ) {
    case .show: showHelpBar(for: bundleIdentifier)
    case .hide: helpBar.hide()
    case .ignore: break
    }
}
```

  3. Beobachter-Closure (Zeile ~225-227): `self?.activateProfile(for: bundleIdentifier)` → `self?.handleAppActivation(bundleIdentifier: bundleIdentifier)`.
  4. Doc-Kommentar über `workspaceActivationObserver` (Zeile ~64) ändern zu: `/// App activation notifications for the profile switch and the help bar (issue #29).` (Vorhandenen Text ergänzen, nicht kürzen, falls er mehr enthält.)
  5. In `showHelpBar(for:)` (aus #28) direkt vor `helpBar.show(...)`:

```swift
// The help bar and the HUD share the bottom of the screen: a lingering HUD after the gesture
// that switched apps ends now.
gestureFeedback.endLinger()
```

  6. Doc-Kommentar von `showHelpBar(for:)`: „Entry point for #29.“ ersetzen durch „Called on app activation (#29) and from the Debug menu.“ Rest unverändert.
  7. Falls der Name der Feedback-Property nicht `gestureFeedback` ist, den tatsächlichen Namen aus `showHelpBar` übernehmen.
- **StatusMenu:** Doc-Kommentar von `showHelpBar` in `StatusMenuContent`: „(issue #28, manual test until #29)“ → „(issue #28; manual trigger, works with automatic showing off)“. `GestoApp.swift` bleibt unverändert.
- **Tests:** keine neuen (Logik in Task 2/3 abgedeckt, AppDelegate hat keine Unit-Tests).
- **Verifikation:** Mac-Tests-Befehl **und** Mac-Build-Befehl.
- **Commit:** `Show the help bar on app activation`
- **Akzeptanzkriterien:**
  - [ ] Genau ein Beobachter für `didActivateApplicationNotification`
  - [ ] `activateProfile` läuft vor der Policy
  - [ ] Build und Tests grün, keine Warnungen

---

### Task 6: Dokumentation

- **Betroffene Dateien:** `gesto_features.md` (Deutsch), `README.md` (Englisch, wie bisher).
- **`gesto_features.md`, Abschnitt „Design“:**
  1. Im #28-Punkt den Satz „Das automatische Einblenden kommt mit #29.“ ersetzen durch „Automatisch erscheint sie beim App-Wechsel (#29).“
  2. Direkt danach neuer Punkt:
     „Automatisches Einblenden (Issue #29): Bei jeder Aktivierung einer App (⌘Tab, Dock, Klick, App-Menü) zeigt Gesto die Hilfeleiste mit den Gesten dieser App. Auslöser ist die Aktivierungsmeldung von macOS, ohne Timer und ohne Abfrageschleife. Das gilt nur, solange Gesten erkannt werden; pausiert oder ohne Bedienungshilfen-Berechtigung erscheint keine Leiste. Eine sichtbare Leiste zeigt dann die neue App, und ihre Zeit beginnt neu. Wird Gesto selbst aktiv (Einstellungsfenster), blendet sie sich aus. Folgt die Aktivierung auf eine Geste, endet deren 0,6-s-Nachanzeige sofort, damit sich Anzeige und Leiste am unteren Rand nicht überlappen. Abschaltbar im Tab „Allgemein“ („Hilfeleiste beim App-Wechsel zeigen“, Standard an).“
  3. Zeile 105 („Hilfeleiste am unteren Bildschirmrand, sobald die App aktiviert wird …“) bleibt.
- **`README.md`:** Den Eintrag „Shortcut help bar when Gesto is activated“ (bzw. die von #28 angepasste Fassung) aus „Planned“ in die Liste der vorhandenen Funktionen verschieben und korrigieren: „Shortcut help bar at the bottom of the screen whenever an app is activated (can be turned off in General settings)“. Wo #28 „automatic showing follows (#29)“ schreibt, auf „shows automatically on app switch“ ändern. Ist „Planned“ danach leer, die Überschrift samt Leerzeile entfernen. Sonst nichts kürzen.
- **Verifikation:** Core- und Mac-Tests-Befehl erneut grün.
- **Commit:** `Document the help bar on app activation`

---

### Task 7: Manuelle Prüfung am signierten Build (Nutzer)

Pflicht laut CLAUDE.md. In Xcode signiert starten, Accessibility erteilt:

- [X] ⌘Tab, Dock-Klick, Fensterklick und App-Menü-Starter zeigen jeweils die Leiste mit dem Inhalt der richtigen App.
- [X] Erneutes ⌘Tab bei sichtbarer Leiste: neuer Inhalt, volle Dauer.
- [X] ⌘Tab zu Gestos Einstellungsfenster: Leiste verschwindet. Fenster schließen: Leiste für die vorherige App.
- [X] Geste, die die App wechselt (z. B. ⌘W auf letztem Fenster): HUD verschwindet sofort, Leiste ohne Überlappung.
- [X] Pausiert / ohne Berechtigung: keine Leiste.
- [X] Toggle aus: keine Leiste, Stepper deaktiviert, Debug-Menüpunkt funktioniert weiterhin.
- [X] Aktivitätsanzeige: im Leerlauf keine CPU-Last.
