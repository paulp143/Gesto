# Plan: Phase 4 neu – App-Menü als App-Starter (ersetzt Aktionsmenü #23–#25; Parent #21)

Branch: `feat/23-25-app-menu` (bestehend, enthält das alte Aktionsmenü, das ersetzt wird). PR-Ziel: `feat/21-app-menu`.
Vor dem ersten Commit: `git config user.email` = `283554802+paulp143@users.noreply.github.com`. `GestoMac/Signing.xcconfig` und `Gesto.xcscheme` nie committen, nie `git add -A`, Dateien einzeln adden, `CLAUDE.md` nicht ändern.
Commit-Trailer: `Co-Authored-By: <aktives Modell> <noreply@anthropic.com>`.
Code, Tests, Kommentare auf Englisch; UI-Texte Deutsch; `gesto_features.md` Deutsch; `README.md` englisch.
Core: `cd GestoCore && swift build && swift test`.
Mac: `cd GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test` (nach jedem Hinzufügen/Löschen von Dateien zuerst `xcodegen generate`; neue Quellen für Tests in `project.yml` unter `GestoMacTests.sources` eintragen, gelöschte entfernen).

## Entscheidungen des Nutzers (fest, 2026-11-13)

1. Das bisherige Aktionsmenü (Kürzel, Systemfunktionen, Untermenüs, `menu.json`, Medientasten) wird **ersetzt**.
2. Das Menü zeigt bis zu **8 App-Icons im Kreis** am Zeiger, geöffnet mit **↓** (Aktion `openAppMenu`, umschaltbar wie bisher).
3. Auswahl per **Klick** (linke Taste) auf das Icon; die App wird gestartet bzw. aktiviert.
4. Einstellungen: pro Slot (8 Richtungen) ein Button mit **Dateidialog für .app**, Slot leerbar; Speicherung in den Einstellungen (UserDefaults) mit Bundle-ID.

Vom Architekten festgelegt (bei Einwand ändern): Start bei Mouse-Down; Klick auf Lücke/Mitte/außen schließt nur; nur Icons ohne Beschriftung im Ring; neuer Einstellungs-Tab „App-Menü“; Aktionsname „App-Menü öffnen“ bleibt; Hover-Vergrößerung 1,3× des Icons unter dem Zeiger (nachträglich entschieden am 2026-11-14; Mouse-Moved nur im Hilfs-Tap, solange das Menü offen ist).

## Architektur

- **Klick-Hit-Test im reinen Core-Tracker.** Ringgeometrie (`AppMenuRing`) ist die einzige Quelle für Zeichnen (Mac) und Treffer (Core). Das Panel bleibt click-through (`OverlayPanel.ignoresMouseEvents = true`, `OverlayPanel.swift:21`) und bekommt keine Mausereignisse. Der Hilfs-Tap (nur solange das Menü „engaged“ ist) liefert den Linksklick.
- **Ring-Mittelpunkt:** Die Mac-Schicht berechnet einmal pro Öffnen den auf den sichtbaren Bildschirmbereich geklemmten Mittelpunkt (`menuCenter`), und `open(at:)` bekommt genau diesen. Gezeichneter und getesteter Ring sind damit identisch.
- **Speicherung:** `GestoSettings.launcherApps: MenuSlots<LauncherApp>`; `LauncherApp` = Bundle-ID + Anzeigename. URL wird beim Start per `NSWorkspace` aufgelöst, nie gespeichert (keine Sandbox, keine Bookmarks nötig).
- **Icons:** `LauncherIconCache` lädt beim Start und bei Änderung der Slots, nie pro Ereignis; Fallback lazy beim Öffnen. Panel setzt Bilder nur neu, wenn sich die Slots seit dem letzten Öffnen geändert haben.
- **Start:** `NSWorkspace.openApplication(at:configuration:)`, `activates = true`, aus dem Tap-Callback per `Task { @MainActor }` entkoppelt.
- **Migration ohne rote Zwischenstände:** neue Typen mit Endnamen (`AppMenu*`, `LauncherApp`) neben den alten bauen, in einem Schalt-Slice (M7) umstellen, dann den alten Code in eigenen Slices löschen.
- **Bleibt unverändert:** `MenuDirection`, `MenuDirectionClassifier`, `MenuDirectionConfiguration` (+Tests), `GestureAction.openAppMenu` (Rohwert `openAppMenu` steht in gespeicherten `disabledActions`, nicht umbenennen), `ActionResolution.opensMenu`, Dispatcher-Skip, `OverlayPanel`, `CGEventBridge` (inkl. Escape-Up-Fix), Hilfs-Tap-Logik in `MacGestureEventTap`, `dismissMenu` beim App-Wechsel, `JSONValue`, `ProfileFile`.

## Schnittstellen (Referenz für alle Tasks)

Core (`GestoCore/Sources/GestoCore`, kein AppKit):

```swift
// MenuSlots.swift (aus MenuLayout.swift:1-25 verschoben; Setter neu, storage wird var)
public struct MenuSlots<Element: Sendable & Equatable>: Sendable, Equatable {
    public static var empty: MenuSlots<Element> { get }
    public init(_ elements: [MenuDirection: Element])
    public subscript(direction: MenuDirection) -> Element? { get set }
    public var isEmpty: Bool { get }
    public var occupiedCount: Int { get }
}

// LauncherApp.swift
public struct LauncherApp: Sendable, Hashable, Codable {
    public static let maximumLength = 255
    public let bundleIdentifier: String
    public let name: String
    /// Trims both. nil if the id is empty, longer than maximumLength or has whitespace/control characters.
    /// Empty name -> id; longer name is truncated to maximumLength characters.
    public init?(bundleIdentifier: String, name: String)
    // Codable: keys bundleIdentifier, name; init(from:) goes through init?, throws .dataCorrupted on nil;
    // missing/non-string name counts as "".
}

// GestoSettings.swift (ändern)
//   public var launcherApps: MenuSlots<LauncherApp>        // default .empty
//   init(..., launcherApps: MenuSlots<LauncherApp> = .empty)
//   public mutating func setLauncherApp(_ app: LauncherApp?, for direction: MenuDirection)
//   JSON: "launcherApps": object keyed by MenuDirection.rawValue, only occupied slots, {} if empty.
//   Decoding is lossy like `LossyAction` (GestoSettings.swift:89-96): missing/null/non-object -> .empty and other
//   fields keep their values; unknown direction keys and invalid entries are dropped (private LossyLauncherApp that never throws).
//   Update the doc comment at lines 9-10.

// AppMenuRing.swift
public struct AppMenuRing: Sendable, Equatable {
    public static let standard = AppMenuRing(iconSize: 44, iconRadius: 80, innerRadius: 28, outerRadius: 112)
    public let iconSize, iconRadius, innerRadius, outerRadius: Double
    public var diameter: Double { 2 * outerRadius }   // 224
    public init(iconSize: Double, iconRadius: Double, innerRadius: Double, outerRadius: Double)
    /// Offset of the icon centre from the ring centre (y down); diagonals use sqrt(1/2).
    public func iconCenterOffset(for direction: MenuDirection) -> (dx: Double, dy: Double)
    /// nil inside innerRadius, beyond outerRadius, or for non-finite input. O(1), no sqrt/trig.
    public func direction(at point: GesturePoint, center: GesturePoint) -> MenuDirection?
    // internally MenuDirectionClassifier(configuration: .init(minimumLength: innerRadius, boundaryTolerance: 0)),
    // classify(from:to:previous: nil), outerRadiusSquared
}

// AppMenuFeedback.swift
public enum AppMenuFeedback: Sendable, Equatable { case none; case show(MenuSlots<LauncherApp>, center: GesturePoint); case hide }
public struct AppMenuOutcome: Sendable, Equatable {
    public let disposition: MenuEventDisposition; public let feedback: AppMenuFeedback; public let selection: LauncherApp?
    public static let notHandled: AppMenuOutcome
    public init(disposition: MenuEventDisposition, feedback: AppMenuFeedback = .none, selection: LauncherApp? = nil)
}
// MenuEventDisposition wird in D5 hierher verschoben (heute MenuFeedback.swift:2).

// AppMenuTracker.swift (State-Maschine aus MenuTracker.swift portiert)
public struct AppMenuTracker: Sendable {
    public let ring: AppMenuRing
    public private(set) var apps: MenuSlots<LauncherApp>
    public private(set) var center: GesturePoint?           // nil while closed
    public init(apps: MenuSlots<LauncherApp> = .empty, ring: AppMenuRing = .standard)
    public var isOpen: Bool { get }; public var isEngaged: Bool { get }   // open || heldButtons != 0 || isCancelKeyHeld
    public mutating func open(at center: GesturePoint) -> AppMenuFeedback  // .none+closed if apps empty or center not finite; clears stale Escape hold
    public mutating func setApps(_ apps: MenuSlots<LauncherApp>) -> AppMenuFeedback  // closes open menu keeping holds -> .hide, else .none
    public mutating func handle(_ event: PointerEvent) -> AppMenuOutcome
    public mutating func handleCancelKey(isDown: Bool) -> AppMenuOutcome  // wörtlich portiert (MenuTracker.swift:88-99)
    public mutating func dismiss() -> AppMenuFeedback                     // portiert (:103-107)
    public mutating func cancel() -> AppMenuFeedback                      // portiert (:111-117)
}
// handle(): down+closed -> clearHold(button), .notHandled. down+open -> if button == .primary
//   selection = ring.direction(at: event.point, center: center).flatMap { apps[$0] }; close; setHold(button);
//   return (.suppress, .hide, selection). dragged: held -> .suppress; else open ? .passThrough : .notHandled.
//   up: held -> clear hold, .suppress; else open ? .passThrough : .notHandled.
```

Mac (`GestoMac/Sources/GestoMac`, alles `@MainActor`, Logger `Logger(subsystem: "com.paulp143.gesto", category: "menu")`, Bundle-IDs/Namen nur `privacy: .private`):

```swift
// ApplicationPicker.swift
enum ApplicationPickResult: Equatable { case cancelled, picked(LauncherApp), invalid }
@MainActor protocol ApplicationPicker: AnyObject { func pickApplication(completion: @escaping @MainActor (ApplicationPickResult) -> Void) }
enum LauncherAppReader { static func launcherApp(atBundleURL url: URL) -> LauncherApp? } // Bundle(url:)?.bundleIdentifier + FileManager.displayName without ".app"; nil without bundle id
@MainActor final class OpenPanelApplicationPicker: ApplicationPicker
// NSOpenPanel: allowedContentTypes [.application], canChooseFiles true, canChooseDirectories false, allowsMultipleSelection false,
// directoryURL /Applications, prompt "Auswählen", message "App für das App-Menü auswählen", non-blocking begin {}

// AppLauncher.swift
@MainActor protocol AppLauncher: AnyObject { func launch(_ app: LauncherApp) }
@MainActor final class WorkspaceAppLauncher: AppLauncher {
    init(resolveURL: @escaping @MainActor (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) },
         openApplication: @escaping @MainActor (URL) -> Void = WorkspaceAppLauncher.openApplication,
         onUnavailable: @escaping @MainActor () -> Void = { NSSound.beep() })
    func launch(_ app: LauncherApp)   // URL nil -> warning log + onUnavailable
    static func openApplication(_ url: URL) // OpenConfiguration.activates = true; completion only logs errors (nonisolated logger)
}

// LauncherIconCache.swift
struct LauncherIcon { let image: NSImage; let isAvailable: Bool }
@MainActor final class LauncherIconCache {
    init(loadIcon: @escaping @MainActor (String) -> NSImage? = LauncherIconCache.workspaceIcon(bundleIdentifier:),
         fallbackIcon: @escaping @MainActor () -> NSImage = LauncherIconCache.genericAppIcon)
    func update(for apps: MenuSlots<LauncherApp>)      // loads new ids, drops unused, O(8)
    func icon(for app: LauncherApp) -> LauncherIcon     // miss -> lazy load once; unresolvable -> fallback, isAvailable false
    static func workspaceIcon(bundleIdentifier: String) -> NSImage?  // urlForApplication + icon(forFile:), size = ring.iconSize
    static func genericAppIcon() -> NSImage
}

// OverlayGeometry.swift (ergänzen)
static func menuCenter(for anchor: GesturePoint, size: CGSize, primaryScreenHeight: CGFloat,
                       screenFrames: [CGRect], visibleFrames: [CGRect]) -> GesturePoint
// reuses appKitPoint, indexOfScreen, menuFrame; back-conversion y = primaryScreenHeight - frame.midY; keeps anchor timestamp; no screens -> anchor

// AppMenuPanelLayout.swift
enum AppMenuPanelLayout {
    static let ring = AppMenuRing.standard
    static var panelSize: CGSize { get }                         // diameter x diameter
    static func iconFrame(for direction: MenuDirection) -> CGRect // AppKit y up: centre (side/2 + dx, side/2 - dy), size iconSize
}

// AppMenuPresenter.swift
@MainActor protocol AppMenuPresenter: AnyObject { func present(_ feedback: AppMenuFeedback) }

// AppMenuPanelController.swift
@MainActor protocol AppMenuPanelSurface: AnyObject { func show(_ apps: MenuSlots<LauncherApp>, at center: GesturePoint); func hide() }
@MainActor final class AppMenuPanelController: AppMenuPresenter {
    init(surface: any AppMenuPanelSurface); private(set) var isVisible: Bool
    func present(_ feedback: AppMenuFeedback)  // .show -> surface.show; .hide only when visible; .none nothing
}

// AppKitAppMenuPanelSurface.swift
@MainActor final class AppKitAppMenuPanelSurface: AppMenuPanelSurface {
    init(icons: LauncherIconCache); private(set) var panel: OverlayPanel?
    func show(_ apps: MenuSlots<LauncherApp>, at center: GesturePoint); func hide()
    static func center(for anchor: GesturePoint) -> GesturePoint   // NSScreen wrapper around OverlayGeometry.menuCenter
}
// Draw: lazy panel + clamped frame ported from AppKitMenuPanelSurface.swift:20-96; NSVisualEffectView(.hudWindow) with circular
// mask image built once; 8 NSImageViews (.scaleProportionallyUpOrDown, accessibility off) with frames set once from iconFrame(for:);
// per show: reassign images only if apps != lastApps; empty slot -> image nil/hidden; unavailable icon alpha 0.45; no animations, no timers.

// AppMenuSettingsPane.swift: see Task M9a
// SettingsModel: var launcherApps: MenuSlots<LauncherApp> { get }; func setLauncherApp(_ app: LauncherApp?, for direction: MenuDirection)
// SettingsTab: new case .appMenu (title "App-Menü", SF Symbol "circle.grid.cross"), order general, gestures, appMenu, permissions
// SettingsDependencies (SettingsView.swift:6-13): + launcherIcons: LauncherIconCache, applicationPicker: any ApplicationPicker
// MacGestureEventTap: menu: AppMenuTracker, menuPresenter: (any AppMenuPresenter)?, onMenuSelection: (LauncherApp) -> Void,
//   new init param menuCenter: @MainActor (GesturePoint) -> GesturePoint = { $0 }; open at :181 -> menu.open(at: menuCenter(event.point));
//   warning text "App menu gesture recognized, but no app is configured or the position is invalid";
//   func setLauncherApps(_ apps: MenuSlots<LauncherApp>) { presentMenu(menu.setApps(apps)); syncMenuTap() }
```

## Tasks

Jeder Task endet grün (Core- bzw. Mac-Befehl), Test zuerst (Red-Green), ein atomarer Commit je Task.

### Task C1: `MenuSlots` extrahieren und Setter ergänzen
- **Dateien:** erstellen `GestoCore/Sources/GestoCore/MenuSlots.swift`, `GestoCore/Tests/GestoCoreTests/MenuSlotsTests.swift` (Tests aus `MenuLayoutTests.swift:10-41` verschieben); kürzen `MenuLayout.swift`, `MenuLayoutTests.swift`.
- **Logik:** `storage` wird `private var`; Subscript bekommt `set { storage[direction.slotIndex] = newValue }`.
- **Tests:** Setter schreibt und leert einen Slot; `occupiedCount` folgt dem Setter; Gleichheit nach Setzen.
- **Verifikation:** Core + Mac.

### Task C2: `LauncherApp`
- **Dateien:** `LauncherApp.swift`, `LauncherAppTests.swift`.
- **Tests:** trimmt; leere/whitespace-ID → nil; ID mit innerem Whitespace/Steuerzeichen → nil; ID mit 256 Zeichen → nil; leerer Name → ID; langer Name gekürzt; Codable-Round-Trip; fehlender Name beim Decodieren; ungültige ID beim Decodieren wirft.
- **Verifikation:** Core.

### Task C3: `GestoSettings.launcherApps`
- **Dateien:** `GestoSettings.swift`, `GestoSettingsTests.swift` (bestehenden Stable-JSON-Test auf `{"disabledActions":[],"gesturesEnabled":true,"launcherApps":{}}` anpassen).
- **Tests:** Default leer; Altdaten ohne Schlüssel behalten andere Felder; Round-Trip aller 8 Slots; stabiles JSON mit sortierten Schlüsseln; `[]`, `"x"`, `3`, `null` → Default, andere Felder bleiben; unbekannte Richtungsschlüssel verworfen; Eintrag mit leerer ID verworfen, übrige bleiben; `setLauncherApp` setzt/leert.
- **Verifikation:** Core + Mac.

### Task C4: `AppMenuRing`
- **Dateien:** `AppMenuRing.swift`, `AppMenuRingTests.swift`.
- **Tests:** `direction(at: center + iconCenterOffset(d)) == d` für alle 8; alle vier Ecken jedes Icon-Quadrats liefern dieselbe Richtung (beweist Übereinstimmung Zeichnen/Treffer); Icons überlappen nicht; innerhalb `innerRadius` und jenseits `outerRadius` → nil; nicht-endliche Eingabe → nil; Punkt exakt auf 22,5° → Hauptrichtung; `diameter == 224`.
- **Verifikation:** Core.

### Task C5: `AppMenuFeedback` und `AppMenuTracker`
- **Dateien:** `AppMenuFeedback.swift`, `AppMenuTracker.swift`, `AppMenuTrackerTests.swift` (aus `MenuTrackerTests` :38-61, :218-253, :289-352 portiert und angepasst).
- **Tests:** Öffnen mit leeren Apps/nicht-endlichem Zentrum bleibt zu; `open` zeigt Apps am Zentrum; geschlossener Tracker ignoriert Ereignisse; Primärklick auf belegten Slot wählt, schließt, schluckt Down und Up; Klick auf Lücke/Mitte/außen schließt ohne Auswahl und wird geschluckt; Rechts-/Mittelklick schließt und schluckt den ganzen Klick; Up ohne Down läuft durch, solange offen; Escape schließt und schluckt Down/Repeat/Up; verlorenes Escape-Up blockiert nächstes Öffnen nicht; `setApps` offen → `.hide`, Holds bleiben; `setApps` leer → nächstes `open` scheitert; `dismiss` behält Hold, `cancel` verwirft alles; veralteter Hold wird beim nächsten Down im geschlossenen Zustand gelöscht.
- **Verifikation:** Core.

### Task C6: Performance-Budget `AppMenuTracker`
- **Datei:** `AppMenuTrackerPerformanceTests.swift` (XCTest, Muster `MenuTrackerPerformanceTests.swift:1-7`).
- **Test:** `open` + Primär-Down/Up, 10 000 Durchläufe, Mittel < 1 µs (Budget 0,01 ms).
- **Verifikation:** Core.

### Task M1: `ApplicationPicker` und `LauncherAppReader`
- **Dateien:** `ApplicationPicker.swift`, `LauncherAppReaderTests.swift`, `project.yml` (Quelle eintragen).
- **Tests:** temporäres `X.app/Contents/Info.plist` mit ID → `LauncherApp(id, "X")`; ohne ID → nil; Nicht-Bundle → nil.
- **Verifikation:** Mac.

### Task M2: `AppLauncher`
- **Dateien:** `AppLauncher.swift`, `AppLauncherTests.swift`, `project.yml`.
- **Tests:** aufgelöste URL → `openApplication` genau einmal mit dieser URL; URL nil → `onUnavailable`, kein Open.
- **Verifikation:** Mac.

### Task M3: `LauncherIconCache`
- **Dateien:** `LauncherIconCache.swift`, `LauncherIconCacheTests.swift`, `project.yml`.
- **Tests:** `update` lädt jede neue ID einmal; wiederholtes `update` lädt nicht neu; entfernte ID fällt raus und lädt beim Wiederhinzufügen neu; unauflösbare ID → Fallback mit `isAvailable == false`; Miss in `icon(for:)` lädt lazy einmal.
- **Verifikation:** Mac.

### Task M4: `OverlayGeometry.menuCenter` und `AppMenuPanelLayout`
- **Dateien:** `OverlayGeometry.swift`, `AppMenuPanelLayout.swift`, `OverlayGeometryTests.swift`, `AppMenuPanelLayoutTests.swift`, `project.yml`.
- **Tests:** Zentrum unverändert, wenn das Panel passt; Klemmung an jeder Kante; zweiter Bildschirm mit negativem Ursprung; keine Bildschirme → Anker; Panelgröße 224×224; jeder `iconFrame` liegt im Panel und passt zu `ring.iconCenterOffset` mit y-Flip (oben über unten).
- **Verifikation:** Mac.

### Task M5: `AppMenuPresenter`, `AppMenuPanelController`, Test-Doubles
- **Dateien:** `AppMenuPresenter.swift`, `AppMenuPanelController.swift`, `AppMenuPanelControllerTests.swift`, `AppMenuTestDoubles.swift` (`RecordingAppMenuPresenter`, `RecordingAppMenuPanelSurface`, `FakeApplicationPicker`, `RecordingAppLauncher`), `project.yml`.
- **Tests:** show wird weitergereicht; hide nur wenn sichtbar; `.none` ruft nichts; zweites show ersetzt das erste.
- **Verifikation:** Mac.

### Task M6: `AppKitAppMenuPanelSurface`
- **Dateien:** `AppKitAppMenuPanelSurface.swift`, `AppKitAppMenuPanelSurfaceTests.swift`, `project.yml`.
- **Tests:** vor erstem show kein Panel; hide im Leerlauf sicher; show erzeugt click-through Panel 224×224; Panel wird wiederverwendet; leere Slots haben versteckte ImageViews, belegte sichtbare; nicht verfügbare Icons Alpha 0,45; gleiche Slots zweimal fragen den Cache nicht erneut (zählender Stub-Loader).
- **Verifikation:** Mac.

### Task M7: Umschalten im Event-Tap und `AppDelegate`
- **Dateien:** `MacGestureEventTap.swift`, `AppDelegate.swift`, `MacGestureEventTapMenuTests.swift` (aus der alten Liste :72-251 neu geschrieben).
- **Logik:** siehe Referenz oben. `AppDelegate`: `launcherIcons = LauncherIconCache()`; `menuPanel = AppMenuPanelController(surface: AppKitAppMenuPanelSurface(icons:))`; `applicationPicker`; beim Start `launcherIcons.update(for:)`, Tracker aus `settingsModel.settings.launcherApps`, `menuCenter: { AppKitAppMenuPanelSurface.center(for: $0) }`, `onMenuSelection` loggt (`privacy: .private`) und ruft `Task { @MainActor in launcher.launch(app) }`; `settingsModel.onChange` vergleicht mit `appliedLauncherApps` und ruft bei Änderung `launcherIcons.update` + `eventTap?.setLauncherApps`. Entfernen: `loadMenu()` (:151-166), `MacMenuActionPerformer` (:78), altes `onMenuSelection` (:86-89); Kommentar :69 anpassen.
- **Tests:** Öffnungsgeste zeigt bei `menuCenter(anchor)` und wird nicht an `onGesture` geliefert; keine Apps → öffnet nie; Profil-Bindung von ↓ wird geliefert; Linksklick auf Icon über `menuDecision` ruft `onMenuSelection` einmal und schluckt Down und Up; Klick außerhalb schließt ohne Auswahl; Escape, Recovery, `stop`, `dismiss`, Recording wie bisher; `setLauncherApps` im offenen Zustand blendet aus; Escape-Up-ohne-Down wird nicht geschluckt.
- **Verifikation:** Mac; danach **manuell auf echtem Mac** (CLAUDE.md).

### Task M8: `SettingsModel`-API
- **Dateien:** `SettingsModel.swift`, `SettingsModelTests.swift`.
- **Tests:** `setLauncherApp` persistiert im Storage, spiegelt, feuert `onChange`; Leeren funktioniert.
- **Verifikation:** Mac.

### Task M9a: `AppMenuSettingsPane`
- **Dateien:** `AppMenuSettingsPane.swift`, `AppMenuSettingsPaneTests.swift`, `project.yml`.
- **UI (Deutsch):** gruppiertes Form wie `GesturesSettingsPane.swift:23-53`. Kopfzeile: „Das App-Menü öffnet sich mit der Geste ↓ am Mauszeiger. Klicke eine App an, um sie zu starten.“; Hinweis, wenn „App-Menü öffnen“ deaktiviert ist (Verweis auf Tab „Gesten“). Pro Richtung eine Zeile (Pfeil-Badge wie `GesturesSettingsPane.swift:78-86`, Richtungsname z. B. „Oben“, „Oben rechts“): Icon (aus `LauncherIconCache`) + App-Name oder „Leer“; bei nicht gefundener App Zusatz „nicht gefunden“; Buttons „Auswählen…“ und „Entfernen“ (nur wenn belegt). `.invalid` → rote Meldung „Diese App hat keine Bundle-ID und kann nicht verwendet werden.“, nichts wird gespeichert. `static let` für Texte (Muster `GeneralSettingsPane.swift:8-9`), `directionTitle(_:)` für alle 8 Richtungen.
- **Tests:** layoutet ohne Apps, mit 8 Apps und mit deaktiviertem `openAppMenu` (NSHostingController, Muster `GesturesSettingsPaneTests.swift:9-22`); `directionTitle` deckt alle 8; `.picked` speichert in den Slot (FakeApplicationPicker); `.invalid` setzt die Meldung und speichert nichts; `.cancelled` ändert nichts.
- **Verifikation:** Mac.

### Task M9b: Tab verdrahten
- **Dateien:** `SettingsTab.swift`, `SettingsView.swift`, `SettingsTestDoubles.swift` (`makeTestSettingsDependencies()` mit `LauncherIconCache(loadIcon: { _ in nil }, fallbackIcon: { NSImage() })` und `FakeApplicationPicker()`), `AppDelegate.swift`, `SettingsTabTests.swift`.
- **Tests:** Tab-Reihenfolge; deutscher Titel „App-Menü“; SF Symbol existiert; Symbole eindeutig; bestehende Fenster-Tests grün.
- **Verifikation:** Mac.

### Task D1: Menü-Dateiladen löschen
- `Menus/default.json` (und Verzeichnis), `MenuFileStorage.swift`, `MenuFileStorageTests.swift`, `ShippedMenuTests.swift`; `project.yml`: Resource `../Menus` entfernen, Post-Build-Schleife auf `for path in Profiles; do`, Quellen entfernen. **Verifikation:** Mac.

### Task D2: Aktions-Performer löschen
- `MacMenuActionPerformer(+Tests)`, `MacSystemFunctionPerformer(+Tests)`, nur von ihnen genutzte Doubles in `MenuTestDoubles.swift`; `project.yml`. **Verifikation:** Mac.

### Task D3: Altes Panel löschen
- `MenuPresentation`, `MenuPresenter`, `MenuPanelController`, `AppKitMenuPanelSurface`, `MenuPanelLayout` samt Tests, `MenuTestDoubles.swift`; `project.yml`. **Verifikation:** Mac.

### Task D4: Core-Decoder löschen
- `MenuDecoder`, `MenuLoader`, `MenuLoadError` samt Tests, `MenuFixtures/`, `Package.swift` (`.copy("MenuFixtures")` entfernen), `Scripts/generate_fixtures.swift` prüfen, Kommentar `JSONValue.swift:3` → „Used by `ProfileDecoder`“. **Verifikation:** Core + Mac.

### Task D5: Alten Core-Tracker löschen
- `MenuTracker(+Tests, +PerformanceTests)`; `MenuEventDisposition` nach `AppMenuFeedback.swift` verschieben; `MenuFeedback.swift` löschen. **Verifikation:** Core + Mac.

### Task D6: Alte Core-Typen löschen
- `MenuLayout.swift`, `MenuLayoutTests.swift`, `MenuAction.swift`, `SystemFunction.swift`. **Verifikation:** Core + Mac.

### Task X1: Dokumentation
- `README.md` (englisch): Tabs Allgemein, Gesten, App-Menü, Berechtigungen (:9, :16-17, :19); `Menus/` entfernen (:50); :100; Abschnitt „App menu“ (:205-251) neu: Öffnen mit ↓, Klick, Schließen (Escape, Klick daneben, andere Taste), leere Slots, Einstellungen, nicht installierte Apps, Datenschutz (nur Bundle-ID und Name lokal gespeichert, kein Netzwerk).
- `gesto_features.md` (deutsch): :109-114, :126, :139 neu.
- Rest-Referenzen: `grep -rn "menu.json\|Menus/\|SystemFunction\|MenuLoader" /Users/paul/projects/Gesto --include='*.swift' --include='*.md' --include='*.yml'` findet außerhalb `tasks/` nichts.
- Memory `phase4-menu-decisions.md` auf App-Starter aktualisieren.
- **Verifikation:** Core + Mac + grep.

## Risiken / Prüfung auf echtem Mac (blockiert GO, nicht den Plan)

- `openApplication(activates: true)` aus dem nie aktiven LSUIElement-Prozess holt eine bereits laufende App unter macOS 14+ eventuell nicht nach vorn. Fallback in `WorkspaceAppLauncher.openApplication`: im Completion-Handler (auf Main Actor) `runningApp.activate()`; Seam bleibt gleich.
- Rechtsklick bei offenem Menü wird geschluckt (schließt nur); eine neue Geste startet erst danach.
- Manuelle Checkliste: ↓ öffnet Ring am Zeiger (auch am Bildschirmrand und auf zweitem Display); Klick auf jedes der 8 Icons startet/aktiviert die App (laufende, nicht laufende, versteckte); Klick auf Lücke/Mitte/außen schließt; Escape, Escape mit ⌘, andere Maustaste; App-Wechsel schließt; Einstellungen: App wählen/entfernen, nicht installierte App; Schalter „App-Menü öffnen“ aus → ↓ tut nichts; keine Apps → ↓ öffnet nichts (Log-Warnung).
