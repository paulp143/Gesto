# Plan: Issue #54 – Einstellungsfenster aus dem Menüleisten-Menü öffnen

Teil von #48 (Phase 1b: App-Oberfläche mit Einstellungen).

## 1. Kontext & Ergebnis der Analyse

**Ziel (Issue #54):** Ein Einstellungsfenster, das aus dem Menüleisten-Menü geöffnet wird. Gesto bleibt eine Menüleisten-App ohne Dock-Symbol (`LSUIElement = true`).

**Akzeptanzkriterien aus dem Issue:**
- [ ] Menüeintrag „Einstellungen …“ mit ⌘, öffnet das Fenster und holt es in den Vordergrund, auch wenn eine andere App aktiv ist
- [ ] Erneutes Öffnen zeigt dasselbe Fenster, es entsteht kein zweites
- [ ] Bereiche als Tabs (Allgemein, Gesten, Berechtigungen), erst einmal mit Platzhaltern
- [ ] Geschlossenes Fenster verbraucht keine CPU; Speicher im Leerlauf vor und nach dem Öffnen gemessen und im PR genannt
- [ ] VoiceOver kann alle Bedienelemente erreichen

**Basis:** Branch `origin/feat/4-macos-layer` (Integrationsbranch der macOS-Schicht, enthält #5–#9). Neuer Branch: `feat/54-settings-window`.

**Nur GestoMac.** `GestoCore` bleibt unverändert: Tab-Titel sind deutsche UI-Texte, Symbole sind SF Symbols, Fenster-Lebenszyklus ist Plattformarbeit.

### Bestehender Code (Belege auf `origin/feat/4-macos-layer`)

- [GestoApp.swift](GestoMac/Sources/GestoMac/GestoApp.swift): nur eine `MenuBarExtra`-Scene, DEBUG- und Release-Zweig übergeben unterschiedliche Argumente an `StatusMenuContent` (Zeilen 9–17), jeweils mit Trailing Closure für die Bedienungshilfen.
- [StatusMenu.swift](GestoMac/Sources/GestoMac/StatusMenu.swift): `StatusMenuContent` hat die Closure `openSettings` (Zeile 22), die **die Bedienungshilfen in den Systemeinstellungen** öffnet. „Beenden“ nutzt `.keyboardShortcut("q")` (Zeilen 38–39). Deutsche UI-Texte mit „ …“.
- [AppDelegate.swift](GestoMac/Sources/GestoMac/AppDelegate.swift): `@MainActor final class`, Modelle als Stored-Property-Initializer (Zeilen 11, 14), `openAccessibilitySettings()` (Zeilen 53–55), `NSMenu.didBeginTrackingNotification`-Beobachter (Zeilen 38–48).
- [StrokeRecordingController.swift](GestoMac/Sources/GestoMac/StrokeRecordingController.swift): `Task { @MainActor [weak self] in … }`, damit Arbeit nach dem Menü-Tracking läuft (Zeilen 61–63); `NSApp.activate()` (macOS-14-API, nicht deprecated) in Zeile 68.
- [project.yml](GestoMac/project.yml): Testtarget `GestoMacTests` hat **keine Host-App** und kompiliert ausgewählte App-Quellen direkt (Liste unter `sources:`, letzte Zeile `- path: Sources/GestoMac/CGEventBridge.swift`). `Gesto.xcodeproj` wird generiert und eingecheckt.
- Tests: Swift Testing, `@MainActor @Suite("…") struct`, parametrisierte `arguments:`, `#require` (z. B. `ActionShortcutTests.swift`, `MacGestureEventTapLostUpTests.swift`). Tests importieren nur `Testing` und Frameworks, App-Typen liegen im selben Modul (kein `@testable import`).
- Die Geste `openSettings` sendet ⌘, an die vorderste App (`ActionShortcut.swift:46-49`). Sie bleibt unverändert.

## 2. Architekturentscheidung

**Gewählt: eigenes AppKit-`NSWindow` mit `NSHostingController` und SwiftUI-`TabView`**, verwaltet von einem kleinen `@MainActor`-Controller mit injizierbarer Fabrik.

- Fenster wird erst beim ersten Öffnen erzeugt, beim Schließen werden alle Referenzen fallen gelassen → geschlossenes Fenster hält keinen View-Graphen, keine Observer, keine Layer (Performance-Priorität aus CLAUDE.md).
- Reihenfolge `NSApp.activate()` → `makeKeyAndOrderFront(nil)` → `orderFrontRegardless()` liegt in unserer Hand.
- Einzelfenster, Wiederverwendung und Freigabe sind mit Fakes ohne echtes Fenster testbar.
- Erweiterungspunkte für #49–#53: `SettingsView.pane(for:)` (Platzhalter je Tab ersetzen), `SettingsWindowController.show(tab:)` (#51 öffnet direkt „Berechtigungen“), `AppKitSettingsWindowFactory` (spätere Modelle injizieren).

**Verworfen:**
- SwiftUI-`Settings`-Scene mit `SettingsLink`: aktiviert in Menüleisten-Apps auf macOS 14 nicht zuverlässig, Lebensdauer nicht steuerbar; übliche Workarounds brauchen ein Dritt-Paket oder ein Dock-Symbol.
- Temporäre Activation-Policy `.regular`: zeigt ein Dock-Symbol, verletzt das Issue.
- `NSTabViewController` mit Toolbar-Tabs: mehr AppKit-Code ohne Nutzen für Platzhalter; später innerhalb von `SettingsWindow.swift`/`SettingsView.swift` austauschbar.
- Fensterebene `.floating`: bliebe nach App-Wechsel über anderen Apps. Es bleibt `.normal`.

### Risiken (für Task 5 und den PR)

1. **Aktivierung ist auf macOS 14+ kooperativ.** Öffnen aus dem eigenen Statusmenü gilt als Nutzerabsicht; `orderFrontRegardless()` stellt das Fenster auch ohne Aktivierung nach vorn, ggf. ohne Tastaturfokus. Nur auf einem echten Mac prüfbar. Falls es scheitert: **nicht** eigenmächtig auf `.regular` umstellen, sondern nachfragen (Dock-Symbol verletzt das Issue).
2. **Freigabe aus `windowWillClose` heraus.** Mit `isReleasedWhenClosed = false` übliches Muster. `windowWillClose` leert `onClose` *vor* dem Aufruf und fasst danach `self` nicht mehr an. Einmal mit Address Sanitizer prüfen (Task 5).
3. **Speicher nach dem Schließen** sinkt nicht ganz auf den Ausgangswert (Frameworks, Font-Caches bleiben gemappt). Werte berichten, keine vollständige Rückkehr versprechen.

## 3. Dateien im Überblick

| Datei | Änderung | Task |
|---|---|---|
| `GestoMac/Sources/GestoMac/SettingsTab.swift` | neu: `SettingsTab`, `SettingsTabSelection` | 1 |
| `GestoMac/Tests/GestoMacTests/SettingsTabTests.swift` | neu | 1 |
| `GestoMac/Sources/GestoMac/SettingsWindowController.swift` | neu: `SettingsWindowHandle`, `SettingsWindowFactory`, `SettingsWindowController` | 2 |
| `GestoMac/Tests/GestoMacTests/SettingsWindowControllerTests.swift` | neu | 2 |
| `GestoMac/Sources/GestoMac/SettingsView.swift` | neu: `SettingsView`, `SettingsPlaceholderPane` | 3 |
| `GestoMac/Sources/GestoMac/SettingsWindow.swift` | neu: `SettingsWindow`, `AppKitSettingsWindow`, `AppKitSettingsWindowFactory` | 3 |
| `GestoMac/Tests/GestoMacTests/SettingsWindowTests.swift` | neu | 3 |
| `GestoMac/Sources/GestoMac/StatusMenu.swift` | Closure umbenannt, neuer Menüeintrag | 4 |
| `GestoMac/Sources/GestoMac/GestoApp.swift` | beide Closures beschriftet übergeben | 4 |
| `GestoMac/Sources/GestoMac/AppDelegate.swift` | `settingsWindow`, `showSettingsWindow()` | 4 |
| `GestoMac/project.yml` | 4 neue Testquellen | 1–3 |
| `GestoMac/Gesto.xcodeproj/project.pbxproj` | per `xcodegen generate` neu erzeugt | 1–3 |

**Keine Änderungen** an GestoCore, `ActionMap`, `ActionShortcut`, `MacShortcutActionPerformer`, `Info.plist`. `setActivationPolicy` wird nie aufgerufen.

### Verifikationsbefehle (gelten für jeden Task)

```bash
cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate
cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "warning:|error:" | grep -v "appintentsmetadataprocessor" ; echo "exit $?"
```

Der dritte Befehl darf für die geänderten Dateien nichts ausgeben (`grep` endet dann mit `exit 1`). Warnungen werden behoben, nicht unterdrückt.

## 4. Vorab (vor Task 1)

```bash
cd /Users/paul/projects/Gesto
git fetch origin
git checkout -b feat/54-settings-window origin/feat/4-macos-layer
git config user.email   # muss die GitHub-noreply-Adresse <ID>+<Login>@users.noreply.github.com sein
```

Die ungestagten Änderungen an `tasks/plan.md` und `tasks/todo.md` wandern beim Checkout mit (der Stand von `tasks/` ist auf beiden Branches identisch).

---

## 5. Tasks

### Task 1: Tab-Modell `SettingsTab` und `SettingsTabSelection`

- **Zweck & Ziel:** Feste, testbare Liste der Einstellungsbereiche mit deutschen Titeln und SF Symbols, plus beobachtbare Auswahl, die das Schließen des Fensters überlebt.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/SettingsTab.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/SettingsTabTests.swift`
  - Ändern: `GestoMac/project.yml` (Testquelle ergänzen), danach `xcodegen generate`
- **Imports & Abhängigkeiten:**
  - `SettingsTab.swift`: `import Observation` (kein AppKit, kein SwiftUI)
  - `SettingsTabTests.swift`: `import AppKit`, `import Testing`
- **Exakte Schnittstellen & Typdefinitionen** (`SettingsTab.swift`, vollständiger Dateiinhalt):

```swift
import Observation

/// Sections of the settings window, in display order. Titles are German UI strings.
enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general
    case gestures
    case permissions

    var id: Self { self }

    /// Tab title shown in the window and read by VoiceOver.
    var title: String {
        switch self {
        case .general: "Allgemein"
        case .gestures: "Gesten"
        case .permissions: "Berechtigungen"
        }
    }

    /// SF Symbol name for the tab.
    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .gestures: "hand.draw"
        case .permissions: "lock.shield"
        }
    }
}

/// Selected settings tab. Owned by `SettingsWindowController`, so the last tab is kept while
/// the app runs even though the window is released on close. Not persisted; issue #49 decides
/// about persistence.
@MainActor
@Observable
final class SettingsTabSelection {
    var tab: SettingsTab = .general
}
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. Testdatei `SettingsTabTests.swift` mit den Tests unten anlegen.
  2. In `GestoMac/project.yml` unter `targets.GestoMacTests.sources` direkt nach `- path: Sources/GestoMac/CGEventBridge.swift` einfügen (gleiche Einrückung):
     `      - path: Sources/GestoMac/SettingsTab.swift`
  3. `xcodegen generate` ausführen, Test laufen lassen → schlägt fehl (Typ fehlt) = Red.
  4. `SettingsTab.swift` mit dem Inhalt oben anlegen. `xcodegen generate` erneut (neue Datei im App-Target), Tests → grün.
- **Zu behandelnde Randfälle & Fehler:** Switch ohne `default`, damit jeder neue Tab eine explizite Entscheidung braucht. Keine Laufzeitfehler möglich.
- **Konkrete Test-Spezifikation** (`SettingsTabTests.swift`):

```swift
import AppKit
import Testing

@Suite("SettingsTab")
struct SettingsTabTests {
    @Test("tabs are in display order")
    func tabsAreInDisplayOrder() {
        #expect(SettingsTab.allCases == [.general, .gestures, .permissions])
    }

    @Test("German titles", arguments: [
        (SettingsTab.general, "Allgemein"),
        (SettingsTab.gestures, "Gesten"),
        (SettingsTab.permissions, "Berechtigungen"),
    ])
    func germanTitles(_ tab: SettingsTab, _ title: String) {
        #expect(tab.title == title)
    }

    @Test("every symbol exists in SF Symbols", arguments: SettingsTab.allCases)
    func symbolExists(_ tab: SettingsTab) {
        #expect(NSImage(systemSymbolName: tab.systemImage, accessibilityDescription: nil) != nil)
    }

    @Test("symbols are distinct")
    func symbolsAreDistinct() {
        #expect(Set(SettingsTab.allCases.map(\.systemImage)).count == SettingsTab.allCases.count)
    }

    @Test("selection defaults to general")
    @MainActor
    func selectionDefaultsToGeneral() {
        #expect(SettingsTabSelection().tab == .general)
    }
}
```

- **Verifikationsbefehl:** die drei Befehle aus Abschnitt 3 (generate, test, build ohne Warnungen).
- **Commit:** `Add settings tab model (#54)` (Dateien: `SettingsTab.swift`, `SettingsTabTests.swift`, `project.yml`, `Gesto.xcodeproj/project.pbxproj`).
- **Akzeptanzkriterien:**
  - [x] Schnittstelle entspricht exakt der definierten Signatur
  - [x] Alle 5 Testfunktionen existieren und sind grün
  - [x] Build ohne Warnungen

---

### Task 2: Lebenszyklus-Controller `SettingsWindowController`

- **Zweck & Ziel:** Hält höchstens ein Einstellungsfenster, erzeugt es bei Bedarf über eine Fabrik, verwendet es wieder, solange es offen ist, und gibt es beim Schließen frei.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/SettingsWindowController.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/SettingsWindowControllerTests.swift`
  - Ändern: `GestoMac/project.yml`, danach `xcodegen generate`
- **Imports & Abhängigkeiten:**
  - `SettingsWindowController.swift`: keine Imports (nur Swift-Standardbibliothek und `SettingsTab.swift` aus demselben Modul). Kein AppKit.
  - Testdatei: `import Testing`
- **Exakte Schnittstellen & Typdefinitionen** (`SettingsWindowController.swift`, vollständiger Dateiinhalt):

```swift
/// One settings window as the controller sees it. The AppKit implementation is
/// `AppKitSettingsWindow`; tests use a fake.
@MainActor
protocol SettingsWindowHandle: AnyObject {
    /// Called once when the window is about to close. The controller then drops the handle.
    var onClose: (@MainActor () -> Void)? { get set }
    /// Activates the app and brings the window to the front, making it key.
    func show()
}

/// Creates settings windows. Called only when no window is open.
@MainActor
protocol SettingsWindowFactory {
    func makeWindow(selection: SettingsTabSelection) -> any SettingsWindowHandle
}

/// Owns at most one settings window. Creates it on demand, reuses it while it is open and
/// drops it on close, so a closed window costs no memory or CPU.
@MainActor
final class SettingsWindowController {
    /// Selected tab. Outlives the window, so reopening shows the last tab.
    let selection = SettingsTabSelection()
    private let factory: any SettingsWindowFactory
    private var window: (any SettingsWindowHandle)?

    init(factory: any SettingsWindowFactory) {
        self.factory = factory
    }

    /// True while a window exists, i.e. between `show` and its close.
    var isWindowOpen: Bool { window != nil }

    /// Shows the open window or creates one. A non-nil `tab` selects that tab first (issue #51).
    func show(tab: SettingsTab? = nil) {
        if let tab {
            selection.tab = tab
        }
        if let window {
            window.show()
            return
        }
        let handle = factory.makeWindow(selection: selection)
        // The identity check ignores a late close of an older window, so it cannot drop a newer one.
        handle.onClose = { [weak self, weak handle] in
            guard let self, let handle, self.window === handle else { return }
            self.window = nil
        }
        window = handle
        handle.show()
    }
}
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. Testdatei mit Fakes und Tests unten anlegen.
  2. In `project.yml` nach `- path: Sources/GestoMac/SettingsTab.swift` einfügen:
     `      - path: Sources/GestoMac/SettingsWindowController.swift`
  3. `xcodegen generate`, Test → Red.
  4. `SettingsWindowController.swift` mit Inhalt oben anlegen, `xcodegen generate`, Tests → grün.
- **Zu behandelnde Randfälle & Fehler:**
  - Zweites `show()` bei offenem Fenster → kein neues Fenster, nur erneut `show()`.
  - Verspäteter `onClose` eines alten Fensters → ignoriert (Identitätsprüfung `===`).
  - Controller schon freigegeben → `weak self` → nichts passiert.
  - `onClose` hält weder Controller noch Handle stark (kein Zyklus).
- **Konkrete Test-Spezifikation** (`SettingsWindowControllerTests.swift`, vollständig):

```swift
import Testing

@MainActor
private final class FakeWindow: SettingsWindowHandle {
    var onClose: (@MainActor () -> Void)?
    private(set) var showCount = 0

    func show() {
        showCount += 1
    }

    /// Mirrors `AppKitSettingsWindow.windowWillClose`: clear first, then call.
    func simulateClose() {
        let callback = onClose
        onClose = nil
        callback?()
    }
}

@MainActor
private final class FakeFactory: SettingsWindowFactory {
    var made: [FakeWindow] = []
    var receivedSelections: [SettingsTabSelection] = []

    func makeWindow(selection: SettingsTabSelection) -> any SettingsWindowHandle {
        receivedSelections.append(selection)
        let window = FakeWindow()
        made.append(window)
        return window
    }
}

@MainActor
@Suite("SettingsWindowController")
struct SettingsWindowControllerTests {
    @Test("creates no window before the first show")
    func startsWithoutWindow() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        #expect(!controller.isWindowOpen)
        #expect(factory.made.isEmpty)
    }

    @Test("first show creates and shows exactly one window")
    func firstShowCreatesAndShowsOneWindow() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        #expect(factory.made.count == 1)
        #expect(factory.made[0].showCount == 1)
        #expect(controller.isWindowOpen)
    }

    @Test("second show reuses the open window")
    func secondShowReusesSameWindow() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        controller.show()
        #expect(factory.made.count == 1)
        #expect(factory.made[0].showCount == 2)
    }

    @Test("close releases the window")
    func closeReleasesWindow() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        weak let weakWindow = factory.made.first
        factory.made[0].simulateClose()
        factory.made.removeAll()
        #expect(!controller.isWindowOpen)
        #expect(weakWindow == nil)
    }

    @Test("show after close creates a new window")
    func showAfterCloseCreatesNewWindow() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        factory.made[0].simulateClose()
        controller.show()
        #expect(factory.made.count == 2)
        #expect(controller.isWindowOpen)
    }

    @Test("a late close of an old window keeps the new one")
    func staleCloseDoesNotDropNewWindow() throws {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show()
        let staleCallback = try #require(factory.made[0].onClose)
        factory.made[0].simulateClose()
        controller.show()
        staleCallback()
        #expect(controller.isWindowOpen)
    }

    @Test("show with a tab selects it and passes the shared selection")
    func showWithTabSelectsTab() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show(tab: .permissions)
        #expect(controller.selection.tab == .permissions)
        #expect(factory.receivedSelections.first === controller.selection)
    }

    @Test("show without a tab keeps the last selection across close")
    func showWithoutTabKeepsSelection() {
        let factory = FakeFactory()
        let controller = SettingsWindowController(factory: factory)
        controller.show(tab: .gestures)
        factory.made[0].simulateClose()
        controller.show()
        #expect(controller.selection.tab == .gestures)
    }
}
```

- **Verifikationsbefehl:** die drei Befehle aus Abschnitt 3.
- **Commit:** `Add settings window controller (#54)`
- **Akzeptanzkriterien:**
  - [x] Schnittstelle entspricht exakt der definierten Signatur
  - [x] Alle 8 Testfunktionen existieren und sind grün
  - [x] Build ohne Warnungen, keine Concurrency-Diagnosen

---

### Task 3: AppKit-Fenster und SwiftUI-Ansicht mit Platzhalter-Tabs

- **Zweck & Ziel:** Echtes Einstellungsfenster (`NSWindow` + `NSHostingController`) mit drei Platzhalter-Tabs, ⌘W-Unterstützung und Freigabe beim Schließen.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/SettingsView.swift`
  - Erstellen: `GestoMac/Sources/GestoMac/SettingsWindow.swift`
  - Testdatei: `GestoMac/Tests/GestoMacTests/SettingsWindowTests.swift`
  - Ändern: `GestoMac/project.yml` (beide Quellen), danach `xcodegen generate`
- **Imports & Abhängigkeiten:**
  - `SettingsView.swift`: `import SwiftUI`
  - `SettingsWindow.swift`: `import AppKit`, `import SwiftUI`, `import os`
  - Testdatei: `import AppKit`, `import SwiftUI`, `import Testing`
- **Exakte Schnittstellen & Typdefinitionen**

`SettingsView.swift` (vollständig):

```swift
import SwiftUI

/// Root of the settings window: one tab per `SettingsTab`.
struct SettingsView: View {
    @Bindable var selection: SettingsTabSelection

    var body: some View {
        TabView(selection: $selection.tab) {
            ForEach(SettingsTab.allCases) { tab in
                pane(for: tab)
                    .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                    .tag(tab)
            }
        }
        .padding()
        .frame(width: 480, height: 300)
    }

    /// Plug-in point for issues #50–#53: each issue replaces one case with its real pane.
    @ViewBuilder
    private func pane(for tab: SettingsTab) -> some View {
        switch tab {
        case .general: SettingsPlaceholderPane(tab: tab)
        case .gestures: SettingsPlaceholderPane(tab: tab)
        case .permissions: SettingsPlaceholderPane(tab: tab)
        }
    }
}

/// Static placeholder until the section's issue lands. No animation, no timers.
struct SettingsPlaceholderPane: View {
    let tab: SettingsTab

    static let placeholderText = "Dieser Bereich folgt in einer späteren Version."

    var body: some View {
        VStack(spacing: 8) {
            Text(tab.title)
                .font(.title2)
                .accessibilityAddTraits(.isHeader)
            Text(Self.placeholderText)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
```

`SettingsWindow.swift` (vollständig):

```swift
import AppKit
import SwiftUI
import os

/// Settings window. Handles ⌘W itself because an LSUIElement app shows no menu bar, so ⌘W
/// from the keyboard or the "close window" gesture would otherwise do nothing.
final class SettingsWindow: NSWindow {
    /// True for ⌘W without Shift, Option or Control. Caps Lock and other state flags are ignored.
    static func isCloseShortcut(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        return modifiers == .command && event.charactersIgnoringModifiers?.lowercased() == "w"
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if Self.isCloseShortcut(event) {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// AppKit implementation of `SettingsWindowHandle`. Owns the window; the window and its hosting
/// controller are freed when `SettingsWindowController` drops this handle on close.
@MainActor
final class AppKitSettingsWindow: NSObject, SettingsWindowHandle, NSWindowDelegate {
    static let title = "Gesto-Einstellungen"
    static let frameAutosaveName = "GestoSettingsWindow"
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "settings")

    let window: SettingsWindow
    var onClose: (@MainActor () -> Void)?

    init(selection: SettingsTabSelection) {
        let hosting = NSHostingController(rootView: SettingsView(selection: selection))
        hosting.sizingOptions = [.preferredContentSize]
        let window = SettingsWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable]
        window.title = Self.title
        // ARC owns the window; `true` would release it a second time on close.
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.level = .normal
        self.window = window
        super.init()
        window.delegate = self
        // Centered on first open; afterwards the saved frame is restored.
        window.center()
        if !window.setFrameAutosaveName(Self.frameAutosaveName) {
            Self.logger.debug("Frame autosave name already in use")
        }
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Keeps the window visible on top even if macOS declines the cooperative activation.
        window.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        // Clear before calling: the callback drops the controller's reference, which may free
        // `self`. Nothing touches `self` after the call.
        let callback = onClose
        onClose = nil
        callback?()
    }
}

/// Production factory. Later issues (#49–#53) add their models as stored properties here.
@MainActor
struct AppKitSettingsWindowFactory: SettingsWindowFactory {
    func makeWindow(selection: SettingsTabSelection) -> any SettingsWindowHandle {
        AppKitSettingsWindow(selection: selection)
    }
}
```

- **Schritt-für-Schritt-Implementierungslogik:**
  1. Testdatei unten anlegen.
  2. In `project.yml` nach `- path: Sources/GestoMac/SettingsWindowController.swift` einfügen:
     ```
           - path: Sources/GestoMac/SettingsView.swift
           - path: Sources/GestoMac/SettingsWindow.swift
     ```
  3. `xcodegen generate`, Test → Red.
  4. `SettingsView.swift` und `SettingsWindow.swift` mit Inhalt oben anlegen, `xcodegen generate`, Tests → grün.
  5. Falls der Compiler bei `setFrameAutosaveName` oder `SettingsWindow(contentViewController:)` meldet, dass die Signatur abweicht: SDK-Header prüfen und die Abweichung im Commit-Text nennen. Keine Warnung stehen lassen.
- **Zu behandelnde Randfälle & Fehler:**
  - `isReleasedWhenClosed` muss `false` sein (sonst Doppel-Release).
  - `window.delegate` ist weak → kein Zyklus Handle ↔ Fenster.
  - `windowWillClose` mehrfach aufgerufen → `onClose` läuft nur einmal.
  - `setFrameAutosaveName` liefert `false`, wenn ein anderes lebendes Fenster den Namen nutzt → nur Debug-Log, kein Fehler.
  - ⌘W mit Caps Lock zählt als ⌘W; ⌘⇧W, ⌥⌘W, ⌃⌘W, „w“ ohne ⌘ und ⌘Q zählen nicht.
  - ⌘, im Fenster tut nichts (kein Hauptmenü, Fenster ist schon offen). Gewollt.
- **Konkrete Test-Spezifikation** (`SettingsWindowTests.swift`, vollständig). Die Suite ist `.serialized`, weil alle Tests denselben Autosave-Namen nutzen. Fenster werden erzeugt, aber nie angezeigt (CI braucht keine sichtbare UI).

```swift
import AppKit
import SwiftUI
import Testing

private struct KeyRow: Sendable, CustomTestStringConvertible {
    let name: String
    let characters: String
    let modifiers: NSEvent.ModifierFlags
    let keyCode: UInt16
    let isClose: Bool

    var testDescription: String { name }
}

private let keyRows: [KeyRow] = [
    KeyRow(name: "⌘W", characters: "w", modifiers: [.command], keyCode: 13, isClose: true),
    KeyRow(name: "⌘W with Caps Lock", characters: "w", modifiers: [.command, .capsLock], keyCode: 13, isClose: true),
    KeyRow(name: "⌘⇧W", characters: "W", modifiers: [.command, .shift], keyCode: 13, isClose: false),
    KeyRow(name: "⌥⌘W", characters: "w", modifiers: [.command, .option], keyCode: 13, isClose: false),
    KeyRow(name: "⌃⌘W", characters: "w", modifiers: [.command, .control], keyCode: 13, isClose: false),
    KeyRow(name: "w", characters: "w", modifiers: [], keyCode: 13, isClose: false),
    KeyRow(name: "⌘Q", characters: "q", modifiers: [.command], keyCode: 12, isClose: false),
]

@MainActor
@Suite("Settings window", .serialized)
struct SettingsWindowTests {
    init() {
        // The test bundle has no host app; make sure an application object exists before
        // AppKit windows are created.
        _ = NSApplication.shared
    }

    @Test("window is configured as specified")
    func windowConfiguration() {
        let handle = AppKitSettingsWindow(selection: SettingsTabSelection())
        let window = handle.window
        #expect(window.title == "Gesto-Einstellungen")
        #expect(window.styleMask.contains(.titled))
        #expect(window.styleMask.contains(.closable))
        #expect(!window.styleMask.contains(.resizable))
        #expect(!window.styleMask.contains(.miniaturizable))
        #expect(window.isReleasedWhenClosed == false)
        #expect(window.level == .normal)
        #expect(window.tabbingMode == .disallowed)
        #expect(window.frameAutosaveName == "GestoSettingsWindow")
        #expect(window.delegate === handle)
        #expect(window.contentViewController is NSHostingController<SettingsView>)
    }

    @Test("windowWillClose calls onClose exactly once")
    func willCloseCallsOnCloseOnce() {
        let handle = AppKitSettingsWindow(selection: SettingsTabSelection())
        var calls = 0
        handle.onClose = { calls += 1 }
        let notification = Notification(name: NSWindow.willCloseNotification, object: handle.window)
        handle.windowWillClose(notification)
        handle.windowWillClose(notification)
        #expect(calls == 1)
        #expect(handle.onClose == nil)
    }

    @Test("detects only ⌘W as the close shortcut", arguments: keyRows)
    private func closeShortcut(_ row: KeyRow) throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: row.modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: row.characters,
            charactersIgnoringModifiers: row.characters,
            isARepeat: false,
            keyCode: row.keyCode
        ))
        #expect(SettingsWindow.isCloseShortcut(event) == row.isClose)
    }

    @Test("production factory makes an AppKit window")
    func factoryMakesAppKitWindow() {
        let handle = AppKitSettingsWindowFactory().makeWindow(selection: SettingsTabSelection())
        #expect(handle is AppKitSettingsWindow)
    }
}
```

  Hinweis: `keyCode` 13 = `kVK_ANSI_W`, 12 = `kVK_ANSI_Q` (Carbon.HIToolbox); Literale vermeiden den Carbon-Import im Test.

- **Verifikationsbefehl:** die drei Befehle aus Abschnitt 3.
- **Commit:** `Add AppKit settings window with placeholder tabs (#54)`
- **Akzeptanzkriterien:**
  - [x] Schnittstellen entsprechen exakt den definierten Signaturen
  - [x] Alle 4 Testfunktionen (davon 7 Fälle für ⌘W) existieren und sind grün, auch in CI ohne sichtbare UI
  - [x] Build ohne Warnungen, insbesondere keine Deprecation-Warnung (`NSApp.activate()` statt `activate(ignoringOtherApps:)`)

---

### Task 4: Menüeintrag „Einstellungen …“ verdrahten

- **Zweck & Ziel:** Das Statusmenü bekommt „Einstellungen …“ mit ⌘,, das über den `AppDelegate` das Fenster nach dem Schließen des Menüs öffnet.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/StatusMenu.swift`
  - Ändern: `GestoMac/Sources/GestoMac/GestoApp.swift`
  - Ändern: `GestoMac/Sources/GestoMac/AppDelegate.swift`
  - Keine neue Testdatei (die drei Dateien hängen an App-only- und DEBUG-Typen und stehen nicht im Testbundle; bestehende Tests müssen grün bleiben).
- **Imports & Abhängigkeiten:** keine neuen Imports.
- **Exakte Änderungen:**

  **`StatusMenu.swift`**, in `struct StatusMenuContent`:
  1. Doc-Kommentar `/// Menu content: version, status, permission hint and quit.` ersetzen durch
     `/// Menu content: version, status, permission hint, settings and quit.`
  2. Property `let openSettings: () -> Void` ersetzen durch:
     ```swift
         /// Opens the Accessibility pane in System Settings.
         let openAccessibilitySettings: () -> Void
         /// Opens Gesto's own settings window.
         let showSettingsWindow: () -> Void
     ```
  3. `Button("Bedienungshilfen öffnen …", action: openSettings)` ersetzen durch
     `Button("Bedienungshilfen öffnen …", action: openAccessibilitySettings)`
  4. Den Block am Ende von `body`
     ```swift
             Divider()
             Button("Beenden") { NSApplication.shared.terminate(nil) }
                 .keyboardShortcut("q")
     ```
     ersetzen durch
     ```swift
             Divider()
             Button("Einstellungen …", action: showSettingsWindow)
                 .keyboardShortcut(",")
             Button("Beenden") { NSApplication.shared.terminate(nil) }
                 .keyboardShortcut("q")
     ```

  **`GestoApp.swift`**, den `MenuBarExtra`-Inhalt ersetzen durch:
  ```swift
          MenuBarExtra {
              #if DEBUG
              StatusMenuContent(
                  model: appDelegate.statusModel,
                  recording: appDelegate.strokeRecording,
                  openAccessibilitySettings: { appDelegate.openAccessibilitySettings() },
                  showSettingsWindow: { appDelegate.showSettingsWindow() }
              )
              #else
              StatusMenuContent(
                  model: appDelegate.statusModel,
                  openAccessibilitySettings: { appDelegate.openAccessibilitySettings() },
                  showSettingsWindow: { appDelegate.showSettingsWindow() }
              )
              #endif
          } label: {
              StatusMenuIcon(model: appDelegate.statusModel)
          }
  ```

  **`AppDelegate.swift`**:
  1. Nach dem `#endif` hinter `strokeRecording` (vor `private var inputController`) einfügen:
     ```swift
         /// Gesto's settings window. The window itself is created only when the user opens it
         /// and released when it closes.
         let settingsWindow = SettingsWindowController(factory: AppKitSettingsWindowFactory())
     ```
  2. Nach `openAccessibilitySettings()` einfügen:
     ```swift
         /// Shows the settings window on the next main-actor turn, after the status menu closed,
         /// so activation does not race the menu's tracking loop (same pattern as the fixture export).
         func showSettingsWindow() {
             Task { @MainActor [weak self] in
                 self?.settingsWindow.show()
             }
         }
     ```
  3. `applicationWillTerminate` bleibt unverändert (kein Aufräumen nötig).
- **Schritt-für-Schritt-Implementierungslogik:** Änderungen in der Reihenfolge StatusMenu → GestoApp → AppDelegate, dann generate/test/build. Zusätzlich Release-Build prüfen, weil der `#else`-Zweig sonst nicht kompiliert wird:
  ```bash
  cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Release -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
  ```
- **Zu behandelnde Randfälle & Fehler:**
  - ⌘, wirkt nur bei geöffnetem Menü (wie ⌘Q heute), kein globaler Hotkey.
  - Der `NSMenu.didBeginTrackingNotification`-Beobachter bleibt korrekt: das Fenster bringt kein eigenes `NSMenu` mit.
  - Keine Änderung an `Info.plist`/`LSUIElement`, kein `setActivationPolicy`.
- **Konkrete Test-Spezifikation:** keine neuen Tests; alle bestehenden GestoMac-Tests und die Tests aus Task 1–3 bleiben grün.
- **Verifikationsbefehl:** die drei Befehle aus Abschnitt 3 plus der Release-Build oben.
- **Commit:** `Open settings window from status menu (#54)`
- **Akzeptanzkriterien:**
  - [x] Debug- und Release-Build ohne Fehler und Warnungen
  - [x] Alle Tests grün
  - [x] `grep -n "openSettings" GestoMac/Sources/GestoMac/StatusMenu.swift GestoMac/Sources/GestoMac/GestoApp.swift` findet nichts mehr (nur noch `openAccessibilitySettings`)

---

### Task 5: Abschlussprüfung und manueller Test auf einem echten Mac

- **Zweck & Ziel:** Kern unverändert grün, Verhalten auf echtem Mac bestätigt, Speicher- und CPU-Werte für den PR gemessen.
- **Betroffene Dateien:** keine Codeänderung. Ergebnisse gehen in die PR-Beschreibung.
- **Automatisch:**
  ```bash
  cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test
  ```
- **Manuell (vom Nutzer, signierter Build über Xcode, „Gesten aktiv“):**
  1. **Kein Dock-Symbol:** nach Start, bei offenem und nach geschlossenem Fenster nie ein Gesto-Symbol im Dock oder im ⌘Tab-Umschalter.
  2. **Menüeintrag:** „Einstellungen …“ zeigt ⌘, und steht direkt über „Beenden“. Klick öffnet das Fenster; ⌘, bei offenem Menü ebenso.
  3. **Vordergrund (Hauptrisiko):** Safari aktiv, Fokus in einem Textfeld, dann Einstellungen über das Gesto-Menü. Fenster liegt vorn, ist Key (Titelleiste nicht gedimmt), Tab bewegt den Fokus im Fenster. Wiederholen über einer Vollbild-App und auf einem zweiten Space. **Scheitert das: nicht selbst auf `.regular` umstellen, sondern melden.**
  4. **Ein Fenster:** öffnen, andere App anklicken, erneut öffnen → dasselbe Fenster, gleiche Position, gleicher Tab; Mission Control zeigt ein Gesto-Fenster.
  5. **Schließen:** roter Knopf, ⌘W, Geste „Fenster schließen“ über dem Fenster, VoiceOver auf dem Schließknopf. App läuft weiter, Menü funktioniert. Wieder öffnen: Position wiederhergestellt, letzter Tab erhalten.
  6. **Freigabe:** Debug-Lauf in Xcode, öffnen, schließen, Debug Memory Graph → keine `SettingsWindow`-, `AppKitSettingsWindow`- oder `NSHostingController<SettingsView>`-Instanzen. Einmal mit Address Sanitizer (Scheme → Diagnostics) 10× öffnen und schließen ohne Absturz.
  7. **CPU bei geschlossenem Fenster:** Maus ruhig, vor dem ersten Öffnen und nach dem Schließen:
     `top -l 7 -s 5 -pid $(pgrep -x Gesto) -stats pid,cpu,idlew,mem` → CPU 0.0, Idle Wakeups ≈ 0.
  8. **Speicher:** jeweils 30 s Leerlauf, dann dreimal `footprint $(pgrep -x Gesto)` (alternativ `vmmap --summary $(pgrep -x Gesto) | grep "Physical footprint"`), Median nehmen:
     (a) nach Start, vor dem Öffnen; (b) Fenster offen, alle drei Tabs angeklickt; (c) 30 s nach dem Schließen. Werte a/b/c in MB in den PR. c darf etwas über a liegen.
  9. **VoiceOver (⌘F5):** liest „Gesto-Einstellungen“; VO+Pfeiltasten erreichen Schließknopf, Tab-Steuerung mit „Allgemein“, „Gesten“, „Berechtigungen“, Überschrift und Platzhaltertext je Tab; VO-Leertaste wechselt Tabs. Im Menü wird „Einstellungen …, Befehl-Komma“ vorgelesen.
  10. **Regression Geste „Einstellungen“:** in Safari öffnet die Geste weiterhin Safaris Einstellungen.
- **Akzeptanzkriterien:**
  - [x] `swift build` und `swift test` in GestoCore grün
  - [ ] Schritte 1–10 vom Nutzer bestätigt
  - [ ] Messwerte a/b/c und CPU-Ergebnis im PR notiert

## 6. PR-Hinweise

- Ziel-Branch: `feat/4-macos-layer` (wie #5–#9), Titel: `Add settings window opened from the status menu (#54)`.
- Beschreibung: Entscheidung AppKit-Fenster statt `Settings`-Scene (Abschnitt 2), Messwerte aus Task 5, Ergebnis von Schritt 3 (Vordergrund).
- Rollback: PR revertieren; keine Datenmigration, einziger persistierter Wert ist der Fensterrahmen unter `NSWindow Frame GestoSettingsWindow` in den App-Defaults (harmlos, kann bleiben).

## 7. Nachträge aus `/ship`

- **Freigabe beim Schließen:** Zwei Tests (`realCloseReleasesThroughController`, `commandWReleasesThroughController`) führen den echten AppKit-Weg über `close()` und ⌘W durch den Controller aus und prüfen, dass das Fenster danach freigegeben ist. Beide sind unter Address Sanitizer grün (`xcodebuild … -enableAddressSanitizer YES test`). Die synchrone Freigabe in `windowWillClose` bleibt deshalb; eine Verschiebung per `Task` wurde verworfen.
- **⌘W-Pfad:** `performKeyEquivalent` ist direkt getestet (⌘W schließt, ⌘Q geht an `super`). Neue Fälle in `keyRows`: ⌘W als `keyUp`, „W“ mit Caps Lock.
- **Test-Isolation:** Fenster-Tests geben ihr Fenster vor dem Ende frei (`withSettingsWindow`, `autoreleasepool`), damit der Autosave-Name nicht von der Testreihenfolge abhängt. Neuer Test `reopenedWindowReclaimsAutosaveName`. Fehlgeschlagenes Autosave wird als `.error` geloggt.
- **Controller:** neuer Test `showWithTabOnOpenWindowSwitchesTab` (Vorbereitung für #51).
- **Bekannte Grenze:** Bei nicht-lateinischen Tastaturbelegungen schließt ⌘W das Fenster nicht (Zeichenvergleich statt Keycode). Der Schließknopf funktioniert.
