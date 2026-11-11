# Plan: Issue #6 – Berechtigungsprüfung (Accessibility)

Issue: https://github.com/paulp143/Gesto/issues/6 (`gh issue view 6`), Teil von #4.

## 0. Kontext & Baseline

- `main` steht auf `2156b2c` (Merge von #5). Vorhanden sind `GestureInputSource` (Protokoll, `start() throws(GestureInputError)`, `stop()`, `isRunning`), `MacGestureEventTap` und `AppDelegate`, der den Tap direkt startet.
- **GestoCore:** swift-tools 6.0, macOS 14, Swift 6. CI testet zusätzlich auf **Linux** (`swift:6.0`). `PlatformPurityTests` verbietet AppKit, SwiftUI, CoreGraphics, ApplicationServices usw. in `Sources/GestoCore`.
- **GestoMac:** XcodeGen. `project.yml` bleibt unverändert, der ganze Ordner `Sources/GestoMac` ist eingebunden. Die CI baut aus dem **eingecheckten** `project.pbxproj`, deshalb muss das regenerierte pbxproj mit committet werden. Es gibt kein Test-Target.
- **Tests:** Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`).
- **Baseline:** `cd GestoCore && swift test` ist grün (91 Tests). Der App-Build ist grün.
- **Arbeitsverzeichnis:** Alle Befehle starten im Repo-Root `/Users/paul/projects/Gesto`.

### Branch
```bash
git checkout main && git pull --ff-only && git checkout -b feat/6-accessibility-permission
```

### Git-Regeln (aus CLAUDE.md)
- Commit-Autor ist die noreply-Adresse. Vor dem ersten Commit prüfen: `git config user.email` muss `283554802+paulp143@users.noreply.github.com` liefern.
- Ein Commit pro Task, Imperativ, Englisch, Suffix `(#6)`.
- Trailer `Co-Authored-By: …` gemäß der aktuellen Attribution-Vorgabe der Sitzung.

## 1. Architektur-Entscheidungen (verbindlich)

1. **Logik in GestoCore:** Ein neues Protokoll `GestureInputPermission` dient als Plattform-Naht. Dazu kommen der Status-Enum `GestureInputStatus` und der Koordinator `GestureInputController`. Der Controller entscheidet über Start und Stopp der Quelle und hält den Status. Er wird mit Fakes per `swift test` getestet.
   - **Invariante:** `source.start()` wird nie aufgerufen, solange `permission.isGranted == false` ist. Das erfüllt Akzeptanzkriterium 1.
2. **macOS-Adapter:** `MacAccessibilityPermission` nutzt `AXIsProcessTrusted()`, zeigt den System-Prompt höchstens einmal, öffnet die Einstellungen per URL und beobachtet Änderungen.
3. **Erkennung der Freigabe ohne Polling:**
   - **Primär:** die Distributed Notification `com.apple.accessibility.api` mit `suspensionBehavior: .deliverImmediately`.
     - Ohne `.deliverImmediately` hält AppKit die Zustellung zurück, solange die App inaktiv ist. Eine LSUIElement-App ist fast nie aktiv.
     - Pro Notification gibt es eine sofortige Prüfung und **genau eine** einmalige Nachprüfung nach 1 s, weil `AXIsProcessTrusted()` nachhinken kann. Eine noch offene Nachprüfung wird abgebrochen. Es gibt keinen wiederholenden Timer.
   - **Fallback:** `NSMenu.didBeginTrackingNotification`. Beim Öffnen des Gesto-Menüs wird `refresh()` aufgerufen. Das kostet nichts, bis der Nutzer handelt.
   - **Abgelehnt:**
     - Timer- oder Polling-Schleife (verstößt gegen CLAUDE.md).
     - `NSWorkspace.didActivateApplication` (feuert bei jedem App-Wechsel).
     - `didBecomeActive` (LSUIElement wird nie aktiv).
     - Block-API von `DistributedNotificationCenter` (kein `suspensionBehavior`).
4. **System-Prompt:**
   - `AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true])` erscheint **einmal pro Installation**, beim ersten Start ohne Berechtigung. Gemerkt wird das über den UserDefaults-Schlüssel `accessibilityPromptShown`.
   - Der Prompt trägt Gesto in die Liste ein, sodass der Nutzer nur noch den Schalter setzen muss.
   - Spätere Starts zeigen nur den Hinweis im Menü.
   - Das Literal statt `kAXTrustedCheckOptionPrompt` ist nötig, weil der C-Global ohne `const` deklariert ist (`AXUIElement.h:66`). Swift 6 lehnt den Zugriff darauf als „not concurrency-safe“ ab.
5. **Entzug während des Betriebs:**
   - Dieselbe Notification löst `refresh()` aus. Ohne Berechtigung folgen `source.stop()` und der Status `.permissionMissing`.
   - Bei erneuter Freigabe startet der Tap wieder automatisch.
   - Das explizite `stop()` ist wichtig, weil `recoverFromDisabledTap` einen Tap ohne Berechtigung sonst immer wieder aktivieren würde.
6. **UI-Bindung:** `GestureStatusModel` (`@Observable`, `@MainActor`) liegt in GestoMac. Er spiegelt den Status nur bei echten Übergängen. Der Controller in Core bleibt UI-frei, damit eine spätere Windows-Oberfläche anders binden kann.
7. **Concurrency:**
   - Kein `@unchecked Sendable`, kein `nonisolated(unsafe)`.
   - Der Selector der Distributed Notification ist `@objc nonisolated` und springt mit `Task { @MainActor … }` auf den Main Actor. Der Zustellthread ist nicht garantiert, deshalb kein `assumeIsolated`.
   - Der Menü-Observer nutzt `queue: .main` zusammen mit `MainActor.assumeIsolated`.
8. **Datenschutz:** Lokal wird nur ein UserDefaults-Bool gespeichert. Logs enthalten nur den Statusnamen. Kein Netzwerk, keine neuen Abhängigkeiten.
9. **Unverändert bleiben:** `MacGestureEventTap.swift`, `CGEventBridge.swift`, `project.yml`, `Info.plist`.

### Dateien (Endzustand)
```
GestoCore/Sources/GestoCore/
  GestureInputStatus.swift                 (Task 1, neu)
  GestureInputPermission.swift             (Task 1, neu)
  GestureInputController.swift             (Task 2, neu)
GestoCore/Tests/GestoCoreTests/
  GestureInputControllerTests.swift        (Task 1 angelegt, Task 2 erweitert)
GestoMac/Sources/GestoMac/
  MacAccessibilityPermission.swift         (Task 3, neu)
  GestureStatusModel.swift                 (Task 4, neu)
  AppDelegate.swift                        (Task 4, ersetzt)
  StatusMenu.swift                         (Task 5, neu)
  GestoApp.swift                           (Task 5, ersetzt)
GestoMac/Gesto.xcodeproj/project.pbxproj   (Task 3/4/5, regeneriert)
README.md                                  (Task 6)
```

### Verifikationsbefehle
- **Core:** `cd GestoCore && swift build 2>&1 | grep -E "warning:|error:"; swift test 2>&1 | grep -E "error:|failed|Test run"`
- **App** (Log ins Scratchpad, nicht nach `/tmp`):
```bash
cd GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build > "$SCRATCHPAD/gesto-build.log" 2>&1; echo "exit $?"; grep -E "warning:|error:" "$SCRATCHPAD/gesto-build.log" | grep -v appintents | sort -u
```
  `$SCRATCHPAD` ist das Scratchpad-Verzeichnis der Sitzung. Erwartet werden `exit 0` und keine Ausgabe von grep.

---

## 2. Tasks

### Task 1: `GestureInputStatus` und `GestureInputPermission` [x]

- **Zweck & Ziel:** Status-Enum und Plattform-Naht für die Berechtigung bereitstellen.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/GestureInputStatus.swift`
  - Erstellen: `GestoCore/Sources/GestoCore/GestureInputPermission.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/GestureInputControllerTests.swift` (anlegen)
- **Imports:** Die Quelldateien haben keine Imports. Die Testdatei importiert `import Testing` und `@testable import GestoCore`.
- **Code `GestureInputStatus.swift`:**
```swift
/// State of the system-wide gesture input as shown to the user.
public enum GestureInputStatus: Sendable, Equatable, CaseIterable {
    /// Not activated yet, or deactivated (app terminating).
    case inactive
    /// The platform permission is missing. No hook is installed.
    case permissionMissing
    /// The hook is installed and gestures are recognized.
    case running
    /// The permission is granted but the hook could not be installed. Retried on the next refresh.
    case unavailable
}
```
- **Code `GestureInputPermission.swift`:**
```swift
/// Platform seam: the permission a `GestureInputSource` needs (macOS: Accessibility).
///
/// A platform without such a permission returns `isGranted == true` and implements the rest
/// as no-ops.
@MainActor
public protocol GestureInputPermission: AnyObject {
    /// Current permission state. Queried only on events, never in a loop.
    var isGranted: Bool { get }
    /// `true` once `requestGrant()` was called on this installation (persisted by the platform layer).
    var hasRequestedGrant: Bool { get }
    /// Shows the platform's own permission prompt, if any, and records that it was shown.
    func requestGrant()
    /// Opens the system settings page where the user grants the permission.
    func openSettings()
    /// Calls `onChange` on the main actor whenever the permission may have changed. Replaces a
    /// previous observer. `onChange` may fire without an actual change.
    func startObserving(_ onChange: @escaping @MainActor () -> Void)
    /// Stops observation and cancels pending callbacks. Idempotent.
    func stopObserving()
}
```
- **Testdatei** (Anfangsstand, die Fakes werden in Task 2 benutzt):
```swift
import Testing
@testable import GestoCore

/// Input source that records calls instead of installing a hook.
@MainActor
private final class FakeInputSource: GestureInputSource {
    private(set) var isRunning = false
    private(set) var startCount = 0
    private(set) var stopCount = 0
    var failsToStart = false

    func start() throws(GestureInputError) {
        startCount += 1
        if failsToStart { throw .eventHookUnavailable }
        isRunning = true
    }

    func stop() {
        stopCount += 1
        isRunning = false
    }
}

/// Permission whose state the test controls. `calls` records the order of interactions.
@MainActor
private final class FakePermission: GestureInputPermission {
    private var granted: Bool
    var hasRequestedGrant: Bool
    private(set) var calls: [String] = []
    private(set) var requestGrantCount = 0
    private(set) var openSettingsCount = 0
    private(set) var startObservingCount = 0
    private var onChange: (@MainActor () -> Void)?

    init(granted: Bool, requested: Bool = false) {
        self.granted = granted
        self.hasRequestedGrant = requested
    }

    var isGranted: Bool {
        calls.append("isGranted")
        return granted
    }

    var isObserving: Bool { onChange != nil }

    func requestGrant() {
        requestGrantCount += 1
        hasRequestedGrant = true
        calls.append("requestGrant")
    }

    func openSettings() {
        openSettingsCount += 1
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) {
        startObservingCount += 1
        calls.append("startObserving")
        self.onChange = onChange
    }

    func stopObserving() {
        onChange = nil
    }

    /// Simulates the platform change event (e.g. the Accessibility notification).
    func simulateChange(granted: Bool) {
        self.granted = granted
        onChange?()
    }
}

@Suite("GestureInputController")
@MainActor
struct GestureInputControllerTests {
    @Test func statusCases() {
        #expect(GestureInputStatus.allCases == [.inactive, .permissionMissing, .running, .unavailable])
    }
}
```
  Ungenutzte `private`-Klassen erzeugen in Swift keine Warnung. Falls doch eine auftritt, die Fakes erst in Task 2 einfügen und das im Commit-Text vermerken.
- **Verifikation:** Core-Befehl. Erwartet werden 92 Tests grün und keine Warnungen.
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] `statusCases` grün
  - [ ] `PlatformPurityTests` grün
- **Commit:** `Add gesture input permission protocol and status (#6)`

---

### Task 2: `GestureInputController` [x]

- **Zweck & Ziel:** Der Koordinator startet und stoppt die Quelle abhängig von der Berechtigung und meldet den Status.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/GestureInputController.swift`
  - Ändern: `GestoCore/Tests/GestoCoreTests/GestureInputControllerTests.swift`
- **Imports:** keine in der Quelldatei.
- **RED zuerst:** Die Tests unten ergänzen. `swift test` scheitert dann mit „cannot find 'GestureInputController'“.
- **Code `GestureInputController.swift`:**
```swift
/// Starts and stops a `GestureInputSource` according to its permission and publishes the status.
///
/// Invariant: `source.start()` is never called while `permission.isGranted` is `false`.
/// All methods are cheap and event-driven; the controller owns no timer.
@MainActor
public final class GestureInputController {
    /// Current status. `onStatusChange` fires only when the value actually changes.
    public private(set) var status: GestureInputStatus = .inactive {
        didSet {
            if status != oldValue { onStatusChange?(status) }
        }
    }

    /// Set before `activate()` so the first status is delivered.
    public var onStatusChange: (@MainActor (GestureInputStatus) -> Void)?

    private let source: any GestureInputSource
    private let permission: any GestureInputPermission
    private var isActive = false

    public init(source: any GestureInputSource, permission: any GestureInputPermission) {
        self.source = source
        self.permission = permission
    }

    /// Starts observing the permission, applies the current state and, on the first launch
    /// without permission only, shows the platform prompt. Idempotent.
    public func activate() {
        guard !isActive else { return }
        isActive = true
        // Observe before the first check so a change between check and registration is not lost.
        permission.startObserving { [weak self] in
            self?.refresh()
        }
        refresh()
        if status == .permissionMissing, !permission.hasRequestedGrant {
            permission.requestGrant()
        }
    }

    /// Re-reads the permission and reconciles the source. Called on permission-change events
    /// and when the user opens the menu. No-op while inactive.
    public func refresh() {
        guard isActive else { return }
        guard permission.isGranted else {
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

    /// Stops observation and the source; status becomes `.inactive`. Idempotent.
    public func deactivate() {
        guard isActive else { return }
        isActive = false
        permission.stopObserving()
        if source.isRunning { source.stop() }
        status = .inactive
    }

    /// Opens the platform settings page for the permission.
    public func openPermissionSettings() {
        permission.openSettings()
    }
}
```
- **Ergänzungen in der Testdatei:**
  - Direkt nach `FakePermission` und vor `@Suite` diese Helfer einfügen:
```swift
/// Collects status callbacks. A reference type avoids capturing a mutable local in a
/// main-actor closure.
@MainActor
private final class StatusRecorder {
    var statuses: [GestureInputStatus] = []
}

@MainActor
private func makeController(
    granted: Bool, requested: Bool = false
) -> (controller: GestureInputController, source: FakeInputSource, permission: FakePermission) {
    let source = FakeInputSource()
    let permission = FakePermission(granted: granted, requested: requested)
    return (GestureInputController(source: source, permission: permission), source, permission)
}
```
  - In `struct GestureInputControllerTests` nach `statusCases` diese Tests einfügen:
```swift
    @Test func activateWithoutPermissionCreatesNoHook() {
        let (controller, source, _) = makeController(granted: false)
        controller.activate()
        #expect(source.startCount == 0)
        #expect(!source.isRunning)
        #expect(controller.status == .permissionMissing)
    }

    @Test func activateWithPermissionStartsHook() {
        let (controller, source, _) = makeController(granted: true)
        controller.activate()
        #expect(source.startCount == 1)
        #expect(source.isRunning)
        #expect(controller.status == .running)
    }

    @Test func firstUntrustedActivationRequestsGrantOnce() {
        let (controller, _, permission) = makeController(granted: false)
        controller.activate()
        controller.refresh()
        #expect(permission.requestGrantCount == 1)
        #expect(permission.hasRequestedGrant)
    }

    @Test func laterUntrustedActivationDoesNotPrompt() {
        let (controller, _, permission) = makeController(granted: false, requested: true)
        controller.activate()
        #expect(permission.requestGrantCount == 0)
        #expect(controller.status == .permissionMissing)
    }

    @Test func trustedActivationNeverPrompts() {
        let (controller, _, permission) = makeController(granted: true)
        controller.activate()
        #expect(permission.requestGrantCount == 0)
    }

    @Test func grantAfterLaunchStartsHookWithoutRestart() {
        let (controller, source, permission) = makeController(granted: false)
        controller.activate()
        permission.simulateChange(granted: true)
        #expect(source.startCount == 1)
        #expect(source.isRunning)
        #expect(controller.status == .running)
    }

    @Test func changeEventWithoutActualChangeIsHarmless() {
        let (controller, source, permission) = makeController(granted: false)
        controller.activate()
        permission.simulateChange(granted: false)
        permission.simulateChange(granted: false)
        #expect(source.startCount == 0)
        #expect(source.stopCount == 0)
        #expect(controller.status == .permissionMissing)
    }

    @Test func revokeWhileRunningStopsHook() {
        let (controller, source, permission) = makeController(granted: true)
        controller.activate()
        permission.simulateChange(granted: false)
        #expect(source.stopCount == 1)
        #expect(!source.isRunning)
        #expect(controller.status == .permissionMissing)
    }

    @Test func regrantAfterRevokeRestartsHook() {
        let (controller, source, permission) = makeController(granted: true)
        controller.activate()
        permission.simulateChange(granted: false)
        permission.simulateChange(granted: true)
        #expect(source.startCount == 2)
        #expect(source.isRunning)
        #expect(controller.status == .running)
    }

    @Test func hookFailureReportsUnavailableAndRetries() {
        let (controller, source, _) = makeController(granted: true)
        source.failsToStart = true
        controller.activate()
        #expect(controller.status == .unavailable)
        #expect(!source.isRunning)
        source.failsToStart = false
        controller.refresh()
        #expect(controller.status == .running)
        #expect(source.startCount == 2)
    }

    @Test func refreshWhileRunningDoesNotRestart() {
        let (controller, source, _) = makeController(granted: true)
        controller.activate()
        controller.refresh()
        controller.refresh()
        #expect(source.startCount == 1)
    }

    @Test func statusCallbackFiresOnlyOnChange() {
        let (controller, _, permission) = makeController(granted: false, requested: true)
        let recorder = StatusRecorder()
        controller.onStatusChange = { recorder.statuses.append($0) }
        controller.activate()
        controller.refresh()
        controller.refresh()
        permission.simulateChange(granted: true)
        #expect(recorder.statuses == [.permissionMissing, .running])
    }

    @Test func refreshBeforeActivateDoesNothing() {
        let (controller, source, _) = makeController(granted: true)
        controller.refresh()
        #expect(source.startCount == 0)
        #expect(controller.status == .inactive)
    }

    @Test func activateObservesBeforeFirstCheckAndIsIdempotent() {
        let (controller, source, permission) = makeController(granted: true)
        controller.activate()
        controller.activate()
        #expect(permission.calls.first == "startObserving")
        #expect(permission.startObservingCount == 1)
        #expect(source.startCount == 1)
    }

    @Test func deactivateStopsHookAndObservation() {
        let (controller, source, permission) = makeController(granted: true)
        controller.activate()
        controller.deactivate()
        #expect(source.stopCount == 1)
        #expect(!source.isRunning)
        #expect(!permission.isObserving)
        #expect(controller.status == .inactive)
        permission.simulateChange(granted: true)
        #expect(source.startCount == 1)
    }

    @Test func openPermissionSettingsForwards() {
        let (controller, _, permission) = makeController(granted: false)
        controller.openPermissionSettings()
        #expect(permission.openSettingsCount == 1)
    }
```
- **Randfälle:**
  - `refresh()` vor `activate()` macht nichts.
  - Ein doppeltes `activate()` oder `deactivate()` macht nichts.
  - Wirft `start()`, wird der Status `.unavailable`, und der nächste `refresh()` versucht es erneut. Es gibt keine Schleife.
- **Swift-6-Hinweis:** Falls der Compiler den Abschluss `controller.onStatusChange = { recorder.statuses.append($0) }` ablehnt, die Annotation `{ @MainActor status in recorder.statuses.append(status) }` verwenden. Keine anderen Umgehungen.
- **Verifikation:** Core-Befehl. Erwartet werden 108 Tests grün (92 + 16) und keine Warnungen.
- **Akzeptanzkriterien:**
  - [ ] Logik exakt wie oben
  - [ ] 16 neue Tests grün
  - [ ] Linux-tauglich (nur Standardbibliothek)
- **Commit:** `Add gesture input controller with permission handling (#6)`

---

### Task 3: macOS-Adapter `MacAccessibilityPermission` [x]

- **Zweck & Ziel:** Die Accessibility-Berechtigung auf macOS prüfen, einmal anfragen, die Einstellungen öffnen und Änderungen ereignisgesteuert melden.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/MacAccessibilityPermission.swift`
  - Regenerieren: `GestoMac/Gesto.xcodeproj/project.pbxproj`
- **Code:**
```swift
import AppKit
import ApplicationServices
import GestoCore
import os

/// macOS Accessibility permission: `AXIsProcessTrusted`, a one-time system prompt, the
/// settings deep link and event-driven change detection (no polling).
@MainActor
final class MacAccessibilityPermission: NSObject, GestureInputPermission {
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "permission")
    /// Undocumented distributed notification posted when the Accessibility trust list changes.
    private static let trustListChanged = Notification.Name("com.apple.accessibility.api")
    /// Value of `kAXTrustedCheckOptionPrompt`. The C global is declared without `const`
    /// (AXUIElement.h), so Swift 6 imports it as a mutable global and rejects the access.
    private static let promptOptionKey = "AXTrustedCheckOptionPrompt"
    private static let promptShownDefaultsKey = "accessibilityPromptShown"
    private static let settingsURLString = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    /// `AXIsProcessTrusted()` can lag behind the notification; one delayed re-check covers that.
    private static let recheckDelay: Duration = .seconds(1)

    private var onChange: (@MainActor () -> Void)?
    private var pendingRecheck: Task<Void, Never>?

    var isGranted: Bool { AXIsProcessTrusted() }

    var hasRequestedGrant: Bool {
        UserDefaults.standard.bool(forKey: Self.promptShownDefaultsKey)
    }

    func requestGrant() {
        UserDefaults.standard.set(true, forKey: Self.promptShownDefaultsKey)
        let options = [Self.promptOptionKey: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func openSettings() {
        guard let url = URL(string: Self.settingsURLString), NSWorkspace.shared.open(url) else {
            Self.logger.error("Could not open the Accessibility settings pane")
            return
        }
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) {
        stopObserving()
        self.onChange = onChange
        // `.deliverImmediately`: AppKit suspends distributed notifications while the app is
        // inactive, and an LSUIElement app is practically never active.
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(trustListDidChange(_:)),
            name: Self.trustListChanged,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    func stopObserving() {
        DistributedNotificationCenter.default().removeObserver(self, name: Self.trustListChanged, object: nil)
        pendingRecheck?.cancel()
        pendingRecheck = nil
        onChange = nil
    }

    /// The delivery thread is not guaranteed by the API, so hop to the main actor instead of
    /// assuming isolation. Rare event; the hop costs nothing measurable.
    @objc private nonisolated func trustListDidChange(_ notification: Notification) {
        Task { @MainActor [weak self] in
            self?.handleTrustListChange()
        }
    }

    private func handleTrustListChange() {
        onChange?()
        pendingRecheck?.cancel()
        pendingRecheck = Task { [weak self] in
            do {
                try await Task.sleep(for: Self.recheckDelay)
            } catch {
                return
            }
            self?.onChange?()
        }
    }
}
```
- **Kompilier-Hinweise:**
  - Lehnt der Compiler `@objc private nonisolated` in dieser Reihenfolge ab, die Reihenfolge `@objc nonisolated private func` verwenden.
  - Meldet Swift 6 bei `Task { [weak self] in … }` in `handleTrustListChange`, dass `self` nicht Sendable sei, wird `Task { @MainActor [weak self] in … }` geschrieben.
  - Keine weiteren Umgehungen. Bei anderen Fehlern stoppen und nachfragen.
- **Tests:** Es gibt kein Test-Target, die Logik ist in Task 2 getestet. Hier wird nur gebaut.
- **Verifikation:** App-Befehl. Erwartet werden `exit 0` und keine Warnungen. Zusätzlich muss `grep -rn "unchecked\|nonisolated(unsafe)" GestoMac/Sources` leer sein.
- **Commit:** `Add macOS Accessibility permission adapter (#6)` (inklusive `project.pbxproj`)

---

### Task 4: `GestureStatusModel` und Verdrahtung im `AppDelegate` [x]

- **Zweck & Ziel:** Der Tap wird nur über den Controller gestartet. Der Status landet im Model, und das Öffnen des Menüs löst eine Prüfung aus.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/GestureStatusModel.swift`
  - Ersetzen: `GestoMac/Sources/GestoMac/AppDelegate.swift` (vollständiger neuer Inhalt unten)
  - Regenerieren: `project.pbxproj`
- **Code `GestureStatusModel.swift`:**
```swift
import GestoCore
import Observation

/// Main-actor UI mirror of `GestureInputController.status`. Changes only on status transitions.
@MainActor
@Observable
final class GestureStatusModel {
    var status: GestureInputStatus = .inactive
}
```
- **Code `AppDelegate.swift`:**
```swift
import AppKit
import GestoCore
import os

/// Owns the system-wide gesture input for the app's lifetime.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "gesture")

    /// Observed by the menu. Created with the delegate so it exists before the scene renders.
    let statusModel = GestureStatusModel()
    private var inputController: GestureInputController?
    private var menuTrackingObserver: (any NSObjectProtocol)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let source = MacGestureEventTap { gesture in
            // Executing the action is issue #7. Only symbols and action names are logged,
            // never coordinates.
            let action = ActionMap.globalDefaults.action(for: gesture)
            Self.logger.info("Gesture \(gesture.description, privacy: .private) -> \(action?.rawValue ?? "none", privacy: .private)")
        }
        let controller = GestureInputController(source: source, permission: MacAccessibilityPermission())
        controller.onStatusChange = { [weak self] status in
            self?.statusModel.status = status
            Self.logger.info("Gesture input status: \(String(describing: status), privacy: .public)")
        }
        inputController = controller
        // Fallback for a missed or lagging permission notification: re-check when the user opens
        // the menu. Costs nothing until the user acts. Gesto has no other menus (LSUIElement).
        menuTrackingObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.inputController?.refresh()
            }
        }
        controller.activate()
    }

    /// Opens the Accessibility pane in System Settings.
    func openAccessibilitySettings() {
        inputController?.openPermissionSettings()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let menuTrackingObserver {
            NotificationCenter.default.removeObserver(menuTrackingObserver)
        }
        inputController?.deactivate()
    }
}
```
  Wegfallen das Property `gestureSource`, sein Kommentar „Kept even if start fails…“ und das Fehler-Log „…relaunch“. Der Controller besitzt jetzt die Quelle und versucht es selbst erneut. Das wird im Commit-Text begründet.
- **Kompilier-Hinweis:** Lehnt Swift 6 das Einfangen von `self` im `@Sendable`-Block von `addObserver` ab, sind `@MainActor`-Klassen trotzdem Sendable. Bei einem Fehler genau melden und stoppen, nicht umgehen.
- **Verifikation:** App-Befehl. Erwartet werden `exit 0` und keine Warnungen.
- **Commit:** `Start gesture input only with Accessibility permission (#6)`

  Commit-Text:
  ```
  The input controller now owns the event tap and retries on permission changes, so the relaunch hint and the separate gestureSource property are obsolete.
  ```

---

### Task 5: Menü mit Status und Einstellungs-Link [x]

- **Zweck & Ziel:** Status, Pfad-Hinweis und den Button „Bedienungshilfen öffnen …“ im Menü anzeigen. Das Icon zeigt, ob die Gesten aktiv sind.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/StatusMenu.swift`
  - Ersetzen: `GestoMac/Sources/GestoMac/GestoApp.swift`
  - Regenerieren: `project.pbxproj`
- **Code `StatusMenu.swift`:**
```swift
import GestoCore
import SwiftUI

/// Menu-bar icon: `hand.draw` while gestures run, `hand.raised.slash` otherwise.
struct StatusMenuIcon: View {
    let model: GestureStatusModel

    var body: some View {
        Image(systemName: model.status == .running ? "hand.draw" : "hand.raised.slash")
            .accessibilityLabel("Gesto")
    }
}

/// Menu content: version, status, permission hint and quit.
struct StatusMenuContent: View {
    let model: GestureStatusModel
    let openSettings: () -> Void

    var body: some View {
        Text("Gesto \(GestoCore.version)")
        Text(Self.statusText(for: model.status))
        if model.status == .permissionMissing {
            Divider()
            Text("Gesto braucht Zugriff auf die Bedienungshilfen:")
            Text("Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen")
            Button("Bedienungshilfen öffnen …", action: openSettings)
        }
        Divider()
        Button("Beenden") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// German status line for the menu.
    static func statusText(for status: GestureInputStatus) -> String {
        switch status {
        case .inactive: "Gesten inaktiv"
        case .permissionMissing: "Berechtigung fehlt"
        case .running: "Gesten aktiv"
        case .unavailable: "Gesten nicht verfügbar"
        }
    }
}
```
- **Code `GestoApp.swift`:**
```swift
import SwiftUI
import GestoCore

@main
struct GestoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            StatusMenuContent(model: appDelegate.statusModel) {
                appDelegate.openAccessibilitySettings()
            }
        } label: {
            StatusMenuIcon(model: appDelegate.statusModel)
        }
    }
}
```
  Die Versionszeile und „Beenden“ mit ⌘Q wandern unverändert nach `StatusMenuContent`. `import GestoCore` bleibt in `GestoApp.swift` stehen. Meldet der Compiler einen ungenutzten Import, darf die Zeile entfernt werden, das wird im Commit vermerkt.
- **Verifikation:** App-Befehl. Erwartet werden `exit 0` und keine Warnungen.
- **Commit:** `Show permission status and settings link in menu (#6)`

---

### Task 6: README, Gesamtverifikation [x]

- **Zweck & Ziel:** Den Berechtigungsablauf dokumentieren und alles gesamt prüfen.
- **Betroffene Dateien:** `README.md`. Die README ist auf Englisch und bleibt es.
  - Im Abschnitt `## Permissions` nach der Zeile `System Settings → Privacy & Security → Accessibility` eine Leerzeile und diesen Absatz einfügen:
    ```
    Gesto asks once on first launch, shows the path in its menu, and starts gestures automatically once access is granted. No restart is needed.
    ```
  - Die bestehenden Zeilen bleiben unverändert.
- **Gesamtverifikation:** den Core-Befehl ausführen, dann den App-Befehl. Danach `git status --short` zeigt nur `?? tasks/`.
- **Commit:** `Document Accessibility permission flow (#6)`

---

## 3. Manuelle Prüfung auf einem echten Mac (Pflicht laut CLAUDE.md)

**M0 – Vorbereitung**
- Mit **signiertem** Build aus Xcode starten (Automatic Signing, festes Team). Ad-hoc- oder `CODE_SIGNING_ALLOWED=NO`-Builds verlieren die Freigabe bei jedem Neubau.
- Für den Abschlusslauf die gebaute App aus dem Finder starten, nicht unter dem Debugger.
- Zustand zurücksetzen:
  ```bash
  tccutil reset Accessibility com.paulp143.gesto
  defaults delete com.paulp143.gesto accessibilityPromptShown
  log stream --predicate 'subsystem == "com.paulp143.gesto"' --level info
  ```

**Prüfungen**
1. **Erster Start:** Der System-Dialog erscheint einmal, das Icon zeigt `hand.raised.slash`, das Menü zeigt „Berechtigung fehlt“, die zwei Hinweiszeilen und den Button. Rechtsklicks funktionieren normal. Im Log steht **keine** Zeile „Event tap could not be created“ (Kriterium 1).
2. **Button:** „Bedienungshilfen öffnen …“ öffnet Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen, und Gesto steht in der Liste.
3. **Freigabe:** Den Schalter für Gesto einschalten. Innerhalb von etwa 1 s steht im Log `Gesture input status: running`, das Icon zeigt `hand.draw` und das Menü „Gesten aktiv“. Ein Rechts-Ziehen nach links wird geloggt. Kein Neustart (Kriterium 3).
4. **Neustart mit Freigabe:** Beenden und neu starten. Kein Dialog, sofort aktiv.
5. **Entzug im Betrieb:** Den Schalter ausschalten. Innerhalb von etwa 1 s steht der Status auf `permissionMissing`, Maus, Tastatur und Rechtsklick reagieren weiter. Wieder einschalten ergibt wieder `running`.
6. **Neustart ohne Freigabe** (Schlüssel gesetzt): kein Dialog, Hinweis im Menü.
7. **Entfernen per „−“ im Betrieb:** gleiches Verhalten wie in Prüfung 5.
8. **Fallback:** Falls Prüfung 3 nicht von selbst umschaltet, muss das Öffnen des Gesto-Menüs umschalten. Notieren, welcher Weg gegriffen hat.
9. **Leerlauf:** Die Aktivitätsanzeige zeigt 0,0 % CPU und keine Wakeups, solange die Freigabe fehlt.

## 4. Nutzersichtbare Änderungen (Freigabe beim `/ship` nötig)
1. Das Menüleisten-Icon wechselt auf `hand.raised.slash`, solange Gesten nicht laufen.
2. Neue Menüzeilen:
   - Status: „Gesten aktiv“, „Berechtigung fehlt“, „Gesten nicht verfügbar“ oder „Gesten inaktiv“
   - Hinweis: „Gesto braucht Zugriff auf die Bedienungshilfen:“ und „Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen“
   - Button: „Bedienungshilfen öffnen …“
3. Der System-Dialog für Bedienungshilfen erscheint einmal, beim ersten Start ohne Freigabe.

## 5. Bekannte Risiken
- `com.apple.accessibility.api` ist undokumentiert. Fällt die Notification weg, startet der Tap trotzdem über das Öffnen des Menüs (Fallback).
- Ob `MenuBarExtra` bei bereits geöffnetem Menü live aktualisiert, ist ungeprüft. Im schlimmsten Fall erscheint der neue Status beim nächsten Öffnen, der Tap läuft trotzdem.
- Zwischen Entzug der Freigabe und Stopp des Taps vergeht bis zu etwa 1 s.
