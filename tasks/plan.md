# Plan: Neue Einstellungen nach dem Vorbild Gestura (#95) + Fallback ohne Liquid Glass (#40)

Stand: 2026-11-18. Grundlage: Interview mit dem Auftraggeber (siehe „Abgestimmte Anforderungen“) und Architektur-Blueprint des `code-architect`.

## Kontext

Gesto-Einstellungen heute: 6 Reiter als reine Symbole in einem segmentierten Toolbar-Picker (`GestoMac/Sources/GestoMac/SettingsView.swift:147-165`), feste Größe 760×540, jeder Bereich ein `Form(.grouped)`. Gestura (Browser-Erweiterung, github.com/PPP01/Gestura, nur Referenz, kein Code übernommen) wirkt besser durch:

1. benannte Seitenleiste mit Symbolen → Orientierung,
2. Abschnittsköpfe mit Akzentsymbol,
3. einheitliche Zeilen (Titel, Untertitel, Bedienelement rechts),
4. abhängige Optionen in einem eingerückten Unterfeld, nur sichtbar bei aktivem Schalter,
5. ↺ nur bei Abweichung vom Standard,
6. Gesten als Karten im Raster.

## Abgestimmte Anforderungen (Interview 2026-11-18, ersetzt das in #95 verlangte Klärungsgespräch)

| Thema | Entscheidung |
|---|---|
| Navigation | Seitenleiste (Symbol + Name) + ein Bereich je Eintrag, wie die Systemeinstellungen. Keine lange Einzelseite, keine Toolbar-Reiter. |
| Gliederung | Allgemein (Gesten an/aus, Anmeldestart, Tutorial) · **Darstellung** (neu: Hilfeleiste, Liquid Glass) · Gesten · Apps · App-Menü · Gesperrt · Berechtigungen |
| Optik | Nativ (Form grouped, Systemfarben, Systemschrift) + Abschnittsköpfe mit Akzentsymbol |
| Zeilen | Titel + Untertitel, Bedienelement rechts. Abhängige Optionen eingerückt im getönten Unterfeld, nur sichtbar bei aktivem Elternschalter. |
| ↺ | Nur sichtbar bei Abweichung vom Standard: Allgemein + Darstellung (Gesten erkennen, Hilfeleiste als Gruppe, Liquid Glass) sowie Gestenkarten. Nicht an Abschnittsköpfen, nicht an App-Profilen. Kein „Erweitert“-Schalter. |
| Gesten-Raster | Karte: Pfeile + Name („Hoch, dann links“), darunter Aktionsmenü. Der An/Aus-Schalter wandert als „Deaktiviert“ ins Menü. Ecke: ↺ bei geänderter oder entfernter Standardgeste, sonst ✕. Letzte Karte „+ Neue Geste“. |
| Umfang | Alles in einem Plan / PR |
| macOS | Mindestversion bleibt 14. Kein macOS-14-Gerät: Prüfung per CI (macOS 15 + latest) und Code-Audit. Der manuelle 14-Test bleibt in #40 offen. |
| Abnahme | Screenshots hell/dunkel je Bereich auf macOS 26 und 15. VoiceOver + Tastatur für Seitenleiste und Raster. Kein Mehrverbrauch (RSS mit offenem Fenster vorher/nachher). Keine eigenen Animationen/Timer, Bewegung reduzieren wird beachtet. |

## Architekturentscheidung

- **`NavigationSplitView(columnVisibility: .constant(.all))`**
  - Sidebar: `List(selection:)` mit `.listStyle(.sidebar)`, Breite 190.
  - Detail: die bestehende Lazy-Mount-`ZStack` (`SettingsPaneHost` + `settingsPaneActivity`), unverändert.
  - Weil die Spaltensichtbarkeit konstant ist, lässt sich die Sidebar nicht einklappen.
  - Auf macOS 14/15 zeichnet das System die klassische Sidebar, auf 26 automatisch Liquid Glass, ohne eigenen Glas-Aufruf (#40).
- **Fenster:** `.fullSizeContentView`, transparente Titelleiste, keine Toolbar-Bridging mehr, Größe 860×600, Autosave-Name bleibt.
- **Gemeinsame Komponenten** in `SettingsComponents.swift`: `SettingsSectionHeader`, `SettingsRow`, `SettingsSubPanel`, `SettingsResetButton`.
- **Reset-Logik** rein im Core: `ResettableSetting` (`isModified(in:)`, `reset(in:)`). `SettingsModel` bekommt nur dünne Wrapper.
- **Gesten-Raster**
  - Logik im `GlobalBindingsSettingsModel` (`Card`, `ActionMenuItem`, `CardCornerAction`, `selectMenuItem`, `performCornerAction`), die Views sind reines Layout.
  - `BindingRowView` bleibt, weil der Apps-Bereich ihn nutzt (`AppsSettingsPane.swift:201,230`).
- **Lesbare Gestennamen** in `GesturePresentation` (GestoMac): Deutsche UI-Texte bleiben aus dem Core (`TutorialPresentation.swift:3`).
- **Verworfen**
  - Eigene `HStack`-Sidebar: Material und macOS-26-Look müssten von Hand nachgebaut werden. Bleibt Notfall-Fallback, siehe Risiken.
  - `TabView(.sidebarAdaptable)`: erst ab macOS 15.
  - Gestennamen im Core.
  - Gesten-Bereich als `ScrollView`.

## Konventionen für alle Tasks

- **Branch:** `feat/95-settings-redesign`.
  - Basis ist `main`, sofern `fix/ci-macos-15-settings-view-tests` bereits gemerged ist.
  - Sonst als Basis `fix/ci-macos-15-settings-view-tests` nehmen.
  - Vor dem ersten Commit prüfen, dass `git config user.email` die noreply-Adresse ist.
- **Sprache:** Code, Bezeichner, Kommentare und Testnamen auf Englisch. UI-Texte auf Deutsch als `static let` am View/Model (Tests referenzieren sie).
- **Tests:** Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`). Neue GestoMac-Tests wie die bestehenden mit `@MainActor` und `@testable import Gesto` (Kopf einer bestehenden Testdatei übernehmen, z. B. `GestoMac/Tests/GestoMacTests/GeneralSettingsPaneTests.swift`).
- **Neue Datei in `GestoMac/Sources/GestoMac/`:**
  - zusätzlich unter `targets.GestoMacTests.sources` in `GestoMac/project.yml` als `- path: Sources/GestoMac/<Datei>.swift` eintragen,
  - danach `xcodegen generate`.
  - Neue Testdateien unter `Tests/GestoMacTests` werden per Ordner automatisch erfasst (nur `xcodegen generate`).
- **Verboten:** `withAnimation`, `Timer`, `@unchecked Sendable`, `nonisolated(unsafe)`, Warnungen stehen lassen, Tests löschen ohne Ersatz.
- **Verifikationsbefehle:**
  - **CORE:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
  - **MAC:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test`
  - **MAC-SUITE:** wie MAC, zusätzlich `-only-testing:GestoMacTests/<SuiteStructName>`. Nur zum schnellen Iterieren; jeder Task endet mit MAC.
- Ein Commit pro Task, Imperativ, Englisch.

---

### Task 1 (erledigt): Core-Typ `ResettableSetting`

- **Zweck & Ziel:** Reine, testbare Logik, ob eine Einstellung aus Allgemein/Darstellung vom Standard abweicht, und wie man sie einzeln zurücksetzt.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/ResettableSetting.swift`
  - Testdatei: `GestoCore/Tests/GestoCoreTests/ResettableSettingTests.swift`
- **Imports:** keine im Source (kein Foundation nötig). Test: `import Testing`, `@testable import GestoCore`.
- **Schnittstelle:**
```swift
/// Settings of the "Allgemein" and "Darstellung" panes that can be reset one by one (issue #95).
public enum ResettableSetting: CaseIterable, Hashable, Sendable {
    /// `GestoSettings.gesturesEnabled`.
    case gesturesEnabled
    /// `showsHelpBarOnActivation` and `helpBarDurationSeconds` as one group.
    case helpBar
    /// `GestoSettings.liquidGlassEnabled`.
    case liquidGlass

    /// `true` if any field of this setting differs from `GestoSettings.default`.
    public func isModified(in settings: GestoSettings) -> Bool
    /// Sets exactly this setting's fields to `GestoSettings.default`; other fields stay. Idempotent.
    public func reset(in settings: inout GestoSettings)
}
```
- **Logik:**
  1. `let d = GestoSettings.default`.
  2. `isModified`:
     - `.gesturesEnabled`: `settings.gesturesEnabled != d.gesturesEnabled`
     - `.helpBar`: `settings.showsHelpBarOnActivation != d.showsHelpBarOnActivation || settings.helpBarDurationSeconds != d.helpBarDurationSeconds`
     - `.liquidGlass`: `settings.liquidGlassEnabled != d.liquidGlassEnabled`
  3. `reset`:
     - `.gesturesEnabled`: Feld = Default.
     - `.helpBar`: `settings.showsHelpBarOnActivation = d.showsHelpBarOnActivation` und `settings.setHelpBarDuration(seconds: d.helpBarDurationSeconds)`. Vorher die Signatur in `GestoSettings.swift:154-160` nachlesen und exakt diese Methode verwenden.
     - `.liquidGlass`: Feld = Default.
- **Randfälle:** Reset auf bereits Default-Werte ändert nichts (Gleichheit). Andere Felder (`disabledActions`, `launcherApps`, `globalBindingOverrides` …) bleiben unberührt.
- **Tests (`@Suite struct ResettableSettingTests`):**
  1. `defaultIsNotModified`: Für jeden Fall ist `isModified(in: .default) == false`.
  2. `gesturesEnabledChangeMarksOnlyItsCase`: `gesturesEnabled = false` → nur `.gesturesEnabled` ist modified.
  3. `helpBarActivationChangeMarksHelpBar`: `showsHelpBarOnActivation = false` → nur `.helpBar`.
  4. `helpBarDurationChangeMarksHelpBar`: `setHelpBarDuration(seconds: 9)` → nur `.helpBar`.
  5. `liquidGlassChangeMarksOnlyItsCase`.
  6. `helpBarResetRestoresBothFields`: beide Felder geändert → nach Reset beide Default und `isModified == false`.
  7. `resetKeepsOtherFields`: alle drei geändert + `disabledActions` nicht leer → `reset(.helpBar)` lässt `gesturesEnabled`, `liquidGlassEnabled` und `disabledActions` unverändert.
  8. `resetIsIdempotent`: zweimal Reset ergibt denselben Wert.
  9. `allCasesOrder`: `ResettableSetting.allCases == [.gesturesEnabled, .helpBar, .liquidGlass]`.
  10. `storeResetOnDefaultsDoesNotNotify`: `SettingsStore` mit In-Memory-Storage nach dem Muster in `GestoCore/Tests/GestoCoreTests/SettingsStoreTests.swift`. `store.update { ResettableSetting.helpBar.reset(in: &$0) }` löst kein `onChange` aus und speichert nichts.
- **Verifikation:** CORE
- **Akzeptanzkriterien:**
  - [ ] Signaturen exakt wie oben
  - [ ] 10 Tests grün, `PlatformPurityTests` grün
  - [ ] keine Warnungen

### Task 2 (erledigt): `SettingsModel`-Wrapper für Reset

- **Zweck & Ziel:** UI kann `isModified`/`reset` beobachtbar nutzen.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/SettingsModel.swift`
  - Test: `GestoMac/Tests/GestoMacTests/SettingsModelTests.swift` (anhängen)
- **Schnittstelle** (im Klassenrumpf neben den bestehenden Properties, `@MainActor` wie die Klasse):
```swift
/// `true` if the setting differs from its default (issue #95). Reads the observed mirror.
func isModified(_ setting: ResettableSetting) -> Bool { setting.isModified(in: settings) }
/// Resets one setting to its default through the store (issue #95).
func reset(_ setting: ResettableSetting) { store.update { setting.reset(in: &$0) } }
```
  Vorher prüfen, dass die Properties `settings` und `store` so heißen (`SettingsModel.swift:27-50`). Andernfalls die vorhandenen Namen verwenden.
- **Tests** (bestehendes Fixture-Muster der Datei verwenden):
  1. `isModifiedReflectsMirror`: `model.helpBarDurationSeconds = 9` → `model.isModified(.helpBar)`.
  2. `resetPersistsAndClearsModified`: Liquid Glass aus → `reset(.liquidGlass)` → `liquidGlassEnabled == true`, Storage enthält den neuen Wert, `onChange` genau einmal, `isModified(.liquidGlass) == false`.
  3. `resetOnDefaultDoesNotNotify`.
- **Verifikation:** MAC-SUITE `SettingsModelTests`, dann MAC
- **Akzeptanzkriterien:**
  - [ ] 3 neue Tests grün
  - [ ] alle bestehenden grün

### Task 3 (erledigt): Lesbare Gestennamen

- **Zweck & Ziel:** Text „Hoch, dann links“ für die Karten.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/GesturePresentation.swift`
  - Test: `GestoMac/Tests/GestoMacTests/GesturePresentationTests.swift` (anlegen, falls nicht vorhanden; sonst anhängen)
- **Schnittstelle** (bestehende `name(for:)` und `accessibilityLabel(for:)` bleiben unverändert):
```swift
/// "hoch", "runter", "links", "rechts" (card titles, issue #95).
static func word(for direction: Direction) -> String
/// "Hoch, dann links" for ↑←; "Hoch" for ↑; "Keine Geste" for `Gesture.empty`.
static func readableName(for gesture: Gesture) -> String
static let emptyGestureName = "Keine Geste"
```
- **Logik:**
  1. `word`: `.up` → "hoch", `.down` → "runter", `.left` → "links", `.right` → "rechts".
  2. `readableName`:
     - `guard !gesture.isEmpty else { return emptyGestureName }`
     - `let words = gesture.directions.map(word(for:))`
     - Ergebnis: `words.joined(separator: ", dann ")`, wobei das erste Zeichen des Gesamtstrings großgeschrieben wird (`prefix(1).uppercased() + dropFirst()`).
- **Tests:**
  - `↑` → "Hoch"
  - `↑←` → "Hoch, dann links"
  - `↓→↑` → "Runter, dann rechts, dann hoch"
  - empty → "Keine Geste"
  - jede `Direction` hat ein nicht leeres Wort
  - Gesten wie in bestehenden Tests konstruieren (Initializer in `GestoCore/Sources/GestoCore/Gesture.swift` nachlesen)
- **Verifikation:** MAC
- **Akzeptanzkriterien:**
  - [ ] Tests grün
  - [ ] bestehende `accessibilityLabel` unverändert

### Task 4 (erledigt): Gemeinsame Einstellungs-Komponenten

- **Zweck & Ziel:** Einheitlicher Abschnittskopf, Zeile, Unterfeld und ↺-Knopf für alle Bereiche.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/SettingsComponents.swift`
  - Ändern: `GestoMac/project.yml` (Datei in `GestoMacTests.sources` eintragen)
  - Test: `GestoMac/Tests/GestoMacTests/SettingsComponentsTests.swift`
- **Imports:** `import SwiftUI`. Test: zusätzlich `import AppKit`.
- **Schnittstellen:**
```swift
/// Accent-colored SF Symbol + title as a `Section` header (issue #95).
struct SettingsSectionHeader: View {
    let title: String
    let systemImage: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(title).font(.headline)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Title (optional leading symbol, optional ↺), secondary subtitle below, control right-aligned.
struct SettingsRow<Control: View>: View {
    let title: String
    let subtitle: String?
    let systemImage: String?
    let systemImageColor: Color
    /// `nil` hides the ↺ entirely (not in the view tree, so not focusable or announced).
    let reset: (@MainActor () -> Void)?
    let control: Control

    init(
        _ title: String,
        subtitle: String? = nil,
        systemImage: String? = nil,
        systemImageColor: Color = .accentColor,
        reset: (@MainActor () -> Void)? = nil,
        @ViewBuilder control: () -> Control
    )
    // body:
    // HStack(alignment: .center, spacing: 12) {
    //   VStack(alignment: .leading, spacing: 2) {
    //     HStack(spacing: 4) {
    //       if let systemImage { Image(systemName: systemImage).foregroundStyle(systemImageColor).accessibilityHidden(true) }
    //       Text(title).font(.body.weight(.medium))
    //       if let reset { SettingsResetButton(settingTitle: title, action: reset) }
    //     }
    //     if let subtitle { Text(subtitle).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    //   }
    //   Spacer(minLength: 12)
    //   control.labelsHidden()
    // }
    // .accessibilityElement(children: .contain)
}

/// Indented, tinted panel for options that depend on a parent switch. Callers show it only
/// while the parent is on (`if`), never just disabled (issue #95).
struct SettingsSubPanel<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content)
    // body: content.padding(10)
    //   .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    //   .padding(.leading, 20)
}

/// "↺" next to a modified setting's title (issue #95).
struct SettingsResetButton: View {
    let settingTitle: String
    let action: @MainActor () -> Void
    static let systemImage = "arrow.counterclockwise"
    static let helpText = "Auf Standard zurücksetzen"
    /// "\(settingTitle) auf Standard zurücksetzen"
    static func accessibilityLabel(settingTitle: String) -> String
    // body: Button(action: action) { Image(systemName: Self.systemImage) }
    //   .buttonStyle(.borderless).help(Self.helpText)
    //   .accessibilityLabel(Self.accessibilityLabel(settingTitle: settingTitle))
}
```
- **Randfälle:**
  - Kein `withAnimation`.
  - Untertitel dürfen umbrechen (bestehende Hinweistexte werden nicht gekürzt).
  - Symbole müssen in SF Symbols 5 (macOS 14) existieren.
- **Tests (`@MainActor @Suite struct SettingsComponentsTests`):**
  1. `resetAccessibilityLabel`: `accessibilityLabel(settingTitle: "Liquid Glass verwenden") == "Liquid Glass verwenden auf Standard zurücksetzen"`.
  2. `resetSymbolExists`: `NSImage(systemSymbolName: SettingsResetButton.systemImage, accessibilityDescription: nil) != nil`.
  3. `rowLaysOutWithAndWithoutReset`: `NSHostingView(rootView: Form { SettingsRow("A", subtitle: "B") { Toggle("A", isOn: .constant(true)) }; SettingsRow("A", reset: {}) { Toggle("A", isOn: .constant(true)) } }.formStyle(.grouped))` → `fittingSize.height > 0`.
  4. `subPanelLaysOut`: analog mit `SettingsSubPanel { Text("x") }`.
  5. `headerLaysOut`: analog mit `Section(header: SettingsSectionHeader(title: "T", systemImage: "gearshape")) { Text("x") }`.
- **Verifikation:** MAC (inkl. `xcodegen generate`)
- **Akzeptanzkriterien:**
  - [ ] Datei in project.yml eingetragen
  - [ ] 5 Tests grün
  - [ ] keine Warnungen

### Task 5 (erledigt): Neuer Bereich „Darstellung“

- **Zweck & Ziel:** Hilfeleiste und Liquid Glass in einen eigenen Bereich, mit Zeilen, Unterfeld und ↺.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/AppearanceSettingsPane.swift`
  - Ändern: `GestoMac/project.yml` (Eintrag in `GestoMacTests.sources`)
  - Test: `GestoMac/Tests/GestoMacTests/AppearanceSettingsPaneTests.swift`
- **Imports:** `import GestoCore`, `import SwiftUI`.
- **Schnittstelle:**
```swift
/// "Darstellung" pane (issue #95): help bar on app activation (#29) and duration (#28), Liquid Glass (#38).
struct AppearanceSettingsPane: View {
    @Bindable var settings: SettingsModel
    /// `false` before macOS 26: the Liquid Glass switch stays visible but disabled (issue #38).
    var isLiquidGlassSupported: Bool = OverlayMaterial.isLiquidGlassSupported

    // Moved verbatim (same values) from GeneralSettingsPane:
    static let helpBarOnActivationTitle = "Hilfeleiste beim App-Wechsel zeigen"
    static let helpBarHint = "So lange bleibt die Hilfeleiste am unteren Bildschirmrand stehen. Ein Klick schließt sie früher."
    static let liquidGlassTitle = "Liquid Glass verwenden"
    static let liquidGlassHint = "Gilt für die Hilfeleiste und das App-Menü."
    static let liquidGlassUnsupportedHint = "Erfordert macOS 26 oder neuer"
    static func liquidGlassHint(isSupported: Bool) -> String       // unchanged logic
    static func durationText(seconds: Int) -> String               // unchanged logic

    // New:
    static let helpBarSectionTitle = "Hilfeleiste"
    static let helpBarSectionSymbol = "rectangle.bottomthird.inset.filled"
    static let materialSectionTitle = "Material"
    static let materialSectionSymbol = "drop"
    static let helpBarOnActivationSubtitle = "Zeigt nach jedem App-Wechsel die Gesten der aktiven App."
    static let durationTitle = "Anzeigedauer"
    /// ↺ for Liquid Glass only where the switch is usable.
    static func showsLiquidGlassReset(isSupported: Bool, isModified: Bool) -> Bool { isSupported && isModified }
}
```
- **Body (exakt so aufbauen):**
```swift
Form {
    Section {
        SettingsRow(
            Self.helpBarOnActivationTitle,
            subtitle: Self.helpBarOnActivationSubtitle,
            reset: settings.isModified(.helpBar) ? { settings.reset(.helpBar) } : nil
        ) {
            Toggle(Self.helpBarOnActivationTitle, isOn: $settings.showsHelpBarOnActivation)
                .toggleStyle(.switch)
        }
        if settings.showsHelpBarOnActivation {
            SettingsSubPanel {
                SettingsRow(Self.durationTitle, subtitle: Self.helpBarHint) {
                    HStack(spacing: 6) {
                        Text(Self.durationText(seconds: settings.helpBarDurationSeconds))
                            .monospacedDigit()
                        Stepper(
                            Self.durationText(seconds: settings.helpBarDurationSeconds),
                            value: $settings.helpBarDurationSeconds,
                            in: GestoSettings.helpBarDurationRange
                        )
                        .labelsHidden()
                    }
                }
            }
        }
    } header: {
        SettingsSectionHeader(title: Self.helpBarSectionTitle, systemImage: Self.helpBarSectionSymbol)
    }
    Section {
        SettingsRow(
            Self.liquidGlassTitle,
            subtitle: Self.liquidGlassHint(isSupported: isLiquidGlassSupported),
            reset: Self.showsLiquidGlassReset(isSupported: isLiquidGlassSupported, isModified: settings.isModified(.liquidGlass))
                ? { settings.reset(.liquidGlass) } : nil
        ) {
            Toggle(Self.liquidGlassTitle, isOn: isLiquidGlassSupported ? $settings.liquidGlassEnabled : .constant(false))
                .toggleStyle(.switch)
                .disabled(!isLiquidGlassSupported)
        }
    } header: {
        SettingsSectionHeader(title: Self.materialSectionTitle, systemImage: Self.materialSectionSymbol)
    }
}
.formStyle(.grouped)
```
- **Hinweis:** `GeneralSettingsPane` bleibt in diesem Task unverändert. Die Statics existieren vorübergehend doppelt; Task 6 entfernt sie dort.
- **Tests (`@MainActor @Suite struct AppearanceSettingsPaneTests`):**
  - Aus `GeneralSettingsPaneTests` 1:1 übernehmen, mit `AppearanceSettingsPane.` statt `GeneralSettingsPane.`: `durationText` Singular/Plural, die Titel, `liquidGlassHint(isSupported:)` beide Fälle, Layout mit und ohne Liquid-Glass-Unterstützung (Präferenz wird nicht verändert).
  - Neu:
    - `showsLiquidGlassReset` Wahrheitstabelle (4 Fälle)
    - Layout mit `showsHelpBarOnActivation` true und false (`NSHostingView(...).fittingSize.height > 0`)
    - beide Abschnittssymbole existieren (`NSImage(systemSymbolName:)`)
    - die Höhe mit `showsHelpBarOnActivation = false` ist kleiner als mit `true`, d. h. das Unterfeld ist ausgeblendet
- **Verifikation:** MAC
- **Akzeptanzkriterien:**
  - [ ] Pane kompiliert und alle Tests grün
  - [ ] keine Animation

### Task 6 (erledigt): Tab „Darstellung“ einhängen, Allgemein verschlanken

- **Zweck & Ziel:** Neue Reihenfolge der Bereiche. Allgemein enthält nur noch Gesten an/aus, Anmeldung und Tutorial im neuen Zeilenlayout.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/SettingsTab.swift`, `GestoMac/Sources/GestoMac/SettingsView.swift` (nur der Host-Fall), `GestoMac/Sources/GestoMac/GeneralSettingsPane.swift`
  - Tests: `GestoMac/Tests/GestoMacTests/SettingsTabTests.swift`, `GestoMac/Tests/GestoMacTests/GeneralSettingsPaneTests.swift`
- **`SettingsTab`:**
  - Fälle in genau dieser Reihenfolge: `general, appearance, gestures, apps, appMenu, blocked, permissions`.
  - `appearance`: Titel `"Darstellung"`, Symbol `"paintbrush"`. Alle anderen Titel und Symbole bleiben.
  - In `SettingsTabSelection` ergänzen:
```swift
/// Adapter for `List(selection:)`, which needs an optional. `nil` (deselect) keeps the current tab.
var sidebarTab: SettingsTab? {
    get { tab }
    set { if let newValue { tab = newValue } }
}
```
- **`SettingsPaneHost.body`:**
  - neuer Fall `case .appearance: AppearanceSettingsPane(settings: dependencies.settings)`
  - Kommentar „Plug-in point …“ um „#95 (appearance)“ ergänzen
- **`GeneralSettingsPane`:**
  - Entfernen: die Hilfeleisten- und Liquid-Glass-Sections, die Property `isLiquidGlassSupported` und die nach Darstellung verschobenen Statics (`helpBarOnActivationTitle`, `helpBarHint`, `liquidGlass*`, `liquidGlassHint(isSupported:)`, `durationText`).
  - Doc-Kommentar anpassen: „"Allgemein" tab: pause gestures, launch at login (issue #50) and restarting the tutorial (issue #103). Help bar and Liquid Glass moved to `AppearanceSettingsPane` (issue #95).“
  - Neue Statics:
```swift
static let gesturesSectionTitle = "Gesten"
static let gesturesSectionSymbol = "hand.draw"
static let gesturesToggleTitle = "Gesten erkennen"
static let loginSectionTitle = "Anmeldung"
static let loginSectionSymbol = "power"
static let launchAtLoginTitle = "Bei Anmeldung starten"
static let tutorialSectionSymbol = "graduationcap"
static let restartTutorialButton = "Starten"
```
  - Body:
```swift
Form {
    Section {
        SettingsRow(
            Self.gesturesToggleTitle,
            subtitle: Self.gesturesHint,
            reset: settings.isModified(.gesturesEnabled) ? { settings.reset(.gesturesEnabled) } : nil
        ) {
            Toggle(Self.gesturesToggleTitle, isOn: $settings.gesturesEnabled).toggleStyle(.switch)
        }
    } header: { SettingsSectionHeader(title: Self.gesturesSectionTitle, systemImage: Self.gesturesSectionSymbol) }
    Section {
        SettingsRow(Self.launchAtLoginTitle) {
            Toggle(Self.launchAtLoginTitle, isOn: $launchAtLogin.isEnabled).toggleStyle(.switch)
        }
        // unchanged: needsApproval hint + "Anmeldeobjekte öffnen …" button, errorMessage in red
    } header: { SettingsSectionHeader(title: Self.loginSectionTitle, systemImage: Self.loginSectionSymbol) }
    Section {
        SettingsRow(Self.restartTutorialTitle, subtitle: Self.restartTutorialHint) {
            Button(Self.restartTutorialButton) { startTutorial() }
                .accessibilityLabel(Self.restartTutorialTitle)
        }
    } header: { SettingsSectionHeader(title: Self.tutorialSectionTitle, systemImage: Self.tutorialSectionSymbol) }
}
.formStyle(.grouped)
```
  - Launch at login bekommt **kein** ↺: Das ist Systemzustand ohne Default in `GestoSettings`.
- **Tests:**
  - `SettingsTabTests`:
    - Reihenfolge `[.general, .appearance, .gestures, .apps, .appMenu, .blocked, .permissions]`
    - Titel inkl. „Darstellung“
    - neuer Test `sidebarTabNilKeepsTab` (`sidebarTab = nil` → `tab` unverändert)
    - neuer Test `sidebarTabSetsTab` (`sidebarTab = .apps` → `tab == .apps`)
    - Symboltest um `paintbrush` ergänzen, falls ein Symboltest existiert
  - `GeneralSettingsPaneTests`:
    - Die nach Task 5 verschobenen Tests hier entfernen (sie existieren in `AppearanceSettingsPaneTests`).
    - Die übrigen Tests behalten.
    - Neu: Tests für die neuen Statics und dass alle Abschnittssymbole existieren.
    - Den bestehenden Layout-Test an die neue Signatur anpassen: ohne `isLiquidGlassSupported`-Parameter.
  - `grep -rn "GeneralSettingsPane\.\(helpBar\|liquidGlass\|durationText\)" GestoMac` muss leer sein.
- **Verifikation:** MAC. `SettingsWindowTests.everyPaneLaysOut` und `SettingsViewTests` decken `.appearance` automatisch über `allCases` ab.
- **Akzeptanzkriterien:**
  - [ ] 7 Fälle in der richtigen Reihenfolge
  - [ ] alle Tests grün
  - [ ] Tour-Tests (`TutorialAppMenuStepTests`) grün

### Task 7 (erledigt): Seitenleiste und Fenster

- **Zweck & Ziel:** Der segmentierte Toolbar-Picker wird durch eine Sidebar ersetzt. Das Fenster bekommt das passende Format.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/SettingsView.swift`, `GestoMac/Sources/GestoMac/SettingsWindow.swift`
  - Tests: `GestoMac/Tests/GestoMacTests/SettingsViewTests.swift`, `GestoMac/Tests/GestoMacTests/SettingsWindowTests.swift`, `GestoMac/Tests/GestoMacTests/AppsSettingsPaneTests.swift`
- **`SettingsView` (Konstanten):**
  - entfernen: `tabPickerLabel`
  - neu bzw. geändert:
```swift
/// VoiceOver name of the sidebar.
static let sidebarLabel = "Bereich"
static let sidebarWidth: CGFloat = 190
static let windowWidth: CGFloat = 860
static let windowHeight: CGFloat = 600
/// Width left for a pane next to the sidebar.
static var detailWidth: CGFloat { windowWidth - sidebarWidth }
/// Identifier of each pane's `NSHostingView`, so tests can find them among the split view's own hosting views.
static let paneIdentifier = NSUserInterfaceItemIdentifier("GestoSettingsPane")
```
- **`SettingsView.body`:**
```swift
NavigationSplitView(columnVisibility: .constant(.all)) {
    List(SettingsTab.allCases, selection: $selection.sidebarTab) { tab in
        Label(tab.title, systemImage: tab.systemImage)
    }
    .listStyle(.sidebar)
    .accessibilityLabel(Self.sidebarLabel)
    .navigationSplitViewColumnWidth(Self.sidebarWidth)
} detail: {
    ZStack {
        ForEach(SettingsTab.allCases) { tab in
            if Self.isPaneMounted(tab, visited: visitedTabs, selected: selection.tab) {
                SettingsPaneHost(tab: tab, dependencies: dependencies)
                    .equatable()
                    .settingsPaneActivity(tab == selection.tab)
            }
        }
    }
}
.frame(width: Self.windowWidth, height: Self.windowHeight)
.onChange(of: selection.tab) { old, new in   // unchanged
    let updated = Self.visiting(visitedTabs, from: old, to: new)
    if updated != visitedTabs { visitedTabs = updated }
}
```
  - Das äußere `.padding()` und `.toolbar { … }` samt Kommentar entfallen.
  - `SettingsPaneContainer.makeNSView`: nach dem Erzeugen `host.identifier = SettingsView.paneIdentifier`.
  - `SettingsPaneHost`: `.apps` liefert `AppsSettingsPane(...).padding()`, damit die bisher äußere Padding erhalten bleibt. Alle anderen Fälle bleiben ohne Padding.
  - Der Doc-Kommentar über `SettingsView` lautet: „Root of the settings window: a sidebar with one entry per `SettingsTab` and the selected pane (issue #95).“
- **`AppKitSettingsWindow.init`:**
  - `hosting.sceneBridgingOptions = [.toolbars]` → `hosting.sceneBridgingOptions = []` (Kommentar: „No toolbar since the sidebar replaced the tab switcher (issue #95).“)
  - `window.styleMask = [.titled, .closable, .fullSizeContentView]`
  - neu: `window.titlebarAppearsTransparent = true`
  - Kommentar bei `titleVisibility = .hidden` anpassen: „The sidebar reaches under the transparent title bar; the title stays set for VoiceOver and Mission Control.“
  - Alles andere bleibt.
- **Tests (zuerst anpassen, dann implementieren):**
  - `SettingsViewTests`: Alle Stellen, die per `String(describing: type(of:)).contains("NSHostingView")` zählen (Zeilen ~126, 136, 169), filtern zusätzlich auf `$0.identifier == SettingsView.paneIdentifier`. Die erwarteten Anzahlen bleiben so, wie sie für die Panes gemeint sind.
  - `SettingsWindowTests`:
    - Der Style-Mask-Test erwartet `[.titled, .closable, .fullSizeContentView]` und `titlebarAppearsTransparent == true`.
    - Der Toolbar-Bridging-Test wird ersetzt (nicht ersatzlos gelöscht) durch `bridgesNoToolbar`: `sceneBridgingOptions.isEmpty` bzw. `window.toolbar == nil`. Kommentar: Das Feature wurde mit #95 entfernt.
  - neu: `detailWidthIsWindowMinusSidebar`.
  - `AppsSettingsPaneTests`: Die Rahmen nutzen `SettingsView.detailWidth` statt `SettingsView.windowWidth`. Die Höhe bleibt `windowHeight`.
  - Unverändert grün bleiben müssen `switchingBetweenVisitedTabsDoesNotRebuildHostBody`, `closingReleasesVisitedPaneModels` und alle `SettingsWindowControllerTests`.
- **Randfälle:** Ein alter Autosave-Frame (760×540) wird über `sizingOptions = [.preferredContentSize]` auf 860×600 korrigiert; manuell prüfen.
- **Fallback, falls auf macOS 15 (CI) die Sidebar einklappbar ist oder Inhalt unter den Ampel-Knöpfen liegt:**
  - Nur in `SettingsView` ersetzen durch `HStack(spacing: 0) { List(...).listStyle(.sidebar).frame(width: Self.sidebarWidth); Divider(); ZStack {...} }`.
  - Bindings und Tests bleiben gleich.
  - Den Wechsel im Commit-Text begründen und dem Nutzer melden.
- **Verifikation:**
  - MAC
  - Danach manuell auf dem Mac:
    - Sidebar nicht einklappbar
    - ↑/↓ wechselt die Bereiche
    - VoiceOver liest „Bereich“ und die Einträge
    - `show(tab: .permissions)` bei offenem Fenster markiert den Eintrag
    - ⌘W schließt
    - Fensterposition bleibt erhalten
- **Akzeptanzkriterien:**
  - [ ] kein `.toolbar` und kein `Picker` mehr in `SettingsView`
  - [ ] alle Tests grün
  - [ ] Lazy Mount unverändert

### Task 8 (erledigt): Karten-Modell im `GlobalBindingsSettingsModel`

- **Zweck & Ziel:** Alle Daten und Aktionen der Gestenkarten als testbare Logik.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/GlobalBindingsSettingsModel.swift`
  - Test: `GestoMac/Tests/GestoMacTests/GlobalBindingsCardTests.swift` (neu)
- **Schnittstellen** (im Model bzw. als verschachtelte Typen):
```swift
/// Corner button of a gesture card (issue #95).
enum CardCornerAction: Equatable { case resetToDefault, remove }
/// Entries of a card's action menu; `.disabled` replaces the per-action switch (issue #95).
enum ActionMenuItem: Hashable { case action(ActionReference), disabled }

/// One gesture card of the grid. Built from `Row`; views read only these values.
struct Card: Identifiable, Equatable {
    let row: Row
    let gestureSymbols: String          // row.gesture.description
    let gestureName: String             // GesturePresentation.readableName(for: row.gesture)
    let cornerAction: CardCornerAction
    let isActionDisabled: Bool          // row.switchableAction.map { !settings.isActionEnabled($0) } ?? false
    let menuSelection: ActionMenuItem?  // nil for .removed rows; .disabled if isActionDisabled; else row.reference.map(.action)
    let menuTitle: String               // isActionDisabled ? disabledMenuLabel(actionTitle:) : row.actionTitle
    let accessibilityLabel: String      // cardAccessibilityLabel(...)
    var id: String { row.id }
}

/// Cards in the order of `rows`. Computed once per section body.
var cards: [Card]
/// `.resetToDefault` for a changed or removed default gesture, else `.remove`.
static func cornerAction(for row: Row) -> CardCornerAction
/// Applies a menu choice. Ignored while recording.
func selectMenuItem(_ item: ActionMenuItem, for gesture: GestoGesture)
/// Runs the corner button. Ignored while recording.
func performCornerAction(_ action: CardCornerAction, for gesture: GestoGesture)

static let disabledMenuTitle = "Deaktiviert"
static let reRecordMenuTitle = "Geste neu aufnehmen"
static let newCardTitle = "Neue Geste"
static let newCardSymbol = "plus"
static let gridSectionSymbol = "hand.draw"
static let quitConfirmationSectionSymbol = "checkmark.shield"
/// "\(actionTitle) (deaktiviert)"
static func disabledMenuLabel(actionTitle: String) -> String
/// "\(gestureName) auf Standard zurücksetzen"
static func resetCardAccessibilityLabel(gestureName: String) -> String
/// "Geste \(gestureName) entfernen"
static func removeCardAccessibilityLabel(gestureName: String) -> String
/// "\(gestureName): \(row.actionTitle)" + ", Kürzel \(shortcutText)" if any + ", \(caption)" if any + ", deaktiviert" if disabled
static func cardAccessibilityLabel(gestureName: String, row: Row, isDisabled: Bool) -> String
```
  Vor dem Schreiben im Model nachlesen und die tatsächlichen Namen verwenden:
  - `Row` (`:23-37`)
  - `isRecording`
  - `setAction(_:for:)` (`:348-362`)
  - `removeBinding(_:)` (`:410-416`)
  - `resetBinding(_:)` (`:418-424`)
  - `settings.isActionEnabled(_:)`
  - `settings.setAction(_:enabled:)` bzw. das Pendant hinter `subscript(isActionEnabled:)` (`SettingsModel.swift:63-66`)
  - `ActionReference.matches` (falls nicht vorhanden: Gleichheit `==`)
  - der Gesten-Typname (`GestoGesture`)
- **Logik:**
  1. `cornerAction(for:)`: `row.canResetToDefault || row.state == .removed` → `.resetToDefault`, sonst `.remove`.
  2. `cards`: `rows.map { row in … }` nach der Feldbeschreibung oben.
  3. `selectMenuItem`:
     - `guard !isRecording else { return }`
     - `.disabled`:
       - Wenn `row.switchableAction` vorhanden ist: Aktion via `settings` deaktivieren (`settings[isActionEnabled: a] = false` bzw. die vorhandene Setter-Methode).
       - Sonst: nichts tun.
     - `.action(ref)`:
       - Ist `ref` gleich der aktuellen Referenz und die Aktion deaktiviert → wieder aktivieren.
       - Ist `ref` gleich der aktuellen Referenz und die Aktion aktiv → nichts tun.
       - Sonst → bestehendes `setAction(ref, for: gesture)`. Das behält die Duplikat-Rückfrage und die Konfliktprüfung der Beenden-Bestätigung.
  4. `performCornerAction`:
     - `guard !isRecording`
     - `.resetToDefault` → `resetBinding(gesture)`
     - `.remove` → `removeBinding(gesture)`
- **Randfälle:**
  - „Deaktiviert“ gilt pro Aktion, nicht pro Geste (`GestoSettings.swift:20-24`). Alle Karten derselben Aktion zeigen deaktiviert.
  - ↺ auf einer Karte schaltet eine deaktivierte Aktion nicht wieder ein, so wie „Alle zurücksetzen“ heute.
  - System- und Eigenes-Kürzel-Karten bieten kein „Deaktiviert“.
  - `rows` und `quitConfirmationAnchor` bleiben unverändert (genutzt in `GesturesSettingsPaneTests.swift:195`).
- **Tests (`@MainActor @Suite struct GlobalBindingsCardTests`, Fixture wie in `GlobalBindingsSettingsModelTests.swift:17-38`):**
  1. Standardkarte → `.remove`.
  2. Geänderte Standardgeste (`setAction(.builtIn(.undo), for: <Standardgeste>)`) → `.resetToDefault`.
  3. Entfernte Standardgeste → `.resetToDefault` und `menuSelection == nil`.
  4. Hinzugefügte Geste → `.remove`.
  5. `cards.map(\.id) == rows.map(\.id)`.
  6. `gestureName == GesturePresentation.readableName(for:)`.
  7. Nach dem Deaktivieren der Aktion: `isActionDisabled`, `menuSelection == .disabled`, `menuTitle == disabledMenuLabel(...)`, Label endet auf „, deaktiviert“.
  8. `selectMenuItem(.disabled)` deaktiviert die Aktion.
  9. `selectMenuItem(.action(gleiche Ref))` auf einer deaktivierten Aktion aktiviert sie wieder.
  10. `selectMenuItem(.action(andere Ref))`, wenn diese schon belegt ist → `pendingDuplicate != nil` (Name aus dem Model übernehmen).
  11. `selectMenuItem(.action(...))` mit Konflikt zur Beenden-Bestätigung → roter Hinweis an der Zeile (wie im bestehenden Test zu `setAction`).
  12. Systemkarte bzw. Karte mit eigenem Kürzel: `switchableAction == nil`, und `selectMenuItem(.disabled)` ändert nichts.
  13. `performCornerAction(.resetToDefault)` entfernt den Override.
  14. `.remove` auf einer Standardkarte → `state == .removed`.
  15. Beim Aufnehmen sind `selectMenuItem` und `performCornerAction` wirkungslos.
  16. Accessibility-Label-Format mit und ohne Kürzel.
- **Verifikation:** MAC-SUITE `GlobalBindingsCardTests` + `GlobalBindingsSettingsModelTests`, dann MAC
- **Akzeptanzkriterien:**
  - [ ] 16 Tests grün
  - [ ] bestehende Model-Tests unverändert grün

### Task 9 (erledigt): Gesten-Raster (Views)

- **Zweck & Ziel:** Die Liste der globalen Gesten wird zu einem Kartenraster.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/GlobalBindingCardView.swift` (+ Eintrag in `project.yml`)
  - Ändern: `GestoMac/Sources/GestoMac/GlobalBindingsSection.swift`, `GestoMac/Sources/GestoMac/GesturesSettingsPane.swift`, `GestoMac/Sources/GestoMac/UserShortcutsSection.swift`
  - Test: `GestoMac/Tests/GestoMacTests/GesturesSettingsPaneTests.swift` (anhängen)
- **Schnittstellen:**
```swift
/// One gesture card (issue #95). Layout only; data and actions come from `GlobalBindingsSettingsModel`.
struct GlobalBindingCardView: View {
    let card: GlobalBindingsSettingsModel.Card
    let model: GlobalBindingsSettingsModel
    @Bindable var settings: SettingsModel
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    @State private var isPresentingNewShortcut = false
    static let minimumWidth: CGFloat = 180
}
/// Dashed "+ Neue Geste" card at the end of the grid; replaces `NewBindingRowView` (issue #95).
struct NewBindingCardView: View {
    @Bindable var model: GlobalBindingsSettingsModel
}
```
- **Kartenlayout `GlobalBindingCardView`:**
  1. `VStack(alignment: .leading, spacing: 6)` mit `.padding(10)`, `.frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)`, `.background(RoundedRectangle(cornerRadius: 8).fill(.quinary))` und `.overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))`.
  2. Kopfzeile `HStack`:
     - Pfeil-Plakette `Text(card.gestureSymbols)` (Stil wie `GesturesSettingsPane.swift:121-128`: semibold, `.background(.quaternary, in: RoundedRectangle(cornerRadius: 5))`, `.accessibilityHidden(true)`)
     - `Spacer()`
     - Eckknopf `Button { model.performCornerAction(card.cornerAction, for: card.row.gesture) } label: { Image(systemName: card.cornerAction == .resetToDefault ? "arrow.counterclockwise" : "xmark") }` mit `.buttonStyle(.borderless)`, `.help(...)`, `.accessibilityLabel(reset/removeCardAccessibilityLabel(gestureName:))` und `.disabled(model.isRecording)`
  3. `Text(card.gestureName).font(.body.weight(.medium))`.
  4. Bei `card.row.state == .removed`: nur `Text(caption)`, die ganze Karte `.foregroundStyle(.secondary)`.
  5. Wenn diese Karte gerade aufnimmt (`model.recordingTarget == .row(card.row.gesture)`, Name im Model prüfen): `Button(GlobalBindingsSettingsModel.cancelButton) { model.cancelRecording() }.keyboardShortcut(.cancelAction)` + `recordingHint`.
  6. Sonst Aktionsmenü:
     - `Menu { Picker(selection: Binding(get: { card.menuSelection }, set: { if let item = $0 { model.selectMenuItem(item, for: card.row.gesture) } })) { … } label: { EmptyView() }.pickerStyle(.inline) … } label: { Text(card.menuTitle) }`.
     - Picker-Inhalt: dieselben Gruppen und Sonder-Tags wie `BindingRowViews.swift:103-122`, jeweils getaggt mit `ActionMenuItem.action(ref)`. Wenn `card.row.switchableAction != nil`, zusätzlich am Ende `Section { Text(disabledMenuTitle).tag(Optional(ActionMenuItem.disabled)) }`.
     - Nach dem Picker: `Divider()`, „App aktivieren…“ und „Eigenes Tastenkürzel aufnehmen…“ (Sheet `NewUserShortcutSheet`, exakt wie `BindingRowViews.swift:129-142`).
     - Bei `card.row.isRecordable`: `Button(reRecordMenuTitle) { model.toggleRecording(for: .row(card.row.gesture)) }`.
     - Das Menü bekommt `.disabled(model.isRecording)`.
  7. Darunter: `shortcutText` (secondary, monospacedDigit), `caption` (`.caption`) und der Hinweis des Models für diese Zeile (rot bei Fehler, wie `BindingRowViews.swift`).
  8. `.accessibilityElement(children: .contain)` + `.accessibilityLabel(card.accessibilityLabel)`.
  9. `.onChange(of: isPaneActive) { _, active in if !active { isPresentingNewShortcut = false } }` (wie `BindingRowViews.swift:48-52`).
- **`NewBindingCardView`:**
  - gleicher Rahmen, aber `.overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3])))`
  - `Label(newCardTitle, systemImage: newCardSymbol)`
  - Inhalt 1:1 aus `NewBindingRowView` (`GlobalBindingsSection.swift:114-175`) übernehmen: Aktionsauswahl, „App aktivieren…“, Aufnehmen/Abbrechen, Hinweise
- **`GlobalBindingsSection.body`** (die Init-Signatur `init(model:settings:)` bleibt):
```swift
Group {
    Section {
        let cards = model.cards
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: GlobalBindingCardView.minimumWidth), spacing: 12, alignment: .top)],
            alignment: .leading,
            spacing: 12
        ) {
            ForEach(cards) { card in
                GlobalBindingCardView(card: card, model: model, settings: settings)
            }
            NewBindingCardView(model: model)
        }
    } header: {
        SettingsSectionHeader(title: GlobalBindingsSettingsModel.title, systemImage: GlobalBindingsSettingsModel.gridSectionSymbol)
    } footer: {
        // unchanged footer: text + "Alle zurücksetzen" + confirmationDialog
    }
    Section {
        QuitConfirmationRowView(model: model)
    } header: {
        SettingsSectionHeader(title: GlobalBindingsSettingsModel.quitConfirmationTitle, systemImage: GlobalBindingsSettingsModel.quitConfirmationSectionSymbol)
    }
}
.bindingDuplicateConfirmation(model: model, userShortcuts: settings.userShortcuts, isActive: isPaneActive)
.onChange(of: isPaneActive) { … unchanged … }
```
  - Das Verschachteln der Bestätigungszeile unter „App beenden“ (`quitAnchor`) entfällt.
  - `NewBindingRowView` wird gelöscht (ersetzt durch `NewBindingCardView`).
  - Den Namen des Titels der Beenden-Bestätigung im Model prüfen. Falls es keinen gibt, `static let quitConfirmationTitle = "Bestätigungsgeste"` anlegen.
- **`GesturesSettingsPane`:**
  - `pausedHint` = „Gesten sind unter „Allgemein“ ausgeschaltet. Die Einstellungen hier gelten, sobald Gesten wieder erkannt werden.“
  - Header der geplanten Sektion: `SettingsSectionHeader(title: section.title, systemImage: "clock")`.
  - Der Doc-Kommentar erwähnt das Raster (#95).
  - `GestureOverviewRowView` bleibt für die geplanten Aktionen.
- **`UserShortcutsSection`:** Header → `SettingsSectionHeader(title: <bestehender Titel>, systemImage: "keyboard")`.
- **Tests (anhängen):**
  - Alle bestehenden `GesturesSettingsPaneTests` bleiben unverändert grün.
  - Neu (Layout, `fittingSize.height > 0`):
    - mit deaktivierter Aktion
    - mit entfernter Standardgeste
    - während eine Karte neu aufnimmt
  - Neu: `gridSymbolsExist` für `gridSectionSymbol`, `quitConfirmationSectionSymbol`, `newCardSymbol`, `"clock"`, `"keyboard"`, `"xmark"`, `"arrow.counterclockwise"`.
  - Neu: `pausedHint` enthält nicht „Schalter“.
- **Verifikation:**
  - MAC
  - Danach manuell:
    - Tab und Full Keyboard Access erreichen Menü und Eckknopf jeder Karte.
    - VoiceOver liest die Kartenlabels.
    - Esc bricht eine Aufnahme ab.
    - Duplikat-Dialog und „Alle zurücksetzen“ funktionieren.
- **Akzeptanzkriterien:**
  - [ ] Raster sichtbar
  - [ ] alle Funktionen der alten Zeilen erreichbar
  - [ ] Tests grün

### Task 10 (erledigt): Übrige Bereiche und Texte

- **Zweck & Ziel:** Einheitliche Köpfe und Zeilen in Berechtigungen, Gesperrt und App-Menü. Texte, die noch von „Tab“ oder „Schalter“ sprechen, werden angepasst.
- **Betroffene Dateien:**
  - Ändern: `PermissionsSettingsPane.swift`, `BlockedSettingsPane.swift`, `AppMenuSettingsPane.swift`, `TutorialPresentation.swift` (alle unter `GestoMac/Sources/GestoMac/`)
  - Tests: die zugehörigen bestehenden Testdateien (anhängen)
- **Änderungen:**
  - **Permissions:**
    - `static let sectionTitle = "Bedienungshilfen"`, `static let sectionSymbol = "lock.shield"`, `static let openButtonTitle = "Bedienungshilfen öffnen …"`. Falls der bestehende Button-Text abweicht, den bestehenden Text übernehmen und nur die Konstante anlegen.
    - Statuszeile als `SettingsRow(statusText, subtitle: explanation, systemImage: <bisheriges Statussymbol>, systemImageColor: <bisherige Farbe>) { Button(openButtonTitle) { openAccessibilitySettings() } }`.
    - Danach der bisherige Hinweis zum Pfad in den Einstellungen.
    - Alle bestehenden Texte und ihre Statics bleiben.
  - **Blocked:**
    - Header `SettingsSectionHeader(title: appsHeader, systemImage: "app.badge")` und `SettingsSectionHeader(title: sitesHeader, systemImage: "globe")`. Die bestehenden Header-Konstanten verwenden.
    - App-Zeile `SettingsRow(app.name, subtitle: app.bundleIdentifier) { <bestehender Entfernen-Button inkl. accessibilityLabel> }`.
    - Website-Zeile `SettingsRow(host) { <bestehender Button> }`.
    - Hinzufügen-Buttons und Hinweise bleiben unverändert.
  - **AppMenu:**
    - Erste Section bekommt den Header `SettingsSectionHeader(title: SettingsTab.appMenu.title, systemImage: SettingsTab.appMenu.systemImage)`.
    - In `unboundIntro` und `disabledHint` „im Tab „Gesten““ → „unter „Gesten““.
    - `disabledHint` = „„App-Menü öffnen“ ist unter „Gesten“ deaktiviert. Das Menü öffnet sich erst wieder, wenn die Aktion dort wieder gewählt ist.“
  - **TutorialPresentation:**
    - Tour-Text `.general` = „Pausiere die Gestenerkennung und starte dieses Tutorial erneut.“
    - In `appMenuLaterNote` „im Tab“ → „unter“.
    - Die Tour-Reihenfolge `.gestures, .appMenu, .general` bleibt.
- **Tests:**
  - Bestehende `PermissionsSettingsPaneTests`, `BlockedSettingsPaneTests`, `AppMenuSettingsPaneTests` und `TutorialAppMenuStepTests` bleiben grün. Prüfen Tests den alten Text wörtlich, den Erwartungswert auf die neue Konstante umstellen (kein Test löschen).
  - Neu:
    - Abschnittssymbole existieren
    - `AppMenuSettingsPane.disabledHint` und `unboundIntro` enthalten nicht „im Tab“
    - Tour-Text `.general` enthält nicht „Hilfeleiste“
- **Verifikation:** MAC
- **Akzeptanzkriterien:**
  - [ ] keine Funktionsänderung
  - [ ] Tests grün
  - [ ] `grep -rn "im Tab" GestoMac/Sources` leer

### Task 11 (erledigt): #40-Audit (Fallback ohne Liquid Glass)

- **Zweck & Ziel:** Nachweis, dass ohne macOS 26 keine Glas-APIs ungeschützt laufen und alles auf macOS 14/15 baut.
- **Betroffene Dateien:** keine Codeänderung erwartet. Ergebnis kommt in die Commit-Nachricht und den PR-Text.
- **Schritte:**
  1. Grep:
```bash
cd /Users/paul/projects/Gesto && grep -rnE "glassEffect|GlassEffect|containerBackground\(|toolbarBackgroundVisibility|windowToolbarFullScreenVisibility|sidebarAdaptable|TabSection|Tab\(\"|presentationSizing|onScrollGeometryChange|scrollPosition\(|pointerStyle|navigationTransition|matchedTransitionSource|backgroundExtensionEffect|symbolEffect|contentTransition|containerRelativeFrame|@available\(macOS 1[5-9]|#available\(macOS" GestoMac/Sources
```
     Erwartete Treffer: nur `OverlayBackground.swift:19,44` und `OverlayMaterial.swift:18`. Jeder weitere Treffer bekommt `#available` mit Fallback oder wird entfernt; der Fix wird als eigener Commit festgehalten.
  2. Alle neuen SF Symbols müssen in SF Symbols 5 (macOS 14) existieren. Liste: `paintbrush`, `rectangle.bottomthird.inset.filled`, `drop`, `hand.draw`, `power`, `graduationcap`, `arrow.counterclockwise`, `xmark`, `plus`, `checkmark.shield`, `clock`, `keyboard`, `app.badge`, `globe`, `lock.shield`. Fehlt eines laut SF-Symbols-App, ein vorhandenes Alternativsymbol wählen und Konstante plus Test anpassen.
  3. `grep -rn "withAnimation\|Timer\|unchecked Sendable\|nonisolated(unsafe)" GestoMac/Sources` darf keine neuen Treffer gegenüber `main` zeigen (Vergleich mit `git diff main --stat` und `git grep` auf `main`).
  4. CORE + MAC + Build-Befehl (`xcodebuild … build`) grün. CI-Lauf auf `macos-15` und `macos-latest` grün (nach Push durch den Nutzer).
- **Akzeptanzkriterien:**
  - [ ] Audit-Ergebnis dokumentiert
  - [ ] CI auf macOS 15 grün
  - [ ] der Punkt „manueller Test auf macOS 14“ bleibt in #40 ausdrücklich offen

### Task 12: Abnahme-Checkliste (manuell, vor `/ship`)

- **Zweck & Ziel:** Die im Interview festgelegten Abnahmekriterien nachweisen.
- **Schritte:**
  1. **RSS messen.** Vorher auf `main`, nachher auf dem Branch: App starten, Einstellungen öffnen, jeden Bereich einmal besuchen, dann `ps -o rss= -p $(pgrep -x Gesto)`. Nachher darf der Wert höchstens 5 % über vorher liegen. Danach das Fenster schließen und erneut messen: wieder auf dem Niveau vor dem Öffnen.
  2. **Screenshots** jedes der 7 Bereiche in hell und dunkel auf macOS 26 (Glas) und, falls verfügbar, auf macOS 15 (Fallback). Ablage im PR, nicht im Repo.
  3. **VoiceOver:** Seitenleiste („Bereich“, 7 Einträge), Abschnittsköpfe als Überschrift, ↺-Knöpfe mit Label, Gestenkarten mit Label.
  4. **Nur Tastatur** (Full Keyboard Access an): jeder Bereich, jede Karte (Menü, Eckknopf), „+ Neue Geste“.
  5. **Bewegung reduzieren** an: keine Bewegung außer der des Systems.
  6. **Funktionsabgleich:**
     - Allgemein: Gesten an/aus, Anmeldestart, Tutorial
     - Darstellung: Hilfeleiste an/aus und Dauer (Unterfeld erscheint/verschwindet), Liquid Glass, ↺ erscheint nur bei Abweichung und setzt zurück
     - Gesten: Aktion wählen, Deaktiviert, ↺/✕, neu aufnehmen, Neue Geste, Beenden-Bestätigung, eigene Kürzel, Alle zurücksetzen
     - Apps, App-Menü, Gesperrt, Berechtigungen: unverändert funktionsfähig
     - Tutorial-Tour öffnet „Gesten“
     - Menüleiste „Einstellungen…“ öffnet den zuletzt gewählten Bereich
- **Akzeptanzkriterien:**
  - [ ] alle Punkte abgehakt
  - [ ] Ergebnisse und Messwerte im PR-Text
  - [ ] nutzersichtbare Textänderungen (Task 6, 9, 10) für `/ship` aufgelistet

## Risiken

1. **`NavigationSplitView` in einem eigenen `NSWindow` auf macOS 14** ist nicht testbar. Fallback siehe Task 7.
2. **Alter Autosave-Frame:** wird beim ersten Öffnen über die bevorzugte Größe korrigiert. Manuell prüfen.
3. **Nutzersichtbare Textänderungen** (pausedHint, App-Menü-Hinweise, Tutorial-Text, neue Untertitel und Abschnittstitel, Button „Starten“) brauchen die Freigabe bei `/ship`.
4. **„Deaktiviert“ gilt pro Aktion:** Alle Karten derselben Aktion ändern sich gemeinsam. Das ist heutiges Verhalten, nur anders dargestellt.

## Rollback

Ein PR mit atomaren Commits. Rücknahme per `git revert` des Merge-Commits. Es gibt keine Datenmigration: Neue Logik liest nur bestehende `GestoSettings`-Felder, `ResettableSetting` speichert nichts Eigenes.
