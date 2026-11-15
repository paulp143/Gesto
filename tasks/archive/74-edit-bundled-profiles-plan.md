# Plan: Issue #74 – Mitgelieferte Profile ändern und auf Werkseinstellung zurücksetzen

> **Status:** Bereit, **wartet auf #71 und #73.** Baut auf `tasks/plan-73.md` auf, das noch nicht umgesetzt ist. Alle #73-Symbole unten (`StoredAppProfile`, `appProfiles`, `AppProfiles.swift`, `ProfileCatalog.init(global:bundled:user:)`, `ProfileSwitcher.replaceCatalog`, `AppProfilesSettingsModel`, `AppsSettingsPane`, `BindingListModel`/`BindingRowView`, `AppDelegate.applyProfiles`/`bundledProfiles`) stammen aus diesem Plan. Weichen die finalen #73-Namen ab, nur die Namen anpassen, die Semantik bleibt. Übernahme siehe Task 0.

## Ziel

VS Code und Finder sind nicht mehr gesperrt. Gesto speichert nur die Änderungen gegenüber der Werkseinstellung, damit spätere Updates der Profile die eigenen Änderungen nicht überschreiben.

Akzeptanzkriterien (Issue #74):
- Jede Geste des Profils ist änderbar oder entfernbar
- Ein Knopf „Auf Werkseinstellung zurücksetzen“ je Profil
- Nur Änderungen werden gespeichert (Overlay über die ausgelieferten Profile)
- Ein Update der ausgelieferten Profile überschreibt keine gespeicherten Änderungen

## Entscheidungen des Nutzers (2026-11-14, fest)

- Mitgelieferte Profile lassen sich als Ganzes **abschalten**: Schalter „Profil aktiv“ im Tab „Apps“. Aus → in dieser App gelten nur die globalen Gesten.
- „Auf Werkseinstellung zurücksetzen“ (mit Rückfrage) verwirft alle Gestenänderungen **und** schaltet das Profil wieder ein.
- Der **Name** mitgelieferter Profile ist **fest** (App-Name, nicht editierbar).
- Zeilen verhalten sich wie in der Liste „Global“ (#72/#71): Standard / geändert („Standard: …“) / hinzugefügt / entfernt („Wiederherstellen“), Zurücksetzen je Zeile, Neu-Zeichnen, Aktions-Menü, „Geste hinzufügen“ wie bei eigenen Profilen (#73).

## Architekturentscheidungen

| Punkt | Entscheidung | Begründung |
|---|---|---|
| Diff-Modell | Wie die globale Liste (`GlobalBindings.swift:29-164`), Basis = mitgeliefertes Profil statt `ActionMap.globalDefaults` | Bewährte Normalisierung, gleiche Zeilen-Zustände |
| JSON-Kürzel referenzieren | Neuer Case `ActionReference.profileShortcut(title: String)`; aufgelöst gegen das **aktuelle** mitgelieferte Profil | Ändert ein Update die Tasten eines Titels, folgen auch verschobene/neu belegte Gesten des Nutzers. Titel sind heute eindeutig (`Profiles/*.json`), ein neuer Test erzwingt das |
| Abgelehnt | Referenz über Herkunftsgeste (bricht, wenn ein Update die Geste verschiebt); neues `"id"`-Feld im JSON (Schemaänderung ohne Gewinn); `CustomAction` mit Tasten im Diff (Update erreicht Nutzergesten nicht mehr); eigenes Feld `bundledProfileOverrides` (#73 hat `appProfiles` als gemeinsame Form festgelegt) | |
| Basis | `BundledProfileBase` (neu, Core): `references: [Gesture: ActionReference]` (`.custom(c)` → `.profileShortcut(title: c.title)`), `shortcuts: [String: CustomAction]`, `shortcutTitles`; einmal je Start gebaut | Nie pro Geste |
| Ablage | Gleiches Array `GestoSettings.appProfiles` (#73). Eintrag mit mitgelieferter ID = Diff. `name` = Bundle-ID, wird nie gelesen | Keine Migration |
| Schalter | Neues Feld `StoredAppProfile.isEnabled: Bool` (Standard `true`), nur geschrieben, wenn `false`; tolerant decodiert (fehlt/`null`/kein Bool → `true`); wirkt nur für mitgelieferte IDs | Nur Änderungen gespeichert |
| „Nur Änderungen“ | Ein Normalisierer `writeBundledDiff`: verwirft `.bound(r)` gleich Basis, Tombstones auf Gesten ohne Basis, leere Gesten; leerer Diff + aktiv → Eintrag weg | Akzeptanzkriterium 3 |
| Katalog | `GestoSettings.profileCatalog(global:bundled:)`: wirksame mitgelieferte Profile (Diff angewandt, abgeschaltete fehlen), dann eigene ohne mitgelieferte IDs | Ein Ort für die Zusammensetzung |
| AppDelegate | `applyProfiles` baut den Katalog bei jeder Einstellungsänderung und ruft `replaceCatalog` nur bei `catalog != switcher.catalog` | Hot Path unverändert (ein Lookup), kein Timer |
| Global | `.profileShortcut` ist global nie auflösbar: `boundAction(for:)` → `nil`, `setGlobalBinding` ignoriert ihn, beim Decode aus `globalBindingOverrides` entfernt | Kein toter Zustand |
| Downgrade | Ältere Builds verwerfen `profileShortcut`-Einträge (unbekannter Schlüssel) | Akzeptiert (Privat-App, wie #72) |

### Update-Semantik (Nutzer gewinnt bei angefassten Gesten)

| Neue mitgelieferte Version | Ergebnis |
|---|---|
| Standardaktion geändert, Geste unberührt | Neue Standardaktion gilt (`standard`) |
| Standardaktion geändert, Nutzer hat geändert | Nutzerwahl bleibt, `changed` mit neuer „Standard: …“-Caption |
| Standardaktion geändert, Nutzer hat entfernt | Bleibt entfernt (`removed`, neue Caption) |
| Tasten eines referenzierten Titels geändert | `.profileShortcut(title)` folgt den neuen Tasten |
| Standardgeste entfällt, Nutzer hatte geändert | Nutzerbindung bleibt, Zeile `added` |
| Standardgeste entfällt, Nutzer hatte entfernt | Tombstone wirkungslos, unsichtbar, beim nächsten Schreiben dieses Profils entfernt |
| Neue Standardgeste, im Diff frei | Erscheint als `standard` |
| Neue Standardgeste, Nutzer nutzt die Geste schon | Nutzer gewinnt (`changed`; bei Gleichheit `standard`, beim nächsten Schreiben bereinigt) |
| Titel umbenannt/entfernt | Zeile `missingShortcut` („Kürzel nicht gefunden“), Bindung nicht wirksam; Zurücksetzen bringt die Standardaktion |
| Mitgelieferte Datei fehlt/lädt nicht | Eintrag zählt als eigenes Profil (#73-Regeln) |

Der Start schreibt nie; Bereinigung nur beim nächsten Schreiben in dieses Profil.

## Feste Konventionen

- Branch `feat/74-edit-bundled-profiles` von der fertigen `feat/73-app-profiles`. Commits Englisch, Imperativ, Trailer `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Dateien einzeln adden. **Nie committen:** `tasks/*`, `GestoMac/Signing.xcconfig`, `*.xcscheme`, `CLAUDE.md`.
- Code/Bezeichner/Kommentare Englisch, UI-Texte Deutsch. Swift Testing. 4 Leerzeichen. Kein `@unchecked Sendable`/`nonisolated(unsafe)`, keine unterdrückten Warnungen. Bestehende Kommentare/Tests nicht kürzen.
- GestoCore-Dateien importieren nur `Foundation` (wie `GlobalBindings.swift:1`), kein AppKit/SwiftUI (`PlatformPurityTests` prüft das).
- **Core-Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Mac-Verifikation:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test 2>&1 | tail -30` (erwartet `** TEST SUCCEEDED **`)
- Testnotation: `←` = `Gesture(.left)`, `↓↑` = `Gesture(.down, .up)` usw.
- **Test-Fixture (Core):** in jeder neuen Core-Testdatei als `private func vsCodeLike(reloadKeys: KeyCombination = …) -> ActionProfile` bauen: `↓↑` → `.custom(CustomAction(title: "Reload Window", keys: …))`, `←→` → `.custom("Close Tab")`, `←` → `.custom("Go Back")`, `↑←` → `.builtIn(.undo)`; `bundleIdentifier: "com.microsoft.VSCode"`, `source: "com.microsoft.VSCode.json"`. `KeyCombination`-Konstruktion aus `KeyCombinationTests.swift` übernehmen. `let base = BundledProfileBase(vsCodeLike())`.
- `GestoMac/project.yml`: keine neuen Mac-Quelldateien; `xcodegen generate` trotzdem in jeder Mac-Verifikation.

---

### Task 0: Voraussetzungen prüfen, Pläne umhängen, Branch anlegen

- **Schritte:**
  1. #73 ist abgeschlossen (sein `tasks/todo.md` vollständig abgehakt inkl. manueller Prüfung, oder ausdrückliche Freigabe des Nutzers). Sonst stoppen und nachfragen.
  2. `git status --short` zeigt nur Änderungen in `tasks/`; `git config user.email` = `283554802+paulp143@users.noreply.github.com`.
  3. Pläne umhängen: `tasks/plan.md` → `tasks/archive/73-app-profiles-plan.md`, `tasks/todo.md` → `tasks/archive/73-app-profiles-todo.md`; `tasks/plan-74.md` → `tasks/plan.md`, `tasks/todo-74.md` → `tasks/todo.md`.
  4. `git switch feat/73-app-profiles && git switch -c feat/74-edit-bundled-profiles` (ist #73 schon in `main`: `git fetch && git switch -c feat/74-edit-bundled-profiles origin/main`).
  5. Per `grep -rn` prüfen, dass es gibt: `struct StoredAppProfile`, `var appProfiles`, `func appProfileActionProfiles`, `func setAppProfileBinding`, `init(global globalBindings: ActionBindings, bundled:`, `func replaceCatalog`, `final class AppProfilesSettingsModel`, `readOnlyRows`, `struct AppsSettingsPane`, `protocol BindingListModel`, `func applyProfiles`, `bundledProfiles`. Fehlt eins: stoppen und nachfragen.
  6. Beide Verifikationen grün (Baseline).
- **Akzeptanzkriterien:**
  - [ ] Branch existiert, Baseline grün

---

### Task 1: Core + Mac – Referenz `.profileShortcut(title:)`

- **Zweck & Ziel:** Ein Diff kann ein Kürzel des mitgelieferten Profils über seinen Titel referenzieren; global ist das nie wirksam.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/BindingOverride.swift`, `GestoCore/Sources/GestoCore/GlobalBindings.swift`, `GestoCore/Sources/GestoCore/GestoSettings.swift`, `GestoMac/Sources/GestoMac/ActionPresentation.swift`
  - Tests: `GestoCore/Tests/GestoCoreTests/BindingOverrideTests.swift`, `GlobalBindingsTests.swift`, `AppProfileBindingsTests.swift` (#73); `GestoMac/Tests/GestoMacTests/ActionPresentationTests.swift`
- **Schnittstelle:**

```swift
public enum ActionReference: Hashable, Sendable {
    case builtIn(GestureAction)
    case system(SystemFunction)
    /// A user shortcut from `GestoSettings.userShortcuts`, by its id.
    case userShortcut(id: String)
    /// A shortcut of a bundled profile by its title (issue #74). Resolves only against that
    /// profile's `BundledProfileBase`; elsewhere it is unknown, like a missing user shortcut.
    case profileShortcut(title: String)
}

struct EncodedOverrideEntry: Encodable, Equatable {
    let gesture: [String]
    let action: String?
    let system: String?
    let userShortcut: String?
    let profileShortcut: String?   // neu, vor `removed`
    let removed: Bool?
}
```

- **Logik:**
  1. `candidateKeys = ["action", "system", "userShortcut", "profileShortcut", "removed"]`.
  2. Neuer `case "profileShortcut":` exakt wie `"userShortcut"` (trim, leer/Steuerzeichen → `nil`), Ergebnis `.bound(.profileShortcut(title: trimmed))`.
  3. Alle Aufrufe von `EncodedOverrideEntry(...)` in `BindingOverrideCoding.encodedEntries` (`BindingOverride.swift:149-166`) um `profileShortcut:` ergänzen: `nil` für bestehende Fälle, `title` für den neuen Case.
  4. `GlobalBindings.swift` `boundAction(for:)` (Zeile 60-70): `case .profileShortcut: return nil`.
  5. `setGlobalBinding` (Zeile 117-136): als erste Zeile `if case .profileShortcut? = reference { return }` (Rückgabetyp der Funktion beibehalten; gibt sie `Bool` zurück, `return false`).
  6. `GestoSettings.init(from:)` nach dem Decode von `globalBindingOverrides` (ca. Zeile 153-157): `overrides = overrides.filter { if case .bound(.profileShortcut) = $0.value { return false }; return true }`.
  7. `ActionPresentation.title(for reference:userShortcuts:)` (Zeile 49-58): `case .profileShortcut(let title): return title`. Weitere erschöpfende `switch` über `ActionReference` per `grep -rn "case .userShortcut" GestoCore/Sources GestoMac/Sources` finden und den neuen Case jeweils so ergänzen, dass er wie ein unbekanntes eigenes Kürzel behandelt wird.
  8. `setAppProfileBinding` (#73) prüft `boundAction(for:) != nil` – damit ist `.profileShortcut` dort automatisch abgelehnt; nur Test ergänzen.
- **Tests:**
  1. `{"gesture":["down","up"],"profileShortcut":" Reload Window "}` → `.bound(.profileShortcut(title: "Reload Window"))`
  2. `""`, `"  "`, `"a\u{0007}"`, `5` → Eintrag verworfen
  3. `profileShortcut` zusammen mit `action` → verworfen
  4. Round-Trip kodiert `"profileShortcut":"Reload Window"` ohne andere Schlüssel
  5. `GestoSettings().boundAction(for: .profileShortcut(title: "X")) == nil`
  6. `setGlobalBinding(.profileShortcut…, for: ←↓, …)` → Einstellungen unverändert
  7. Gespeicherter globaler Override mit `profileShortcut` wird beim Decode entfernt, andere bleiben
  8. `setAppProfileBinding(.profileShortcut(title: "X"), …)` → `false`
  9. `ActionPresentation.title(for: .profileShortcut(title: "Go Back"), userShortcuts: []) == "Go Back"`
- **Verifikation:** Core- **und** Mac-Verifikation (Mac-`switch` muss kompilieren).
- **Akzeptanzkriterien:**
  - [ ] 9 Tests grün, keine Warnungen zu nicht erschöpfenden `switch`
- **Commit:** `Add a reference to shortcuts of bundled profiles`

---

### Task 2: Core – Schalter `isEnabled` an `StoredAppProfile`

- **Betroffene Dateien:** `GestoCore/Sources/GestoCore/StoredAppProfile.swift`; Test `GestoCore/Tests/GestoCoreTests/StoredAppProfileTests.swift`
- **Schnittstelle:**

```swift
/// Only for bundled profiles (issue #74): `false` switches the profile off, its app then uses the
/// global gestures. Ignored for user profiles. Default `true`; stored only when `false`.
public internal(set) var isEnabled: Bool

public init?(bundleIdentifier: String, name: String, bindingOverrides: [Gesture: BindingOverride] = [:], isEnabled: Bool = true)
```

- **Logik:**
  1. `init?` setzt `self.isEnabled = isEnabled`.
  2. `LossyStoredAppProfile`: `CodingKeys` + `isEnabled`; `let enabled = (try? c.decode(Bool.self, forKey: .isEnabled)) ?? true`; an `init?` übergeben.
  3. `EncodedStoredAppProfile`: `let isEnabled: Bool?` = `profile.isEnabled ? nil : false` (Property **nach** `bundleIdentifier` deklarieren; Schlüsselreihenfolge regelt `.sortedKeys`).
- **Tests:** (1) Standard `true`; (2) `isEnabled: false` übersteht Round-Trip; (3) kodiertes JSON ohne `isEnabled`, wenn `true`, mit `"isEnabled":false`, wenn `false`; (4) `"isEnabled": "no"`, `null`, fehlend → `true`; (5) bestehender #73-Test zur Schlüsselreihenfolge bleibt grün.
- **Verifikation:** Core-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] 4 neue Tests grün, #73-Tests unverändert grün
- **Commit:** `Let a stored bundled profile be switched off`

---

### Task 3: Core – `BundledProfileBase` und Test eindeutiger Titel

- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/BundledProfileBase.swift`
  - Tests: `GestoCore/Tests/GestoCoreTests/BundledProfileBaseTests.swift`; ergänzen `GestoMac/Tests/GestoMacTests/ShippedProfilesTests.swift`
- **Schnittstelle:**

```swift
/// Factory state of a bundled profile: the base its stored diff applies to (issue #74).
/// Built once per load; never per gesture.
public struct BundledProfileBase: Sendable, Equatable {
    public let profile: ActionProfile
    /// Default reference per gesture: `.custom(c)` → `.profileShortcut(title: c.title)`.
    public let references: [Gesture: ActionReference]
    /// The profile's shortcuts by title. On a repeated title the first gesture in hint order wins.
    public let shortcuts: [String: CustomAction]
    /// Distinct shortcut titles in hint order of their first gesture (action picker).
    public let shortcutTitles: [String]
    public var bundleIdentifier: String { profile.bundleIdentifier }
    /// Lowercased bundle identifier.
    public var key: String { profile.bundleIdentifier.lowercased() }

    public init(_ profile: ActionProfile)

    /// `.builtIn(a)` → `.builtIn(a)`, `.system(f)` → `.system(f)`, `.custom(c)` → `.profileShortcut(title: c.title)`.
    public static func reference(for action: BoundAction) -> ActionReference
}
```

- **Logik `init`:** Gesten aus `profile.bindings.actions.keys` sortieren mit der Hinweis-Vergleichsfunktion (`Gesture.precedesInHints`, `GestureContinuations.swift:38`; exakten Aufruf aus `GlobalBindings.swift` übernehmen). Für jede Geste: `references[g] = Self.reference(for: action)`; bei `.custom(c)` und `shortcuts[c.title] == nil`: `shortcuts[c.title] = c`, `shortcutTitles.append(c.title)`.
- **Tests (Core):** (1) Referenzen: `↓↑` → `.profileShortcut(title: "Reload Window")`, `↑←` → `.builtIn(.undo)`; (2) `shortcuts["Close Tab"]` = die `CustomAction`; (3) `shortcutTitles` in Hinweis-Reihenfolge (Erwartung mit derselben Vergleichsfunktion berechnen); (4) zwei Gesten mit gleichem Titel, verschiedenen Tasten → Tasten der in Hinweis-Reihenfolge ersten Geste, Titel einmal; (5) `key == "com.microsoft.vscode"`.
- **Tests (Mac, `ShippedProfilesTests`, bestehenden Helfer `loadCatalog()` nutzen):** (6) jedes mitgelieferte Profil hat eindeutige `.custom`-Titel; (7) `BundledProfileBase(p).references.count == p.bindings.actions.count`.
- **Verifikation:** Core- und Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] 7 Tests grün
- **Commit:** `Describe the factory state of a bundled profile`

---

### Task 4: Core – Lesen und Mutationen mitgelieferter Profile

- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/BundledProfiles.swift`
  - Test: `GestoCore/Tests/GestoCoreTests/BundledProfileBindingsTests.swift`
- **Schnittstelle:**

```swift
/// One row of a bundled profile (issue #74), like the global entries but with reference defaults.
public struct BundledProfileBindingEntry: Equatable, Sendable {
    public enum Origin: Equatable, Sendable {
        case standard
        case changed(default: ActionReference)
        case added
        case removed(default: ActionReference)
    }
    public let gesture: Gesture
    /// Effective reference; `nil` for `.removed`.
    public let reference: ActionReference?
    public let origin: Origin
    public init(gesture: Gesture, reference: ActionReference?, origin: Origin)
}

extension GestoSettings {
    /// Resolves `.profileShortcut` via `base.shortcuts`, everything else via `boundAction(for:)`.
    public func boundAction(for reference: ActionReference, base: BundledProfileBase) -> BoundAction?
    /// `false` only if a stored entry for `base` has `isEnabled == false`.
    public func isBundledProfileEnabled(_ base: BundledProfileBase) -> Bool
    /// `true` if a diff entry is stored (any override or switched off).
    public func bundledProfileHasChanges(_ base: BundledProfileBase) -> Bool
    /// Override, else base; `nil` if removed or unbound.
    public func bundledProfileReference(for gesture: Gesture, base: BundledProfileBase) -> ActionReference?
    /// Every base gesture (removed included) plus every `.bound` override on a non-base gesture,
    /// in hint order. A tombstone on a non-base gesture is skipped.
    public func bundledProfileEntries(_ base: BundledProfileBase) -> [BundledProfileBindingEntry]
    /// Base + diff, unresolvable references dropped, ignoring `isEnabled`. For conflict checks.
    public func bundledProfileBindings(_ base: BundledProfileBase) -> ActionBindings
    /// Gestures whose effective reference equals `reference`, hint order.
    public func bundledProfileGestures(for reference: ActionReference, base: BundledProfileBase) -> [Gesture]
    /// Effective profile for the catalog (`source` = `base.profile.source`); `nil` while switched off.
    public func bundledActionProfile(_ base: BundledProfileBase) -> ActionProfile?

    /// Binds/removes like `setGlobalBinding`, normalized against `base`. `false` and no change for an
    /// empty gesture or a non-nil reference for which `boundAction(for:base:)` is `nil`.
    @discardableResult
    public mutating func setBundledProfileBinding(_ reference: ActionReference?, for gesture: Gesture, base: BundledProfileBase) -> Bool
    /// Drops the override of `gesture`: a default returns, an added gesture disappears.
    public mutating func resetBundledProfileBinding(for gesture: Gesture, base: BundledProfileBase)
    /// Same rules as `moveGlobalBinding` against `bundledProfileReference`. `false` and no change for
    /// an empty target, target == source, a source without a resolvable reference, or a target with
    /// any profile reference (same action included). A global binding on the target does not block.
    @discardableResult
    public mutating func moveBundledProfileBinding(from source: Gesture, to target: Gesture, base: BundledProfileBase) -> Bool
    /// Switches the bundled profile on or off; overrides stay.
    public mutating func setBundledProfileEnabled(_ enabled: Bool, base: BundledProfileBase)
    /// Factory reset: removes the stored entry (all gesture changes gone, switched on).
    public mutating func resetBundledProfile(_ base: BundledProfileBase)
}
```

- **Private Helfer:**

```swift
private func bundledDiff(_ base: BundledProfileBase) -> StoredAppProfile?   // = appProfile(forBundleIdentifier: base.bundleIdentifier)
private mutating func writeBundledDiff(_ overrides: [Gesture: BindingOverride], isEnabled: Bool, base: BundledProfileBase)
```

- **Logik:**
  1. `boundAction(for:base:)`: `if case .profileShortcut(let t) = reference { return base.shortcuts[t].map(BoundAction.custom) }`, sonst `boundAction(for: reference)`.
  2. `bundledProfileReference`: `switch bundledDiff(base)?.bindingOverrides[g]` → `.bound(r)`: `r`; `.removed`: `nil`; `nil`: `base.references[g]`.
  3. `bundledProfileEntries`: Gesten = `Set(base.references.keys) ∪ {g | override .bound}`, sortiert nach Hinweis-Reihenfolge. Je Geste: Basis `d = base.references[g]`, Override `o`:
     - `d != nil, o == nil` → `.standard`, `reference: d`
     - `d != nil, o == .bound(r)` → `r == d` ? `.standard` : `.changed(default: d)`, `reference: r`
     - `d != nil, o == .removed` → `.removed(default: d)`, `reference: nil`
     - `d == nil, o == .bound(r)` → `.added`, `reference: r`
  4. `bundledProfileBindings`: `ActionBindings(Dictionary(entries.compactMap { e in e.reference.flatMap { boundAction(for: $0, base: base) }.map { (e.gesture, $0) } }, uniquingKeysWith: { a, _ in a }))`.
  5. `bundledActionProfile`: `guard isBundledProfileEnabled(base) else { return nil }`; `ActionProfile(bundleIdentifier: base.bundleIdentifier, source: base.profile.source, bindings: bundledProfileBindings(base))`.
  6. `setBundledProfileBinding`: Prüfungen (leer, unauflösbar) → `false`. `var o = bundledDiff(base)?.bindingOverrides ?? [:]`. `reference != nil`: `o[g] = .bound(r)`; `nil`: `o[g] = base.references[g] != nil ? .removed : nil`. `writeBundledDiff(o, isEnabled: isBundledProfileEnabled(base), base: base)`; `true`.
  7. `resetBundledProfileBinding`: `o[g] = nil`, schreiben.
  8. `moveBundledProfileBinding`: wie `GlobalBindings.swift:156-164` – `guard !target.isEmpty, source != target, let ref = bundledProfileReference(for: source, …), boundAction(for: ref, base:) != nil, bundledProfileReference(for: target, …) == nil else { return false }`; dann `setBundledProfileBinding(nil, for: source…)`, `setBundledProfileBinding(ref, for: target…)`; `true`. **Achtung:** Ein Tombstone auf `target` gibt `bundledProfileReference == nil` und ist damit frei.
  9. `setBundledProfileEnabled`: `writeBundledDiff(current, isEnabled: enabled, base:)`.
  10. `resetBundledProfile`: `appProfiles.removeAll { $0.key == base.key }`.
  11. `writeBundledDiff`: normalisieren – Einträge mit leerer Geste weg; `.bound(r)` mit `r == base.references[g]` weg; `.removed` mit `base.references[g] == nil` weg. Index `i` des Eintrags (case-insensitive). Ergebnis leer und `isEnabled` → Eintrag mit `i` entfernen (falls vorhanden). Sonst: vorhanden → `appProfiles[i].bindingOverrides = n; appProfiles[i].isEnabled = isEnabled`; fehlt → `guard let p = StoredAppProfile(bundleIdentifier: base.bundleIdentifier, name: base.bundleIdentifier, bindingOverrides: n, isEnabled: isEnabled) else { return }; appProfiles.append(p)`.
- **Tests (`@Suite("Bundled profile bindings")`, `var s = GestoSettings()`):**
  1. Unberührt: alle Einträge `.standard`, `bundledProfileBindings(base) == base.profile.bindings`, `appProfiles` leer, aktiv, `hasChanges == false`
  2. `↓↑` → `.builtIn(.undo)`: `.changed(default: .profileShortcut(title: "Reload Window"))`, ein Eintrag gespeichert
  3. Zurück auf `.profileShortcut("Reload Window")` → Eintrag entfernt (`appProfiles` leer)
  4. `nil` auf Standardgeste → `.removed`, nicht wirksam; `resetBundledProfileBinding` → `.standard`, Eintrag weg
  5. Freie Geste `↑↓↑` binden → `.added`; `nil` → weg, kein Tombstone
  6. `↑↓↑` → `.profileShortcut("Reload Window")`: `true`, beide Gesten liefern dieselbe `CustomAction`
  7. Abgelehnt, `s == before`: `.profileShortcut("Unknown")`, `.userShortcut(id: "missing")`, leere Geste
  8. Verschieben `↓↑ → ↑↓↑`: Quelle `.removed`, Ziel `.bound(.profileShortcut…)`, wirksame Tasten gleich
  9. Verschieben auf belegte Profilgeste (andere und gleiche Aktion), leeres Ziel, Ziel == Quelle, ungebundene Quelle → `false`, unverändert
  10. Verschieben auf `→` (nur global belegt, nicht im Profil) → `true`
  11. `↓↑ → ↑↓↑`, dann `↑↓↑ → ↓↑` → Diff leer, Eintrag weg
  12. `setBundledProfileEnabled(false)` → Eintrag mit `isEnabled == false`, Overrides bleiben, `bundledActionProfile == nil`; wieder `true` ohne Overrides → Eintrag weg
  13. `resetBundledProfile` → Eintrag weg, aktiv, Standards zurück
  14. `bundledProfileEntries` in Hinweis-Reihenfolge; `bundledProfileGestures(for: .profileShortcut("Reload Window"))` nach Verschieben/Ergänzen korrekt
  15. Nach allen Mutationen: `globalBindingOverrides`, `userShortcuts`, `disabledActions` und ein vorher angelegtes eigenes Profil unverändert
- **Verifikation:** Core-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Signaturen wie oben, 15 Tests grün
- **Commit:** `Edit bundled profiles as a diff over their factory state`

---

### Task 5: Core – Katalog und Update-Szenarien

- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/BundledProfiles.swift`, `GestoCore/Sources/GestoCore/AppProfiles.swift` (#73), `GestoCore/Sources/GestoCore/ProfileCatalog.swift` (nur Doc)
  - Tests: neu `GestoCore/Tests/GestoCoreTests/BundledProfileUpdateTests.swift`; ergänzen `ProfileCatalogTests.swift`, `AppProfileBindingsTests.swift`
- **Schnittstelle:**

```swift
// BundledProfiles.swift
/// Effective bundled profiles (diff applied, switched-off ones absent), then user profiles
/// without bundled ids (issue #74). Settings changes only, never per gesture.
public func profileCatalog(global: ActionBindings, bundled: [BundledProfileBase]) -> ProfileCatalog {
    ProfileCatalog(
        global: global,
        bundled: bundled.compactMap { bundledActionProfile($0) },
        user: appProfileActionProfiles(excludingBundleIdentifiers: bundled.map(\.bundleIdentifier))
    )
}

// AppProfiles.swift (#73) – ersetzt appProfileActionProfiles()
/// Catalog input for user profiles, skipping entries whose bundle id (case-insensitive) is in
/// `bundled`: those are diffs of bundled profiles (issue #74).
public func appProfileActionProfiles(excludingBundleIdentifiers bundled: [String]) -> [ActionProfile]
```

- **Schritte:**
  1. `appProfileActionProfiles()` umbenennen/erweitern; alle Aufrufer (`grep -rn appProfileActionProfiles`) anpassen – im AppDelegate wird er in Task 6 durch `profileCatalog` ersetzt; bis dahin dort `excludingBundleIdentifiers: bundledProfiles.map(\.bundleIdentifier)` übergeben, damit der Build grün bleibt.
  2. Doc-Kommentare von `setAppProfileBinding`, `moveAppProfileBinding`, `renameAppProfile`, `removeAppProfile` um „User profiles only; bundled diffs use `BundledProfiles.swift` (issue #74).“ ergänzen.
  3. `ProfileCatalog.init(global:bundled:user:)` Doc ergänzen: „`bundled` = effective bundled profiles (diff applied, switched-off ones absent, issue #74); `user` never contains bundled ids. First wins stays as a safety net.“
- **Tests `BundledProfileUpdateTests`** (Diff gegen `base1 = BundledProfileBase(vsCodeLike())` schreiben, dann gegen `base2` auswerten):
  1. v2 ändert Tasten von „Reload Window“ → verschobenes `↑↓↑` liefert die neuen Tasten
  2. v2 ändert Standard an einer vom Nutzer geänderten Geste → Nutzerbindung bleibt, `.changed(default: neu)`
  3. v2 ändert Standard an einer vom Nutzer entfernten Geste → bleibt `.removed(default: neu)`
  4. v2 ohne eine vom Nutzer geänderte Standardgeste → `.added`
  5. v2 ohne eine vom Nutzer entfernte Standardgeste → Tombstone unsichtbar (Einträge, Bindungen); nächster `setBundledProfileBinding` auf eine andere Geste entfernt ihn aus dem Diff
  6. v2 mit neuer Standardgeste → `.standard`
  7. v2 mit neuer Standardgeste auf vom Nutzer belegter Geste → Nutzer gewinnt (`.changed`)
  8. v2 benennt Titel um → `.profileShortcut("Reload Window")` nicht in `bundledProfileBindings`, `boundAction(for:base:) == nil`; `resetBundledProfileBinding` für die Zeile bringt den Standard
- **Tests Katalog (`ProfileCatalogTests`/`AppProfileBindingsTests`):**
  9. Geändertes VS-Code-Profil wird über die globalen Bindungen gelegt (`bindings(forBundleIdentifier:)` enthält Änderung und unberührte globale Gesten)
  10. Abgeschaltet → `profile(forBundleIdentifier: "com.microsoft.VSCode") == nil`, Bindungen = global
  11. Diff-Eintrag erscheint nie in `appProfileActionProfiles(excludingBundleIdentifiers:)`
  12. Eigenes Profil (Safari) weiterhin enthalten; `profiles`-Reihenfolge mitgeliefert, dann eigen
  13. Diff-Eintrag zu einer mitgelieferten ID ohne Basis (Basis nicht übergeben) → als eigenes Profil im Katalog
- **Verifikation:** Core- und Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] 13 Tests grün
- **Commit:** `Build the profile catalog from bundled diffs and user profiles`

---

### Task 6: Mac – `SettingsModel`-Weiterleitungen und AppDelegate

- **Betroffene Dateien:** `GestoMac/Sources/GestoMac/SettingsModel.swift`, `GestoMac/Sources/GestoMac/AppDelegate.swift`; Test `GestoMac/Tests/GestoMacTests/SettingsModelTests.swift`
- **Schnittstelle `SettingsModel`** (Muster `var success = false; store.update { success = … }; return success`, für `Void` einfach `store.update { … }`):

```swift
func isBundledProfileEnabled(_ base: BundledProfileBase) -> Bool { settings.isBundledProfileEnabled(base) }
func bundledProfileHasChanges(_ base: BundledProfileBase) -> Bool { settings.bundledProfileHasChanges(base) }
@discardableResult func setBundledProfileBinding(_ reference: ActionReference?, for gesture: GestoGesture, base: BundledProfileBase) -> Bool
func resetBundledProfileBinding(for gesture: GestoGesture, base: BundledProfileBase)
@discardableResult func moveBundledProfileBinding(from source: GestoGesture, to target: GestoGesture, base: BundledProfileBase) -> Bool
func setBundledProfileEnabled(_ enabled: Bool, base: BundledProfileBase)
func resetBundledProfile(_ base: BundledProfileBase)
```

- **AppDelegate (auf #73 Task 4 aufbauend):**
  1. `appliedGlobalBindings` und `appliedUserProfiles` entfernen (Aufrufer per `grep` prüfen); neu `private var bundledBases: [BundledProfileBase] = []`. `bundledProfiles` bleibt (für `SettingsDependencies`).
  2. `startProfiles`: `bundledProfiles = result.catalog.profiles`; `bundledBases = bundledProfiles.map(BundledProfileBase.init)`; Katalog = `settingsModel.settings.profileCatalog(global: settingsModel.settings.globalBindings(defaults: actionMap), bundled: bundledBases)`. Logging unverändert.
  3. `applyProfiles(_ settings: GestoSettings)`:
     ```swift
     guard let switcher = profileSwitcher else { return }
     let catalog = settings.profileCatalog(global: settings.globalBindings(defaults: actionMap), bundled: bundledBases)
     guard catalog != switcher.catalog else { return }
     switcher.replaceCatalog(catalog)
     ```
     Doc-Kommentar ergänzen („…or bundled profile diffs changed (issue #74)“), bestehenden Text behalten.
- **Tests:** (1) jede Weiterleitung persistiert (neuer Store auf demselben `InMemorySettingsStorage`) mit genau einem `onChange`; (2) abgelehntes Setzen/Verschieben → `false`, kein `onChange`; (3) `resetBundledProfile` persistiert das Entfernen. Basis aus einem synthetischen `ActionProfile` (Fixture wie oben, in der Testdatei als `private func`).
- **Verifikation:** Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Tests grün; AppDelegate wird in Task 9 manuell geprüft
- **Commit:** `Apply bundled profile changes at once`

---

### Task 7: Mac – Modell: mitgelieferte Zeilen bearbeiten

- **Betroffene Dateien:** `GestoMac/Sources/GestoMac/AppProfilesSettingsModel.swift` (#73); Tests neu `GestoMac/Tests/GestoMacTests/AppProfilesBundledTests.swift`, `GestoMac/Tests/GestoMacTests/AppProfilesBundledRecordingTests.swift`; bestehende #73-Tests zu `readOnlyRows` anpassen (s. u.)
- **Änderungen:**
  1. `ProfileItem` + `let isEnabled: Bool`, `let hasChanges: Bool` (eigene Profile: `true`/`false`).
  2. `ReadOnlyRow`, `readOnlyRows` und `bundledNote` **entfernen** (durch die Funktion ersetzt). #73-Tests darauf (Task 7 Test 10, Task 8 Layout „mitgeliefertes Profil“) durch die Tests unten ersetzen; Grund im Commit nennen.
  3. `@ObservationIgnored private let bundledBases: [String: BundledProfileBase]` (Schlüssel `key`), in `init` aus `bundledProfiles`.
  4. Privat:
     ```swift
     private enum Selection { case user(String), bundled(BundledProfileBase) }
     private var selection: Selection? { get }   // aus selectedID: bundledBases[id] → .bundled, sonst gespeichertes Profil → .user
     ```
  5. Öffentlich neu:
     ```swift
     var isSelectedProfileBundled: Bool { get }
     var isSelectedProfileEnabled: Bool { get }      // true für eigene Profile
     /// Bundled and has changes (overrides or switched off).
     var canResetSelectedProfile: Bool { get }
     /// User profile, or bundled and switched on.
     var canEditSelectedProfile: Bool { get }
     ```
  6. `rows` für `.bundled(base)`: `private func bundledRows(_ base: BundledProfileBase) -> [GlobalBindingsSettingsModel.Row]`, nach dem Vorbild des Zeilen-Builders `GlobalBindingsSettingsModel.swift:141-227` auf `bundledProfileEntries(base)`:
     - Standardtitel `ActionPresentation.title(for: d, userShortcuts: settings.userShortcuts)`
     - `.standard`/`.changed`/`.added`/`.removed` → gleichnamige `Row.State`; `.missingShortcut`, wenn `reference != nil && boundAction(for: reference, base:) == nil`
     - `canResetToDefault` = Origin `.changed`; `switchableAction: nil`
     - `shortcutText` aus `boundAction(for:base:)` (gleicher Helfer wie global)
     - Captions: `changedCaption(defaultTitle:)`, `addedCaption`, `removedCaption(defaultTitle:)`, `missingShortcutCaption` aus `GlobalBindingsSettingsModel`; `.standard` mit Überschreiben einer globalen Geste → `overridesCaption` (#73), sonst `nil`
  7. `choiceGroups` für `.bundled(base)`: `[ChoiceGroup(id: "profileShortcuts", title: Self.groupProfileShortcuts, choices: base.shortcutTitles.map { Choice(reference: .profileShortcut(title: $0), title: $0) })] + GlobalBindingsSettingsModel.choiceGroups(userShortcuts:)`; eigene Profile unverändert.
  8. Routing für `.bundled(base)` (eigene Profile unverändert wie #73):

     | Methode | Verhalten |
     |---|---|
     | `setAction` | `guard canEditSelectedProfile`; aktuelle Referenz `bundledProfileReference`; Duplikat gegen `bundledProfileGestures(for:).filter { $0 != g }`; Commit `setBundledProfileBinding` |
     | `removeBinding` | `setBundledProfileBinding(nil, …)` |
     | `resetBinding` | `resetBundledProfileBinding` (Zurücksetzen und Wiederherstellen) |
     | `toggleRecording(.row(g))` | nur wenn `canEditSelectedProfile`, `bundledProfileReference(for: g) != nil` und `boundAction(for:base:) != nil` |
     | `toggleRecording(.newBinding)` | nur wenn `canEditSelectedProfile` |
     | `finishReRecording` | `evaluate(result, for: action, replacing: source, globalBindings: bundledProfileBindings(base))`, Belegt-Prüfung über `bundledProfileReference`, dann `moveBundledProfileBinding`; `false` → `interruptedHint` |
     | `finishNewBinding` | `evaluate(result, freeIn: bundledProfileBindings(base))`; angenommen, aber `bundledProfileReference(for: g) != nil` (unauflösbar) → `conflictHint(…, actionTitle: missingShortcutCaption)` |
     | `choosePendingAction`/`commit` | Duplikat gegen `bundledProfileGestures`, dann `setBundledProfileBinding` |
  9. Logging wie bisher mit `privacy: .private`.
- **Deutsche Texte (`static` am Modell, neu):** `enabledToggle = "Profil aktiv"`, `disabledNote(name:) = "Profil aus: In \(name) gelten nur die globalen Gesten."`, `factoryResetButton = "Auf Werkseinstellung zurücksetzen …"`, `factoryResetConfirmTitle(name:) = "Profil „\(name)“ auf Werkseinstellung zurücksetzen?"`, `factoryResetConfirmMessage = "Alle geänderten, hinzugefügten und entfernten Gesten dieses Profils gehen verloren. Das Profil wird wieder eingeschaltet."`, `factoryResetConfirmButton = "Zurücksetzen"`, `groupProfileShortcuts = "Kürzel des Profils"`, `bundledChangedCaption = "mitgeliefert, geändert"`, `bundledOffCaption = "mitgeliefert, aus"`, `bundledFooter = "Änderungen an mitgelieferten Profilen bleiben bei Updates erhalten. Neue Gesten eines Updates erscheinen automatisch."`. `bundledCaption` bleibt.
- **Tests `AppProfilesBundledTests`** (synthetisches VS-Code-`ActionProfile` als `bundledProfiles`, `appName: { $0.lowercased() == "com.microsoft.vscode" ? "Visual Studio Code" : nil }`):
  1. Auswahl VS Code → Zeilen für alle Standards, `.standard`, Titel = JSON-Titel, Kürzeltext vorhanden
  2. `choiceGroups` beginnt mit „Kürzel des Profils“ mit allen Titeln; bei eigenem Profil keine solche Gruppe
  3. `setAction(.builtIn(.undo), for: ↓↑)` → `.changed`, Caption „geändert – Standard: Reload Window“, `canResetToDefault`
  4. `resetBinding` → `.standard`
  5. `removeBinding` → `.removed` mit „entfernt – Standard: …“; `resetBinding` stellt wieder her
  6. Duplikat-Dialog nur, wenn das Profil die Aktion schon nutzt
  7. Gespeicherter unbekannter Titel → `.missingShortcut`
  8. `ProfileItem.hasChanges`/`isEnabled` folgen den Einstellungen
- **Tests `AppProfilesBundledRecordingTests`** (`FakeGestureCaptureSource`, Settle 5× `Task.yield()` wie `GlobalBindingsReRecordingTests.swift:46-48`):
  9. Standardzeile neu zeichnen → Tombstone + neue Zeile mit gleichem Titel
  10. Ziel im Profil belegt → Konflikthinweis, unverändert
  11. Ziel nur global belegt → angenommen
  12. Geste hinzufügen → wartet → `.profileShortcut("Reload Window")` wählen → gespeichert, Gespeichert-Hinweis
  13. Hinzufügen auf belegte Profilgeste → Konflikt
  14. Abgeschaltetes Profil: Aufnahme startet nicht (`beginCount` unverändert)
- **Verifikation:** Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] 14 Tests grün, #73-Tests (außer den ersetzten) unverändert grün
- **Commit:** `Edit bundled profile gestures in the Apps tab model`

---

### Task 8: Mac – Schalter, Werkseinstellung, Pane

- **Betroffene Dateien:** `GestoMac/Sources/GestoMac/AppProfilesSettingsModel.swift`, `GestoMac/Sources/GestoMac/AppsSettingsPane.swift`; Tests in `AppProfilesBundledTests.swift`, `GestoMac/Tests/GestoMacTests/AppsSettingsPaneTests.swift`
- **Modell:**

```swift
/// Bundled only. Refused while recording. Switching off drops a pending gesture, duplicate and hint.
func setSelectedProfileEnabled(_ enabled: Bool)
/// Bundled only. Cancels a recording, clears pending state, then `settings.resetBundledProfile`.
func resetSelectedProfileToFactory()
```

- **Pane (Detail bei mitgeliefertem Profil, von oben nach unten):**
  1. Name als `Text` (nicht editierbar).
  2. `Toggle(AppProfilesSettingsModel.enabledToggle, isOn: Binding(get: { model.isSelectedProfileEnabled }, set: { model.setSelectedProfileEnabled($0) }))`, `.disabled(model.isRecording)`.
  3. Aus: `Text(AppProfilesSettingsModel.disabledNote(name:))` (sekundär).
  4. `ForEach(model.rows) { BindingRowView(row: $0, model: model) }` mit `.disabled(!model.canEditSelectedProfile)`.
  5. Derselbe „Geste hinzufügen“-Block wie bei eigenen Profilen, `.disabled(!model.canEditSelectedProfile)`.
  6. `Button(factoryResetButton)` → `showingFactoryResetConfirmation = true`, `.disabled(!model.canResetSelectedProfile || model.isRecording)`.
  7. `.confirmationDialog(factoryResetConfirmTitle(name:), isPresented: $showingFactoryResetConfirmation, titleVisibility: .visible) { Button(factoryResetConfirmButton, role: .destructive) { model.resetSelectedProfileToFactory() } } message: { Text(factoryResetConfirmMessage) }` (Muster `GlobalBindingsSection.swift:22-35`).
  8. Footer `footer` + `bundledFooter`.
  - Listenzeile: Caption `bundledOffCaption`, wenn aus; sonst `bundledChangedCaption`, wenn `hasChanges`; sonst `bundledCaption`.
  - Den nur lesbaren Block aus #73 entfernen.
- **Tests:**
  1. `setSelectedProfileEnabled(false)` → `isSelectedProfileEnabled == false`, `canEditSelectedProfile == false`, wartende Geste verworfen, persistiert
  2. Während Aufnahme abgelehnt
  3. `canResetSelectedProfile`: unberührt `false`, nach Änderung bzw. Abschalten `true`
  4. `resetSelectedProfileToFactory` → alle Zeilen `.standard`, aktiv, Eintrag weg, laufende Aufnahme abgebrochen (`cancelCount` +1)
  5. Eigenes Profil: Schalter und Reset ändern nichts
  6. Pane-Layout (Stil `AppMenuSettingsPaneTests`): mitgeliefertes Profil an, aus, nach Änderung – passt in 560×460
- **Verifikation:** Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] 6 Tests grün, keine Warnungen
- **Commit:** `Add profile switch and factory reset for bundled profiles`

---

### Task 9: Dokumentation und manuelle Prüfung

- **Betroffene Dateien:** `gesto_features.md`, `README.md` (nur ergänzen/ersetzen wie angegeben; `CLAUDE.md` **nicht** ändern)
- **Schritte:**
  1. `gesto_features.md`, „Offene Entscheidungen“: neuer Punkt **„Mitgelieferte Profile ändern (entschieden, Issue #74):“** Jede Geste von VS Code und Finder lässt sich ändern, entfernen, ergänzen und neu zeichnen wie in der Liste „Global“; Schalter „Profil aktiv“ (aus: in der App nur globale Gesten); „Auf Werkseinstellung zurücksetzen“ mit Rückfrage, schaltet wieder ein; Name fest; gespeichert werden nur Änderungen, Kürzel des Profils über ihren Titel; Updates: angefasste Gesten behält der Nutzer, neue Gesten erscheinen, geänderte Tasten eines Titels gelten auch für verschobene Gesten.
  2. Punkt „App-Profile (entschieden, Issues #11, #12)“: „Mitgelieferte Profile sind in den Einstellungen änderbar (#74).“ ergänzen; im #73-Punkt „nur lesbar bis #74“ durch „änderbar seit #74“ ersetzen.
  3. `README.md`: neuer Unterabschnitt `### Changing the bundled profiles` nach `### Finder` und vor `## App menu` (Englisch): Overlay der Änderungen, Schalter, Werkseinstellung, Update-Verhalten, und: „Titles in shipped profiles are identifiers: renaming one detaches user changes that use it.“ Nicht in die VS-Code-/Finder-Abschnitte schreiben (`ShippedProfileConsistencyTests.swift:16-22` parst Abschnitte bis zur nächsten `##`/`###`-Überschrift).
  4. Beide Verifikationen grün.
  5. **Manuelle Prüfung am signierten Build (Nutzer):** In VS Code ↓↑ ändern, ← entfernen, →↓ neu zeichnen – wirkt sofort, HUD und Hilfeleiste stimmen; Schalter aus → in VS Code globale Gesten; Werkseinstellung → Standard; Neustart → Änderungen bleiben; Tasten eines Titels im JSON des Build-Produkts ändern, neu starten → verschobene Geste nutzt die neuen Tasten.
- **Commit:** `Document editing of bundled profiles`
- **Akzeptanzkriterien:**
  - [ ] Doku ergänzt, Verifikationen grün, PR mit `Closes #74` (erst nach `/review` und `/ship`)
