# Plan: Issues #49–#51 – Einstellungsmodell, Allgemein-Tab, Berechtigungen-Tab

Teil von #48 (Phase 1b: App-Oberfläche mit Einstellungen). Ein Branch, ein PR, der #49, #50 und #51 schließt.

## 1. Kontext & Akzeptanzkriterien

**#49 Einstellungsmodell und Speicherung**
- [ ] Einstellungstyp in `GestoCore` als reine Daten (`Codable`, `Sendable`), ohne Apple-UI-Imports
- [ ] Speicherung hinter einem Protokoll im Kern, die macOS-Schicht implementiert es (`UserDefaults`)
- [ ] Fehlende oder ungültige Werte fallen auf dokumentierte Standardwerte zurück, ohne Absturz
- [ ] Änderungen wirken sofort, ohne Neustart
- [ ] Tests mit `swift test` für Standardwerte, Lesen, Schreiben und ungültige Daten

**#50 Allgemein: Gesten pausieren und Start bei Anmeldung**
- [ ] Schalter „Gesten aktiv“: ausgeschaltet wird der Event-Tap entfernt; Rechtsklick wie ohne Gesto
- [ ] Zustand auch im Menüleisten-Menü umschaltbar und im Symbol sichtbar
- [ ] Schalter „Bei Anmeldung starten“ über `SMAppService`, Standard aus
- [ ] Beide Einstellungen bleiben nach Neustart erhalten
- [ ] Manueller Test auf echtem Mac

**#51 Berechtigungsstatus in den Einstellungen**
- [ ] Tab „Berechtigungen“ zeigt, ob der Zugriff auf die Bedienungshilfen erteilt ist
- [ ] Button öffnet Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen
- [ ] Status aktualisiert sich nach dem Erteilen ohne Neustart, ohne Polling
- [ ] Fehlt die Berechtigung beim Start, öffnet sich das Fenster mit diesem Tab – **nur beim allerersten Start** (Entscheidung des Nutzers)

**Entscheidungen des Nutzers (2026-11-12):** Speicherung nur in `UserDefaults` (keine JSON-Datei); Onboarding-Fenster nur beim allerersten Start.

**Basis:** `origin/feat/4-macos-layer` (HEAD `929b841`, enthält #54). Neuer Branch `feat/49-51-settings`.

**Nicht anfassen:** die lokale Änderung an `GestoMac/Signing.xcconfig` (Signierung des Nutzers). Nie mit `git add -A`/`git commit -a` committen, immer Dateien einzeln angeben.

### Bestehender Code (Belege)

- `GestoCore/Sources/GestoCore/GestureInputController.swift`: `status` mit `onStatusChange` (Z. 8–15), `activate()` (Z. 28–39: beobachten → `refresh()` → einmaliger Prompt bei `.permissionMissing`), `refresh()` (Z. 43–60), `deactivate()` (Z. 63–69).
- `GestoCore/Sources/GestoCore/GestureInputStatus.swift`: 4 Fälle, `CaseIterable`; `GestureInputControllerTests.statusCases` (Z. 116–118) fixiert die Liste.
- `GestoCore/Tests/GestoCoreTests/GestureInputControllerTests.swift`: `@testable import GestoCore`, private Fakes `FakeInputSource` (`startCount`, `stopCount`, `onStart`, `isRunning`), `FakePermission(granted:requested:)` (`requestGrantCount`, `isObserving`, `simulateChange(granted:)`), `StatusRecorder`, `makeController(granted:requested:)`. Suite `@Suite("GestureInputController") @MainActor struct GestureInputControllerTests`, endet in Z. 424.
- `GestoCore/Sources/GestoCore/GestureFixture.swift:1`: Muster für `import Foundation` im Kern mit Linux-Kommentar.
- `GestoMac/Sources/GestoMac/StatusMenu.swift`: Icon nach `running` (Z. 11), `statusText(for:)` (Z. 48–55) mit erschöpfendem Switch.
- `GestoMac/Sources/GestoMac/AppDelegate.swift`: vollständig in Task 8 und 11 als Zielzustand angegeben.
- `GestoMac/Sources/GestoMac/MacGestureEventTap.swift:97-112`: `stop()` entfernt den Tap vollständig → Pause = `source.stop()`.
- `GestoMac/Sources/GestoMac/MacAccessibilityPermission.swift:16`: Muster für App-Zustand unter eigenem `UserDefaults`-Schlüssel (`accessibilityPromptShown`).
- `GestoMac/Sources/GestoMac/StrokeRecordingController.swift:19-28`: berechnete get/set-Property als `Toggle`-Bindung.
- `GestoMac/Sources/GestoMac/SettingsView.swift:19-27`: `pane(for:)` ist der Einhängepunkt; `SettingsWindow.swift:74-80`: Fabrik bekommt die Modelle.
- `GestoMac/project.yml`: Testbundle ohne Host; letzte Testquelle `- path: Sources/GestoMac/SettingsWindow.swift`.

## 2. Architekturentscheidungen

- **D1 – Ein Codable-Wert unter einem Schlüssel (`"settings"`), Kodierung im Kern.** `GestoSettings` (Daten, tolerantes Dekodieren pro Feld), `SettingsStorage` (Protokoll, lädt/speichert `Data`), `SettingsStore` (lädt einmal, `update`, speichert, `onChange`). Die Mac-Schicht schiebt nur Bytes (`UserDefaultsSettingsStorage`). So sind Standardwerte, Fehlerfälle und Vorwärtskompatibilität mit `swift test` auch unter Linux testbar. Verworfen: Einzelschlüssel pro Feld (Schema-Logik im untestbaren Mac-Teil).
- **D2 – `GestoSettings` enthält nur Nutzerpräferenzen: `gesturesEnabled` (Standard `true`).** Anmeldestart wird **nicht** gespeichert; Quelle der Wahrheit ist `SMAppService.mainApp.status` (der Nutzer kann ihn in den Systemeinstellungen ändern, das System speichert ihn über Neustarts). Das Erststart-Flag ist App-Zustand unter eigenem Schlüssel `firstLaunchCompleted`.
- **D3 – Pausieren über `GestureInputController.isEnabled`, nicht über `deactivate()`.** `false` → `refresh()` stoppt die Quelle, neuer Status `.paused`. Die Berechtigungsbeobachtung läuft weiter (Berechtigungen-Tab bleibt aktuell). `.paused` hat Vorrang vor `.permissionMissing`. Kein Systemprompt im pausierten Zustand.
- **D4 – Berechtigung getrennt vom Status veröffentlicht:** `isPermissionGranted` + `onPermissionChange`, weil `.paused` sie im Status verdeckt. Weiterhin genau ein `permission.isGranted` pro `refresh()`.
- **D5 – Anmeldestart hinter `LoginItemService` (Mac-Protokoll).** `SMAppServiceLoginItem` (Produktion), `LaunchAtLoginModel` (testbar mit Fake). Status wird nur bei Ereignissen gelesen (Fenster öffnen, App-Aktivierung, nach jeder Änderung), nie beim Start. Fehler werden am Ergebnis bewertet: nach `register()`/`unregister()` Status neu lesen, Fehlermeldung nur, wenn der Zielzustand nicht erreicht ist. `.requiresApproval` zählt als „an“ mit Hinweis und Button.
- **D6 – Erststart:** `PermissionOnboarding` liefert nur beim allerersten Start `true`, und nur ohne Berechtigung; markiert den Erststart in jedem Fall als erledigt. Reihenfolge: Fenster zeigen, **dann** `controller.activate()` – so liegt der Systemprompt (anderer Prozess) vor dem Fenster und behält den Fokus.
- **D7 – `GestureStatusPresentation`** (Text und SF Symbol je Status) ersetzt `StatusMenuContent.statusText`, damit es im Testbundle testbar ist. Pausiert: `pause.circle`.
- **D8 – `SettingsDependencies`** (Status-Modell, Einstellungsmodell, Anmeldestart-Modell, Aktion „Bedienungshilfen öffnen“) wird über die Fabrik an `AppKitSettingsWindow` und `SettingsView` gereicht. Das Protokoll `SettingsWindowFactory` bleibt unverändert. In `AppDelegate` wird `settingsWindow` zu `private lazy var`.
- **D9 – Tab-Auswahl bleibt pro Sitzung**, nicht gespeichert (nur Kommentar in `SettingsTab.swift`).

**Risiken (manuell prüfen, Task 12):** Fokus zwischen Fenster und Systemprompt beim Erststart; `SMAppService` bei unsignierten Builds und mehreren App-Kopien (DerivedData vs. `/Applications`); bestehende Installationen haben kein `firstLaunchCompleted` → einmaliges Öffnen, wenn beim ersten Start nach dem Update die Berechtigung fehlt (im PR erwähnen).

## 3. Verifikationsbefehle

```bash
# Kern (in jedem Task, weil die App vom Kern abhängt)
cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test

# Mac
cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate
cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test 2>&1 | grep -E "(warning|error): |TEST (SUCCEEDED|FAILED)|Test run with|✘" | grep -v -e appintents -e CoreUI -e linkd

# Release (Tasks 5, 8, 11): prüft den #else-Zweig in GestoApp.swift
cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Release -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "(warning|error): |BUILD (SUCCEEDED|FAILED)" | grep -v appintents
```

Erwartung: `TEST SUCCEEDED` bzw. `BUILD SUCCEEDED`, keine `warning:`-Zeilen. Warnungen werden behoben, nicht unterdrückt. Neue Mac-Quelldateien brauchen danach immer `xcodegen generate` (auch wenn sie nicht ins Testbundle kommen), und das regenerierte `Gesto.xcodeproj/project.pbxproj` wird mitcommittet.

## 4. Vorab

```bash
cd /Users/paul/projects/Gesto
git fetch origin
git checkout -b feat/49-51-settings origin/feat/4-macos-layer
git branch --unset-upstream
git config user.email   # muss 283554802+paulp143@users.noreply.github.com sein
```

Die lokale Änderung an `GestoMac/Signing.xcconfig` wandert beim Checkout mit und bleibt uncommittet.

---

## 5. Tasks

### Task 1: Kern-Datentyp `GestoSettings` (#49)

- **Zweck & Ziel:** Nutzerpräferenzen als reine Daten mit dokumentierten Standardwerten und fehlertolerantem Dekodieren.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/GestoSettings.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/GestoSettingsTests.swift`
- **Imports:** Quelle `import Foundation`; Test `import Foundation`, `import Testing`, `@testable import GestoCore`.
- **Vollständiger Inhalt `GestoSettings.swift`:**

```swift
import Foundation // JSONEncoder/JSONDecoder and Data; available on Linux via swift-corelibs-foundation.

/// User preferences of Gesto as pure data. Persisted by `SettingsStore` through a platform
/// `SettingsStorage`.
///
/// Decoding is field-wise tolerant: a missing, `null` or mistyped field takes its documented
/// default, other fields keep their stored values and unknown keys are ignored. This keeps
/// stored values readable across versions that add or remove fields.
/// Fields are limited to types that always encode (Bool, Int, String, enums), so encoding
/// cannot fail; floating-point fields would need a finite check.
public struct GestoSettings: Codable, Sendable, Equatable {
    /// Documented defaults, used for every missing or invalid field.
    public static let `default` = GestoSettings()

    /// `true`: gestures are recognized (the event hook is installed when permitted).
    /// `false`: paused; the hook is removed. Default: `true`.
    public var gesturesEnabled: Bool

    public init(gesturesEnabled: Bool = true) {
        self.gesturesEnabled = gesturesEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case gesturesEnabled
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = GestoSettings.default
        gesturesEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .gesturesEnabled))
            ?? defaults.gesturesEnabled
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
```

- **Implementierungslogik:** 1. Testdatei anlegen. 2. Leere Quelldatei `GestoSettings.swift` mit nur `import Foundation` anlegen, `swift test` → Red (Kompilierfehler). 3. Inhalt oben einsetzen → Green.
- **Randfälle:** `nil`, leere Daten, kein JSON, JSON-Array/Zahl/`null` auf oberster Ebene, fehlendes/`null`/falsch typisiertes Feld, unbekannte Schlüssel (auch verschachtelte).
- **Vollständiger Inhalt `GestoSettingsTests.swift`:**

```swift
import Foundation
import Testing
@testable import GestoCore

@Suite("GestoSettings")
struct GestoSettingsTests {
    private func decode(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    @Test("defaults are documented")
    func defaultsAreDocumented() {
        #expect(GestoSettings.default.gesturesEnabled == true)
        #expect(GestoSettings() == .default)
    }

    @Test("nil data gives defaults")
    func nilDataGivesDefaults() {
        #expect(GestoSettings.decoded(from: nil) == .default)
    }

    @Test("encoded value round-trips")
    func roundTrip() throws {
        let settings = GestoSettings(gesturesEnabled: false)
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
    }

    @Test("encoded JSON is stable")
    func encodedJSONIsStable() throws {
        let json = String(decoding: try GestoSettings.default.encodedData(), as: UTF8.self)
        #expect(json == #"{"gesturesEnabled":true}"#)
    }

    @Test("invalid data gives defaults", arguments: ["", "not json", "[]", "null", "42", "{"])
    func invalidDataGivesDefaults(_ json: String) {
        #expect(decode(json) == .default)
    }

    @Test("missing field takes its default")
    func missingFieldTakesDefault() {
        #expect(decode("{}").gesturesEnabled == true)
    }

    @Test("mistyped field takes its default")
    func mistypedFieldTakesDefault() {
        #expect(decode(#"{"gesturesEnabled":"no"}"#).gesturesEnabled == true)
    }

    @Test("null field takes its default")
    func nullFieldTakesDefault() {
        #expect(decode(#"{"gesturesEnabled":null}"#).gesturesEnabled == true)
    }

    @Test("unknown keys are ignored")
    func unknownKeysAreIgnored() {
        #expect(decode(#"{"gesturesEnabled":false,"futureOption":3}"#).gesturesEnabled == false)
    }

    @Test("stored value survives a nested unknown sibling")
    func storedValueSurvivesUnknownSibling() {
        #expect(decode(#"{"gesturesEnabled":false,"futureOption":{"nested":[1,2]}}"#).gesturesEnabled == false)
    }
}
```

- **Verifikation:** Kernbefehl aus Abschnitt 3.
- **Commit:** `Add tolerant settings model (#49)`
- **Akzeptanzkriterien:**
  - [x] Signaturen exakt wie oben
  - [x] 10 Testfunktionen (15 Fälle) grün; Kern baut ohne Warnungen

---

### Task 2: Kern-Speicher `SettingsStorage` und `SettingsStore` (#49)

- **Zweck & Ziel:** Einstellungen einmal laden, Änderungen sofort anwenden und speichern, Änderungen melden.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/SettingsStorage.swift`, `GestoCore/Sources/GestoCore/SettingsStore.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/SettingsStoreTests.swift`
- **Vollständiger Inhalt `SettingsStorage.swift`:**

```swift
import Foundation // Data only; available on Linux via swift-corelibs-foundation.

/// Platform seam: persists the encoded settings as one opaque value (macOS: UserDefaults).
@MainActor
public protocol SettingsStorage: AnyObject {
    /// Stored bytes, or `nil` if nothing (or a value of another type) is stored.
    func loadSettingsData() -> Data?
    /// Replaces the stored bytes.
    func saveSettingsData(_ data: Data)
}
```

- **Vollständiger Inhalt `SettingsStore.swift`:**

```swift
/// Loads settings once, applies changes immediately and persists them.
/// Reads from `settings` are plain property reads; nothing here touches the event-tap hot path.
@MainActor
public final class SettingsStore {
    /// Current settings. Defaults if storage was empty or invalid.
    public private(set) var settings: GestoSettings
    /// Fires after every effective change, after the value was saved. Not on load.
    public var onChange: (@MainActor (GestoSettings) -> Void)?

    private let storage: any SettingsStorage

    /// Reads storage once. Invalid data is not overwritten until the first change.
    public init(storage: any SettingsStorage) {
        self.storage = storage
        self.settings = GestoSettings.decoded(from: storage.loadSettingsData())
    }

    /// Applies `change`. No-op (no write, no callback) if the value did not change.
    public func update(_ change: (inout GestoSettings) -> Void) {
        var next = settings
        change(&next)
        guard next != settings else { return }
        settings = next
        // Cannot fail for the field types allowed in `GestoSettings`; if it ever did, the new
        // value still applies for this session and the stored value stays as it was.
        if let data = try? next.encodedData() {
            storage.saveSettingsData(data)
        }
        onChange?(next)
    }
}
```

- **Implementierungslogik:** Tests zuerst (Red durch fehlende Typen), dann beide Dateien.
- **Randfälle:** ungültige gespeicherte Daten werden beim Laden nicht überschrieben; unveränderte Updates schreiben nicht und melden nicht; `onChange` erst nach dem Speichern.
- **Vollständiger Inhalt `SettingsStoreTests.swift`:**

```swift
import Foundation
import Testing
@testable import GestoCore

/// In-memory storage that counts loads and saves.
@MainActor
private final class InMemorySettingsStorage: SettingsStorage {
    var data: Data?
    private(set) var saveCount = 0
    private(set) var loadCount = 0

    init(data: Data? = nil) {
        self.data = data
    }

    func loadSettingsData() -> Data? {
        loadCount += 1
        return data
    }

    func saveSettingsData(_ data: Data) {
        saveCount += 1
        self.data = data
    }
}

/// Collects `onChange` values. A reference type avoids capturing a mutable local.
@MainActor
private final class SettingsRecorder {
    var values: [GestoSettings] = []
    var saveCountsAtCallback: [Int] = []
}

private func json(_ string: String) -> Data {
    Data(string.utf8)
}

@Suite("SettingsStore")
@MainActor
struct SettingsStoreTests {
    @Test("empty storage loads defaults without writing")
    func emptyStorageLoadsDefaults() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        #expect(store.settings == .default)
        #expect(storage.saveCount == 0)
        #expect(storage.loadCount == 1)
    }

    @Test("loads the stored value")
    func loadsStoredValue() {
        let store = SettingsStore(storage: InMemorySettingsStorage(data: json(#"{"gesturesEnabled":false}"#)))
        #expect(store.settings.gesturesEnabled == false)
    }

    @Test("invalid storage loads defaults and is not overwritten")
    func invalidStorageLoadsDefaultsWithoutOverwriting() {
        let garbage = json("garbage")
        let storage = InMemorySettingsStorage(data: garbage)
        let store = SettingsStore(storage: storage)
        #expect(store.settings == .default)
        #expect(storage.saveCount == 0)
        #expect(storage.data == garbage)
    }

    @Test("update applies immediately and persists")
    func updateAppliesImmediatelyAndPersists() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        store.update { $0.gesturesEnabled = false }
        #expect(store.settings.gesturesEnabled == false)
        #expect(storage.saveCount == 1)
        #expect(GestoSettings.decoded(from: storage.data).gesturesEnabled == false)
    }

    @Test("update fires onChange once with the new value, after saving")
    func updateFiresOnChangeAfterSave() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        let recorder = SettingsRecorder()
        store.onChange = { settings in
            recorder.values.append(settings)
            recorder.saveCountsAtCallback.append(storage.saveCount)
        }
        store.update { $0.gesturesEnabled = false }
        #expect(recorder.values == [GestoSettings(gesturesEnabled: false)])
        #expect(recorder.saveCountsAtCallback == [1])
    }

    @Test("unchanged update neither writes nor fires")
    func unchangedUpdateDoesNothing() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        let recorder = SettingsRecorder()
        store.onChange = { recorder.values.append($0) }
        store.update { $0.gesturesEnabled = true }
        #expect(storage.saveCount == 0)
        #expect(recorder.values.isEmpty)
    }

    @Test("a new store reads the previous write (survives restart)")
    func newStoreReadsPreviousWrite() {
        let storage = InMemorySettingsStorage()
        SettingsStore(storage: storage).update { $0.gesturesEnabled = false }
        #expect(SettingsStore(storage: storage).settings.gesturesEnabled == false)
    }

    @Test("update after invalid data writes a valid value")
    func updateAfterInvalidDataWritesValidValue() {
        let storage = InMemorySettingsStorage(data: json("garbage"))
        let store = SettingsStore(storage: storage)
        store.update { $0.gesturesEnabled = false }
        #expect(GestoSettings.decoded(from: storage.data).gesturesEnabled == false)
    }

    @Test("storage is read only once")
    func loadReadsStorageOnlyOnce() {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        _ = store.settings
        _ = store.settings
        _ = store.settings
        store.update { $0.gesturesEnabled = false }
        #expect(storage.loadCount == 1)
    }
}
```

- **Verifikation:** Kernbefehl.
- **Commit:** `Add settings store with storage seam (#49)`
- **Akzeptanzkriterien:**
  - [x] Signaturen exakt wie oben
  - [x] 9 Tests grün; Kern ohne Warnungen

---

### Task 3: Mac-Speicher `UserDefaultsSettingsStorage` und `SettingsModel` (#49)

- **Zweck & Ziel:** UserDefaults als Speicher und ein bindbarer UI-Spiegel des Stores.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/UserDefaultsSettingsStorage.swift`, `GestoMac/Sources/GestoMac/SettingsModel.swift`
  - Testdateien: `GestoMac/Tests/GestoMacTests/SettingsTestDoubles.swift`, `GestoMac/Tests/GestoMacTests/UserDefaultsSettingsStorageTests.swift`, `GestoMac/Tests/GestoMacTests/SettingsModelTests.swift`
  - Ändern: `GestoMac/project.yml`, `GestoMac/Sources/GestoMac/SettingsTab.swift` (nur Kommentar)
- **Vollständiger Inhalt `UserDefaultsSettingsStorage.swift`:**

```swift
import Foundation
import GestoCore

/// `SettingsStorage` backed by UserDefaults: one Data value under `key`.
@MainActor
final class UserDefaultsSettingsStorage: SettingsStorage {
    static let key = "settings"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadSettingsData() -> Data? {
        defaults.data(forKey: Self.key)
    }

    func saveSettingsData(_ data: Data) {
        defaults.set(data, forKey: Self.key)
    }
}
```

- **Vollständiger Inhalt `SettingsModel.swift`:**

```swift
import GestoCore
import Observation

/// Main-actor UI mirror of `SettingsStore`, bindable from the menu and the settings window.
/// The only subscriber of `store.onChange`; forwards changes through `onChange`.
@MainActor
@Observable
final class SettingsModel {
    private(set) var settings: GestoSettings
    /// Fires after the mirror updated. Used by `AppDelegate` to apply settings to the input controller.
    @ObservationIgnored var onChange: (@MainActor (GestoSettings) -> Void)?
    @ObservationIgnored private let store: SettingsStore

    init(store: SettingsStore) {
        self.store = store
        self.settings = store.settings
        store.onChange = { [weak self] settings in
            self?.storeDidChange(settings)
        }
    }

    /// Binding target for "Gesten aktiv". Writing persists and applies immediately.
    var gesturesEnabled: Bool {
        get { settings.gesturesEnabled }
        set { store.update { $0.gesturesEnabled = newValue } }
    }

    private func storeDidChange(_ settings: GestoSettings) {
        self.settings = settings
        onChange?(settings)
    }
}
```

- **`SettingsTab.swift`:** Doc-Kommentar von `SettingsTabSelection` ersetzen durch:
  ```swift
  /// Selected settings tab. Owned by `SettingsWindowController`, so the last tab is kept while
  /// the app runs even though the window is released on close. Not persisted (decided in #49):
  /// the window opens on the session's last tab or the tab a caller requests.
  ```
- **`project.yml`:** nach `      - path: Sources/GestoMac/SettingsWindow.swift` einfügen:
  ```
        - path: Sources/GestoMac/UserDefaultsSettingsStorage.swift
        - path: Sources/GestoMac/SettingsModel.swift
  ```
- **Vollständiger Inhalt `SettingsTestDoubles.swift`** (wird in Task 6 und 7 erweitert):

```swift
import Foundation
import GestoCore

/// In-memory `SettingsStorage` for Mac tests.
@MainActor
final class InMemorySettingsStorage: SettingsStorage {
    var data: Data?

    init(data: Data? = nil) {
        self.data = data
    }

    func loadSettingsData() -> Data? {
        data
    }

    func saveSettingsData(_ data: Data) {
        self.data = data
    }
}

/// Error thrown by test doubles.
struct TestError: Error {}

/// Runs `body` with a fresh, isolated UserDefaults suite and removes it afterwards.
@MainActor
func withTestDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
    let suiteName = "GestoTests.\(UUID().uuidString)"
    guard let defaults = UserDefaults(suiteName: suiteName) else {
        preconditionFailure("Could not create UserDefaults suite \(suiteName)")
    }
    defer { defaults.removePersistentDomain(forName: suiteName) }
    try body(defaults)
}
```

- **Vollständiger Inhalt `UserDefaultsSettingsStorageTests.swift`:**

```swift
import Foundation
import GestoCore
import Testing

@MainActor
@Suite("UserDefaults settings storage")
struct UserDefaultsSettingsStorageTests {
    @Test("empty defaults load nil")
    func emptyDefaultsLoadNil() {
        withTestDefaults { defaults in
            #expect(UserDefaultsSettingsStorage(defaults: defaults).loadSettingsData() == nil)
        }
    }

    @Test("save then load round-trips")
    func saveThenLoadRoundTrip() {
        withTestDefaults { defaults in
            let storage = UserDefaultsSettingsStorage(defaults: defaults)
            let data = Data(#"{"gesturesEnabled":false}"#.utf8)
            storage.saveSettingsData(data)
            #expect(storage.loadSettingsData() == data)
        }
    }

    @Test("uses the settings key")
    func usesSettingsKey() {
        withTestDefaults { defaults in
            let data = Data("x".utf8)
            UserDefaultsSettingsStorage(defaults: defaults).saveSettingsData(data)
            #expect(defaults.data(forKey: "settings") == data)
        }
    }

    @Test("a non-data value loads nil")
    func nonDataValueLoadsNil() {
        withTestDefaults { defaults in
            defaults.set("x", forKey: "settings")
            #expect(UserDefaultsSettingsStorage(defaults: defaults).loadSettingsData() == nil)
        }
    }

    @Test("a store over UserDefaults survives a new instance")
    func storeSurvivesNewInstance() {
        withTestDefaults { defaults in
            SettingsStore(storage: UserDefaultsSettingsStorage(defaults: defaults))
                .update { $0.gesturesEnabled = false }
            let reloaded = SettingsStore(storage: UserDefaultsSettingsStorage(defaults: defaults))
            #expect(reloaded.settings.gesturesEnabled == false)
        }
    }
}
```

- **Vollständiger Inhalt `SettingsModelTests.swift`:**

```swift
import Foundation
import GestoCore
import Testing

/// Collects forwarded settings.
@MainActor
private final class ModelChangeRecorder {
    var values: [GestoSettings] = []
}

@MainActor
@Suite("SettingsModel")
struct SettingsModelTests {
    @Test("mirrors the initial store value")
    func mirrorsInitialStoreValue() {
        let storage = InMemorySettingsStorage(data: Data(#"{"gesturesEnabled":false}"#.utf8))
        let model = SettingsModel(store: SettingsStore(storage: storage))
        #expect(model.gesturesEnabled == false)
    }

    @Test("writing persists and mirrors")
    func writingPersistsAndMirrors() {
        let storage = InMemorySettingsStorage()
        let model = SettingsModel(store: SettingsStore(storage: storage))
        model.gesturesEnabled = false
        #expect(model.settings.gesturesEnabled == false)
        #expect(GestoSettings.decoded(from: storage.data).gesturesEnabled == false)
    }

    @Test("onChange forwards effective changes only")
    func onChangeForwardsEffectiveChangesOnly() {
        let model = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let recorder = ModelChangeRecorder()
        model.onChange = { recorder.values.append($0) }
        model.gesturesEnabled = false
        model.gesturesEnabled = false
        #expect(recorder.values == [GestoSettings(gesturesEnabled: false)])
    }

    @Test("the model is not retained through the store")
    func modelIsNotRetainedThroughStore() {
        let store = SettingsStore(storage: InMemorySettingsStorage())
        weak var weakModel: SettingsModel?
        do {
            let model = SettingsModel(store: store)
            weakModel = model
        }
        #expect(weakModel == nil)
    }
}
```

- **Implementierungslogik:** 1. Testdateien und `project.yml` anlegen, Quelldateien leer (nur Imports), `xcodegen generate`, Mac-Test → Red. 2. Inhalte einsetzen, `xcodegen generate`, Mac-Test → Green. 3. Kommentar in `SettingsTab.swift`.
- **Verifikation:** Kern- und Mac-Befehle aus Abschnitt 3.
- **Commit:** `Add UserDefaults settings storage and model (#49)`
- **Akzeptanzkriterien:**
  - [x] 9 neue Mac-Tests grün, alle bestehenden grün
  - [x] Keine Warnungen

---

### Task 4: Pausieren im Kern (`.paused`, `isEnabled`) (#50)

- **Zweck & Ziel:** Der Controller kann pausieren: Hook entfernt, Status `.paused`, Berechtigung weiter beobachtet.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/GestureInputStatus.swift`, `GestoCore/Sources/GestoCore/GestureInputController.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/GestureInputControllerTests.swift`
  - Ändern (nur damit der Mac-Build grün bleibt): `GestoMac/Sources/GestoMac/StatusMenu.swift`
- **`GestureInputStatus.swift`:** nach `case inactive` einfügen:
  ```swift
      /// The user paused gestures. No hook is installed; the permission is still observed.
      case paused
  ```
- **`GestureInputController.swift`:**
  1. Klassen-Doc: nach `/// Invariant: \`source.start()\` is never called while \`permission.isGranted\` is \`false\`.` eine Zeile ergänzen:
     `/// Invariant: \`source.start()\` is never called while \`isEnabled\` is \`false\`.`
  2. Nach `public var onStatusChange: …` einfügen:
     ```swift

         /// `false` pauses gestures: the source is stopped (hook removed) and status is `.paused`.
         /// Permission observation continues. Set before `activate()` to start paused.
         public var isEnabled = true {
             didSet {
                 if isEnabled != oldValue { refresh() }
             }
         }
     ```
  3. In `refresh()` direkt nach `guard isActive else { return }` einfügen:
     ```swift
             guard isEnabled else {
                 if source.isRunning { source.stop() }
                 status = .paused
                 return
             }
     ```
     (Task 9 baut `refresh()` danach so um, dass `permission.isGranted` vorher gelesen wird.)
  4. Doc von `activate()`: Satz ergänzen `No prompt while paused.` (der Prompt-Code prüft weiter `status == .permissionMissing`, das ist im pausierten Zustand nie wahr).
- **`StatusMenu.swift`:** in `statusText(for:)` nach `case .inactive: "Gesten inaktiv"` einfügen: `case .paused: "Gesten pausiert"` (Task 5 ersetzt die Funktion).
- **Tests (`GestureInputControllerTests.swift`):**
  1. `statusCases` ändern zu `#expect(GestureInputStatus.allCases == [.inactive, .paused, .permissionMissing, .running, .unavailable])`.
  2. Nach `GrantLog` (vor `makeController`) einfügen:
     ```swift
     /// Records `isEnabled` at each `start()` call.
     @MainActor
     private final class EnabledLog {
         var enabledAtStart: [Bool] = []
     }
     ```
  3. Vor der schließenden `}` der Suite einfügen:

```swift
    // MARK: - Pause (issue #50)

    @Test func pausedBeforeActivateNeverStartsHook() {
        let (controller, source, permission) = makeController(granted: true)
        controller.isEnabled = false
        controller.activate()
        #expect(source.startCount == 0)
        #expect(controller.status == .paused)
        #expect(permission.isObserving)
    }

    @Test func pauseWhileRunningRemovesHook() {
        let (controller, source, _) = makeController(granted: true)
        controller.activate()
        controller.isEnabled = false
        #expect(source.stopCount == 1)
        #expect(!source.isRunning)
        #expect(controller.status == .paused)
    }

    @Test func resumeReinstallsHook() {
        let (controller, source, _) = makeController(granted: true)
        controller.activate()
        controller.isEnabled = false
        controller.isEnabled = true
        #expect(source.startCount == 2)
        #expect(source.isRunning)
        #expect(controller.status == .running)
    }

    @Test func resumeWithoutPermissionReportsMissing() {
        let (controller, source, _) = makeController(granted: false, requested: true)
        controller.activate()
        controller.isEnabled = false
        controller.isEnabled = true
        #expect(controller.status == .permissionMissing)
        #expect(source.startCount == 0)
    }

    @Test func permissionGrantWhilePausedKeepsHookRemoved() {
        let (controller, source, permission) = makeController(granted: false, requested: true)
        controller.isEnabled = false
        controller.activate()
        permission.simulateChange(granted: true)
        #expect(source.startCount == 0)
        #expect(controller.status == .paused)
    }

    @Test func pausedFirstLaunchDoesNotPrompt() {
        let (controller, _, permission) = makeController(granted: false, requested: false)
        controller.isEnabled = false
        controller.activate()
        #expect(permission.requestGrantCount == 0)
    }

    @Test func settingSameEnabledValueDoesNothing() {
        let (controller, source, _) = makeController(granted: true)
        let recorder = StatusRecorder()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.activate()
        controller.isEnabled = true
        controller.isEnabled = true
        #expect(source.startCount == 1)
        #expect(source.stopCount == 0)
        #expect(recorder.statuses == [.running])
    }

    @Test func enabledChangeBeforeActivateTouchesNothing() {
        let (controller, source, _) = makeController(granted: true)
        controller.isEnabled = false
        controller.isEnabled = true
        #expect(source.startCount == 0)
        #expect(source.stopCount == 0)
        #expect(controller.status == .inactive)
    }

    @Test func deactivateWhilePausedDoesNotStopAgain() {
        let (controller, source, _) = makeController(granted: true)
        controller.activate()
        controller.isEnabled = false
        controller.deactivate()
        #expect(source.stopCount == 1)
        #expect(controller.status == .inactive)
    }

    @Test func pauseStatusSequence() {
        let (controller, _, _) = makeController(granted: true)
        let recorder = StatusRecorder()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.activate()
        controller.isEnabled = false
        controller.isEnabled = true
        controller.deactivate()
        #expect(recorder.statuses == [.running, .paused, .running, .inactive])
    }

    @Test func startIsNeverCalledWhilePaused() {
        let (controller, source, permission) = makeController(granted: false, requested: true)
        let log = EnabledLog()
        source.onStart = { log.enabledAtStart.append(controller.isEnabled) }
        controller.activate()
        permission.simulateChange(granted: true)
        controller.isEnabled = false
        permission.simulateChange(granted: true)
        controller.refresh()
        controller.isEnabled = true
        permission.simulateChange(granted: false)
        permission.simulateChange(granted: true)
        #expect(!log.enabledAtStart.isEmpty)
        #expect(log.enabledAtStart.allSatisfy { $0 })
    }
```

  Hinweis: `source.onStart` ist `var onStart: (@MainActor () -> Void)?` (Z. 13); die Closure fängt `controller` (eine Klasse) – kein Zyklus-Problem im Test.
- **Verifikation:** Kernbefehl, danach Mac-Test (wegen `StatusMenu.swift`).
- **Commit:** `Pause gesture input without deactivating (#50)`
- **Akzeptanzkriterien:**
  - [x] Alle bestehenden Controller-Tests grün, 11 neue grün
  - [x] Mac-Build und -Tests grün, keine Warnungen

---

### Task 5: Status-Darstellung und Pause-Schalter im Menü (#50)

- **Zweck & Ziel:** Pausiert ist im Symbol erkennbar; „Gesten aktiv“ ist im Menü umschaltbar.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/GestureStatusPresentation.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/GestureStatusPresentationTests.swift`
  - Ändern: `GestoMac/Sources/GestoMac/StatusMenu.swift`, `GestoMac/Sources/GestoMac/GestoApp.swift`, `GestoMac/Sources/GestoMac/AppDelegate.swift`, `GestoMac/project.yml`
- **Vollständiger Inhalt `GestureStatusPresentation.swift`:**

```swift
import GestoCore

/// German status text and SF Symbol per `GestureInputStatus`, shared by menu icon and menu.
enum GestureStatusPresentation {
    static func text(for status: GestureInputStatus) -> String {
        switch status {
        case .inactive: "Gesten inaktiv"
        case .paused: "Gesten pausiert"
        case .permissionMissing: "Berechtigung fehlt"
        case .running: "Gesten aktiv"
        case .unavailable: "Gesten nicht verfügbar"
        }
    }

    static func symbolName(for status: GestureInputStatus) -> String {
        switch status {
        case .running: "hand.draw"
        case .paused: "pause.circle"
        case .inactive, .permissionMissing, .unavailable: "hand.raised.slash"
        }
    }
}
```

- **`StatusMenu.swift`:**
  1. `StatusMenuIcon`: Doc ersetzen durch `/// Menu-bar icon: \`hand.draw\` while running, \`pause.circle\` while paused, \`hand.raised.slash\` otherwise.` (die zwei VoiceOver-Zeilen darunter bleiben). Body:
     ```swift
             Image(systemName: GestureStatusPresentation.symbolName(for: model.status))
                 .accessibilityLabel("Gesto, " + GestureStatusPresentation.text(for: model.status))
     ```
  2. `StatusMenuContent`: Doc → `/// Menu content: version, status, pause toggle, permission hint, settings and quit.`; nach `let model: GestureStatusModel` einfügen:
     ```swift
         /// Persisted settings; the pause toggle binds to it.
         @Bindable var settings: SettingsModel
     ```
  3. `Text(Self.statusText(for: model.status))` ersetzen durch
     ```swift
             Text(GestureStatusPresentation.text(for: model.status))
             Toggle("Gesten erkennen", isOn: $settings.gesturesEnabled)
     ```
  4. Die Funktion `statusText(for:)` samt Doc-Kommentar löschen (umgezogen nach `GestureStatusPresentation`).
- **`GestoApp.swift`:** in beiden Zweigen nach `model: appDelegate.statusModel,` einfügen: `settings: appDelegate.settingsModel,`
- **`AppDelegate.swift`:** nach `let statusModel = GestureStatusModel()` einfügen:
  ```swift
      /// Persisted user settings (issue #49). Loaded once; changes apply immediately.
      let settingsModel = SettingsModel(store: SettingsStore(storage: UserDefaultsSettingsStorage()))
  ```
  (Wirkung auf den Controller folgt in Task 8. Bis dahin ändert der Menü-Schalter nur die Einstellung.)
- **`project.yml`:** nach `SettingsModel.swift` einfügen: `      - path: Sources/GestoMac/GestureStatusPresentation.swift`
- **Vollständiger Inhalt `GestureStatusPresentationTests.swift`:**

```swift
import AppKit
import GestoCore
import Testing

@Suite("Gesture status presentation")
struct GestureStatusPresentationTests {
    @Test("German texts", arguments: [
        (GestureInputStatus.inactive, "Gesten inaktiv"),
        (GestureInputStatus.paused, "Gesten pausiert"),
        (GestureInputStatus.permissionMissing, "Berechtigung fehlt"),
        (GestureInputStatus.running, "Gesten aktiv"),
        (GestureInputStatus.unavailable, "Gesten nicht verfügbar"),
    ])
    func germanTexts(_ status: GestureInputStatus, _ text: String) {
        #expect(GestureStatusPresentation.text(for: status) == text)
    }

    @Test("every symbol exists", arguments: GestureInputStatus.allCases)
    func symbolExists(_ status: GestureInputStatus) {
        let name = GestureStatusPresentation.symbolName(for: status)
        #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
    }

    @Test("paused is distinguishable from running and missing permission")
    func pausedIsDistinguishable() {
        let paused = GestureStatusPresentation.symbolName(for: .paused)
        #expect(paused != GestureStatusPresentation.symbolName(for: .permissionMissing))
        #expect(paused != GestureStatusPresentation.symbolName(for: .running))
    }
}
```

- **Verifikation:** Kern, Mac-Test, Release-Build; `grep -n "statusText" GestoMac/Sources/GestoMac/*.swift` findet nichts.
- **Commit:** `Show paused status and add pause toggle to menu (#50)`
- **Akzeptanzkriterien:**
  - [x] 3 Testfunktionen (11 Fälle) grün
  - [x] Debug- und Release-Build ohne Warnungen

---

### Task 6: Anmeldestart-Modell `LoginItemService` und `LaunchAtLoginModel` (#50)

- **Zweck & Ziel:** Testbare Logik für „Bei Anmeldung starten“ über `SMAppService`, Systemzustand als Quelle der Wahrheit.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/LoginItemService.swift`, `GestoMac/Sources/GestoMac/LaunchAtLoginModel.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/LaunchAtLoginModelTests.swift`
  - Ändern: `GestoMac/Tests/GestoMacTests/SettingsTestDoubles.swift`, `GestoMac/project.yml`
- **Vollständiger Inhalt `LoginItemService.swift`:**

```swift
import ServiceManagement

/// Launch-at-login state as Gesto shows it.
enum LoginItemStatus: Sendable, Equatable {
    case disabled
    case enabled
    /// Registered, but the user must allow it in System Settings → Login Items.
    case requiresApproval
}

/// Platform seam for launch at login, so the toggle logic is testable without SMAppService.
@MainActor
protocol LoginItemService: AnyObject {
    /// Current system state. Reads system state; call on events only.
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
    /// Opens System Settings → General → Login Items.
    func openSystemSettings()
}

/// `SMAppService.mainApp` implementation. The system is the source of truth; nothing is cached.
@MainActor
final class SMAppServiceLoginItem: LoginItemService {
    var status: LoginItemStatus { Self.status(for: SMAppService.mainApp.status) }

    func register() throws {
        try SMAppService.mainApp.register()
    }

    func unregister() throws {
        try SMAppService.mainApp.unregister()
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// `.notFound` counts as not registered: some macOS versions report it for an app that has
    /// never registered, and the toggle must stay usable.
    nonisolated static func status(for status: SMAppService.Status) -> LoginItemStatus {
        switch status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notRegistered, .notFound: .disabled
        @unknown default: .disabled
        }
    }
}
```

- **Vollständiger Inhalt `LaunchAtLoginModel.swift`:**

```swift
import Observation
import os

/// "Bei Anmeldung starten" toggle. Reads the system state only on `refresh()` (window open,
/// app activation, after each change). No launch-time cost, no polling.
@MainActor
@Observable
final class LaunchAtLoginModel {
    static let failureMessage = "Der Anmeldestart konnte nicht geändert werden."
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "loginItem")

    private(set) var status: LoginItemStatus = .disabled
    /// Set when the last change did not reach the requested state; cleared by the next change.
    private(set) var errorMessage: String?
    @ObservationIgnored private let service: any LoginItemService

    init(service: any LoginItemService) {
        self.service = service
    }

    /// Binding target. `true` while registered (enabled or awaiting approval).
    var isEnabled: Bool {
        get { status != .disabled }
        set { setEnabled(newValue) }
    }

    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = service.status
    }

    func openSystemSettings() {
        service.openSystemSettings()
    }

    private func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        refresh()
        guard enabled != isEnabled else { return }
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            Self.logger.error("Login item change failed: \(error.localizedDescription, privacy: .public)")
        }
        refresh()
        if isEnabled != enabled {
            errorMessage = Self.failureMessage
        }
    }
}
```

- **`SettingsTestDoubles.swift`:** am Dateiende anhängen:

```swift

/// `LoginItemService` whose state the test controls. `register()`/`unregister()` first apply the
/// configured result status, then throw the configured error (like SMAppService, which can
/// register and still report requiresApproval as an error).
@MainActor
final class FakeLoginItemService: LoginItemService {
    var status: LoginItemStatus = .disabled
    var statusAfterRegister: LoginItemStatus = .enabled
    var statusAfterUnregister: LoginItemStatus = .disabled
    var registerError: (any Error)?
    var unregisterError: (any Error)?
    private(set) var registerCount = 0
    private(set) var unregisterCount = 0
    private(set) var openCount = 0

    func register() throws {
        registerCount += 1
        status = statusAfterRegister
        if let registerError { throw registerError }
    }

    func unregister() throws {
        unregisterCount += 1
        status = statusAfterUnregister
        if let unregisterError { throw unregisterError }
    }

    func openSystemSettings() {
        openCount += 1
    }
}
```

- **`project.yml`:** nach `GestureStatusPresentation.swift` einfügen:
  ```
        - path: Sources/GestoMac/LoginItemService.swift
        - path: Sources/GestoMac/LaunchAtLoginModel.swift
  ```
- **Vollständiger Inhalt `LaunchAtLoginModelTests.swift`:**

```swift
import ServiceManagement
import Testing

@MainActor
@Suite("Launch at login")
struct LaunchAtLoginModelTests {
    @Test("starts disabled without querying the system")
    func startsDisabledWithoutQueryingSystem() {
        let service = FakeLoginItemService()
        service.status = .enabled
        let model = LaunchAtLoginModel(service: service)
        #expect(model.status == .disabled)
        #expect(!model.isEnabled)
    }

    @Test("refresh reads the system state")
    func refreshReadsSystemState() {
        let service = FakeLoginItemService()
        service.status = .enabled
        let model = LaunchAtLoginModel(service: service)
        model.refresh()
        #expect(model.isEnabled)
    }

    @Test("enabling registers")
    func enablingRegisters() {
        let service = FakeLoginItemService()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        #expect(service.registerCount == 1)
        #expect(model.status == .enabled)
        #expect(model.errorMessage == nil)
    }

    @Test("disabling unregisters")
    func disablingUnregisters() {
        let service = FakeLoginItemService()
        service.status = .enabled
        let model = LaunchAtLoginModel(service: service)
        model.refresh()
        model.isEnabled = false
        #expect(service.unregisterCount == 1)
        #expect(model.status == .disabled)
    }

    @Test("failed register shows an error and keeps the state")
    func failedRegisterShowsError() {
        let service = FakeLoginItemService()
        service.statusAfterRegister = .disabled
        service.registerError = TestError()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        #expect(model.status == .disabled)
        #expect(model.errorMessage == LaunchAtLoginModel.failureMessage)
    }

    @Test("requires approval counts as on, without error")
    func requiresApprovalCountsAsOn() {
        let service = FakeLoginItemService()
        service.statusAfterRegister = .requiresApproval
        service.registerError = TestError()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        #expect(model.isEnabled)
        #expect(model.needsApproval)
        #expect(model.errorMessage == nil)
    }

    @Test("no call when already in the requested state")
    func noOpWhenAlreadyInRequestedState() {
        let service = FakeLoginItemService()
        service.status = .enabled
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        #expect(service.registerCount == 0)
        #expect(model.isEnabled)
    }

    @Test("next successful change clears the error")
    func nextSuccessfulChangeClearsError() {
        let service = FakeLoginItemService()
        service.statusAfterRegister = .disabled
        service.registerError = TestError()
        let model = LaunchAtLoginModel(service: service)
        model.isEnabled = true
        service.statusAfterRegister = .enabled
        service.registerError = nil
        model.isEnabled = true
        #expect(model.errorMessage == nil)
        #expect(model.isEnabled)
    }

    @Test("opening system settings forwards")
    func openSystemSettingsForwards() {
        let service = FakeLoginItemService()
        LaunchAtLoginModel(service: service).openSystemSettings()
        #expect(service.openCount == 1)
    }

    @Test("maps SMAppService status", arguments: [
        (SMAppService.Status.enabled, LoginItemStatus.enabled),
        (SMAppService.Status.requiresApproval, LoginItemStatus.requiresApproval),
        (SMAppService.Status.notRegistered, LoginItemStatus.disabled),
        (SMAppService.Status.notFound, LoginItemStatus.disabled),
    ])
    func mapsSMAppServiceStatus(_ system: SMAppService.Status, _ expected: LoginItemStatus) {
        #expect(SMAppServiceLoginItem.status(for: system) == expected)
    }
}
```

  Falls `SMAppService.Status` als Testargument nicht `Sendable` ist (Compilerfehler): Argumente als `[(Int, LoginItemStatus)]` mit `rawValue` übergeben und im Test `SMAppService.Status(rawValue:)!` nutzen. Keine Warnung stehen lassen.
- **Verifikation:** Kern, Mac-Test.
- **Commit:** `Add launch at login model (#50)`
- **Akzeptanzkriterien:**
  - [x] 10 Testfunktionen (13 Fälle) grün
  - [x] Keine Warnungen (insbesondere keine Concurrency-Diagnose für `status(for:)`)

---

### Task 7: Allgemein-Tab und Abhängigkeiten des Fensters (#50)

- **Zweck & Ziel:** Das Fenster bekommt seine Modelle; der Tab „Allgemein“ zeigt beide Schalter.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/GeneralSettingsPane.swift`
  - Ändern: `GestoMac/Sources/GestoMac/SettingsView.swift`, `GestoMac/Sources/GestoMac/SettingsWindow.swift`, `GestoMac/Sources/GestoMac/AppDelegate.swift`, `GestoMac/project.yml`
  - Testdateien ändern: `GestoMac/Tests/GestoMacTests/SettingsTestDoubles.swift`, `GestoMac/Tests/GestoMacTests/SettingsWindowTests.swift`
- **Vollständiger Inhalt `GeneralSettingsPane.swift`:**

```swift
import SwiftUI

/// "Allgemein" tab: pause gestures and launch at login (issue #50).
struct GeneralSettingsPane: View {
    @Bindable var settings: SettingsModel
    @Bindable var launchAtLogin: LaunchAtLoginModel

    static let gesturesHint = "Ausgeschaltet erkennt Gesto keine Gesten, und der Rechtsklick verhält sich wie ohne Gesto."
    static let approvalHint = "Der Anmeldestart muss in den Systemeinstellungen unter Allgemein → Anmeldeobjekte erlaubt werden."

    var body: some View {
        Form {
            Section {
                Toggle("Gesten erkennen", isOn: $settings.gesturesEnabled)
                Text(Self.gesturesHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Bei Anmeldung starten", isOn: $launchAtLogin.isEnabled)
                if launchAtLogin.needsApproval {
                    Text(Self.approvalHint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button("Anmeldeobjekte öffnen …") { launchAtLogin.openSystemSettings() }
                }
                if let message = launchAtLogin.errorMessage {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }
}
```

- **`SettingsView.swift`:**
  1. Nach `import SwiftUI` einfügen:
     ```swift

     /// Models and actions the settings panes need. Built once by `AppDelegate`.
     @MainActor
     struct SettingsDependencies {
         let status: GestureStatusModel
         let settings: SettingsModel
         let launchAtLogin: LaunchAtLoginModel
         let openAccessibilitySettings: @MainActor () -> Void
     }
     ```
  2. In `SettingsView` nach `@Bindable var selection: SettingsTabSelection` einfügen: `let dependencies: SettingsDependencies`
  3. `pane(for:)` ersetzen durch:
     ```swift
         /// Plug-in point for the panes: #50 (general) and #51 (permissions) are done;
         /// #52/#53 replace the gestures placeholder.
         @ViewBuilder
         private func pane(for tab: SettingsTab) -> some View {
             switch tab {
             case .general:
                 GeneralSettingsPane(settings: dependencies.settings, launchAtLogin: dependencies.launchAtLogin)
             case .gestures:
                 SettingsPlaceholderPane(tab: tab)
             case .permissions:
                 SettingsPlaceholderPane(tab: tab)
             }
         }
     ```
     (Task 10 ersetzt `.permissions`.)
- **`SettingsWindow.swift`:**
  1. `init(selection: SettingsTabSelection)` → `init(selection: SettingsTabSelection, dependencies: SettingsDependencies)`; Zeile `NSHostingController(rootView: SettingsView(selection: selection))` → `NSHostingController(rootView: SettingsView(selection: selection, dependencies: dependencies))`.
  2. `AppKitSettingsWindowFactory` ersetzen durch:
     ```swift
     /// Production factory. Holds the pane models (#49–#51); later issues add theirs to
     /// `SettingsDependencies`.
     @MainActor
     struct AppKitSettingsWindowFactory: SettingsWindowFactory {
         let dependencies: SettingsDependencies

         func makeWindow(selection: SettingsTabSelection) -> any SettingsWindowHandle {
             AppKitSettingsWindow(selection: selection, dependencies: dependencies)
         }
     }
     ```
- **`AppDelegate.swift`:**
  1. Nach `settingsModel` einfügen:
     ```swift
         /// Launch at login (issue #50). Reads the system state only when the settings window opens
         /// or the app becomes active.
         let launchAtLogin = LaunchAtLoginModel(service: SMAppServiceLoginItem())
     ```
  2. `let settingsWindow = SettingsWindowController(factory: AppKitSettingsWindowFactory())` samt Doc ersetzen durch:
     ```swift
         /// Gesto's settings window. Lazy so the factory can reference the models and `self`. The
         /// window itself is created only when the user opens it and released when it closes.
         private lazy var settingsWindow = SettingsWindowController(factory: AppKitSettingsWindowFactory(
             dependencies: SettingsDependencies(
                 status: statusModel,
                 settings: settingsModel,
                 launchAtLogin: launchAtLogin,
                 openAccessibilitySettings: { [weak self] in self?.openAccessibilitySettings() }
             )
         ))
     ```
- **`project.yml`:** nach `LaunchAtLoginModel.swift` einfügen:
  ```
        - path: Sources/GestoMac/GestureStatusModel.swift
        - path: Sources/GestoMac/GeneralSettingsPane.swift
  ```
- **`SettingsTestDoubles.swift`:** am Ende anhängen:
  ```swift

  /// Dependencies for settings window tests: in-memory settings, fake login item, no-op action.
  @MainActor
  func makeTestSettingsDependencies() -> SettingsDependencies {
      SettingsDependencies(
          status: GestureStatusModel(),
          settings: SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage())),
          launchAtLogin: LaunchAtLoginModel(service: FakeLoginItemService()),
          openAccessibilitySettings: {}
      )
  }
  ```
- **`SettingsWindowTests.swift`:**
  1. In `OffscreenSettingsWindow.init`: `inner = AppKitSettingsWindow(selection: selection, dependencies: makeTestSettingsDependencies())`.
  2. `withSettingsWindow` ersetzen durch:
     ```swift
         /// Creates a production window, passes it to `body` and releases it before returning, so
         /// the next test can claim the frame autosave name regardless of test order.
         private func withSettingsWindow(
             selection: SettingsTabSelection = SettingsTabSelection(),
             _ body: (AppKitSettingsWindow) throws -> Void
         ) rethrows {
             try autoreleasepool {
                 try body(AppKitSettingsWindow(selection: selection, dependencies: makeTestSettingsDependencies()))
             }
         }
     ```
  3. In `factoryMakesAppKitWindow`: `AppKitSettingsWindowFactory(dependencies: makeTestSettingsDependencies()).makeWindow(selection: SettingsTabSelection())`.
  4. Neuen Test vor `factoryMakesAppKitWindow` einfügen:
     ```swift
         @Test("every pane lays out without the window on screen", arguments: SettingsTab.allCases)
         func everyPaneLaysOut(_ tab: SettingsTab) {
             let selection = SettingsTabSelection()
             selection.tab = tab
             withSettingsWindow(selection: selection) { handle in
                 handle.window.contentView?.layoutSubtreeIfNeeded()
                 #expect(handle.window.contentViewController is NSHostingController<SettingsView>)
             }
         }
     ```
- **Verifikation:** Kern, Mac-Test.
- **Commit:** `Add general settings pane (#50)`
- **Akzeptanzkriterien:**
  - [x] Alle Fenster-Tests grün, 3 neue Fälle für `everyPaneLaysOut`
  - [x] Keine Warnungen

---

### Task 8: Pause und Anmeldestart verdrahten (#50)

- **Zweck & Ziel:** Der Schalter wirkt sofort auf den Event-Tap, der Zustand überlebt den Neustart, der Anmeldestart-Status wird bei Ereignissen aktualisiert.
- **Betroffene Dateien:** Ändern: `GestoMac/Sources/GestoMac/AppDelegate.swift` (kein Unit-Test; nicht im Testbundle).
- **Änderungen:**
  1. Nach `private var menuTrackingObserver: (any NSObjectProtocol)?` einfügen: `private var appActivationObserver: (any NSObjectProtocol)?`
  2. In `applicationDidFinishLaunching` direkt nach dem `controller.onStatusChange = { … }`-Block einfügen:
     ```swift
             // Restore pause before the first refresh, so a paused launch never installs the tap.
             controller.isEnabled = settingsModel.gesturesEnabled
             settingsModel.onChange = { [weak self] settings in
                 self?.inputController?.isEnabled = settings.gesturesEnabled
             }
     ```
  3. Direkt vor `controller.activate()` einfügen:
     ```swift
             // Re-check settings state when the user returns, e.g. from System Settings.
             appActivationObserver = NotificationCenter.default.addObserver(
                 forName: NSApplication.didBecomeActiveNotification,
                 object: nil,
                 queue: .main
             ) { [weak self] _ in
                 MainActor.assumeIsolated {
                     self?.refreshSettingsState()
                 }
             }
     ```
  4. `showSettingsWindow()` samt Doc ersetzen durch:
     ```swift
         /// Shows the settings window on the next main-actor turn, after the status menu closed,
         /// so activation does not race the menu's tracking loop (same pattern as the fixture export).
         func showSettingsWindow(tab: SettingsTab? = nil) {
             Task { @MainActor [weak self] in
                 self?.presentSettingsWindow(tab: tab)
             }
         }

         /// Re-checks permission and login-item state, then shows the window.
         private func presentSettingsWindow(tab: SettingsTab?) {
             refreshSettingsState()
             settingsWindow.show(tab: tab)
         }

         /// Event-driven re-check (window open, app activation). Each call is one cheap system query.
         private func refreshSettingsState() {
             inputController?.refresh()
             launchAtLogin.refresh()
         }
     ```
  5. In `applicationWillTerminate` nach dem `menuTrackingObserver`-Block einfügen:
     ```swift
             if let appActivationObserver {
                 NotificationCenter.default.removeObserver(appActivationObserver)
             }
     ```
  `GestoApp.swift` ruft weiter `appDelegate.showSettingsWindow()` ohne Argument auf – keine Änderung.
- **Randfälle:** Toggle im Menü und im Fenster nutzen dieselbe Bindung (`SettingsModel.gesturesEnabled`); `isEnabled`-Setter mit gleichem Wert tut nichts (Task 4).
- **Verifikation:** Kern, Mac-Test, Release-Build.
- **Commit:** `Apply pause setting and refresh login item state (#50)`
- **Akzeptanzkriterien:**
  - [x] Debug- und Release-Build ohne Warnungen, alle Tests grün

---

### Task 9: Berechtigungszustand im Kern veröffentlichen (#51)

- **Zweck & Ziel:** `isPermissionGranted` + `onPermissionChange`, auch im pausierten Zustand aktuell.
- **Betroffene Dateien:** Ändern: `GestoCore/Sources/GestoCore/GestureInputController.swift`; Testdatei: `GestoCore/Tests/GestoCoreTests/GestureInputControllerTests.swift`.
- **`GestureInputController.swift`:**
  1. Nach `public var onStatusChange: …` (vor `isEnabled`) einfügen:
     ```swift

         /// Last permission state read by `refresh()`. Starts `false`; `onPermissionChange` fires only
         /// on actual changes. Kept as last known value after `deactivate()`.
         public private(set) var isPermissionGranted = false {
             didSet {
                 if isPermissionGranted != oldValue { onPermissionChange?(isPermissionGranted) }
             }
         }

         /// Set before `activate()` so the first granted state is delivered.
         public var onPermissionChange: (@MainActor (Bool) -> Void)?
     ```
  2. `refresh()` vollständig ersetzen (Doc-Kommentar darüber bleibt):
     ```swift
         public func refresh() {
             guard isActive else { return }
             // One permission read per refresh; published even while paused.
             let granted = permission.isGranted
             isPermissionGranted = granted
             guard isEnabled else {
                 if source.isRunning { source.stop() }
                 status = .paused
                 return
             }
             guard granted else {
                 if source.isRunning { source.stop() }
                 status = .permissionMissing
                 return
             }
             if source.isRunning {
                 status = .running
                 return
             }
             do {
                 try source.start()
                 status = .running
             } catch {
                 status = .unavailable
             }
         }
     ```
- **Tests:** nach `EnabledLog` einfügen:
  ```swift
  /// Collects permission callbacks.
  @MainActor
  private final class PermissionRecorder {
      var values: [Bool] = []
  }
  ```
  Vor der schließenden `}` der Suite:
  ```swift
      // MARK: - Permission state (issue #51)

      @Test func permissionStateStartsFalse() {
          let (controller, _, _) = makeController(granted: true)
          #expect(controller.isPermissionGranted == false)
      }

      @Test func permissionStateFollowsRefresh() {
          let (controller, _, permission) = makeController(granted: true)
          controller.activate()
          #expect(controller.isPermissionGranted)
          permission.simulateChange(granted: false)
          #expect(!controller.isPermissionGranted)
      }

      @Test func permissionCallbackFiresOnlyOnChange() {
          let (controller, _, permission) = makeController(granted: false, requested: true)
          let recorder = PermissionRecorder()
          controller.onPermissionChange = { recorder.values.append($0) }
          controller.activate()
          controller.refresh()
          permission.simulateChange(granted: true)
          permission.simulateChange(granted: true)
          permission.simulateChange(granted: false)
          #expect(recorder.values == [true, false])
      }

      @Test func permissionStateUpdatesWhilePaused() {
          let (controller, _, permission) = makeController(granted: false, requested: true)
          controller.isEnabled = false
          controller.activate()
          permission.simulateChange(granted: true)
          #expect(controller.isPermissionGranted)
          #expect(controller.status == .paused)
      }
  ```
  Der bestehende Test, der die Reihenfolge `isGranted` vor `requestGrant` prüft, muss unverändert grün bleiben (genau ein `isGranted` pro `refresh()`).
- **Verifikation:** Kern, Mac-Test.
- **Commit:** `Publish permission state from gesture input controller (#51)`
- **Akzeptanzkriterien:**
  - [x] 4 neue Tests grün, alle bestehenden grün

---

### Task 10: Tab „Berechtigungen“ (#51)

- **Zweck & Ziel:** Status der Bedienungshilfen mit Weg zur Freigabe, live aktualisiert.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/PermissionsSettingsPane.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/PermissionsSettingsPaneTests.swift`
  - Ändern: `GestoMac/Sources/GestoMac/GestureStatusModel.swift`, `GestoMac/Sources/GestoMac/SettingsView.swift`, `GestoMac/project.yml`
- **`GestureStatusModel.swift`:** Doc → `/// Main-actor UI mirror of \`GestureInputController.status\` and \`isPermissionGranted\`. Changes only on transitions.`; nach `var status …` einfügen:
  ```swift
      /// Mirror of `GestureInputController.isPermissionGranted`; independent of pause.
      var isPermissionGranted = false
  ```
- **Vollständiger Inhalt `PermissionsSettingsPane.swift`:**

```swift
import SwiftUI

/// "Berechtigungen" tab: Accessibility status and the way to grant it (issue #51).
/// Updates through `GestureStatusModel`; no polling.
struct PermissionsSettingsPane: View {
    let status: GestureStatusModel
    let openAccessibilitySettings: @MainActor () -> Void

    static let explanation = "Gesto braucht Zugriff auf die Bedienungshilfen, um Gesten in allen Apps zu erkennen und Tastenkürzel zu senden."
    static let settingsPath = "Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen"

    static func statusText(isGranted: Bool) -> String {
        isGranted ? "Zugriff auf die Bedienungshilfen ist erteilt." : "Zugriff auf die Bedienungshilfen fehlt."
    }

    static func symbolName(isGranted: Bool) -> String {
        isGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Image(systemName: Self.symbolName(isGranted: status.isPermissionGranted))
                        .foregroundStyle(status.isPermissionGranted ? .green : .orange)
                        .accessibilityHidden(true)
                    Text(Self.statusText(isGranted: status.isPermissionGranted))
                }
                Text(Self.explanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(Self.settingsPath)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Bedienungshilfen öffnen …") { openAccessibilitySettings() }
            }
        }
        .formStyle(.grouped)
    }
}
```

- **`SettingsView.swift`:** in `pane(for:)` den Fall `.permissions` ersetzen durch:
  ```swift
          case .permissions:
              PermissionsSettingsPane(
                  status: dependencies.status,
                  openAccessibilitySettings: dependencies.openAccessibilitySettings
              )
  ```
- **`project.yml`:** nach `GeneralSettingsPane.swift` einfügen: `      - path: Sources/GestoMac/PermissionsSettingsPane.swift`
- **Vollständiger Inhalt `PermissionsSettingsPaneTests.swift`:**

```swift
import AppKit
import Testing

/// Counts button actions.
@MainActor
private final class ActionCounter {
    var count = 0
}

@MainActor
@Suite("Permissions pane")
struct PermissionsSettingsPaneTests {
    @Test("status texts")
    func statusTexts() {
        #expect(PermissionsSettingsPane.statusText(isGranted: true) == "Zugriff auf die Bedienungshilfen ist erteilt.")
        #expect(PermissionsSettingsPane.statusText(isGranted: false) == "Zugriff auf die Bedienungshilfen fehlt.")
    }

    @Test("symbols exist", arguments: [true, false])
    func symbolsExist(_ isGranted: Bool) {
        let name = PermissionsSettingsPane.symbolName(isGranted: isGranted)
        #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
    }

    @Test("settings path matches the menu hint")
    func settingsPathMatchesMenuHint() {
        #expect(PermissionsSettingsPane.settingsPath == "Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen")
    }

    @Test("button action forwards")
    func buttonActionForwards() {
        let counter = ActionCounter()
        let pane = PermissionsSettingsPane(status: GestureStatusModel()) { counter.count += 1 }
        pane.openAccessibilitySettings()
        #expect(counter.count == 1)
    }
}
```

- **Verifikation:** Kern, Mac-Test.
- **Commit:** `Add permissions settings pane (#51)`
- **Akzeptanzkriterien:**
  - [x] 4 Testfunktionen (5 Fälle) grün; `everyPaneLaysOut` weiter grün
  - [x] Keine Warnungen

---

### Task 11: Erststart-Onboarding und Verdrahtung (#51)

- **Zweck & Ziel:** Beim allerersten Start ohne Berechtigung öffnet sich das Fenster auf „Berechtigungen“; der Tab aktualisiert sich live.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/PermissionOnboarding.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/PermissionOnboardingTests.swift`
  - Ändern: `GestoMac/Sources/GestoMac/AppDelegate.swift`, `GestoMac/project.yml`
- **Vollständiger Inhalt `PermissionOnboarding.swift`:**

```swift
import Foundation

/// Decides whether the settings window opens on "Berechtigungen" at launch (issue #51):
/// only on the very first launch of this installation, and only if the permission is missing then.
@MainActor
struct PermissionOnboarding {
    static let firstLaunchCompletedKey = "firstLaunchCompleted"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Call once per launch, before the system permission prompt. Marks the first launch as
    /// completed in every case, so the window never opens automatically again.
    func shouldOpenPermissionsTab(isPermissionGranted: Bool) -> Bool {
        let isFirstLaunch = !defaults.bool(forKey: Self.firstLaunchCompletedKey)
        if isFirstLaunch {
            defaults.set(true, forKey: Self.firstLaunchCompletedKey)
        }
        return isFirstLaunch && !isPermissionGranted
    }
}
```

- **`AppDelegate.swift`:**
  1. Zeile `let controller = GestureInputController(source: source, permission: MacAccessibilityPermission())` ersetzen durch:
     ```swift
             let permission = MacAccessibilityPermission()
             let controller = GestureInputController(source: source, permission: permission)
     ```
  2. Nach dem `controller.onStatusChange`-Block (vor `controller.isEnabled = …`) einfügen:
     ```swift
             controller.onPermissionChange = { [weak self] granted in
                 self?.statusModel.isPermissionGranted = granted
             }
     ```
  3. Direkt vor `controller.activate()` (nach dem `appActivationObserver`-Block) einfügen:
     ```swift
             // First launch without permission: window first, so the system prompt shown by
             // `activate()` ends up in front of it and keeps the focus.
             if PermissionOnboarding().shouldOpenPermissionsTab(isPermissionGranted: permission.isGranted) {
                 presentSettingsWindow(tab: .permissions)
             }
     ```
- **`project.yml`:** nach `PermissionsSettingsPane.swift` einfügen: `      - path: Sources/GestoMac/PermissionOnboarding.swift`
- **Vollständiger Inhalt `PermissionOnboardingTests.swift`:**

```swift
import Foundation
import Testing

@MainActor
@Suite("Permission onboarding")
struct PermissionOnboardingTests {
    @Test("first launch without permission opens once")
    func firstLaunchWithoutPermissionOpensOnce() {
        withTestDefaults { defaults in
            #expect(PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: false))
            #expect(!PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: false))
        }
    }

    @Test("first launch with permission never opens later")
    func firstLaunchWithPermissionNeverOpensLater() {
        withTestDefaults { defaults in
            #expect(!PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: true))
            #expect(!PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: false))
        }
    }

    @Test("marks the first launch as completed", arguments: [true, false])
    func marksFirstLaunchCompleted(_ isGranted: Bool) {
        withTestDefaults { defaults in
            _ = PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: isGranted)
            #expect(defaults.bool(forKey: "firstLaunchCompleted"))
        }
    }

    @Test("independent of the system prompt flag")
    func independentOfPromptFlag() {
        withTestDefaults { defaults in
            defaults.set(true, forKey: "accessibilityPromptShown")
            #expect(PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: false))
        }
    }
}
```

- **Verifikation:** Kern, Mac-Test, Release-Build.
- **Commit:** `Open permissions tab on first launch (#51)`
- **Akzeptanzkriterien:**
  - [x] 4 Testfunktionen (5 Fälle) grün
  - [x] Debug- und Release-Build ohne Warnungen

---

### Task 12: Abschlussprüfung und manueller Test auf echtem Mac

- **Automatisch:** Kern-Befehl; Mac-Test zusätzlich einmal mit `-enableAddressSanitizer YES`; Release-Build.
- **Manuell (Nutzer, signierter Build über Xcode; für den Anmeldestart die Kopie in `/Applications`):**
  - **M1 Pause entfernt den Tap:** „Gesten erkennen“ im Fenster aus → Rechtsklick öffnet sofort das Kontextmenü, Rechts-Ziehen verhält sich wie ohne Gesto. Wieder an → Gesten funktionieren.
  - **M2 Menü:** Der Haken „Gesten erkennen“ im Menü spiegelt das Fenster; Umschalten im Menü aktualisiert das offene Fenster.
  - **M3 Symbol:** pausiert `pause.circle`, aktiv `hand.draw`, Berechtigung entzogen `hand.raised.slash`. VoiceOver liest „Gesto, Gesten pausiert“.
  - **M4 Neustart:** pausieren, beenden, starten → weiter pausiert, kein Tap, kein Prompt. Fortsetzen, beenden, starten → aktiv.
  - **M5 Anmeldestart an:** einschalten, ab- und anmelden → Gesto startet; Systemeinstellungen → Allgemein → Anmeldeobjekte listet Gesto.
  - **M6 Extern ausgeschaltet:** In den Anmeldeobjekten deaktivieren, zurück zu Gesto → Schalter zeigt den neuen Zustand. Bei „Genehmigung nötig“ erscheinen Hinweis und Button.
  - **M7 Unsignierter Build:** Umschalten funktioniert oder zeigt die rote Fehlermeldung; kein Absturz, Schalter zeigt den echten Zustand.
  - **M8 Berechtigungen live:** Tab offen, Berechtigung erteilen → wechselt binnen ~1 s auf „erteilt“; entziehen → zurück. Auch im pausierten Zustand.
  - **M9 Erststart:** `defaults delete com.paulp143.gesto` und `tccutil reset Accessibility com.paulp143.gesto`, starten → Fenster auf „Berechtigungen“ **und** der Systemprompt davor mit Fokus.
  - **M10 Nie wieder:** beenden, ohne Berechtigung neu starten → kein Fenster; der Menühinweis bleibt.
  - **M11 Button:** „Bedienungshilfen öffnen …“ öffnet die Seite in den Systemeinstellungen.
  - **M12 Leerlauf:** Fenster zu, Maus ruhig: `top -l 7 -s 5 -pid $(pgrep -x Gesto) -stats pid,cpu,idlew,mem` → CPU 0.0, Idle Wakeups ≈ 0, pausiert und aktiv.
- **Akzeptanzkriterien:**
  - [x] Automatische Prüfungen grün
  - [ ] M1–M12 vom Nutzer bestätigt

## 6. PR-Hinweise

- Ziel-Branch `feat/4-macos-layer`, Titel `Add settings model, general and permissions panes (#49, #50, #51)`.
- Text: Entscheidungen D1–D6, Hinweis auf einmaliges Onboarding bei bestehenden Installationen, nutzersichtbare Änderungen (Menü-Schalter, Pause-Symbol, zwei Tabs, Erststart-Fenster).
- `Closes` wirkt nicht bei Merges außerhalb von `main`: Issues #49–#51 nach dem Merge von Hand schließen.
- Rollback: PR revertieren. Gespeichert werden `settings` (Data) und `firstLaunchCompleted` in den App-Defaults; beide sind harmlos und können bleiben. Ein registrierter Anmeldestart bleibt bis zum Ausschalten in den Systemeinstellungen bestehen.

## 7. Nachträge aus `/ship`

- **Controller:** Ein Berechtigungs-Rückruf, der `deactivate()` aufrief, ließ den äußeren `refresh()` den Hook nach der Deaktivierung noch starten. Behoben mit `guard isActive` nach dem Veröffentlichen der Berechtigung; neue Tests für Verschachtelung (Pause im Berechtigungs-Rückruf, Fortsetzen im Status-Rückruf, Deaktivieren im Rückruf), Rückruf-Reihenfolge (erst Berechtigung, dann Status) und `isEnabled` nach `deactivate()`.
- **GestoSettings:** Zahlen, Text, Array und Objekt statt Bool ergeben den Standardwert (Absicherung gegen Darwin/Linux-Unterschiede); Binärdaten ergeben den Standardwert. Ein UTF-8-BOM wird von `JSONDecoder` toleriert und bewusst nicht festgeschrieben.
- **Anmeldestart:** Fehlermeldung verschwindet, wenn `refresh()` einen anderen Systemzustand sieht. Das Log enthält nur Domain und Code des Fehlers (der lokalisierte Text kann den App-Pfad enthalten). Neue Tests: `unregister()` schlägt fehl, Setter liest den Systemzustand frisch, Abbestätigung bei `requiresApproval`, harmloser Fehler mit erreichtem Zielzustand.
- **Beschriftung:** Der Schalter heißt „Gesten erkennen“ (Menü und Fenster), damit er nicht dieselbe Beschriftung wie die Statuszeile „Gesten aktiv“ trägt.
- **Dock-Symbol:** Während das Einstellungsfenster offen ist, wird Gesto zur normalen App (`SettingsWindowController.onWindowPresenceChange`, `AppDelegate.setRegularAppPresence`), danach wieder zur Menüleisten-App. Das weicht vom Kriterium aus #54 („ohne Dock-Symbol“) ab und wurde vom Nutzer so gewünscht.
- **Bekannte Grenze:** Wer erstmals pausiert startet und später ohne Berechtigung fortsetzt, bekommt keine Systemabfrage (nur Hinweis im Menü und Tab).
