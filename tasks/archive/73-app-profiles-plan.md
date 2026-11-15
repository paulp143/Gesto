# Plan: Issue #73 – App-Profile anlegen, bearbeiten und löschen

> **Status:** Bereit, **wartet auf den Abschluss von #71** (`tasks/plan.md`, Branch `feat/71-rerecord-global-gesture`, offen ist nur die manuelle Prüfung + `/ship`). Separat gespeichert, damit der #71-Plan nicht überschrieben wird. Übernahme siehe Task 0.

## Ziel

Profile für beliebige Apps entstehen direkt im Einstellungsfenster, ohne JSON-Datei.

Akzeptanzkriterien (Issue #73):
- App wird per Dateidialog gewählt (wie beim App-Menü)
- Profil lässt sich umbenennen, Gesten und Aktionen ändern und das ganze Profil löschen
- Eine App hat höchstens ein Profil
- Profile werden in den Einstellungen gespeichert und bleiben reine Daten

## Entscheidungen des Nutzers (2026-11-14, fest)

- Neuer Tab **„Apps“** in den Einstellungen: links Liste der Profile (Icon + Name), rechts Gesten des gewählten Profils, Zeilen-UI wie in der Liste „Global“.
- Mitgelieferte Profile (VS Code, Finder) erscheinen **nur lesbar** bis #74. Wird im Dateidialog eine App gewählt, die schon ein Profil hat (mitgeliefert oder eigen), wird dieses ausgewählt, kein zweites angelegt.
- Ein neues Profil startet **leer** (Overlay: globale Gesten gelten weiter). „Geste hinzufügen“ = erst aufnehmen (Mechanismus aus #71), dann Aktion wählen (Menü wie #72). Profilgesten dürfen globale Gesten überschreiben.

## Architekturentscheidungen

| Punkt | Entscheidung | Begründung |
|---|---|---|
| Speicherform | Neues Feld `GestoSettings.appProfiles: [StoredAppProfile]`, je Eintrag `bundleIdentifier`, `name`, `bindingOverrides: [Gesture: BindingOverride]` | Gleicher Diff-Typ und dieselbe Codierung wie `globalBindingOverrides` (`BindingOverride.swift:50-166`). Für #73 ist die Basis leer; #74 nutzt dieselbe Form als Diff über das mitgelieferte Profil, ohne Migration |
| Reihenfolge | Array in Anlage-Reihenfolge, Duplikate (Bundle-ID ohne Groß-/Kleinschreibung) „erster gewinnt“ in Decode und `init` | Stabiles JSON, eine App = ein Profil |
| Kernlogik | Alle Mutationen als `GestoSettings`-Extension in `AppProfiles.swift`, je `Bool`, bei Ablehnung keine Änderung | Wie `GlobalBindings.swift:117-164`; testbar mit `swift test` |
| Profilbindungen schreiben | `nil` löscht den Eintrag, `.removed` wird in #73 nie geschrieben (bleibt beim Decode erhalten, für #74) | Basis ist leer |
| Katalog | `ProfileCatalog.init(global:bundled:user:)` = mitgelieferte zuerst, dann eigene; erster gewinnt | Eigener Eintrag mit mitgelieferter ID wird ignoriert (bis #74) |
| Sofortige Wirkung | `ProfileSwitcher.replaceCatalog(_:)` merkt sich die zuletzt aktivierte Bundle-ID (`activeBundleIdentifier`), auch ohne Profil | Heute merkt er sich nur den Profil-Schlüssel (`ProfileSwitcher.swift:11, 25-33`): ein neu angelegtes Profil für die aktive App würde erst nach dem nächsten App-Wechsel wirken |
| AppDelegate | `applyGlobalBindings` → `applyProfiles(_:)`: vergleicht globale Bindungen **und** `appProfileActionProfiles()` mit dem zuletzt angewandten Stand, baut nur bei Änderung neu | Kein Neubau beim Umbenennen; Hot Path unverändert (ein Dictionary-Lookup) |
| Mac-Modell | Eigenes `AppProfilesSettingsModel`, kein generalisiertes `GlobalBindingsSettingsModel` | Standard/geändert/entfernt/Reset/Schalter gibt es nur global |
| Zeilen-UI | Protokoll `BindingListModel` + generische `BindingRowView` + Modifier `bindingDuplicateConfirmation` in neuer Datei `BindingRowViews.swift`, aus `GlobalBindingsSection.swift` verschoben | Gleiche Optik und Bedienung wie „Global“ |
| App-Menü als Aktion in Profilen | Erlaubt (volles Menü aus `GlobalBindingsSettingsModel.choiceGroups`) | Der Menü-Auslöser nutzt denselben Resolver (`AppDelegate.swift:150-152`), kein Zusatzcode |
| Name | Standard = App-Name aus dem Dateidialog; Umbenennen per Textfeld, geschrieben bei Enter/Fokusverlust | Kein Store-Write pro Tastendruck |
| Löschen | Bestätigungsdialog | Wie „Alle Gesten auf Standard zurücksetzen …“ (#72) |
| Unbekannte eigene Kürzel | Wie global: aus wirksamen Bindungen weggelassen, Zeile `.missingShortcut` | `GlobalBindings.swift:60-70`; Kaskadenlöschung entscheidet #75 |
| Icons | Eigene `LauncherIconCache`-Instanz im Pane | `update(for:)` der Menü-Cache verwirft Nicht-Slot-Icons (`LauncherIconCache.swift:33-56`) |
| Eine Aufnahme gleichzeitig | Nur ein Pane existiert (`SettingsView.swift:55-79`), beide brechen `onDisappear` ab, Fenster schließen bricht ab (`AppDelegate.swift:186-190`); im Tab „Apps“ sind Auswahl/Hinzufügen/Löschen/Name während Aufnahme deaktiviert | `beginCapture` ersetzt eine laufende Aufnahme stillschweigend (`GestureCaptureController.swift:42-48`) |
| Unverändert | `CLAUDE.md`, `Profiles/*.json`, `BundleProfileStorage.swift`, Hot Path, HUD/Hilfeleiste (lesen schon `resolver` bzw. `profileSwitcher.catalog`, `AppDelegate.swift:82, 98, 113`) | |

## Feste Konventionen

- Branch `feat/73-app-profiles` von der fertigen `feat/71-rerecord-global-gesture`. Commits Englisch, Imperativ, Trailer `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Dateien einzeln adden. **Nie committen:** `tasks/*`, `GestoMac/Signing.xcconfig`, `*.xcscheme`, `CLAUDE.md`.
- Code/Bezeichner/Kommentare Englisch, UI-Texte Deutsch. Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`). 4 Leerzeichen. Kein `@unchecked Sendable`/`nonisolated(unsafe)`, keine unterdrückten Warnungen. Bestehende Kommentare/Tests nicht kürzen; verschobener Code behält seine Kommentare.
- In GestoMac ist `GestoGesture` der Alias für `GestoCore.Gesture` (wie im bestehenden Code verwenden).
- **Core-Verifikation:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Mac-Verifikation:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test 2>&1 | tail -30` (erwartet `** TEST SUCCEEDED **`)
- Testnotation: `←` = `Gesture(.left)`, `←↓` = `Gesture(.left, .down)`. `let defaults = ActionMap.globalDefaults` (← back, → forward, ↑← undo, ↑→ redo, ↓→ closeWindow, ↑↓ openSettings, ↓ openAppMenu). Test-App: `let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!`. Mitgelieferte IDs in Tests: `["com.apple.finder", "com.microsoft.VSCode"]`.
- **Test-Target Mac:** `GestoMac/project.yml` listet jede getestete Quelldatei unter `GestoMacTests.sources` einzeln (ab Zeile 62). Neue Mac-Quelldateien, die Tests brauchen, dort ergänzen; die App bindet den ganzen Ordner ein. Core-Tests werden automatisch gefunden.

---

### Task 0: Voraussetzungen prüfen, Pläne umhängen, Branch anlegen

- **Schritte:**
  1. #71 ist abgeschlossen: `tasks/todo.md` (#71) vollständig abgehakt **inkl.** manueller Prüfung, oder der Nutzer gibt ausdrücklich frei. Sonst stoppen und nachfragen.
  2. `git status --short` zeigt nur Änderungen in `tasks/`; `git config user.email` = `283554802+paulp143@users.noreply.github.com`.
  3. Pläne umhängen: `tasks/plan.md` → `tasks/archive/71-rerecord-global-gesture-plan.md`, `tasks/todo.md` → `tasks/archive/71-rerecord-global-gesture-todo.md`; `tasks/plan-73.md` → `tasks/plan.md`, `tasks/todo-73.md` → `tasks/todo.md`.
  4. `git switch feat/71-rerecord-global-gesture && git switch -c feat/73-app-profiles` (falls #71 inzwischen in `main` gemergt ist: `git fetch && git switch -c feat/73-app-profiles origin/main`).
  5. Prüfen per `grep -rn`, dass es gibt: `moveGlobalBinding(from:` (Core, `-> Bool`), `BindingOverrideCoding`, `LossyBindingOverrideEntry`, `EncodedOverrideEntry`, `recordingTarget`, `finishReRecording`, `GestureAssignment.evaluate(_ capture: GestureCapture, for action: BoundAction, replacing`, `OpenPanelApplicationPicker`, `LauncherAppReader`, `FakeApplicationPicker`, `FakeGestureCaptureSource`. Fehlt eins: stoppen und nachfragen.
  6. Beide Verifikationen grün (Baseline).
- **Akzeptanzkriterien:**
  - [ ] Branch existiert, Baseline grün

---

### Task 1: Core – Typ `StoredAppProfile` und Feld `appProfiles`

- **Zweck & Ziel:** Eigene Profile als tolerant decodierbare reine Daten in `GestoSettings`.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/StoredAppProfile.swift`
  - Ändern: `GestoCore/Sources/GestoCore/GestoSettings.swift`
  - Test: `GestoCore/Tests/GestoCoreTests/StoredAppProfileTests.swift`
- **Imports:** Quelle keine (nur Swift-Standard); Test `import Foundation`, `import Testing`, `@testable import GestoCore`.
- **Schnittstelle (`StoredAppProfile.swift`):**

```swift
/// An app profile the user created in the settings (issue #73). Pure data: the app's bundle
/// identifier, a display name and the profile's bindings as a diff over its base. For profiles
/// created in the settings the base is empty; issue #74 will use the same shape as a diff over a
/// bundled profile.
public struct StoredAppProfile: Sendable, Equatable {
    /// `ActionProfile.source` of profiles from the settings, for logs.
    public static let source = "settings"

    /// Trimmed, valid by `LauncherApp` rules.
    public let bundleIdentifier: String
    /// Trimmed, non-empty, at most `LauncherApp.maximumLength` characters.
    public internal(set) var name: String
    /// Diff over the base. Empty gestures are never stored.
    public internal(set) var bindingOverrides: [Gesture: BindingOverride]

    /// `nil` if `bundleIdentifier` is invalid (same rules as `LauncherApp`). A name rejected by
    /// `normalizedName` becomes the bundle identifier. Empty gestures are dropped.
    public init?(bundleIdentifier: String, name: String, bindingOverrides: [Gesture: BindingOverride] = [:]) {
        guard let app = LauncherApp(bundleIdentifier: bundleIdentifier, name: name) else { return nil }
        self.bundleIdentifier = app.bundleIdentifier
        self.name = Self.normalizedName(name) ?? app.bundleIdentifier
        self.bindingOverrides = bindingOverrides.filter { !$0.key.isEmpty }
    }

    /// Trimmed (whitespace and newlines) and truncated to `LauncherApp.maximumLength`.
    /// `nil` if the result is empty or contains a control character.
    public static func normalizedName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else { return nil }
        return String(trimmed.prefix(LauncherApp.maximumLength))
    }

    /// Lowercased bundle identifier, the key for case-insensitive comparison.
    public var key: String { bundleIdentifier.lowercased() }
}

/// Decodes one stored profile; `profile` is `nil` for an unusable entry.
/// Rules: not an object or missing/non-string/invalid "bundleIdentifier" → nil.
/// Missing/non-string/rejected "name" → bundle identifier. Missing/non-array "bindingOverrides"
/// → [:] (profile kept). Override entries via `LossyBindingOverrideEntry` +
/// `BindingOverrideCoding.decode` (invalid dropped, first gesture wins, `.removed` kept).
struct LossyStoredAppProfile: Decodable {
    let profile: StoredAppProfile?
    private enum CodingKeys: String, CodingKey { case bundleIdentifier, name, bindingOverrides }
    init(from decoder: any Decoder) {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self),
              let id = try? c.decode(String.self, forKey: .bundleIdentifier) else { profile = nil; return }
        let name = (try? c.decode(String.self, forKey: .name)) ?? ""
        let entries = (try? c.decode([LossyBindingOverrideEntry].self, forKey: .bindingOverrides)) ?? []
        profile = StoredAppProfile(bundleIdentifier: id, name: name, bindingOverrides: BindingOverrideCoding.decode(entries))
    }
}

/// Stored form; overrides sorted in hint order by `BindingOverrideCoding.encodedEntries`.
struct EncodedStoredAppProfile: Encodable, Equatable {
    let bundleIdentifier: String
    let name: String
    let bindingOverrides: [EncodedOverrideEntry]
    init(_ profile: StoredAppProfile) {
        bundleIdentifier = profile.bundleIdentifier
        name = profile.name
        bindingOverrides = BindingOverrideCoding.encodedEntries(profile.bindingOverrides)
    }
}
```

  Vor dem Schreiben prüfen: Falls `LossyBindingOverrideEntry.init(from:)` bei kaputten Einträgen wirft statt `nil` zu liefern, das Decoding-Muster von `globalBindingOverrides` in `GestoSettings.init(from:)` exakt übernehmen (gleiche Art, das Array zu lesen). `import Foundation` nur hinzufügen, wenn `trimmingCharacters` es verlangt (GestoSettings importiert es bereits; Datei braucht es dann ebenfalls).

- **Änderungen `GestoSettings.swift`:**
  1. Neue Property nach `userShortcuts`:
     ```swift
     /// App profiles the user created in the settings (issue #73), in creation order. Default:
     /// empty. Stored as an array of objects with "bundleIdentifier", "name" and
     /// "bindingOverrides" (same entry format as `globalBindingOverrides`). Invalid entries are
     /// dropped on decode; for a repeated bundle identifier (case-insensitive) the first wins.
     public var appProfiles: [StoredAppProfile]
     ```
  2. `init(...)`: letzter Parameter `appProfiles: [StoredAppProfile] = []`; `self.appProfiles = Self.uniqueByBundleIdentifier(appProfiles)`.
  3. `private static func uniqueByBundleIdentifier(_ profiles: [StoredAppProfile]) -> [StoredAppProfile]` analog zu `uniqueByID` (Set über `key`, erster gewinnt).
  4. `CodingKeys`: `case appProfiles`.
  5. `init(from:)`: `let profiles = (try? c.decode([LossyStoredAppProfile].self, forKey: .appProfiles))?.compactMap(\.profile) ?? []`, über den memberwise `init` (dedupliziert dort).
  6. `encode(to:)`: `try c.encode(appProfiles.map(EncodedStoredAppProfile.init), forKey: .appProfiles)`.
- **Randfälle:** nicht-Array/`null` → `[]`; andere Felder bleiben bei kaputtem `appProfiles` erhalten.
- **Tests (`@Suite("Stored app profiles")`):**
  1. `StoredAppProfile(bundleIdentifier: "", name: "X") == nil`; mit Leerzeichen in der ID → nil
  2. Name `"   "` bzw. `"A\u{0007}B"` → `name == bundleIdentifier`
  3. Name mit 300 Zeichen → 255 Zeichen
  4. `bindingOverrides` mit `Gesture([])` → Eintrag fehlt
  5. Round-Trip: `GestoSettings(appProfiles: [p])` → `encodedData()` → `decoded(from:)` gleich
  6. JSON ohne `appProfiles` → `[]`; `"appProfiles": null` und `"appProfiles": {}` → `[]`
  7. Element `42` im Array verworfen, gültiges Element daneben bleibt
  8. Ungültige `bundleIdentifier` → Element verworfen
  9. `"name": 5` → Name = ID
  10. `bindingOverrides` fehlt bzw. `"x"` → Profil mit `[:]`
  11. Ein ungültiger Override-Eintrag verworfen, gültiger bleibt
  12. `"com.A"` und `"com.a"` im JSON → nur erstes bleibt; ebenso über `GestoSettings(appProfiles:)`
  13. `.removed`-Eintrag übersteht Round-Trip
  14. Kodiertes JSON (UTF-8-String) enthält `"appProfiles":[{"bindingOverrides":[`… mit Schlüsseln `bindingOverrides`, `bundleIdentifier`, `name` in dieser Reihenfolge; Overrides in Hinweis-Reihenfolge (zwei Gesten ↓ und ← einfügen, Reihenfolge wie `BindingOverrideCoding.encodedEntries`)
  15. Kaputtes `appProfiles` (`"x"`) lässt `helpBarDurationSeconds: 7` und `gesturesEnabled: false` intakt
  - JSON-Eingaben über `GestoSettings.decoded(from: Data(json.utf8))` (bestehender Helfer; Name prüfen per `grep -n "static func decoded" GestoCore/Sources`).
- **Verifikation:** Core-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Signaturen wie oben, 15 Tests grün, bestehende `GestoSettings`-Tests grün
- **Commit:** `Store user app profiles in the settings`

---

### Task 2: Core – Profil-Mutationen und Abfragen

- **Zweck & Ziel:** Anlegen, Umbenennen, Löschen und Bindungen eines Profils atomar ändern; Katalog-Eingabe liefern.
- **Betroffene Dateien:**
  - Erstellen: `GestoCore/Sources/GestoCore/AppProfiles.swift`
  - Test: `GestoCore/Tests/GestoCoreTests/AppProfileBindingsTests.swift`
- **Schnittstelle und Logik:**

```swift
/// One own binding of an app profile, for lists.
public struct AppProfileBindingEntry: Equatable, Sendable {
    public let gesture: Gesture
    public let reference: ActionReference
}

extension GestoSettings {
    /// The stored profile for `bundleIdentifier`, compared case-insensitively.
    public func appProfile(forBundleIdentifier bundleIdentifier: String) -> StoredAppProfile? {
        let key = bundleIdentifier.lowercased()
        return appProfiles.first { $0.key == key }
    }

    /// Adds an empty profile named `app.name` (issue #73). Returns `false` and changes nothing if
    /// the app already has a stored profile or its id is in `reservedBundleIdentifiers` (bundled
    /// profiles), both case-insensitive. Settings changes only.
    @discardableResult
    public mutating func addAppProfile(_ app: LauncherApp, reservedBundleIdentifiers: [String]) -> Bool
    // 1. key = app.bundleIdentifier.lowercased()
    // 2. guard appProfile(forBundleIdentifier:) == nil, !reserved.map { $0.lowercased() }.contains(key) else false
    // 3. guard let p = StoredAppProfile(bundleIdentifier: app.bundleIdentifier, name: app.name) else false
    // 4. appProfiles.append(p); true

    /// Renames the profile. `false` for an unknown profile or a name rejected by
    /// `StoredAppProfile.normalizedName`. The same name returns `true` without a change.
    @discardableResult
    public mutating func renameAppProfile(bundleIdentifier: String, to name: String) -> Bool

    /// Deletes the profile. `false` for an unknown profile.
    @discardableResult
    public mutating func removeAppProfile(bundleIdentifier: String) -> Bool

    /// The profile's own reference for `gesture` (`.bound` only); `nil` if unbound or no profile.
    public func appProfileReference(for gesture: Gesture, bundleIdentifier: String) -> ActionReference?

    /// The profile's `.bound` entries in hint order (`Gesture.precedesInHints`); `[]` for an unknown profile.
    public func appProfileBindingEntries(bundleIdentifier: String) -> [AppProfileBindingEntry]

    /// The profile's own effective bindings: `.bound` entries whose reference resolves via
    /// `boundAction(for:)` (unknown shortcuts dropped), `.removed` ignored. For conflict checks.
    public func appProfileBindings(bundleIdentifier: String) -> ActionBindings

    /// Profile gestures bound to `reference`, in hint order.
    public func appProfileGestures(for reference: ActionReference, bundleIdentifier: String) -> [Gesture]

    /// Binds `reference` to `gesture` in the profile, or deletes the entry for `nil` (never writes
    /// `.removed`). `false` and no change for an empty gesture, an unknown profile or a
    /// `.userShortcut` id not in `userShortcuts`. A gesture bound globally is allowed: profiles
    /// override globals in their app.
    @discardableResult
    public mutating func setAppProfileBinding(_ reference: ActionReference?, for gesture: Gesture, bundleIdentifier: String) -> Bool

    /// Moves the profile binding of `source` to `target` (re-recording a profile row). `false` and
    /// no change for: unknown profile, empty target, `target == source`, `source` without a
    /// resolvable reference, `target` already bound in the profile (same action included). A
    /// global binding on `target` does not block.
    @discardableResult
    public mutating func moveAppProfileBinding(from source: Gesture, to target: Gesture, bundleIdentifier: String) -> Bool

    /// Catalog input: one `ActionProfile` per stored profile in stored order, `source`
    /// `StoredAppProfile.source`, bindings = `appProfileBindings(bundleIdentifier:)`.
    public func appProfileActionProfiles() -> [ActionProfile]
}
```

  - Hilfsfunktion: `private func appProfileIndex(_ bundleIdentifier: String) -> Int?` (case-insensitive) – alle Mutationen schreiben über `appProfiles[index]`.
  - `appProfileBindings`: `ActionBindings` so konstruieren, wie `globalBindings(defaults:)` in `GlobalBindings.swift` sein Ergebnis baut (gleichen Initialisierer verwenden; vorher per `grep -n "ActionBindings(" GestoCore/Sources/GestoCore/GlobalBindings.swift` nachsehen).
  - Prüfung auf unbekanntes Kürzel: `boundAction(for: reference) != nil` (wie in `setGlobalBinding`).
  - `moveAppProfileBinding`: alle Prüfungen vor der ersten Änderung, dann `bindingOverrides[source] = nil; bindingOverrides[target] = .bound(ref)`.
  - Sortierung „Hinweis-Reihenfolge“: dieselbe Vergleichsfunktion wie `globalGestures(for:defaults:)` in `GlobalBindings.swift`.
- **Tests (`@Suite("App profile bindings")`, `var s = GestoSettings()`, `let reserved = ["com.apple.finder", "com.microsoft.VSCode"]`):**
  1. `addAppProfile(safari, …)` → `true`, ein Profil, Name „Safari“, `bindingOverrides == [:]`
  2. Zweites Anlegen derselben App (auch `"com.apple.safari"`) → `false`, unverändert
  3. `LauncherApp(bundleIdentifier: "com.apple.Finder", name: "Finder")` → `false` (reserviert, Groß-/Kleinschreibung egal)
  4. `renameAppProfile(… to: "  Browser ")` → `true`, Name „Browser“
  5. Umbenennen in `""`, `"  "`, `"a\u{0007}"` und für unbekannte ID → `false`, unverändert
  6. Umbenennen auf denselben Namen → `true`, `s == before`
  7. `removeAppProfile` → `true`, leer; unbekannte ID → `false`
  8. `setAppProfileBinding(.builtIn(.undo), for: ←↓, …)` → Eintrag `.bound`; danach `nil` → Eintrag weg (kein `.removed`)
  9. Leere Geste, unbekanntes Profil, `.userShortcut("missing")` → `false`, unverändert
  10. Geste ← (global back) im Profil mit `.builtIn(.redo)` belegbar → `true`
  11. `moveAppProfileBinding(←↓ → ↑↓↑)` → `true`, Quelle weg, Ziel gebunden
  12. Verschieben auf belegtes Ziel (andere Aktion und dieselbe Aktion), leeres Ziel, Ziel == Quelle, ungebundene Quelle, Quelle mit unbekanntem Kürzel → `false`, `s == before`
  13. Verschieben auf ← (nur global belegt) → `true`
  14. `appProfileBindings` lässt unbekannte Kürzel und `.removed` weg (Profil per `StoredAppProfile(... bindingOverrides:)` direkt bauen)
  15. `appProfileBindingEntries` in Hinweis-Reihenfolge (↓ vor ← laut `precedesInHints` – Erwartung aus derselben Vergleichsfunktion ableiten)
  16. `appProfileGestures(for: .builtIn(.undo), …)` liefert nur passende Gesten
  17. `appProfileActionProfiles()`: zwei Profile in Anlage-Reihenfolge, `source == "settings"`, Bindungen korrekt
  18. Nach allen Mutationen oben: `globalBindingOverrides`, `disabledActions`, `userShortcuts` unverändert
- **Verifikation:** Core-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Signaturen wie oben, 18 Tests grün
- **Commit:** `Add app profile mutations to the settings`

---

### Task 3: Core – Katalog, ProfileSwitcher, Zuordnung freier Gesten

- **Zweck & Ziel:** Eigene Profile wirken nach dem Speichern sofort, auch in der gerade aktiven App.
- **Betroffene Dateien:**
  - Ändern: `GestoCore/Sources/GestoCore/ProfileCatalog.swift`, `GestoCore/Sources/GestoCore/ProfileSwitcher.swift`, `GestoCore/Sources/GestoCore/GestureAssignment.swift`
  - Tests: bestehende `ProfileCatalogTests.swift`, `ProfileSwitcherTests.swift`, `GestureAssignmentTests.swift` in `GestoCore/Tests/GestoCoreTests/` ergänzen (Dateinamen per `ls GestoCore/Tests/GestoCoreTests` prüfen; fehlt eine, neu anlegen mit diesem Namen)
- **Schnittstellen:**

```swift
// ProfileCatalog
/// Bundled profiles first, then the user's (issue #73). On a repeated bundle identifier the
/// first wins, so a user entry for a bundled app is ignored until #74 applies it as a diff.
public init(global globalBindings: ActionBindings, bundled: [ActionProfile], user: [ActionProfile]) {
    self.init(global: globalBindings, profiles: bundled + user)
}

// ProfileSwitcher
/// Bundle identifier of the last `activate` call, also when no profile matched, so a profile
/// created for the frontmost app takes effect at once (issue #73).
private var activeBundleIdentifier: String?

/// Replaces the whole catalog (global bindings or user profiles changed). Re-selects the profile
/// for the last activated app and writes the dispatcher's bindings; before the first `activate`
/// only the catalog changes. Switches (`disabledActions`) stay. Settings changes only.
public func replaceCatalog(_ catalog: ProfileCatalog) {
    self.catalog = catalog
    guard hasActivated else { return }
    let profile = catalog.profile(forBundleIdentifier: activeBundleIdentifier)
    activeKey = profile?.bundleIdentifier.lowercased()
    activeProfile = profile
    dispatcher.resolver.bindings = catalog.bindings(forBundleIdentifier: activeBundleIdentifier)
}

// GestureAssignment
/// Judges `capture` for a gesture that has no action yet ("Geste hinzufügen" in an app profile,
/// issue #73): any binding in `bindings` is a conflict.
public static func evaluate(_ capture: GestureCapture, freeIn bindings: ActionBindings) -> GestureAssignment {
    switch capture {
    case .click: return .noGesture
    case .overflow: return .tooManyDirections
    case .interrupted: return .interrupted
    case .gesture(let gesture):
        guard !gesture.isEmpty else { return .noGesture }
        if let existing = bindings.action(for: gesture) { return .conflict(gesture: gesture, with: existing) }
        return .accepted(gesture)
    }
}
```

  - In `activate(bundleIdentifier:)` als **erste** Zeile `activeBundleIdentifier = bundleIdentifier` (vor dem frühen `return false`).
  - `replaceGlobalBindings(_:)` Rumpf ersetzen durch `replaceCatalog(catalog.replacingGlobal(global))`; Doc-Kommentar behalten.
- **Tests:**
  - Katalog: (1) mitgeliefertes Finder-Profil + eigenes `com.apple.FINDER` → `profile(forBundleIdentifier: "com.apple.finder")?.source` ist das mitgelieferte; (2) eigenes Profil wird über global gelegt (globale ← bleibt, eigene ←↓ dazu); (3) `profiles` = mitgelieferte, dann eigene.
  - Switcher (bestehende Fake-Dispatcher-Hilfen der Datei verwenden): (4) `activate("com.apple.Safari")` ohne Profil, dann `replaceCatalog` mit Safari-Profil → `dispatcher.resolver.bindings` = Profilbindungen, `activeProfile` gesetzt; (5) danach `replaceCatalog` ohne Safari → globale Bindungen, `activeProfile == nil`; (6) vor erstem `activate`: nur `catalog` ändert sich; (7) zweimal `activate` derselben App ohne Profil, dann `replaceCatalog` mit Profil → wirkt; (8) bestehende `replaceGlobalBindings`-Tests unverändert grün.
  - Zuordnung: (9) `.click` → `.noGesture`; (10) `.overflow` → `.tooManyDirections`; (11) `.interrupted`; (12) `.gesture(Gesture([]))` → `.noGesture`; (13) freie Geste → `.accepted`; (14) belegte Geste → `.conflict(gesture:with:)` mit vorhandener Aktion.
- **Verifikation:** Core-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] 14 Testfälle grün, keine bestehenden Tests geändert
- **Commit:** `Apply user app profiles to the active app at once`

---

### Task 4: Mac – `SettingsModel`-Weiterleitungen und Verdrahtung im AppDelegate

- **Zweck & Ziel:** Jede Profiländerung = ein Schreibvorgang; Katalog wird bei Änderung neu gebaut.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/SettingsModel.swift`, `GestoMac/Sources/GestoMac/AppDelegate.swift`
  - Test: `GestoMac/Tests/GestoMacTests/SettingsModelTests.swift`
- **Schnittstelle `SettingsModel` (nach `moveGlobalBinding`, Muster `var success = false; store.update { success = … }; return success` wie Zeile 98-101):**

```swift
/// App profiles from the settings (issue #73).
var appProfiles: [StoredAppProfile] { settings.appProfiles }
@discardableResult func addAppProfile(_ app: LauncherApp, reservedBundleIdentifiers: [String]) -> Bool
@discardableResult func renameAppProfile(bundleIdentifier: String, to name: String) -> Bool
@discardableResult func removeAppProfile(bundleIdentifier: String) -> Bool
@discardableResult func setAppProfileBinding(_ reference: ActionReference?, for gesture: GestoGesture, bundleIdentifier: String) -> Bool
@discardableResult func moveAppProfileBinding(from source: GestoGesture, to target: GestoGesture, bundleIdentifier: String) -> Bool
```

- **AppDelegate:**
  1. Neue Properties neben `appliedGlobalBindings` (Zeile 65): `private var bundledProfiles: [ActionProfile] = []`, `private var appliedUserProfiles: [ActionProfile] = []`.
  2. `startProfiles` (Zeile 248-263): `bundledProfiles = result.catalog.profiles`; `appliedUserProfiles = settingsModel.settings.appProfileActionProfiles()`; Katalog = `ProfileCatalog(global: appliedGlobalBindings, bundled: bundledProfiles, user: appliedUserProfiles)` statt `result.catalog.replacingGlobal(...)`. Logging/Fehlerbehandlung unverändert.
  3. `applyGlobalBindings` (Zeile 239-244) umbenennen in `applyProfiles(_ settings: GestoSettings)`; Aufrufer Zeile 197 anpassen. Logik:
     ```swift
     let global = settings.globalBindings(defaults: actionMap)
     let user = settings.appProfileActionProfiles()
     guard global != appliedGlobalBindings || user != appliedUserProfiles else { return }
     appliedGlobalBindings = global
     appliedUserProfiles = user
     profileSwitcher?.replaceCatalog(ProfileCatalog(global: global, bundled: bundledProfiles, user: user))
     ```
     Doc-Kommentar der Funktion erweitern („global bindings or user app profiles changed (issue #73)“), bestehenden Text behalten.
- **Tests (`SettingsModelTests`):**
  1. `addAppProfile` → `true`, `onChange` genau einmal; neuer `SettingsStore`/`SettingsModel` auf derselben `InMemorySettingsStorage` liest das Profil
  2. Zweites `addAppProfile` derselben App → `false`, kein `onChange`
  3. `renameAppProfile` persistiert
  4. `setAppProfileBinding` und `moveAppProfileBinding` persistieren je mit einem `onChange`
  5. `removeAppProfile` persistiert, Liste leer
- **Verifikation:** Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Tests grün, AppDelegate baut; Wirkung wird in Task 9 manuell geprüft (AppDelegate ist nicht im Test-Target)
- **Commit:** `Wire user app profiles into the settings model and profile switcher`

---

### Task 5: Mac – Gemeinsame Zeilen-UI herauslösen

- **Zweck & Ziel:** Die Zeile der Liste „Global“ und den Dialog „Zusätzlich belegen“ für den Tab „Apps“ wiederverwendbar machen, ohne Verhaltensänderung.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/BindingRowViews.swift`
  - Ändern: `GestoMac/Sources/GestoMac/GlobalBindingsSection.swift`, `GestoMac/Sources/GestoMac/GlobalBindingsSettingsModel.swift`, `GestoMac/project.yml`
  - Test: `GestoMac/Tests/GestoMacTests/GlobalBindingsSettingsModelTests.swift`
- **Schnittstelle (`BindingRowViews.swift`, `import SwiftUI`, `import GestoCore`, `import Observation`):**

```swift
/// What a binding row and the duplicate dialog need from their list model: the "Global" list
/// (issue #72) or an app profile (issue #73).
@MainActor
protocol BindingListModel: AnyObject, Observable {
    var recordingTarget: GlobalBindingsSettingsModel.Hint.Target? { get }
    var isRecording: Bool { get }
    var hint: GlobalBindingsSettingsModel.Hint? { get }
    var pendingDuplicate: GlobalBindingsSettingsModel.PendingDuplicate? { get }
    var choiceGroups: [GlobalBindingsSettingsModel.ChoiceGroup] { get }
    func setAction(_ reference: ActionReference, for gesture: GestoGesture)
    func removeBinding(for gesture: GestoGesture)
    func resetBinding(for gesture: GestoGesture)
    func toggleRecording(for target: GlobalBindingsSettingsModel.Hint.Target)
    func confirmDuplicate()
    func cancelDuplicate()
}

/// One binding row; body moved unchanged from `GlobalBindingRowView` (issue #72/#71).
struct BindingRowView<Model: BindingListModel>: View {
    let row: GlobalBindingsSettingsModel.Row
    let model: Model          // gleiche Property-Art wie bisher in GlobalBindingRowView (falls @Bindable: beibehalten)
    var body: some View { /* unverändert verschoben */ }
}

extension View {
    /// The "Zusätzlich belegen" confirmation, moved from `GlobalBindingsSection` (lines 38-61).
    func bindingDuplicateConfirmation<Model: BindingListModel>(model: Model, userShortcuts: [UserShortcut]) -> some View
}
```

- **Schritte:**
  1. Test zuerst: `GlobalBindingsSettingsModel.choiceGroups(userShortcuts: [])` == Instanzwert ohne Kürzel, ebenso mit einem `UserShortcut`.
  2. In `GlobalBindingsSettingsModel`: `static func choiceGroups(userShortcuts: [UserShortcut]) -> [ChoiceGroup]` mit dem heutigen Rumpf (Zeilen ~230-260, der Instanzzugriff auf `settings.userShortcuts` wird zum Parameter); Instanz-`choiceGroups` ruft `Self.choiceGroups(userShortcuts: settings.userShortcuts)`. Am Dateiende `extension GlobalBindingsSettingsModel: BindingListModel {}`.
  3. `GlobalBindingRowView` (privat in `GlobalBindingsSection.swift`, ca. Zeile 65-200) samt Kommentaren nach `BindingRowView` verschieben; Typ des Modells durch generisches `Model` ersetzen. Verwendet die Zeile weitere Modell-Member als die Protokoll-Member (z. B. `canRecord`), diese ins Protokoll aufnehmen statt die View zu ändern.
  4. Dialog-Code (Zeilen 38-61) in den Modifier verschieben; `GlobalBindingsSection` nutzt `.bindingDuplicateConfirmation(model: model, userShortcuts: …)` und `BindingRowView(row:model:)`. `NewBindingRowView` und der Dialog „Alle zurücksetzen“ bleiben.
  5. `project.yml`: unter `GestoMacTests.sources` `- path: Sources/GestoMac/BindingRowViews.swift` ergänzen, falls `GlobalBindingsSection.swift` dort gelistet ist (sonst nicht).
- **Tests:** 1 neuer Test; alle bestehenden `GlobalBindingsSettingsModelTests`, `GlobalBindingsReRecordingTests`, `GesturesSettingsPaneTests` unverändert grün.
- **Verifikation:** Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Liste „Global“ verhält sich unverändert, Tests grün, keine Warnungen
- **Commit:** `Share binding row views between gesture lists`

---

### Task 6: Mac – Dateidialog-Text und installierte App per Bundle-ID

- **Zweck & Ziel:** Eigener Dialogtext für Profile; Namen mitgelieferter Profile auflösen.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Sources/GestoMac/ApplicationPicker.swift`
  - Test: `GestoMac/Tests/GestoMacTests/LauncherAppReaderTests.swift` (existiert sie nicht: neu anlegen)
- **Schnittstelle:**

```swift
// OpenPanelApplicationPicker
init(message: String = "App für das App-Menü auswählen")   // gespeichert in `private let message`, statt des Literals in Zeile 43

// LauncherAppReader
/// The installed app for `bundleIdentifier` via `NSWorkspace.urlForApplication(withBundleIdentifier:)`,
/// or `nil` if none is installed. For names of bundled profiles; call on settings changes only.
static func installedApp(bundleIdentifier: String) -> LauncherApp?
```

  (Ist `launcherApp(atBundleURL:)` eine Instanz- statt statische Methode, `installedApp` passend dazu deklarieren.)
- **Tests:** (1) `installedApp(bundleIdentifier: "com.apple.finder")?.name == "Finder"`; (2) `"com.example.does-not-exist"` → `nil`; (3) bestehende Aufrufer von `OpenPanelApplicationPicker()` kompilieren unverändert.
- **Verifikation:** Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Tests grün
- **Commit:** `Let the app picker show a custom message`

---

### Task 7: Mac – `AppProfilesSettingsModel`

- **Zweck & Ziel:** Zustand und Abläufe des Tabs „Apps“: Liste, Auswahl, Anlegen, Umbenennen, Löschen, Gesten hinzufügen/ändern/neu zeichnen.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/AppProfilesSettingsModel.swift`
  - Ändern: `GestoMac/project.yml` (`- path: Sources/GestoMac/AppProfilesSettingsModel.swift` unter `GestoMacTests.sources`)
  - Tests: `GestoMac/Tests/GestoMacTests/AppProfilesSettingsModelTests.swift`, `GestoMac/Tests/GestoMacTests/AppProfilesRecordingTests.swift`
- **Imports:** `import GestoCore`, `import Observation`, `import os`.
- **Schnittstelle:**

```swift
@MainActor
@Observable
final class AppProfilesSettingsModel: BindingListModel {
    struct ProfileItem: Identifiable, Equatable {
        let bundleIdentifier: String
        let name: String
        let isBundled: Bool
        var id: String { bundleIdentifier.lowercased() }
        /// For the icon cache.
        var app: LauncherApp? { LauncherApp(bundleIdentifier: bundleIdentifier, name: name) }
    }

    struct ReadOnlyRow: Identifiable, Equatable {
        let gesture: GestoGesture
        let actionTitle: String
        let shortcutText: String?
        let accessibilityLabel: String
        var id: String { "bundled." + gesture.directions.map(\.rawValue).joined(separator: "-") }
    }

    private(set) var selectedID: String?
    private(set) var recordingTarget: GlobalBindingsSettingsModel.Hint.Target?
    var isRecording: Bool { recordingTarget != nil }
    private(set) var hint: GlobalBindingsSettingsModel.Hint?
    private(set) var pendingDuplicate: GlobalBindingsSettingsModel.PendingDuplicate?
    /// Recorded gesture waiting for its action ("Geste hinzufügen"); not stored.
    private(set) var pendingGesture: GestoGesture?
    private(set) var errorMessage: String?
    private(set) var infoMessage: String?

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let defaults: ActionMap
    @ObservationIgnored private let capture: GestureCaptureController
    @ObservationIgnored private let picker: any ApplicationPicker
    @ObservationIgnored private let bundledProfiles: [ActionProfile]
    /// Display names of bundled profiles, resolved once in `init`; fallback the bundle id.
    @ObservationIgnored private let bundledNames: [String: String]   // key: lowercased id
    @ObservationIgnored private var session = 0
    nonisolated private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "gesture")

    init(settings: SettingsModel, defaults: ActionMap, capture: GestureCaptureController,
         picker: any ApplicationPicker, bundledProfiles: [ActionProfile],
         appName: @MainActor (String) -> String? = { LauncherAppReader.installedApp(bundleIdentifier: $0)?.name })

    /// Bundled + stored (stored entries with a bundled id skipped), sorted by name with `localizedStandardCompare`.
    var profiles: [ProfileItem] { get }
    var selectedProfile: ProfileItem? { get }
    /// Editable rows of the selected user profile, from `appProfileBindingEntries`; `[]` otherwise.
    var rows: [GlobalBindingsSettingsModel.Row] { get }
    /// Rows of the selected bundled profile in hint order; `[]` otherwise.
    var readOnlyRows: [ReadOnlyRow] { get }
    var choiceGroups: [GlobalBindingsSettingsModel.ChoiceGroup] { GlobalBindingsSettingsModel.choiceGroups(userShortcuts: settings.userShortcuts) }
    var reservedBundleIdentifiers: [String] { bundledProfiles.map(\.bundleIdentifier) }
    /// Title of the global action `gesture` overrides in the profile's app; `nil` if none.
    func overriddenGlobalTitle(for gesture: GestoGesture) -> String?

    func select(_ id: String?)
    func addProfile()
    func renameSelectedProfile(to name: String)
    func deleteSelectedProfile()
    func startAddingGesture()                       // = toggleRecording(for: .newBinding)
    func choosePendingAction(_ reference: ActionReference)
    func discardPendingGesture()
    func cancelRecording()
    // BindingListModel
    func setAction(_ reference: ActionReference, for gesture: GestoGesture)
    func removeBinding(for gesture: GestoGesture)
    func resetBinding(for gesture: GestoGesture)    // documented no-op: profile rows have no default
    func toggleRecording(for target: GlobalBindingsSettingsModel.Hint.Target)
    func confirmDuplicate()
    func cancelDuplicate()
}
```

- **Deutsche Texte (`static let` / `static func` am Modell):**
  `title = "Apps"`, `addButton = "App hinzufügen …"`, `deleteButton = "Profil löschen …"`, `deleteConfirmTitle(name:) = "Profil „\(name)“ löschen?"`, `deleteConfirmMessage(name:) = "Die Gesten dieses Profils gehen verloren. In \(name) gelten danach wieder die globalen Gesten."`, `deleteConfirmButton = "Löschen"`, `nameLabel = "Name"`, `emptyNameHint = "Der Name darf nicht leer sein."`, `addGestureButton = "Geste hinzufügen"`, `chooseActionButton = "Aktion wählen"`, `discardButton = "Verwerfen"`, `overridesCaption(globalTitle:) = "ersetzt global: \(globalTitle)"`, `existingProfileMessage(name:) = "Für \(name) gibt es schon ein Profil. Es ist ausgewählt."`, `bundledNote = "Mitgeliefertes Profil. Bearbeiten folgt später."`, `bundledCaption = "mitgeliefert"`, `emptyListMessage = "Noch keine eigenen Profile. Füge eine App hinzu."`, `footer = "Die Gesten eines Profils gelten nur in dieser App und ersetzen dort die globale Geste mit denselben Richtungen. Alle anderen globalen Gesten wirken weiter."`, `pickerMessage = "App für ein App-Profil auswählen"`. Ungültige App: `AppMenuSettingsModel.invalidAppMessage` wiederverwenden. Aufnahme-, Konflikt-, Gespeichert-, Duplikat-Texte: die `static`-Texte von `GlobalBindingsSettingsModel`.
- **Logik:**
  1. `init`: `bundledNames[id.lowercased()] = appName(id) ?? id` für jedes mitgelieferte Profil. `selectedID = profiles.first?.id`.
  2. `profiles`: Mitgelieferte (`isBundled: true`), dann gespeicherte, deren `key` nicht in den mitgelieferten liegt; sortiert nach `name.localizedStandardCompare`.
  3. `rows`: Für das gewählte eigene Profil je `AppProfileBindingEntry` eine `Row` mit `state: .added` bzw. `.missingShortcut`, wenn `settings.settings.boundAction(for: ref) == nil`; `canResetToDefault: false`, `switchableAction: nil`, `actionTitle`/`shortcutText`/`accessibilityLabel` so berechnen wie im `rows`-Builder von `GlobalBindingsSettingsModel` (dieselben Helfer `ActionPresentation`/`GesturePresentation` aufrufen), `caption`: `.missingShortcut` → `missingShortcutCaption`, sonst `overriddenGlobalTitle(for:)` → `overridesCaption`, sonst `nil`. **Achtung:** `Row.id` beginnt mit `"global."` – unschädlich, Zeilen verschiedener Listen erscheinen nie in derselben `ForEach`.
  4. `readOnlyRows`: aus `bundledProfiles` (gewählte ID) die Bindungen in Hinweis-Reihenfolge; Titel per `ActionPresentation.title(for: BoundAction)`. Ist die Bindungsliste von `ActionBindings` nicht direkt iterierbar, den vorhandenen Iterations-Helfer nutzen, den die Hilfeleiste (`HelpBarSelection.swift`) verwendet.
  5. `overriddenGlobalTitle(for:)`: `settings.globalBindings(defaults:).action(for: gesture)` → `ActionPresentation.title(for:)`.
  6. `select(_:)`: `cancelRecording()`, `pendingGesture = nil`, `pendingDuplicate = nil`, `hint = nil`, `errorMessage = nil`, `infoMessage = nil`, `selectedID = id`.
  7. `addProfile()`: `guard !isRecording`. `picker.pickApplication { result in … }` (Signatur aus `ApplicationPicker.swift:14-18` übernehmen): `.cancelled` → nichts; `.invalid` → `errorMessage = AppMenuSettingsModel.invalidAppMessage`; `.picked(app)`: existiert `profiles` mit `id == app.bundleIdentifier.lowercased()` → `select(id)`, `infoMessage = existingProfileMessage(name: item.name)`; sonst `settings.addAppProfile(app, reservedBundleIdentifiers: reservedBundleIdentifiers)` und bei `true` `select(app.bundleIdentifier.lowercased())`.
  8. `renameSelectedProfile(to:)`: nur für eigenes Profil; `false` → `hint = Hint(target: .newBinding, text: emptyNameHint, isError: true)`.
  9. `deleteSelectedProfile()`: nur für eigenes Profil; Index in `profiles` merken, `settings.removeAppProfile`, dann `select` des Nachbarn (gleicher Index, sonst vorheriger, sonst `nil`).
  10. Aufnahme (`toggleRecording(for:)`, `cancelRecording()`, `finish(_:target:session:)`): exakt das Muster aus `GlobalBindingsSettingsModel.swift:328-374` (Sitzungszähler, `beginCapture` → `false` ergibt `unavailableHint`). `.row(g)` startet nur, wenn `appProfileReference(for: g, …)` existiert und `boundAction != nil`; ohne gewähltes eigenes Profil startet nichts.
  11. `finishNewBinding`: `GestureAssignment.evaluate(result, freeIn: settings.settings.appProfileBindings(bundleIdentifier:))`. `.accepted(g)`: hat das Profil für `g` einen Eintrag mit unbekanntem Kürzel (`appProfileReference != nil`) → `conflictHint(…, actionTitle: GlobalBindingsSettingsModel.missingShortcutCaption)`; sonst `pendingGesture = g`. `.conflict` → `conflictHint`; `.noGesture`/`.tooManyDirections`/`.interrupted` → jeweiliger Hinweis; Ziel immer `.newBinding`.
  12. `choosePendingAction(ref)`: `guard let g = pendingGesture`; `others = appProfileGestures(for: ref, …).filter { $0 != g }`; leer → `commit(ref, g, target: .newBinding)`, sonst `pendingDuplicate = PendingDuplicate(gesture: g, reference: ref, otherGestures: others, target: .newBinding)`. `commit` = `setAppProfileBinding` + `savedHint` + `pendingGesture = nil` + Log mit `privacy: .private`. `confirmDuplicate`/`cancelDuplicate` wie global (bei Abbruch bleibt `pendingGesture`).
  13. `setAction(_:for:)`: wie global, aber gegen `appProfileReference`/`appProfileGestures` (nur Profilgesten zählen als Duplikat, globale nicht).
  14. `removeBinding(for:)`: `setAppProfileBinding(nil, …)`, Zeilen-Hinweis löschen.
  15. `finishReRecording`: wie `GlobalBindingsSettingsModel.swift:415-447`, mit `GestureAssignment.evaluate(result, for: action, replacing: source, globalBindings: appProfileBindings)`, `appProfileReference` statt `globalReference` und `moveAppProfileBinding` statt `moveGlobalBinding`.
  16. `discardPendingGesture()`: `pendingGesture = nil`, `hint = nil`.
- **Tests `AppProfilesSettingsModelTests` (`makeTestSettingsDependencies`, `FakeApplicationPicker`, `appName: { ["com.apple.finder": "Finder"][$0] }`):**
  1. Mitgelieferte Profile gelistet, `isBundled`, Name aus `appName`, VS Code ohne Namen → ID
  2. Gespeichertes Profil mit mitgelieferter ID wird nicht gelistet
  3. Sortierung nach Name
  4. `addProfile` mit `.picked(safari)` → angelegt, ausgewählt, persistiert
  5. `.picked` Finder (Schreibweise egal) → Finder ausgewählt, `infoMessage` gesetzt, nichts geschrieben
  6. `.picked` eines bereits eigenen Profils → ausgewählt, `infoMessage`
  7. `.invalid` → `errorMessage`; `.cancelled` → unverändert
  8. Umbenennen persistiert; leerer Name → Fehlerhinweis, Name unverändert
  9. Löschen wählt den Nachbarn und persistiert; letztes Profil löschen → Auswahl = erstes verbleibendes oder `nil`
  10. `readOnlyRows` für Finder in Hinweis-Reihenfolge mit Titeln
  11. Zeilen-Caption „ersetzt global: …“ für ←, keine Caption für ←↓
  12. Zeile mit unbekanntem Kürzel → `.missingShortcut`
  13. `setAction`: Duplikat-Dialog nur, wenn das Profil die Aktion schon nutzt; globale Nutzung löst keinen Dialog aus
  14. `removeBinding` entfernt; `resetBinding` ändert nichts
- **Tests `AppProfilesRecordingTests` (`FakeGestureCaptureSource.deliver`, Settle 5× `Task.yield()` wie `GlobalBindingsReRecordingTests.swift:46-48`):**
  1. Geste hinzufügen → `pendingGesture` → `choosePendingAction(.builtIn(.undo))` → gespeichert, Gespeichert-Hinweis
  2. Global belegte Geste ← wird angenommen, Caption „ersetzt global: Zurück“ (Titel aus `ActionPresentation`)
  3. Im Profil belegte Geste → Konflikthinweis, nichts gespeichert
  4. Klick → `noGestureHint`; Überlauf → `tooManyHint`; Unterbrechung → `interruptedHint`
  5. `canCapture = false` (Fake) → `unavailableHint`
  6. Zeile neu zeichnen verschiebt die Bindung; auf belegte Profilgeste → Konflikthinweis, unverändert
  7. `select` während Aufnahme bricht ab (`cancelCount` +1), späteres Ergebnis wird ignoriert
  8. Dasselbe Ziel erneut umschalten bricht ab
  9. `discardPendingGesture` speichert nichts
- **Verifikation:** Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Schnittstelle wie oben, 23 Tests grün
- **Commit:** `Add the app profiles settings model`

---

### Task 8: Mac – Tab „Apps“, Pane und Abhängigkeiten

- **Zweck & Ziel:** Die Oberfläche des Tabs „Apps“.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Sources/GestoMac/AppsSettingsPane.swift`
  - Ändern: `GestoMac/Sources/GestoMac/SettingsTab.swift`, `GestoMac/Sources/GestoMac/SettingsView.swift`, `GestoMac/Sources/GestoMac/AppDelegate.swift` (nur `SettingsDependencies(...)` Zeile 28), `GestoMac/project.yml`
  - Tests: `GestoMac/Tests/GestoMacTests/SettingsTabTests.swift`, `GestoMac/Tests/GestoMacTests/SettingsTestDoubles.swift`, neu `GestoMac/Tests/GestoMacTests/AppsSettingsPaneTests.swift`
- **Änderungen:**
  1. `SettingsTab`: `case apps` zwischen `gestures` und `appMenu`; Titel `"Apps"`, Symbol `"square.grid.2x2"`.
  2. `SettingsDependencies`: neue Felder mit Doc-Kommentar
     ```swift
     /// Asks the user for an app in the apps tab (issue #73).
     let profileApplicationPicker: any ApplicationPicker
     /// Profiles shipped in the app bundle, shown read-only in the apps tab.
     let bundledProfiles: @MainActor () -> [ActionProfile]
     ```
  3. `SettingsView`: `case .apps: AppsSettingsPane(settings:actionMap:capture:picker:bundledProfiles:)` analog zum `.gestures`-Fall; Kommentar bei Zeile ~54 um den neuen Tab ergänzen.
  4. AppDelegate: `profileApplicationPicker: OpenPanelApplicationPicker(message: AppProfilesSettingsModel.pickerMessage)`, `bundledProfiles: { [weak self] in self?.bundledProfiles ?? [] }`.
  5. `AppsSettingsPane` (`import SwiftUI`, `import GestoCore`):
     - `init(settings: SettingsModel, actionMap: ActionMap, capture: GestureCaptureController, picker: any ApplicationPicker, bundledProfiles: [ActionProfile], icons: LauncherIconCache = LauncherIconCache())`; Modell in `@State` wie `GesturesSettingsPane.swift:11-28`.
     - `HStack(spacing: 0)`: links `List(selection:)` (Breite 170) mit Zeilen Icon 22 pt (`icons.icon(for: item.app)`, Opazität 0,45 ohne Icon, wie `AppMenuSettingsPane.swift:149-163`) + Name + bei `isBundled` Caption `bundledCaption`; darunter `+` (`addButton` als Hilfe-/Accessibility-Label) und `−` (nur für eigenes Profil aktiv, öffnet Löschdialog). Auswahl-Binding ruft `model.select`.
     - Rechts `Form` (`.formStyle(.grouped)`): ohne Auswahl `emptyListMessage`; eigenes Profil: `TextField(nameLabel, text: $draftName)` mit `.onSubmit` und `.onChange(of: focused)` → `renameSelectedProfile`; `draftName` wird bei Auswahlwechsel aus dem Profil gesetzt; `ForEach(model.rows) { BindingRowView(row: $0, model: model) }`; darunter Zeile „Geste hinzufügen“: Knopf `addGestureButton` bzw. `GlobalBindingsSettingsModel.cancelButton` während `recordingTarget == .newBinding`; mit `pendingGesture`: Gesten-Badge (wie in `NewBindingRowView`), optional `overridesCaption`, `Menu(chooseActionButton)` mit Abschnitten aus `choiceGroups` → `choosePendingAction`, Knopf `discardButton`; Hinweis für `.newBinding` darunter. Mitgeliefertes Profil: `readOnlyRows` (Badge + Titel + Kürzel) und `bundledNote`. `errorMessage`/`infoMessage` als Text. Footer `footer`.
     - `.bindingDuplicateConfirmation(model: model, userShortcuts: settings.userShortcuts)`; Löschdialog über `@State showingDeleteConfirmation` + `.confirmationDialog(deleteConfirmTitle…)` mit Rolle `.destructive` (Muster `GlobalBindingsSection.swift:7, 22-35`).
     - Alle Bedienelemente außer „Abbrechen“ während `model.isRecording` deaktiviert; `.onDisappear { model.cancelRecording(); model.cancelDuplicate() }`.
  6. `project.yml`: `Sources/GestoMac/AppsSettingsPane.swift` unter `GestoMacTests.sources`, falls `GesturesSettingsPane.swift` dort gelistet ist.
  7. `SettingsTestDoubles.makeTestSettingsDependencies`: `profileApplicationPicker: FakeApplicationPicker(...)`, `bundledProfiles: { [] }`.
- **Tests:**
  1. `SettingsTabTests`: Reihenfolge `[.general, .gestures, .apps, .appMenu, .permissions]`, Titel „Apps“, Symbol existiert und ist eindeutig
  2. `AppsSettingsPaneTests` (Stil `AppMenuSettingsPaneTests`): Layout ohne eigenes Profil, mit eigenem Profil, mit gewähltem mitgelieferten Profil; passt in 560×460
  3. `SettingsWindowTests`/`SettingsWindowControllerTests` grün
- **Verifikation:** Mac-Verifikation.
- **Akzeptanzkriterien:**
  - [ ] Tab erscheint, Tests grün, keine Warnungen
- **Commit:** `Add the Apps settings tab for app profiles`

---

### Task 9: Dokumentation und manuelle Prüfung

- **Betroffene Dateien:** `gesto_features.md`, `README.md` (beide nur ergänzen, nichts kürzen; `CLAUDE.md` **nicht** ändern)
- **Schritte:**
  1. `gesto_features.md`, Abschnitt „Offene Entscheidungen“: neuer Punkt **„App-Profile in den Einstellungen (entschieden, Issue #73):“** Tab „Apps“; App per Dateidialog; höchstens ein Profil je App (Auswahl einer App mit Profil wählt dieses aus); neues Profil leer, Name = App-Name, umbenennbar; „Geste hinzufügen“ = erst aufnehmen, dann Aktion wählen (gleiches Menü wie #72, inkl. App-Menü); Zeilen lassen sich neu zeichnen, ändern, entfernen; Profilgesten ersetzen die globale Geste nur in dieser App; Löschen mit Rückfrage; mitgelieferte Profile (VS Code, Finder) nur lesbar bis #74; gespeichert in den Einstellungen als reine Daten, wirken sofort.
  2. Punkt „App-Profile (entschieden, Issues #11, #12)“ ergänzen: „Eigene Profile zusätzlich in den Einstellungen (#73).“
  3. `README.md`, Abschnitt zu App-Profilen: Unterabschnitt „Creating profiles in the settings“ (Englisch wie der übrige README-Text) inkl. Hinweis, dass mitgelieferte Profile bei gleicher Bundle-ID Vorrang haben.
  4. Beide Verifikationen erneut grün.
  5. **Manuelle Prüfung am signierten Build (Nutzer):** Profil für Safari anlegen, Geste aufnehmen und Aktion wählen; zu Safari wechseln: Geste wirkt, HUD und Hilfeleiste zeigen sie; zurück in die Einstellungen, weitere Geste hinzufügen, wieder zu Safari: wirkt ohne Neustart; umbenennen; Profil löschen: globale Gesten gelten; Neustart: Profil bleibt; Finder im Dialog wählen: Finder-Profil wird ausgewählt.
- **Commit:** `Document app profiles in the settings`
- **Akzeptanzkriterien:**
  - [ ] Doku ergänzt, Verifikationen grün, PR mit `Closes #73` (erst nach `/review` und `/ship`)
