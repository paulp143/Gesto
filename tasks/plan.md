# Plan: Issues #52, #53, #56 – Gestenübersicht mit Schalter pro Aktion

Teil von #48 (Phase 1b: App-Oberfläche mit Einstellungen). Ein Branch, ein PR für #52, #53 und #56.

## 1. Kontext & Akzeptanzkriterien

**#52 Gestenübersicht im Einstellungsfenster**
- [ ] Tab „Gesten“ listet jede Geste (Pfeilnotation, z. B. ↑←) mit Aktion und Tastenkürzel
- [ ] Inhalt kommt aus `ActionMap`, nicht doppelt gepflegt; neue Bindungen erscheinen ohne Änderung an der Oberfläche
- [ ] Nur Anzeige, Bearbeiten folgt später
- [ ] Aufbau so, dass später App-Profile (Phase 2) als eigene Gruppen erscheinen können

**#53 Aktionen einzeln abschaltbar**
- [ ] Jede Aktion in der Übersicht hat einen Schalter, Standard an (**Entscheidung: alle Aktionen**)
- [ ] Eine abgeschaltete Aktion löst nichts aus, auch kein Tastenkürzel
- [ ] Die Prüfung kostet beim Auslösen keine spürbare Zeit (Lookup, kein Dateizugriff)
- [ ] Tests in `GestoCore` für abgeschaltete und unbekannte Aktionen

**#56 Gesten in der UI sichtbar machen (Platzhalter-Ansicht)**
- [ ] Übersichtliche Liste (**Entscheidung: gruppierte macOS-Liste**, Gruppen „Global“, „Geplant“, später je App-Profil)
- [ ] Pro Eintrag Name, Richtung/Typ und Aktion
- [ ] Nicht umgesetzte Gesten klar als Platzhalter gekennzeichnet (**Entscheidung: geplante Aktionen aus `gesto_features.md` ohne Geste**, keine erfundenen Gesten)
- [ ] Leerer Zustand berücksichtigt
- [ ] Kein Polling, kein Netzwerk, keine aufwendigen Animationen
- [ ] Daten getrennt vom Layout, damit Phase 7 (Liquid Glass) nur die View ersetzt
- [ ] Orientierung an der Gestentabelle von Gestura (Pfeilfolge + Funktion), ohne deren UI zu kopieren (GPL-3.0)

**Entscheidungen des Nutzers (2026-11-12):** alle Aktionen schaltbar; Platzhalter = geplante Aktionen ohne Geste; gruppierte Liste, Fenster ca. 560×460.

**Basis:** `origin/feat/4-macos-layer` (HEAD `23933e6`, enthält #55 und #57). Neuer Branch `feat/52-53-56-gesture-overview`.

**Nicht anfassen:** die lokale Änderung an `GestoMac/Signing.xcconfig`. Nie `git add -A`/`git commit -a`; Dateien immer einzeln angeben.

### Bestehender Code (Belege)

- `GestoCore/Sources/GestoCore/GestureAction.swift:5-11`: `enum GestureAction: String, Sendable, Codable, CaseIterable` mit `back, undo, redo, closeWindow, openSettings`. Rohwerte sind stabile IDs.
- `GestoCore/Sources/GestoCore/ActionMap.swift:2-24`: `bindings: [Gesture: GestureAction]` (ungeordnet), `action(for:)` ist ein Dictionary-Lookup, `globalDefaults` mit 5 Bindungen.
- `GestoCore/Sources/GestoCore/Gesture.swift:31-32`: `description` liefert die Pfeilnotation; `directions: [Direction]` ist öffentlich. `Direction` ist ein String-Enum (`up, down, left, right`).
- `GestoCore/Sources/GestoCore/GestoSettings.swift:27-32`: feldweise tolerantes Dekodieren; `GestoSettingsTests.encodedJSONIsStable` fixiert heute `{"gesturesEnabled":true}`.
- `GestoMac/Sources/GestoMac/AppDelegate.swift:36-44`: Hot Path – der Tap-Callback (`@MainActor (Gesture) -> Void`, `MacGestureEventTap.swift:15,60`) ruft `ActionMap.globalDefaults.action(for:)` und `performer.perform`. `settingsModel.onChange` setzt heute nur `isEnabled`.
- `GestoMac/Sources/GestoMac/ActionShortcut.swift:17-53`: `characters: [UniChar]`, `modifiers: CGEventFlags`; Back hat `"[ö"`.
- `GestoMac/Sources/GestoMac/SettingsView.swift:26` (`.frame(width: 480, height: 300)`), `:37` (Gesten-Tab = `SettingsPlaceholderPane`, einziger Nutzer), `:48-63` (Platzhalter-View).
- `GestoMac/Tests/GestoMacTests/SettingsTestDoubles.swift:67-76`: `makeTestSettingsDependencies()`; `SettingsWindowTests.everyPaneLaysOut` rendert jeden Tab.
- `GestoMac/Sources/GestoMac/GestureStatusPresentation.swift`: Muster für deutsche Texte in der Mac-Schicht (erschöpfender Switch).
- `gesto_features.md:29-44`: Liste der globalen Aktionen; `:127` enthält den offenen Punkt „Ob Aktionen mit Datenverlust-Risiko abschaltbar werden …“.

## 2. Architekturentscheidungen

- **D1 – `disabledActions: Set<GestureAction>` in `GestoSettings`** (gespeichert werden die abgeschalteten, nicht die eingeschalteten). Standard leer = alles an; neue Aktionen späterer Versionen sind automatisch an. JSON als sortiertes String-Array. Tolerant pro Element: unbekannte Namen, Nicht-Strings, Duplikate werden verworfen; ist das Feld kein Array oder `null`, gilt `[]`, andere Felder bleiben erhalten.
- **D2 – Prüfung im Kern:** `ActionResolver` (`ActionMap` + `Set`) liefert `ActionResolution` (`.unbound`, `.disabled`, `.enabled`); `GestureActionDispatcher` (`@MainActor`) ruft `perform` nur bei `.enabled`. Pro Geste ein Dictionary- und ein Set-Lookup, keine Allokation. Einstellungsänderungen setzen `dispatcher.resolver.disabledActions` im bestehenden `settingsModel.onChange`. Testbar mit `swift test`, auch unter Linux.
- **D3 – Deutsche Aktionsnamen in der Mac-Schicht** (`ActionPresentation`), wie `GestureStatusPresentation`.
- **D4 – Katalog „Geplant“ in der Mac-Schicht** (`PlannedAction.catalog`), keine Pseudo-Fälle in `GestureAction`. Die `id` ist der künftige Rohwert; ein Test schlägt fehl, sobald eine ID mit einem `GestureAction`-Rohwert kollidiert. **„App schließen“ (⌘Q) fehlt bewusst** (offene Entscheidung laut CLAUDE.md), „App neu laden“ ebenso (Profilsache).
- **D5 – Kürzeltext aus `ActionShortcut`** (`displayText`, Modifier-Reihenfolge ⌃⌥⇧⌘, Zeichen groß, Alternativen mit „ / “). Zurück zeigt „⌘[ / ⌘Ö“.
- **D6 – Präsentationsmodell ohne SwiftUI** (`GestureOverview`, `GestureOverviewSection`, `GestureOverviewRow`). Zeilen enthalten keinen Ein/Aus-Zustand; die View liest ihn live aus `SettingsModel`. Sektions-IDs „global“, „planned“, später „profile.<bundleID>“. Phase 7 ersetzt nur `GesturesSettingsPane.swift`.
- **D7 – Eine Quelle für die Bindungen:** `AppDelegate.actionMap` (= `.globalDefaults`) geht an den Dispatcher und über `SettingsDependencies.actionMap` an die Übersicht.
- **D8 – Schalter-Bindung über einen Subscript** `SettingsModel[isActionEnabled:]` und `$settings[isActionEnabled: action]` (`@Bindable`). Keine `Binding(get:set:)`-Closures (im Swift-6-SDK `@Sendable`, Isolationsprobleme mit dem main-actor-Modell). Mutationslogik im Kern (`GestoSettings.setAction`).
- **D9 – Schalter pro Aktion:** Zwei Gesten mit derselben Aktion teilen sich den Zustand.
- **D10 – Kein Abbild im Statusmenü.**
- **D11 – Fenster 560×460**, die Liste scrollt. `SettingsPlaceholderPane` wird entfernt.
- **D12 – Hinweis im Gesten-Tab, wenn Gesten pausiert sind** (sonst wirken die Schalter wirkungslos). Beim `/ship` zur Freigabe vorlegen.

**Risiken:** Der Autosave-Frame könnte die alte Größe 480×300 wiederherstellen (`SettingsWindow.swift:50-53`). Erwartet wird, dass `sizingOptions = [.preferredContentSize]` korrigiert; nur falls M2 scheitert, wird nachgebessert (siehe Task 13). Unterschiedliches Dekodierverhalten Darwin/Linux deckt die Linux-CI ab.

## 3. Verifikationsbefehle

```bash
# CORE
cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | grep -E "warning:|error:|Test run with|✘"
# GEN (nach jeder neuen Mac-Datei)
cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate
# MAC – nach dem Schreiben einer Testdatei 2 s warten oder die Datei `touch`en, sonst läuft ein veralteter Build
cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test 2>&1 | grep -E "(warning|error): |TEST (SUCCEEDED|FAILED)|Test run with|✘" | grep -v -e appintents -e CoreUI -e linkd
# RELEASE
cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Release -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "(warning|error): |BUILD (SUCCEEDED|FAILED)" | grep -v appintents
```

Erwartung: grün, keine `warning:`-Zeilen. Die Testzahl („Test run with N tests“) muss nach neuen Testfunktionen steigen – sonst lief ein veralteter Build.

## 4. Vorab

```bash
cd /Users/paul/projects/Gesto
git fetch origin
git checkout -b feat/52-53-56-gesture-overview origin/feat/4-macos-layer
git branch --unset-upstream
git config user.email   # 283554802+paulp143@users.noreply.github.com
```

---

## 5. Tasks

### Task 1: Abgeschaltete Aktionen in `GestoSettings` speichern (#53)

- **Zweck & Ziel:** `disabledActions` als tolerant dekodiertes, sortiert kodiertes Feld mit Hilfsfunktionen.
- **Betroffene Dateien:** Ändern `GestoCore/Sources/GestoCore/GestoSettings.swift`; Test `GestoCore/Tests/GestoCoreTests/GestoSettingsTests.swift`.
- **Vollständiger Zielzustand `GestoSettings.swift`:**

```swift
import Foundation // JSONEncoder/JSONDecoder and Data; available on Linux via swift-corelibs-foundation.

/// User preferences of Gesto as pure data. Persisted by `SettingsStore` through a platform
/// `SettingsStorage`.
///
/// Decoding is field-wise tolerant: a missing, `null` or mistyped field takes its documented
/// default, other fields keep their stored values and unknown keys are ignored. This keeps
/// stored values readable across versions that add or remove fields.
/// Fields are limited to types that always encode (Bool, Int, String, enums and arrays of
/// them), so encoding cannot fail; floating-point fields would need a finite check.
public struct GestoSettings: Codable, Sendable, Equatable {
    /// Documented defaults, used for every missing or invalid field.
    public static let `default` = GestoSettings()

    /// `true`: gestures are recognized (the event hook is installed when permitted).
    /// `false`: paused; the hook is removed. Default: `true`.
    public var gesturesEnabled: Bool

    /// Actions the user switched off (issue #53). A disabled action triggers nothing, not even
    /// its shortcut. The disabled set is stored (not the enabled one) so that every action,
    /// including actions added by later versions, is on by default. Default: empty.
    /// Stored as a sorted array of raw values; unknown or invalid entries are dropped on decode.
    public var disabledActions: Set<GestureAction>

    public init(gesturesEnabled: Bool = true, disabledActions: Set<GestureAction> = []) {
        self.gesturesEnabled = gesturesEnabled
        self.disabledActions = disabledActions
    }

    /// `true` unless the user switched `action` off.
    public func isActionEnabled(_ action: GestureAction) -> Bool {
        !disabledActions.contains(action)
    }

    /// Switches `action` on or off. Idempotent.
    public mutating func setAction(_ action: GestureAction, enabled: Bool) {
        if enabled {
            disabledActions.remove(action)
        } else {
            disabledActions.insert(action)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case gesturesEnabled
        case disabledActions
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = GestoSettings.default
        gesturesEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .gesturesEnabled))
            ?? defaults.gesturesEnabled
        // A non-array or `null` takes the default; inside the array only invalid entries drop.
        if let entries = try? container.decodeIfPresent([LossyAction].self, forKey: .disabledActions) {
            disabledActions = Set(entries.compactMap(\.action))
        } else {
            disabledActions = defaults.disabledActions
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(gesturesEnabled, forKey: .gesturesEnabled)
        // Sorted, because `Set` order is not deterministic.
        try container.encode(disabledActions.map(\.rawValue).sorted(), forKey: .disabledActions)
    }

    /// Decodes stored data. `nil`, invalid JSON or a non-object top level give `.default`. Never throws.
    public static func decoded(from data: Data?) -> GestoSettings {
        guard let data else { return .default }
        do {
            return try JSONDecoder().decode(GestoSettings.self, from: data)
        } catch {
            return .default
        }
    }

    /// Compact, key-sorted JSON.
    public func encodedData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}

/// One array element that never fails to decode: non-strings and unknown action names (e.g.
/// actions removed in a later version) give `nil` and are dropped by the caller.
private struct LossyAction: Decodable {
    let action: GestureAction?

    init(from decoder: any Decoder) throws {
        let rawValue = try? decoder.singleValueContainer().decode(String.self)
        action = rawValue.flatMap(GestureAction.init(rawValue:))
    }
}
```

- **Tests (`GestoSettingsTests.swift`):**
  - Ändern: `defaultsAreDocumented` zusätzlich `#expect(GestoSettings.default.disabledActions.isEmpty)`; `roundTrip` mit `GestoSettings(gesturesEnabled: false, disabledActions: [.closeWindow, .undo])`; `encodedJSONIsStable` erwartet `#"{"disabledActions":[],"gesturesEnabled":true}"#`.
  - Neu (Namen und Assertions exakt):

```swift
    @Test("disabled actions encode sorted")
    func disabledActionsEncodeSorted() throws {
        let settings = GestoSettings(disabledActions: [.undo, .closeWindow, .back])
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json == #"{"disabledActions":["back","closeWindow","undo"],"gesturesEnabled":true}"#)
    }

    @Test("stored data without disabledActions keeps every action on")
    func missingDisabledActionsKeepsEveryActionOn() {
        let settings = decode(#"{"gesturesEnabled":false}"#)
        #expect(settings.disabledActions.isEmpty)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("unknown action names are dropped, known names kept")
    func unknownActionNamesAreDropped() {
        #expect(decode(#"{"disabledActions":["undo","teleport","closeWindow"]}"#).disabledActions == [.undo, .closeWindow])
    }

    @Test("non-string entries are dropped")
    func nonStringEntriesAreDropped() {
        #expect(decode(#"{"disabledActions":["undo",3,null,{},["redo"],true]}"#).disabledActions == [.undo])
    }

    @Test("action names are case-sensitive")
    func actionNamesAreCaseSensitive() {
        #expect(decode(#"{"disabledActions":["Undo"]}"#).disabledActions.isEmpty)
    }

    @Test("duplicates collapse")
    func duplicatesCollapse() throws {
        let settings = decode(#"{"disabledActions":["undo","undo"]}"#)
        #expect(settings.disabledActions == [.undo])
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json == #"{"disabledActions":["undo"],"gesturesEnabled":true}"#)
    }

    @Test("mistyped disabledActions takes the default and keeps siblings", arguments: [#""undo""#, "3", "{}", "null", "true"])
    func mistypedDisabledActionsTakesDefault(_ value: String) {
        let settings = decode(#"{"gesturesEnabled":false,"disabledActions":"# + value + "}")
        #expect(settings.disabledActions.isEmpty)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("unknown names disappear on the next save")
    func unknownNamesDisappearOnNextSave() throws {
        var settings = decode(#"{"disabledActions":["teleport"]}"#)
        settings.setAction(.redo, enabled: false)
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json == #"{"disabledActions":["redo"],"gesturesEnabled":true}"#)
    }

    @Test("every action is enabled by default", arguments: GestureAction.allCases)
    func everyActionIsEnabledByDefault(_ action: GestureAction) {
        #expect(GestoSettings.default.isActionEnabled(action))
    }

    @Test("setAction switches and is idempotent")
    func setActionSwitchesAndIsIdempotent() {
        var settings = GestoSettings()
        settings.setAction(.undo, enabled: false)
        settings.setAction(.undo, enabled: false)
        #expect(!settings.isActionEnabled(.undo))
        #expect(settings.disabledActions.count == 1)
        settings.setAction(.undo, enabled: true)
        #expect(settings.isActionEnabled(.undo))
        #expect(settings.disabledActions.isEmpty)
    }
```

- **Logik:** Tests zuerst (Red: `disabledActions`/`setAction` fehlen), dann Zielzustand einsetzen.
- **Verifikation:** CORE, danach MAC (die Mac-Seite nutzt `GestoSettings(gesturesEnabled:)` und muss weiter kompilieren).
- **Commit:** `Store disabled actions in GestoSettings (#53)` – im Commit-Text erwähnen, dass `encodedJSONIsStable` wegen des neuen, immer kodierten Felds angepasst wurde.
- **Akzeptanzkriterien:**
  - [x] Zielzustand exakt umgesetzt
  - [x] 3 geänderte und 10 neue Testfunktionen grün; Kern und Mac ohne Warnungen

---

### Task 2: `ActionResolver` und `ActionResolution` (#53)

- **Zweck & Ziel:** Hot-Path-Auflösung Geste → Aktion mit Ein/Aus-Prüfung.
- **Betroffene Dateien:** Erstellen `GestoCore/Sources/GestoCore/ActionResolver.swift`; Test `GestoCore/Tests/GestoCoreTests/ActionResolverTests.swift`.
- **Vollständiger Inhalt `ActionResolver.swift`:**

```swift
/// Outcome of resolving a recognized gesture against the bindings and the user's switches.
public enum ActionResolution: Equatable, Sendable, CustomStringConvertible {
    /// No binding (unknown or empty gesture).
    case unbound
    /// Bound, but the user switched the action off (issue #53). Nothing is performed.
    case disabled(GestureAction)
    /// Bound and enabled.
    case enabled(GestureAction)

    /// The action to perform, `nil` for `.unbound` and `.disabled`.
    public var actionToPerform: GestureAction? {
        switch self {
        case .enabled(let action): action
        case .unbound, .disabled: nil
        }
    }

    /// Log text: "none", "undo", "closeWindow (disabled)". Contains no coordinates.
    public var description: String {
        switch self {
        case .unbound: "none"
        case .disabled(let action): "\(action.rawValue) (disabled)"
        case .enabled(let action): action.rawValue
        }
    }
}

/// Hot-path lookup from a gesture to the action to perform: one dictionary and one set lookup,
/// no allocation, no I/O. Mutated only when settings change.
public struct ActionResolver: Sendable, Equatable {
    /// Gesture → action bindings.
    public let map: ActionMap
    /// Actions that must not fire. Entries without a binding have no effect.
    public var disabledActions: Set<GestureAction>

    public init(map: ActionMap, disabledActions: Set<GestureAction> = []) {
        self.map = map
        self.disabledActions = disabledActions
    }

    public func resolve(_ gesture: Gesture) -> ActionResolution {
        guard let action = map.action(for: gesture) else { return .unbound }
        return disabledActions.contains(action) ? .disabled(action) : .enabled(action)
    }
}
```

- **Vollständiger Inhalt `ActionResolverTests.swift`:**

```swift
import Testing
@testable import GestoCore

@Suite("ActionResolver")
struct ActionResolverTests {
    @Test func enabledBindingResolves() {
        let resolution = ActionResolver(map: .globalDefaults).resolve(Gesture(.up, .left))
        #expect(resolution == .enabled(.undo))
        #expect(resolution.actionToPerform == .undo)
    }

    @Test func disabledActionResolvesToDisabled() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.closeWindow])
        let resolution = resolver.resolve(Gesture(.down, .right))
        #expect(resolution == .disabled(.closeWindow))
        #expect(resolution.actionToPerform == nil)
    }

    @Test func disablingOneActionKeepsOthers() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.closeWindow])
        for (gesture, action) in ActionMap.globalDefaults.bindings where action != .closeWindow {
            #expect(resolver.resolve(gesture) == .enabled(action))
        }
    }

    @Test func unknownGestureIsUnbound() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: Set(GestureAction.allCases))
        #expect(resolver.resolve(Gesture(.down)) == .unbound)
        #expect(resolver.resolve(Gesture(.right, .left, .right)) == .unbound)
    }

    @Test func emptyGestureIsUnbound() {
        #expect(ActionResolver(map: .globalDefaults).resolve(.empty) == .unbound)
    }

    @Test func disabledActionWithoutBindingHasNoEffect() {
        let resolver = ActionResolver(map: ActionMap([Gesture(.down): .undo]), disabledActions: [.redo])
        #expect(resolver.resolve(Gesture(.down)) == .enabled(.undo))
    }

    @Test func allGesturesOfADisabledActionAreDisabled() {
        let map = ActionMap([Gesture(.down): .undo, Gesture(.left, .down): .undo])
        let resolver = ActionResolver(map: map, disabledActions: [.undo])
        #expect(resolver.resolve(Gesture(.down)) == .disabled(.undo))
        #expect(resolver.resolve(Gesture(.left, .down)) == .disabled(.undo))
    }

    @Test func reEnablingApplies() {
        var resolver = ActionResolver(map: .globalDefaults, disabledActions: [.undo])
        resolver.disabledActions.remove(.undo)
        #expect(resolver.resolve(Gesture(.up, .left)) == .enabled(.undo))
    }

    @Test func descriptions() {
        #expect(ActionResolution.unbound.description == "none")
        #expect(ActionResolution.enabled(.undo).description == "undo")
        #expect(ActionResolution.disabled(.closeWindow).description == "closeWindow (disabled)")
    }

    @Test func resolveStaysFarBelowTheHotPathBudget() {
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.closeWindow])
        let gestures = [Gesture(.up, .left), Gesture(.down, .right), Gesture(.down), Gesture(.left)]
        let iterations = 10_000
        var enabledCount = 0
        let elapsed = ContinuousClock().measure {
            for index in 0..<iterations where resolver.resolve(gestures[index % gestures.count]).actionToPerform != nil {
                enabledCount += 1
            }
        }
        #expect(enabledCount == iterations / 2)
        #expect(elapsed / iterations < .microseconds(10))
    }
}
```

- **Verifikation:** CORE.
- **Commit:** `Add ActionResolver with enabled check (#53)`
- **Akzeptanzkriterien:**
  - [x] Signaturen exakt wie oben; 10 Tests grün

---

### Task 3: `GestureActionDispatcher` (#53)

- **Zweck & Ziel:** Verbindet Hook und Performer; abgeschaltete Aktionen senden kein Kürzel.
- **Betroffene Dateien:** Erstellen `GestoCore/Sources/GestoCore/GestureActionDispatcher.swift`; Test `GestoCore/Tests/GestoCoreTests/GestureActionDispatcherTests.swift`.
- **Vollständiger Inhalt `GestureActionDispatcher.swift`:**

```swift
/// Connects the input hook to the platform performer: resolves each recognized gesture and
/// performs it only if bound and enabled (issue #53). Disabled actions send no shortcut.
@MainActor
public final class GestureActionDispatcher {
    /// Current bindings and switches. The platform layer updates `disabledActions` when the
    /// settings change; reads on the hot path are plain property reads.
    public var resolver: ActionResolver
    private let performer: any GestureActionPerformer

    public init(resolver: ActionResolver, performer: any GestureActionPerformer) {
        self.resolver = resolver
        self.performer = performer
    }

    /// Called synchronously from the input hook for every recognized gesture. Returns the
    /// resolution for logging. Never throws.
    @discardableResult
    public func dispatch(_ gesture: Gesture) -> ActionResolution {
        let resolution = resolver.resolve(gesture)
        if let action = resolution.actionToPerform {
            performer.perform(action)
        }
        return resolution
    }
}
```

- **Vollständiger Inhalt `GestureActionDispatcherTests.swift`:**

```swift
import Testing
@testable import GestoCore

/// Records performed actions instead of sending shortcuts.
@MainActor
private final class RecordingPerformer: GestureActionPerformer {
    private(set) var performed: [GestureAction] = []

    func perform(_ action: GestureAction) {
        performed.append(action)
    }
}

@Suite("GestureActionDispatcher")
@MainActor
struct GestureActionDispatcherTests {
    @Test func performsEnabledAction() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .enabled(.undo))
        #expect(performer.performed == [.undo])
    }

    @Test func disabledActionPerformsNothing() {
        let performer = RecordingPerformer()
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.closeWindow])
        let dispatcher = GestureActionDispatcher(resolver: resolver, performer: performer)
        #expect(dispatcher.dispatch(Gesture(.down, .right)) == .disabled(.closeWindow))
        #expect(performer.performed.isEmpty)
    }

    @Test func unknownGesturePerformsNothing() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.down)) == .unbound)
        #expect(performer.performed.isEmpty)
    }

    @Test func resolverUpdateAppliesToNextGesture() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        dispatcher.dispatch(Gesture(.up, .left))
        dispatcher.resolver.disabledActions = [.undo]
        dispatcher.dispatch(Gesture(.up, .left))
        dispatcher.resolver.disabledActions = []
        dispatcher.dispatch(Gesture(.up, .left))
        #expect(performer.performed == [.undo, .undo])
    }
}
```

- **Verifikation:** CORE.
- **Commit:** `Add GestureActionDispatcher (#53)`
- **Akzeptanzkriterien:**
  - [x] Signaturen exakt wie oben; 4 Tests grün

---

### Task 4: Kürzeltext aus `ActionShortcut` ableiten (#52)

- **Zweck & Ziel:** Anzeigetext wie „⇧⌘Z“ ohne doppelte Pflege.
- **Betroffene Dateien:** Ändern `GestoMac/Sources/GestoMac/ActionShortcut.swift` (Extension am Dateiende anhängen); Test `GestoMac/Tests/GestoMacTests/ActionShortcutTests.swift` (in der bestehenden Suite ergänzen).
- **Extension:**

```swift

extension ActionShortcut {
    /// Shortcut as shown in the gesture overview, e.g. "⌘Z" or "⇧⌘Z". Alternative characters
    /// are joined with " / ", so Back reads "⌘[ / ⌘Ö" (German layouts, see `shortcut(for:)`).
    var displayText: String {
        let glyphs = Self.modifierGlyphs(modifiers)
        return characters
            .map { glyphs + String(decoding: [$0], as: UTF16.self).uppercased() }
            .joined(separator: " / ")
    }

    /// Modifier glyphs in the order macOS menus use: ⌃⌥⇧⌘.
    static func modifierGlyphs(_ flags: CGEventFlags) -> String {
        var text = ""
        if flags.contains(.maskControl) { text += "⌃" }
        if flags.contains(.maskAlternate) { text += "⌥" }
        if flags.contains(.maskShift) { text += "⇧" }
        if flags.contains(.maskCommand) { text += "⌘" }
        return text
    }
}
```

- **Tests (vor der schließenden `}` der Suite `ActionShortcutTests` einfügen):**

```swift
    @Test("display text per action", arguments: [
        (GestureAction.back, "⌘[ / ⌘Ö"),
        (GestureAction.undo, "⌘Z"),
        (GestureAction.redo, "⇧⌘Z"),
        (GestureAction.closeWindow, "⌘W"),
        (GestureAction.openSettings, "⌘,"),
    ])
    func displayText(_ action: GestureAction, _ text: String) throws {
        #expect(try #require(ActionShortcut.shortcut(for: action)).displayText == text)
    }

    @Test("modifier glyphs use menu order")
    func modifierGlyphsUseMenuOrder() {
        #expect(ActionShortcut.modifierGlyphs([.maskCommand, .maskShift, .maskAlternate, .maskControl]) == "⌃⌥⇧⌘")
        #expect(ActionShortcut.modifierGlyphs([]) == "")
    }
```

- **Verifikation:** MAC.
- **Commit:** `Derive shortcut display text from ActionShortcut (#52)`
- **Akzeptanzkriterien:**
  - [ ] 2 neue Testfunktionen (6 Fälle) grün, keine Warnungen

---

### Task 5: Deutsche Namen und VoiceOver-Texte (#52)

- **Zweck & Ziel:** Aktionsnamen und gesprochene Richtungen für die Übersicht.
- **Betroffene Dateien:** Erstellen `GestoMac/Sources/GestoMac/ActionPresentation.swift`, `GestoMac/Sources/GestoMac/GesturePresentation.swift`; Tests `GestoMac/Tests/GestoMacTests/ActionPresentationTests.swift`, `GestoMac/Tests/GestoMacTests/GesturePresentationTests.swift`; `GestoMac/project.yml`.
- **`ActionPresentation.swift`:**

```swift
import GestoCore

/// German display names of `GestureAction` for the settings window. Exhaustive switch without
/// `default`, so every new action needs a name. Kept out of GestoCore (UI language).
enum ActionPresentation {
    static func title(for action: GestureAction) -> String {
        switch action {
        case .back: "Zurück"
        case .undo: "Rückgängig"
        case .redo: "Wiederholen"
        case .closeWindow: "Fenster schließen"
        case .openSettings: "Einstellungen öffnen"
        }
    }
}
```

- **`GesturePresentation.swift`:**

```swift
import GestoCore

/// German VoiceOver texts for gestures. The visible arrow notation is `Gesture.description`.
enum GesturePresentation {
    static func name(for direction: Direction) -> String {
        switch direction {
        case .up: "nach oben"
        case .down: "nach unten"
        case .left: "nach links"
        case .right: "nach rechts"
        }
    }

    /// E.g. "nach oben, nach links" for ↑←; "keine Geste" for `Gesture.empty`.
    static func accessibilityLabel(for gesture: Gesture) -> String {
        guard !gesture.isEmpty else { return "keine Geste" }
        return gesture.directions.map(name(for:)).joined(separator: ", ")
    }
}
```

- **`project.yml`:** nach der letzten Zeile unter `GestoMacTests.sources` (`- path: Sources/GestoMac/PermissionOnboarding.swift`) einfügen:
  ```
        - path: Sources/GestoMac/ActionPresentation.swift
        - path: Sources/GestoMac/GesturePresentation.swift
  ```
- **`ActionPresentationTests.swift`:**

```swift
import GestoCore
import Testing

@Suite("ActionPresentation")
struct ActionPresentationTests {
    @Test("German titles", arguments: [
        (GestureAction.back, "Zurück"),
        (GestureAction.undo, "Rückgängig"),
        (GestureAction.redo, "Wiederholen"),
        (GestureAction.closeWindow, "Fenster schließen"),
        (GestureAction.openSettings, "Einstellungen öffnen"),
    ])
    func germanTitles(_ action: GestureAction, _ title: String) {
        #expect(ActionPresentation.title(for: action) == title)
    }

    @Test("titles are distinct and non-empty")
    func titlesAreDistinctAndNonEmpty() {
        let titles = GestureAction.allCases.map(ActionPresentation.title(for:))
        #expect(titles.allSatisfy { !$0.isEmpty })
        #expect(Set(titles).count == titles.count)
    }
}
```

- **`GesturePresentationTests.swift`:**

```swift
import GestoCore
import Testing

@Suite("GesturePresentation")
struct GesturePresentationTests {
    @Test("direction names", arguments: [
        (Direction.up, "nach oben"),
        (Direction.down, "nach unten"),
        (Direction.left, "nach links"),
        (Direction.right, "nach rechts"),
    ])
    func directionNames(_ direction: Direction, _ name: String) {
        #expect(GesturePresentation.name(for: direction) == name)
    }

    @Test("gesture labels")
    func gestureLabels() {
        #expect(GesturePresentation.accessibilityLabel(for: Gesture(.up, .left)) == "nach oben, nach links")
        #expect(GesturePresentation.accessibilityLabel(for: Gesture(.left)) == "nach links")
        #expect(GesturePresentation.accessibilityLabel(for: .empty) == "keine Geste")
    }
}
```

- **Verifikation:** GEN, MAC.
- **Commit:** `Add German action and gesture presentation (#52)`
- **Akzeptanzkriterien:**
  - [ ] 4 Testfunktionen (11 Fälle) grün, keine Warnungen

---

### Task 6: Katalog geplanter Aktionen (#56)

- **Zweck & Ziel:** Platzhalter für noch nicht umgesetzte globale Aktionen, ohne Geste.
- **Betroffene Dateien:** Erstellen `GestoMac/Sources/GestoMac/PlannedAction.swift`; Test `GestoMac/Tests/GestoMacTests/PlannedActionTests.swift`; `GestoMac/project.yml`.
- **`PlannedAction.swift`:**

```swift
/// A global action from `gesto_features.md` that Gesto cannot perform yet (issue #56). Shown
/// in the overview as planned, without gesture and switch; never resolved or performed.
struct PlannedAction: Identifiable, Equatable, Sendable {
    /// Stable English identifier; becomes the `GestureAction` raw value once implemented.
    let id: String
    /// German display name.
    let title: String
    /// Intended shortcut, or `nil` if the action is no keyboard shortcut (media keys, app menu).
    let shortcutText: String?

    /// Order follows `gesto_features.md`. "Quit app" (⌘Q) is an open decision and therefore
    /// missing; "reload" belongs to app profiles. Remove an entry when its `GestureAction`
    /// case lands; `PlannedActionTests` fails until then.
    static let catalog: [PlannedAction] = [
        PlannedAction(id: "openAppMenu", title: "App-Menü öffnen", shortcutText: nil),
        PlannedAction(id: "newWindow", title: "Neues Fenster", shortcutText: "⌘N"),
        PlannedAction(id: "save", title: "Speichern", shortcutText: "⌘S"),
        PlannedAction(id: "selectAll", title: "Alles auswählen", shortcutText: "⌘A"),
        PlannedAction(id: "copy", title: "Kopieren", shortcutText: "⌘C"),
        PlannedAction(id: "paste", title: "Einfügen", shortcutText: "⌘V"),
        PlannedAction(id: "cut", title: "Ausschneiden", shortcutText: "⌘X"),
        PlannedAction(id: "find", title: "Suchen", shortcutText: "⌘F"),
        PlannedAction(id: "toggleFullScreen", title: "Vollbild umschalten", shortcutText: "⌃⌘F"),
        PlannedAction(id: "lockScreen", title: "Bildschirm sperren", shortcutText: "⌃⌘Q"),
        PlannedAction(id: "mediaPlayPause", title: "Wiedergabe/Pause", shortcutText: nil),
        PlannedAction(id: "mediaNextTrack", title: "Nächster Titel", shortcutText: nil),
    ]
}
```

- **`project.yml`:** nach `GesturePresentation.swift` einfügen: `      - path: Sources/GestoMac/PlannedAction.swift`
- **`PlannedActionTests.swift`:**

```swift
import GestoCore
import Testing

@Suite("PlannedAction")
struct PlannedActionTests {
    @Test("ids are unique")
    func idsAreUnique() {
        let ids = PlannedAction.catalog.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test("no planned action is implemented yet")
    func noPlannedActionIsImplemented() {
        let implemented = Set(GestureAction.allCases.map(\.rawValue))
        #expect(Set(PlannedAction.catalog.map(\.id)).isDisjoint(with: implemented))
    }

    @Test("titles do not repeat implemented actions")
    func titlesDoNotRepeatImplementedActions() {
        let implemented = Set(GestureAction.allCases.map(ActionPresentation.title(for:)))
        #expect(Set(PlannedAction.catalog.map(\.title)).isDisjoint(with: implemented))
    }

    /// "App schließen" (⌘Q) is an open decision (CLAUDE.md) and must not appear as planned.
    @Test("quit app is left out")
    func quitAppIsLeftOut() {
        #expect(!PlannedAction.catalog.contains { $0.shortcutText == "⌘Q" || $0.id == "quitApp" })
    }

    @Test("titles are non-empty")
    func titlesAreNonEmpty() {
        #expect(PlannedAction.catalog.allSatisfy { !$0.title.isEmpty })
    }
}
```

- **Verifikation:** GEN, MAC.
- **Commit:** `Add planned global actions catalog (#56)`
- **Akzeptanzkriterien:**
  - [ ] 5 Tests grün, keine Warnungen

---

### Task 7: Übersichtsmodell `GestureOverview` (#52, #56)

- **Zweck & Ziel:** Zeilen und Gruppen aus `ActionMap` und Katalog, ohne SwiftUI.
- **Betroffene Dateien:** Erstellen `GestoMac/Sources/GestoMac/GestureOverview.swift`; Test `GestoMac/Tests/GestoMacTests/GestureOverviewTests.swift`; `GestoMac/project.yml`.
- **Vollständiger Inhalt `GestureOverview.swift`:**

```swift
import GestoCore

/// One row of the gesture overview (issues #52, #56). Pure presentation data without SwiftUI,
/// so a later reskin (Liquid Glass, Phase 7) replaces only the view. Contains no on/off state;
/// the view reads it live from `SettingsModel`.
struct GestureOverviewRow: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// A bound gesture; its switch toggles `action` (issue #53).
        case bound(gesture: Gesture, action: GestureAction)
        /// A planned action without gesture and switch.
        case planned
    }

    /// Unique across all sections, e.g. "global.up-left" or "planned.save".
    let id: String
    let kind: Kind
    /// Arrow notation for the badge, e.g. "↑←". Empty for planned rows.
    let gestureSymbols: String
    let actionTitle: String
    let shortcutText: String?
    /// Complete VoiceOver label of the row.
    let accessibilityLabel: String

    /// The switchable action, `nil` for planned rows.
    var action: GestureAction? {
        switch kind {
        case .bound(_, let action): action
        case .planned: nil
        }
    }
}

/// A group of rows: "Global", "Geplant", later one group per app profile (Phase 2).
struct GestureOverviewSection: Identifiable, Equatable, Sendable {
    /// "global", "planned"; app profiles later "profile.<bundle ID>".
    let id: String
    let title: String
    /// Explanation under the group, or `nil`.
    let footer: String?
    let rows: [GestureOverviewRow]
    /// Shown instead of the rows when `rows` is empty.
    let emptyText: String
}

/// Builds the overview from the bindings and the planned-action catalog. Cheap (a few rows);
/// runs when the pane is created, never on the gesture hot path.
enum GestureOverview {
    static let globalSectionID = "global"
    static let plannedSectionID = "planned"
    static let globalTitle = "Global"
    static let plannedTitle = "Geplant"
    static let plannedCaption = "Geplant – noch keine Geste"
    static let plannedFooter = "Diese Aktionen folgen in einer späteren Version und haben noch keine Geste."
    static let emptyGlobalText = "Keine Gesten zugeordnet."

    /// "Global" always (with `emptyGlobalText` if the map is empty); "Geplant" only if
    /// `planned` is not empty. Phase 2 appends one section per app profile via `rows(for:sectionID:)`.
    static func sections(global: ActionMap, planned: [PlannedAction]) -> [GestureOverviewSection] {
        var sections = [
            GestureOverviewSection(
                id: globalSectionID,
                title: globalTitle,
                footer: nil,
                rows: rows(for: global, sectionID: globalSectionID),
                emptyText: emptyGlobalText
            ),
        ]
        if !planned.isEmpty {
            sections.append(GestureOverviewSection(
                id: plannedSectionID,
                title: plannedTitle,
                footer: plannedFooter,
                rows: planned.map(row(for:)),
                emptyText: ""
            ))
        }
        return sections
    }

    /// One row per binding, sorted by `GestureAction.allCases` order, then by arrow notation.
    /// Row id: "<sectionID>.<direction raw values joined by '-'>".
    static func rows(for map: ActionMap, sectionID: String) -> [GestureOverviewRow] {
        let order = Dictionary(uniqueKeysWithValues: GestureAction.allCases.enumerated().map { ($1, $0) })
        let sorted = map.bindings.sorted { lhs, rhs in
            let left = order[lhs.value] ?? Int.max
            let right = order[rhs.value] ?? Int.max
            return left != right ? left < right : lhs.key.description < rhs.key.description
        }
        return sorted.map { gesture, action in
            let title = ActionPresentation.title(for: action)
            let shortcut = ActionShortcut.shortcut(for: action)?.displayText
            var label = "\(title), Geste \(GesturePresentation.accessibilityLabel(for: gesture))"
            if let shortcut {
                label += ", Kürzel \(shortcut)"
            }
            return GestureOverviewRow(
                id: "\(sectionID).\(gesture.directions.map(\.rawValue).joined(separator: "-"))",
                kind: .bound(gesture: gesture, action: action),
                gestureSymbols: gesture.description,
                actionTitle: title,
                shortcutText: shortcut,
                accessibilityLabel: label
            )
        }
    }

    /// id "planned.<id>", empty symbols, label "<title>, <shortcut>, geplant, noch keine Geste"
    /// (the shortcut part is left out if `nil`).
    static func row(for planned: PlannedAction) -> GestureOverviewRow {
        var label = planned.title
        if let shortcut = planned.shortcutText {
            label += ", \(shortcut)"
        }
        label += ", geplant, noch keine Geste"
        return GestureOverviewRow(
            id: "\(plannedSectionID).\(planned.id)",
            kind: .planned,
            gestureSymbols: "",
            actionTitle: planned.title,
            shortcutText: planned.shortcutText,
            accessibilityLabel: label
        )
    }
}
```

- **`project.yml`:** nach `PlannedAction.swift` einfügen: `      - path: Sources/GestoMac/GestureOverview.swift`
- **Vollständiger Inhalt `GestureOverviewTests.swift`:**

```swift
import GestoCore
import Testing

@Suite("GestureOverview")
struct GestureOverviewTests {
    private var defaultSections: [GestureOverviewSection] {
        GestureOverview.sections(global: .globalDefaults, planned: PlannedAction.catalog)
    }

    @Test("default sections")
    func defaultSectionsAreGlobalAndPlanned() {
        #expect(defaultSections.map(\.id) == ["global", "planned"])
        #expect(defaultSections.map(\.title) == ["Global", "Geplant"])
    }

    @Test("global rows follow the action order")
    func globalRowsFollowActionOrder() {
        let rows = defaultSections[0].rows
        #expect(rows.map(\.actionTitle) == ["Zurück", "Rückgängig", "Wiederholen", "Fenster schließen", "Einstellungen öffnen"])
        #expect(rows.map(\.gestureSymbols) == ["←", "↑←", "↑→", "↓→", "↑↓"])
    }

    @Test("global rows cover every binding")
    func globalRowsCoverEveryBinding() {
        let rows = defaultSections[0].rows
        #expect(rows.count == ActionMap.globalDefaults.bindings.count)
        for row in rows {
            guard case .bound(let gesture, let action) = row.kind else {
                Issue.record("Global row \(row.id) is not bound")
                continue
            }
            #expect(ActionMap.globalDefaults.action(for: gesture) == action)
        }
    }

    @Test("shortcut text comes from ActionShortcut")
    func shortcutTextComesFromActionShortcut() {
        for row in defaultSections[0].rows {
            let action = row.action
            #expect(action != nil)
            if let action {
                #expect(row.shortcutText == ActionShortcut.shortcut(for: action)?.displayText)
            }
        }
    }

    @Test("a new binding appears without UI change")
    func newBindingAppearsWithoutUIChange() {
        let rows = GestureOverview.rows(for: ActionMap([Gesture(.down, .left): .undo]), sectionID: "global")
        #expect(rows.count == 1)
        #expect(rows.first?.gestureSymbols == "↓←")
        #expect(rows.first?.actionTitle == "Rückgängig")
        #expect(rows.first?.id == "global.down-left")
    }

    @Test("two gestures for one action give two rows")
    func twoGesturesForOneActionGiveTwoRows() {
        let map = ActionMap([Gesture(.left, .down): .undo, Gesture(.down): .undo])
        let rows = GestureOverview.rows(for: map, sectionID: "global")
        #expect(rows.map(\.gestureSymbols) == ["↓", "←↓"].sorted())
        #expect(Set(rows.map(\.id)).count == 2)
        #expect(rows.allSatisfy { $0.action == .undo })
    }

    @Test("an empty map shows the empty text")
    func emptyMapShowsEmptyText() {
        let sections = GestureOverview.sections(global: ActionMap(), planned: [])
        #expect(sections.map(\.id) == ["global"])
        #expect(sections[0].rows.isEmpty)
        #expect(sections[0].emptyText == "Keine Gesten zugeordnet.")
    }

    @Test("an empty catalog omits the planned section")
    func emptyCatalogOmitsPlannedSection() {
        #expect(GestureOverview.sections(global: .globalDefaults, planned: []).map(\.id) == ["global"])
    }

    @Test("planned rows have no gesture and no switch")
    func plannedRowsHaveNoGestureAndNoSwitch() {
        let rows = defaultSections[1].rows
        #expect(rows.count == PlannedAction.catalog.count)
        #expect(rows.allSatisfy { $0.kind == .planned && $0.action == nil && $0.gestureSymbols.isEmpty })
        #expect(rows.allSatisfy { $0.id.hasPrefix("planned.") })
    }

    @Test("accessibility labels")
    func accessibilityLabels() {
        let global = defaultSections[0].rows
        #expect(global.first { $0.action == .undo }?.accessibilityLabel == "Rückgängig, Geste nach oben, nach links, Kürzel ⌘Z")
        let save = GestureOverview.row(for: PlannedAction(id: "save", title: "Speichern", shortcutText: "⌘S"))
        #expect(save.accessibilityLabel == "Speichern, ⌘S, geplant, noch keine Geste")
        let media = GestureOverview.row(for: PlannedAction(id: "mediaPlayPause", title: "Wiedergabe/Pause", shortcutText: nil))
        #expect(media.accessibilityLabel == "Wiedergabe/Pause, geplant, noch keine Geste")
    }

    @Test("row ids are unique across sections")
    func rowIDsAreUniqueAcrossSections() {
        let ids = defaultSections.flatMap(\.rows).map(\.id)
        #expect(Set(ids).count == ids.count)
    }
}
```

- **Verifikation:** GEN, MAC.
- **Commit:** `Build gesture overview rows from ActionMap (#52, #56)`
- **Akzeptanzkriterien:**
  - [ ] 11 Tests grün, keine Warnungen

---

### Task 8: Schalter-API in `SettingsModel` (#53)

- **Zweck & Ziel:** Bindbarer Ein/Aus-Zustand pro Aktion.
- **Betroffene Dateien:** Ändern `GestoMac/Sources/GestoMac/SettingsModel.swift`; Test `GestoMac/Tests/GestoMacTests/SettingsModelTests.swift`.
- **`SettingsModel.swift`:** nach der Property `gesturesEnabled` einfügen:

```swift

    /// Whether `action` may fire (issue #53). Reads the mirror, so SwiftUI tracks it.
    func isActionEnabled(_ action: GestureAction) -> Bool {
        settings.isActionEnabled(action)
    }

    /// Switches `action` on or off. Writing persists and reaches the hot path through `onChange`.
    func setAction(_ action: GestureAction, enabled: Bool) {
        store.update { $0.setAction(action, enabled: enabled) }
    }

    /// Binding target per action: `$settings[isActionEnabled: .undo]` with `@Bindable`.
    subscript(isActionEnabled action: GestureAction) -> Bool {
        get { isActionEnabled(action) }
        set { setAction(action, enabled: newValue) }
    }
```

- **Tests (vor der schließenden `}` der Suite einfügen):**

```swift
    @Test("every action is enabled by default", arguments: GestureAction.allCases)
    func actionsAreEnabledByDefault(_ action: GestureAction) {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        #expect(model.isActionEnabled(action))
        #expect(model[isActionEnabled: action])
    }

    @Test("setAction persists and mirrors")
    func setActionPersistsAndMirrors() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.setAction(.closeWindow, enabled: false)
        #expect(!model.isActionEnabled(.closeWindow))
        #expect(GestoSettings.decoded(from: storage.data).disabledActions == [.closeWindow])
    }

    @Test("the subscript writes through")
    func subscriptWritesThrough() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model[isActionEnabled: .undo] = false
        #expect(!model.isActionEnabled(.undo))
        model[isActionEnabled: .undo] = true
        #expect(GestoSettings.decoded(from: storage.data).disabledActions.isEmpty)
    }

    @Test("mirrors stored disabled actions")
    func mirrorsStoredDisabledActions() {
        let storage = InMemorySettingsStorage(data: Data(#"{"disabledActions":["undo"]}"#.utf8))
        let model = SettingsModel(store: SettingsStore(storage: storage))
        #expect(!model.isActionEnabled(.undo))
    }

    @Test("setAction forwards effective changes only")
    func setActionForwardsEffectiveChangesOnly() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.setAction(.redo, enabled: false)
        model.setAction(.redo, enabled: false)
        model.setAction(.redo, enabled: true)
        #expect(recorder.values == [GestoSettings(disabledActions: [.redo]), GestoSettings()])
    }
```

  (`ModelChangeRecorder` und `InMemorySettingsStorage` existieren bereits in der Testdatei bzw. in `SettingsTestDoubles.swift`.)
- **Verifikation:** MAC.
- **Commit:** `Add per-action switches to SettingsModel (#53)`
- **Akzeptanzkriterien:**
  - [ ] 5 neue Testfunktionen grün, keine Warnungen

---

### Task 9: Gesten-Tab `GesturesSettingsPane` (#52, #53, #56)

- **Zweck & Ziel:** Layout der Übersicht mit Schaltern; noch nicht eingehängt.
- **Betroffene Dateien:** Erstellen `GestoMac/Sources/GestoMac/GesturesSettingsPane.swift`; Test `GestoMac/Tests/GestoMacTests/GesturesSettingsPaneTests.swift`; `GestoMac/project.yml`.
- **Vollständiger Inhalt `GesturesSettingsPane.swift`:**

```swift
import GestoCore
import SwiftUI

/// "Gesten" tab (issues #52, #53, #56): bound gestures with action, shortcut and an on/off
/// switch per action, plus planned actions without gesture. Layout only; content comes from
/// `GestureOverview`. No animation, no timers.
struct GesturesSettingsPane: View {
    let settings: SettingsModel
    let sections: [GestureOverviewSection]

    static let pausedHint = "Gesten sind unter „Allgemein“ ausgeschaltet. Die Schalter hier gelten, sobald Gesten wieder erkannt werden."

    init(settings: SettingsModel, actionMap: ActionMap, planned: [PlannedAction] = PlannedAction.catalog) {
        self.settings = settings
        self.sections = GestureOverview.sections(global: actionMap, planned: planned)
    }

    var body: some View {
        Form {
            if !settings.gesturesEnabled {
                Section {
                    Text(Self.pausedHint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(sections) { section in
                Section {
                    if section.rows.isEmpty {
                        Text(section.emptyText)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(section.rows) { row in
                            GestureOverviewRowView(row: row, settings: settings)
                        }
                    }
                } header: {
                    Text(section.title)
                } footer: {
                    if let footer = section.footer {
                        Text(footer)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// One row: arrow badge, action title, shortcut and, for bound gestures, the action switch.
private struct GestureOverviewRowView: View {
    let row: GestureOverviewRow
    @Bindable var settings: SettingsModel

    var body: some View {
        if let action = row.action {
            Toggle(isOn: $settings[isActionEnabled: action]) {
                content(isEnabled: settings.isActionEnabled(action))
            }
            .accessibilityLabel(row.accessibilityLabel)
        } else {
            content(isEnabled: false)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.accessibilityLabel)
        }
    }

    private func content(isEnabled: Bool) -> some View {
        HStack(spacing: 10) {
            if !row.gestureSymbols.isEmpty {
                Text(row.gestureSymbols)
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 36)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    .accessibilityHidden(true)
            }
            if row.action == nil {
                VStack(alignment: .leading) {
                    Text(row.actionTitle)
                    Text(GestureOverview.plannedCaption)
                        .font(.caption)
                }
            } else {
                Text(row.actionTitle)
                    .foregroundStyle(isEnabled ? .primary : .secondary)
            }
            Spacer()
            if let shortcut = row.shortcutText {
                Text(shortcut)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}
```

- **`project.yml`:** nach `GestureOverview.swift` einfügen: `      - path: Sources/GestoMac/GesturesSettingsPane.swift`
- **Vollständiger Inhalt `GesturesSettingsPaneTests.swift`:**

```swift
import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("Gestures settings pane")
struct GesturesSettingsPaneTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private func makeSettings() -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    }

    private func layOut(_ pane: GesturesSettingsPane) {
        let hosting = NSHostingController(rootView: pane)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
    }

    @Test("lays out with the default bindings")
    func laysOutWithDefaultBindings() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults)
        layOut(pane)
        #expect(pane.sections.map(\.id) == ["global", "planned"])
    }

    @Test("lays out with an empty map and no planned actions")
    func laysOutWithEmptyMap() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: ActionMap(), planned: [])
        layOut(pane)
        #expect(pane.sections.map(\.id) == ["global"])
    }

    @Test("lays out while gestures are paused")
    func laysOutWhilePaused() {
        let settings = makeSettings()
        settings.gesturesEnabled = false
        layOut(GesturesSettingsPane(settings: settings, actionMap: .globalDefaults))
        #expect(!settings.gesturesEnabled)
    }

    @Test("sections come from the given map")
    func sectionsComeFromTheGivenMap() {
        let pane = GesturesSettingsPane(settings: makeSettings(), actionMap: .globalDefaults)
        #expect(pane.sections == GestureOverview.sections(global: .globalDefaults, planned: PlannedAction.catalog))
    }
}
```

- **Fallback, nur falls `$settings[isActionEnabled: action]` nicht kompiliert:** im Row-View `@Bindable` durch `let settings: SettingsModel` ersetzen und `Binding(get: { settings.isActionEnabled(action) }, set: { settings.setAction(action, enabled: $0) })` verwenden; tritt dabei eine Concurrency-Diagnose auf: stoppen und nachfragen, nicht unterdrücken.
- **Verifikation:** GEN, MAC.
- **Commit:** `Add gestures settings pane (#52, #53, #56)`
- **Akzeptanzkriterien:**
  - [ ] 4 Tests grün, keine Warnungen

---

### Task 10: Gesten-Tab einhängen, Fenster vergrößern (#52, #56)

- **Zweck & Ziel:** Der Tab „Gesten“ zeigt die Übersicht; Fenster 560×460; Platzhalter-View entfernt.
- **Betroffene Dateien:** Ändern `GestoMac/Sources/GestoMac/SettingsView.swift`, `GestoMac/Tests/GestoMacTests/SettingsTestDoubles.swift`, `GestoMac/Sources/GestoMac/AppDelegate.swift`.
- **`SettingsView.swift`:**
  1. Nach `import SwiftUI` ergänzen: `import GestoCore` (Importe alphabetisch: `import GestoCore` vor `import SwiftUI`).
  2. In `SettingsDependencies` nach `let launchAtLogin: LaunchAtLoginModel` einfügen:
     ```swift
         /// Bindings shown in the gestures tab; the same map drives the hot path.
         let actionMap: ActionMap
     ```
  3. `.frame(width: 480, height: 300)` → `.frame(width: 560, height: 460)`.
  4. Doc-Kommentar von `pane(for:)` ersetzen durch `/// Plug-in point for the panes: #50 (general), #51 (permissions) and #52/#53/#56 (gestures).`
  5. `case .gestures: SettingsPlaceholderPane(tab: tab)` ersetzen durch:
     ```swift
             case .gestures:
                 GesturesSettingsPane(settings: dependencies.settings, actionMap: dependencies.actionMap)
     ```
  6. Die Struct `SettingsPlaceholderPane` samt Doc-Kommentar löschen (einziger Nutzer war Schritt 5).
- **`SettingsTestDoubles.swift`:** in `makeTestSettingsDependencies()` nach `launchAtLogin: …,` einfügen: `actionMap: .globalDefaults,`
- **`AppDelegate.swift`:**
  1. Nach `let launchAtLogin = …` einfügen:
     ```swift
         /// Global bindings (issue #52): drive the gesture hot path and the gestures tab.
         private let actionMap = ActionMap.globalDefaults
     ```
  2. Im `SettingsDependencies(...)` der lazy `settingsWindow` nach `launchAtLogin: launchAtLogin,` einfügen: `actionMap: actionMap,`
- **Verifikation:** GEN, MAC (`SettingsWindowTests.everyPaneLaysOut` rendert jetzt den echten Gesten-Tab), RELEASE.
- **Commit:** `Show gesture overview in settings window (#52, #56)`
- **Akzeptanzkriterien:**
  - [ ] `grep -rn "SettingsPlaceholderPane" GestoMac` findet nichts
  - [ ] Alle Tests grün, Debug- und Release-Build ohne Warnungen

---

### Task 11: Abgeschaltete Aktionen im Hot Path überspringen (#53)

- **Zweck & Ziel:** Der Tap-Callback nutzt den Dispatcher; Schalteränderungen wirken sofort.
- **Betroffene Dateien:** Ändern `GestoMac/Sources/GestoMac/AppDelegate.swift` (kein Unit-Test möglich; Logik ist in Task 2/3 getestet).
- **Änderungen:**
  1. Nach `private var inputController: GestureInputController?` einfügen: `private var actionDispatcher: GestureActionDispatcher?`
  2. In `applicationDidFinishLaunching` den Block
     ```swift
             let performer: any GestureActionPerformer = MacShortcutActionPerformer()
             let source = MacGestureEventTap { gesture in
                 // Unknown gestures produce no output. Only symbols and action names are logged,
                 // never coordinates.
                 let action = ActionMap.globalDefaults.action(for: gesture)
                 Self.logger.info("Gesture \(gesture.description, privacy: .private) -> \(action?.rawValue ?? "none", privacy: .private)")
                 guard let action else { return }
                 performer.perform(action)
             }
     ```
     ersetzen durch
     ```swift
             let dispatcher = GestureActionDispatcher(
                 resolver: ActionResolver(map: actionMap, disabledActions: settingsModel.settings.disabledActions),
                 performer: MacShortcutActionPerformer()
             )
             actionDispatcher = dispatcher
             let source = MacGestureEventTap { gesture in
                 // Unknown and disabled gestures produce no output (issue #53). Only symbols and
                 // action names are logged, never coordinates.
                 let resolution = dispatcher.dispatch(gesture)
                 Self.logger.info("Gesture \(gesture.description, privacy: .private) -> \(resolution.description, privacy: .private)")
             }
     ```
     (Vor dem Ersetzen den aktuellen Wortlaut lesen; Logik und Kommentar sind wie oben.)
  3. `settingsModel.onChange = { [weak self] settings in self?.inputController?.isEnabled = settings.gesturesEnabled }` ersetzen durch:
     ```swift
             settingsModel.onChange = { [weak self] settings in
                 self?.inputController?.isEnabled = settings.gesturesEnabled
                 self?.actionDispatcher?.resolver.disabledActions = settings.disabledActions
             }
     ```
- **Verifikation:** CORE, MAC, RELEASE.
- **Commit:** `Skip disabled actions on the gesture hot path (#53)`
- **Akzeptanzkriterien:**
  - [ ] `grep -n "ActionMap.globalDefaults.action" GestoMac/Sources/GestoMac/AppDelegate.swift` findet nichts
  - [ ] Alle Tests grün, Debug- und Release-Build ohne Warnungen

---

### Task 12: Doku nachziehen (#53)

- **Betroffene Dateien:** `gesto_features.md`.
- **Änderung:** In Zeile 127 den Satz „Ob Aktionen mit Datenverlust-Risiko abschaltbar werden, wird mit den Einstellungen entschieden.“ ersetzen durch „Jede Aktion ist im Tab „Gesten“ der Einstellungen einzeln abschaltbar, Standard an (Issue #53).“
- **Commit:** `Document per-action switches (#53)`
- **Akzeptanzkriterien:**
  - [ ] Satz ersetzt, sonst keine Änderung an der Datei

---

### Task 13: Abschlussprüfung und manueller Test auf echtem Mac

- **Automatisch:** CORE; MAC zusätzlich einmal mit `-enableAddressSanitizer YES`; RELEASE.
- **Manuell (Nutzer, signierter Build):**
  - **M1 Übersicht:** Tab „Gesten“: Gruppe „Global“ mit 5 Zeilen in der Reihenfolge Zurück ←, Rückgängig ↑←, Wiederholen ↑→, Fenster schließen ↓→, Einstellungen öffnen ↑↓, mit Kürzel (Zurück „⌘[ / ⌘Ö“, Wiederholen „⇧⌘Z“) und Schalter an. Gruppe „Geplant“ mit 12 abgeschwächten Zeilen ohne Schalter, „Geplant – noch keine Geste“, Footer-Erklärung. Kein ⌘Q.
  - **M2 Fenstergröße:** etwa 560×460, scrollt bis zum letzten geplanten Eintrag. **Auch mit gespeicherter alter Fensterposition** prüfen: darf nicht mit 480×300 öffnen. Falls doch: in `AppKitSettingsWindow.init` nach `setFrameAutosaveName` `window.setContentSize(hosting.view.fittingSize)` ergänzen, mit Test für 560×460; nicht vorab einbauen.
  - **M3 Abschalten wirkt sofort:** „Fenster schließen“ aus; in TextEdit ↓→ zeichnen: Fenster bleibt offen. Wieder an: ↓→ schließt. Andere Gesten funktionieren währenddessen.
  - **M4 Neustart:** „Rückgängig“ aus, Gesto neu starten: Schalter bleibt aus, ↑← macht nichts.
  - **M5 Pausiert:** „Gesten erkennen“ unter „Allgemein“ aus: Gesten-Tab zeigt den Pausenhinweis, Schalter bleiben bedienbar.
  - **M6 Menü:** Statusmenü unverändert.
  - **M7 VoiceOver:** „Rückgängig, Geste nach oben, nach links, Kürzel ⌘Z“ plus Schalterzustand; Badge nicht doppelt; geplante Zeile „Speichern, ⌘S, geplant, noch keine Geste“.
  - **M8 Leerlauf:** Fenster zu: `top -l 7 -s 5 -pid $(pgrep -x Gesto) -stats pid,cpu,idlew,mem` → CPU 0.0, Idle Wakeups ≈ 0; schnelle Gesten ohne spürbare Verzögerung.
  - **M9 Dunkelmodus:** Badge lesbar, abgeschaltete Titel sekundär.
- **Akzeptanzkriterien:**
  - [ ] Automatische Prüfungen grün
  - [ ] M1–M9 vom Nutzer bestätigt

## 6. PR-Hinweise

- Ziel `feat/4-macos-layer`, Titel `Add gesture overview with per-action switches (#52, #53, #56)`; `Refs` statt `Closes`, Issues nach dem Merge von Hand schließen.
- Beim `/ship` zur Freigabe vorlegen: neuer Gesten-Tab, Fenstergröße, Pausenhinweis (D12), „⌘[ / ⌘Ö“, Titel der Platzhalter („Wiedergabe/Pause“, „Nächster Titel“, „App-Menü öffnen“); selbst entschieden: ⌘Q fehlt, Statusmenü ohne Abbild, Fenster öffnet weiter auf dem zuletzt genutzten Tab.
- Rollback: PR revertieren. Der alte Decoder ignoriert den Schlüssel `disabledActions` (unbekannte Schlüssel werden ignoriert), alle Aktionen sind dann wieder an – harmlos.
