# Plan: VS-Code-Profil (Issues #13, #14, #15)

**Nachtrag (vom Nutzer freigegeben):** Sechster Eintrag ← „Go Back“ (⌃-, `workbench.action.navigateBack`, VS-Code-Standard auf macOS, keine Einrichtung nötig). Grund: Die globale Geste ← sendet ⌘[, in VS Code „Outdent Line“. Das Profil überschreibt ← deshalb. Überall unten ist das eingearbeitet (Gesten, Test, JSON, README).

Branch: `feat/13-15-vscode-profile`, neu von `feat/11-12-app-profiles` (enthält den Profil-Mechanismus aus #11/#12, PR #63 noch offen):

```bash
cd /Users/paul/projects/Gesto && git fetch -q origin && git checkout feat/11-12-app-profiles && git pull -q --ff-only && git checkout -b feat/13-15-vscode-profile
```

PR: erst nach dem Merge von #63 gegen `feat/10-vscode-profile`. Muss er früher entstehen, dann gegen `feat/11-12-app-profiles`.
Vor dem ersten Commit: `git config user.email` muss `283554802+paulp143@users.noreply.github.com` sein. `GestoMac/Signing.xcconfig` nie committen, nie `git add -A`, Dateien einzeln adden.
Commit-Trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` (oder das jeweils aktive Modell laut System-Hinweis).

## Ziel

Das erste echte App-Profil ausliefern: VS Code (`com.microsoft.VSCode`). Fünf Gesten-Aktionen plus der Override für ← (Go Back), nur als Daten in einer JSON-Datei in `Profiles/`. Kein neuer Swift-Code in App oder Core.

- **#13:** Fenster neu laden, Tab schließen, im Terminal ausführen. Jede Aktion ist im Profil belegt, wirkt nur in VS Code, Kürzel sind dokumentiert, manueller Test in VS Code.
- **#14:** Workspace duplizieren, im Profil belegt, Verhalten dokumentiert.
- **#15:** Neue Datei, Dateityp über `languageId` im `keybindings.json`-Eintrag wählbar, Standard `plaintext`.

## Nutzerentscheidungen (fest)

| Geste | Titel (HUD) | Kürzel | VS-Code-Befehl |
|---|---|---|---|
| ↓↑ | Reload Window | ⌃⌥⌘R | `workbench.action.reloadWindow` |
| ←→ | Close Tab | ⌘W | Standard „Close Editor“ |
| →↓ | Run in Terminal | ⌃⌥⌘T | `workbench.action.terminal.runSelectedText` |
| →↑ | Duplicate Workspace | ⌃⌥⌘D | `workbench.action.duplicateWorkspaceInNewWindow` |
| ←↓ | New File | ⌃⌥⌘N | `workbench.action.files.newUntitledFile` mit `languageId` |
| ← | Go Back | ⌃- | `workbench.action.navigateBack` (Standard, überschreibt die globale Geste „Zurück“ ⌘[ = Outdent Line) |

- Befehle ohne Standardkürzel bekommen dokumentierte Einträge für VS Codes `keybindings.json`. Keine Befehlsketten.
- „Run in Terminal“ ohne Rückfrage von Gesto (bewusste Ausnahme, der Nutzer markiert den Text selbst). Muss in README und `gesto_features.md` stehen.
- Kein Dateityp-Picker in Gesto.

## Architekturentscheidungen

- **D1 Titel auf Englisch.** CLAUDE.md: JSON-Profile sind Englisch. Die Titel entsprechen den VS-Code-Befehlsnamen, der Nutzer findet sie in der Befehlspalette wieder. Folge: Im HUD stehen in VS Code englische Profiltitel neben deutschen Titeln der globalen Aktionen. Umstellen ist später eine reine Datenänderung.
- **D2 ←→ als eigenes Kürzel ⌘W mit Titel „Close Tab“**, nicht `"action": "closeWindow"`. Gleicher Tastendruck (`ActionShortcut.swift:40-45` vs. `:80-87`), aber der eingebaute Titel wäre „Fenster schließen“, was in VS Code falsch ist. Nebenwirkung: Der Schalter „Fenster schließen“ in den Einstellungen schaltet „Close Tab“ nicht ab (eigene Kürzel sind nie abschaltbar, `ActionResolver.swift:49`). Wird dokumentiert.
- **D3 Dateiname `Profiles/com.microsoft.VSCode.json`.** Bundle-ID als Name macht Duplikate offensichtlich und zeigt die ID in jeder Logzeile.
- **D4 `Profiles/.gitkeep` löschen**, sobald die echte Datei den Ordner hält.
- **D5 Doku als Unterabschnitt `### VS Code` im README-Abschnitt „App profiles“.** Keine Doku-Dateien in `Profiles/` (würden ins App-Bundle kopiert).
- **D6 Inhaltstest im Mac-Target** (`VSCodeProfileTests.swift`): lädt über `BundleProfileStorage` wie die App, prüft zusätzlich den echten Tastendruck über `ActionShortcut.displayText`, hält GestoCore frei vom Repo-Layout und umgeht die Linux-Einschränkung (`try` in `#expect`).
- **D7 `"when": "editorTextFocus"`** für „Run in Terminal“ im `keybindings.json`-Eintrag. Begrenzt Auslösungen auf den Editor.
- **D8 Top-Level-Schlüssel `"comment"`** im Profil verweist auf die README-Einrichtung. Der Decoder ignoriert unbekannte Schlüssel.

Verworfen: `closeWindow` für ←→ (falscher Titel), `Profiles/vscode.json`, Doku in `Profiles/`, eigene `docs/vscode.md` (erst bei mehreren Profilen), Inhaltstest in GestoCore, deutsche Titel, Dateityp-Picker.

## Befehle

- **Core:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Mac:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test 2>&1 | grep -E "Test run with|TEST (SUCCEEDED|FAILED)|✘|: error:|swift.*: warning:"`
- **Mac gefiltert:** gleicher Befehl mit `-only-testing:GestoMacTests/<SuiteTypeName>` vor `test`.
- **Release ohne Warnungen:** `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Release -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "warning:|error:|BUILD" | grep -v appintents`

Hinweis: `project.pbxproj` ist versioniert, CI ruft kein xcodegen auf. Nach neuen Testdateien immer `xcodegen generate` und die `project.pbxproj` mit committen.

---

### Task 1: Inhaltstest für das VS-Code-Profil (RED)

- **Zweck & Ziel:** Den genauen Inhalt des ausgelieferten VS-Code-Profils festnageln, damit ein Tippfehler in der JSON-Datei CI bricht statt still eine Geste zu ändern.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Tests/GestoMacTests/VSCodeProfileTests.swift`
  - Ändern: `GestoMac/Tests/GestoMacTests/ShippedProfilesTests.swift` (nur Zeile 10: `private static var profilesDirectory` → `static var profilesDirectory`, sonst nichts)
  - Danach: `xcodegen generate` (ändert `GestoMac/Gesto.xcodeproj/project.pbxproj`)
- **Imports:** `import Foundation`, `import GestoCore`, `import Testing`. Kein `@testable import Gesto` (Quellen werden direkt ins Testbundle kompiliert; der Import erzeugt eine Build-Warnung).
- **Exakter Inhalt `VSCodeProfileTests.swift`:**

```swift
import Foundation
import GestoCore
import Testing

/// Pins the shipped VS Code profile (issues #13, #14, #15). A typo in
/// `Profiles/com.microsoft.VSCode.json` would only change a gesture silently, so it must fail here.
@Suite("VS Code profile")
struct VSCodeProfileTests {
    static let bundleIdentifier = "com.microsoft.VSCode"

    private static func loadCatalog() -> ProfileCatalog {
        let files = BundleProfileStorage(directory: ShippedProfilesTests.profilesDirectory).loadProfileFiles()
        return ProfileCatalog.load(files, global: .globalDefaults).catalog
    }

    private static func custom(_ title: String, _ key: Character, _ modifiers: ShortcutModifiers) throws -> BoundAction {
        let keys = try #require(KeyCombination(key: key, modifiers: modifiers))
        return .custom(CustomAction(title: title, keys: keys))
    }

    /// The six VS Code gestures exactly as documented in README.md (App profiles > VS Code).
    static func expectedBindings() throws -> ActionBindings {
        let hyper: ShortcutModifiers = [.control, .option, .command]
        return try ActionBindings([
            Gesture(.left): custom("Go Back", "-", [.control]),
            Gesture(.down, .up): custom("Reload Window", "r", hyper),
            Gesture(.left, .right): custom("Close Tab", "w", [.command]),
            Gesture(.right, .down): custom("Run in Terminal", "t", hyper),
            Gesture(.right, .up): custom("Duplicate Workspace", "d", hyper),
            Gesture(.left, .down): custom("New File", "n", hyper),
        ])
    }

    @Test func profileShipsUnderItsBundleIdentifierFileName() {
        let profile = Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier)
        #expect(profile?.source == "com.microsoft.VSCode.json")
        #expect(profile?.bundleIdentifier == Self.bundleIdentifier)
    }

    @Test func profileBindsExactlyTheDocumentedGestures() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let expected = try Self.expectedBindings()
        #expect(profile.bindings == expected)
    }

    @Test func overlayReplacesBackAndKeepsTheOtherGlobalGestures() throws {
        let bindings = Self.loadCatalog().bindings(forBundleIdentifier: Self.bundleIdentifier)
        let expected = ActionBindings(.globalDefaults).overlaid(with: try Self.expectedBindings())
        #expect(bindings == expected)
        #expect(bindings.actions.count == 10)
        #expect(bindings.action(for: Gesture(.left)) == (try Self.expectedBindings()).action(for: Gesture(.left)))
        #expect(bindings.action(for: Gesture(.up, .left)) == .builtIn(.undo))
        #expect(bindings.action(for: Gesture(.up, .right)) == .builtIn(.redo))
        #expect(bindings.action(for: Gesture(.down, .right)) == .builtIn(.closeWindow))
        #expect(bindings.action(for: Gesture(.up, .down)) == .builtIn(.openSettings))
    }

    @Test func otherAppsKeepGlobalBindings() {
        let catalog = Self.loadCatalog()
        #expect(catalog.bindings(forBundleIdentifier: "com.apple.TextEdit") == ActionBindings(.globalDefaults))
        #expect(catalog.bindings(forBundleIdentifier: "com.microsoft.VSCodeInsiders") == ActionBindings(.globalDefaults))
    }

    @Test(arguments: [
        (Gesture(.down, .up), "⌃⌥⌘R"),
        (Gesture(.left, .right), "⌘W"),
        (Gesture(.right, .down), "⌃⌥⌘T"),
        (Gesture(.right, .up), "⌃⌥⌘D"),
        (Gesture(.left, .down), "⌃⌥⌘N"),
        (Gesture(.left), "⌃-"),
    ] as [(Gesture, String)])
    func postsTheDocumentedShortcut(gesture: Gesture, displayText: String) throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        let action = try #require(profile.bindings.action(for: gesture))
        let shortcut = try #require(ActionShortcut.shortcut(for: action))
        #expect(shortcut.displayText == displayText)
    }
}
```

  Falls der Compiler die Tupel-Argumente mit `Gesture` ablehnt: Argumenttyp auf `[([Direction], String)]` ändern und im Test `Gesture(directions)` bauen. Sonst nichts ändern.
- **Schritte:**
  1. Branch anlegen (Befehl oben), `git config user.email` prüfen.
  2. Zeile 10 in `ShippedProfilesTests.swift` ändern.
  3. `VSCodeProfileTests.swift` mit obigem Inhalt anlegen.
  4. `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate`.
  5. Gefilterten Test laufen lassen.
- **Erwartetes RED:** Kompiliert. `profileShipsUnderItsBundleIdentifierFileName`, `profileBindsExactlyTheDocumentedGestures`, `overlayReplacesBackAndKeepsTheOtherGlobalGestures`, `postsTheDocumentedShortcut` schlagen fehl (Profil fehlt). `otherAppsKeepGlobalBindings` ist grün.
- **Verifikation:** Mac-Befehl mit `-only-testing:GestoMacTests/VSCodeProfileTests`.
- **Akzeptanzkriterien:**
  - [ ] Datei exakt wie oben, keine `try` innerhalb von `#expect(...)` außer ganz links
  - [ ] Erwartete Tests rot, Build ohne Warnungen
- **Commit:** keiner (Task 1 und 2 werden zusammen grün committet).

---

### Task 2: VS-Code-Profil ausliefern (GREEN)

- **Zweck & Ziel:** Das Profil als Daten ins Repo und damit ins App-Bundle bringen.
- **Betroffene Dateien:**
  - Erstellen: `Profiles/com.microsoft.VSCode.json`
  - Löschen: `Profiles/.gitkeep` (`git rm Profiles/.gitkeep`)
  - Aus Task 1: `GestoMac/Tests/GestoMacTests/VSCodeProfileTests.swift`, `GestoMac/Tests/GestoMacTests/ShippedProfilesTests.swift`, `GestoMac/Gesto.xcodeproj/project.pbxproj`
- **Exakter Inhalt `Profiles/com.microsoft.VSCode.json`** (2 Leerzeichen Einrückung, Zeilenumbruch am Ende):

```json
{
  "formatVersion": 1,
  "bundleIdentifier": "com.microsoft.VSCode",
  "comment": "Reload Window, Run in Terminal, Duplicate Workspace and New File need the keybindings.json entries from README.md (App profiles > VS Code).",
  "bindings": [
    {
      "gesture": ["left"],
      "title": "Go Back",
      "shortcut": { "key": "-", "modifiers": ["control"] }
    },
    {
      "gesture": ["down", "up"],
      "title": "Reload Window",
      "shortcut": { "key": "r", "modifiers": ["control", "option", "command"] }
    },
    {
      "gesture": ["left", "right"],
      "title": "Close Tab",
      "shortcut": { "key": "w", "modifiers": ["command"] }
    },
    {
      "gesture": ["right", "down"],
      "title": "Run in Terminal",
      "shortcut": { "key": "t", "modifiers": ["control", "option", "command"] }
    },
    {
      "gesture": ["right", "up"],
      "title": "Duplicate Workspace",
      "shortcut": { "key": "d", "modifiers": ["control", "option", "command"] }
    },
    {
      "gesture": ["left", "down"],
      "title": "New File",
      "shortcut": { "key": "n", "modifiers": ["control", "option", "command"] }
    }
  ]
}
```

- **Schritte:**
  1. Datei anlegen, `.gitkeep` per `git rm` löschen.
  2. `python3 -c "import json; json.load(open('/Users/paul/projects/Gesto/Profiles/com.microsoft.VSCode.json'))"` (JSON-Syntax).
  3. Gefilterte Tests `VSCodeProfileTests` und `ShippedProfilesTests`, dann Mac komplett.
  4. Build ohne Tests und Bundle prüfen: `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "error:|BUILD" && ls /Users/paul/projects/Gesto/GestoMac/build/Build/Products/Debug/Gesto.app/Contents/Resources/Profiles/` → enthält `com.microsoft.VSCode.json`. Eine alte `.gitkeep` aus früheren Builds kann dort liegen bleiben; das ist harmlos.
- **Randfälle:** Keine. Ein Fehler in der JSON-Datei würde in `ShippedProfilesTests.everyShippedProfileLoadsWithoutErrors` und `VSCodeProfileTests` auffallen.
- **Verifikation:** Mac komplett grün; Core unverändert (`swift test` grün).
- **Akzeptanzkriterien:**
  - [ ] Alle 5 Tests in `VSCodeProfileTests` grün (`postsTheDocumentedShortcut` mit 6 Argumenten)
  - [ ] `ShippedProfilesTests` grün, Profil im Bundle
- **Commit:** `Ship VS Code profile (#13, #14, #15)` mit `Profiles/com.microsoft.VSCode.json`, `Profiles/.gitkeep` (Löschung), den beiden Testdateien und `project.pbxproj`.

---

### Task 3: README – VS-Code-Abschnitt

- **Zweck & Ziel:** Einrichtung und Verhalten des Profils dokumentieren (Akzeptanzkriterium #13, #14, #15).
- **Betroffene Datei:** `README.md` (Englisch)
- **Änderungen:**
  1. Zeile 9 (Status): Satz „App profiles, the app menu, and the help bar are not built yet.“ ersetzen durch „The first app profile (VS Code) ships with the app; the app menu and the help bar are not built yet.“
  2. Zeile 20 (Feature): Klammer „(format and loader are in place; the first real profile, VS Code, follows)“ ersetzen durch „(first profile: VS Code, see below)“.
  3. Zeile 49 (Struktur): Kommentar „# App profiles as JSON files, copied into the app bundle (empty for now)“ ersetzen durch „# App profiles as JSON files, copied into the app bundle (VS Code so far)“. Spaltenausrichtung des Baums beibehalten.
  4. Neuer Unterabschnitt direkt vor `## Permissions` (nach dem Satz „Gestures are lists of … `ProfileDecoder.swift`.“), exakt:

````markdown
### VS Code

`Profiles/com.microsoft.VSCode.json` adds five gestures in VS Code and replaces the global ← (Back). The other global gestures keep working.

| Gesture | HUD title | Shortcut | VS Code command |
|---|---|---|---|
| ↓↑ | Reload Window | ⌃⌥⌘R | `workbench.action.reloadWindow` |
| ←→ | Close Tab | ⌘W | Close Editor (default, no setup) |
| →↓ | Run in Terminal | ⌃⌥⌘T | `workbench.action.terminal.runSelectedText` |
| →↑ | Duplicate Workspace | ⌃⌥⌘D | `workbench.action.duplicateWorkspaceInNewWindow` |
| ←↓ | New File | ⌃⌥⌘N | `workbench.action.files.newUntitledFile` |
| ← | Go Back | ⌃- | `workbench.action.navigateBack` (default, no setup) |

**Setup:** VS Code has no default shortcut for four of these commands. Run "Preferences: Open Keyboard Shortcuts (JSON)" in VS Code and add these entries to the array. Without them, ↓↑, →↓, →↑ and ←↓ do nothing.

```json
[
  { "key": "ctrl+alt+cmd+r", "command": "workbench.action.reloadWindow" },
  { "key": "ctrl+alt+cmd+t", "command": "workbench.action.terminal.runSelectedText", "when": "editorTextFocus" },
  { "key": "ctrl+alt+cmd+d", "command": "workbench.action.duplicateWorkspaceInNewWindow" },
  { "key": "ctrl+alt+cmd+n", "command": "workbench.action.files.newUntitledFile", "args": { "languageId": "plaintext" } }
]
```

- **Go Back:** replaces the global ← (⌘[), which is "Outdent Line" in VS Code and would change your code. ⌃- is VS Code's default shortcut for navigating back through the cursor history.
- **Close Tab:** sends ⌘W. VS Code closes the active editor and asks before discarding unsaved changes. The global ↓→ (close window, also ⌘W) stays active. The "Fenster schließen" switch in the settings does not turn off Close Tab.
- **Run in Terminal:** runs the selected editor text in the active terminal **without a confirmation from Gesto**, exactly like the VS Code command. It only fires while the editor has focus.
- **Duplicate Workspace:** opens a new window with the same folders.
- **New File:** opens an untitled file. To choose the file type, change `languageId` in the keybindings entry (for example `markdown` or `python`). The default is `plaintext`. Gesto has no picker for this.
- VS Code Insiders (`com.microsoft.VSCodeInsiders`) has no profile. The ⌃⌥⌘ shortcuts are not used by macOS or VS Code by default; check your own hotkey tools for clashes.
````

- **Verifikation:** Datei lesen; Snippet und Tabelle mit `Profiles/com.microsoft.VSCode.json` abgleichen (Gesten, Titel, Tasten).
- **Akzeptanzkriterien:**
  - [ ] Drei Zeilen ersetzt, Abschnitt exakt eingefügt
  - [ ] Hinweis „without a confirmation from Gesto“ vorhanden
- **Commit:** `Document the VS Code profile (#13, #14, #15)`

---

### Task 4: gesto_features.md – Entscheidungen

- **Zweck & Ziel:** Produktentscheidungen in der deutschen Feature-Liste festhalten.
- **Betroffene Datei:** `gesto_features.md` (Deutsch)
- **Änderungen:**
  1. Zeile 57: „- Neue Datei (Dateityp in den Einstellungen wählbar)“ ersetzen durch „- Neue Datei (Dateityp über `languageId` im keybindings.json-Eintrag wählbar, Standard Text)“.
  2. Nach dem Punkt „**App-Profile (entschieden, Issues #11, #12):** …“ (vor „**Zusatzfunktionen:**“) einfügen:
     „- **VS-Code-Profil (entschieden, Issues #13–#15):** ↓↑ Fenster neu laden (⌃⌥⌘R), ←→ Tab schließen (⌘W), →↓ Im Terminal ausführen (⌃⌥⌘T, ohne Rückfrage: bewusste Ausnahme, der Nutzer markiert den Text selbst), →↑ Workspace duplizieren (⌃⌥⌘D), ←↓ Neue Datei (⌃⌥⌘N, Dateityp über `languageId`), ← Zurück (⌃-, überschreibt die globale Geste ⌘[, weil das in VS Code „Zeile ausrücken“ ist). Befehle ohne Standardkürzel bekommen dokumentierte Einträge für VS Codes keybindings.json, keine Befehlsketten. Titel im Profil auf Englisch.“
- **Verifikation:** Datei lesen.
- **Commit:** `Record VS Code profile decisions (#13, #14, #15)`

---

### Task 5: Abschlussprüfung und manueller Test

- **Automatisch:**
  - Core: `swift build && swift test` grün (keine Änderungen erwartet).
  - Mac komplett grün, Anzahl notieren.
  - Release-Build ohne Warnungen.
  - `git status` sauber bis auf `GestoMac/Signing.xcconfig`.
  - Ergebnis in `tasks/todo.md` abhaken und committen: `Record final checks for VS Code profile (#13, #14, #15)`.
- **Manuell (Nutzer, signierter Build aus Xcode, echter Mac):**
  - **P1:** Die vier `keybindings.json`-Einträge aus dem README in VS Code einfügen.
  - **P2:** Console.app, Subsystem `com.paulp143.gesto`, Kategorie `profile`: `Loaded 1 profiles`, keine Fehler.
  - **C1:** In VS Code „Keyboard Shortcuts“ (⌘K ⌘S) → „Record Keys“ → ⌃⌥⌘R, T, D, N einzeln drücken: je nur der neue Eintrag.
  - **C2:** Systemeinstellungen → Tastatur → Tastaturkurzbefehle und laufende Hotkey-Tools auf ⌃⌥⌘R/T/D/N prüfen.
  - **V1 ↓↑:** HUD „Reload Window“, Fenster lädt neu.
  - **V2 ←→:** HUD „Close Tab“, aktiver Tab schließt; geänderte Datei → Speichern-Dialog von VS Code.
  - **V3 →↓:** `echo gesto` markieren → HUD „Run in Terminal“, Text läuft im Terminal. Ohne Auswahl wiederholen und Verhalten notieren. Mit Fokus in der Seitenleiste: nichts passiert.
  - **V4 →↑:** HUD „Duplicate Workspace“, neues Fenster mit denselben Ordnern.
  - **V5 ←↓:** HUD „New File“, neuer unbenannter Tab, Statusleiste „Plain Text“. `languageId` auf `markdown` ändern und wiederholen: Markdown-Datei, ohne Gesto-Neustart.
  - **V6 ↓→:** HUD „Fenster schließen“, sendet ⌘W.
  - **V7:** Globale Gesten ↑← Rückgängig, ↑→ Wiederholen, ↑↓ Einstellungen funktionieren in VS Code.
  - **V7b ←:** HUD „Go Back“. Cursor zwischen zwei Stellen springen (Zeile anklicken, woanders hin klicken), dann ←: Cursor springt zurück, der Text bleibt unverändert (kein Ausrücken).
  - **V8:** Wechsel zu Finder: VS-Code-Gesten lösen nichts aus, globale Gesten wirken. Zurück zu VS Code: Profil sofort aktiv.
  - **V9:** Einstellungen → Gesten → „Fenster schließen“ aus: ↓→ zeigt „(aus)“, ←→ schließt weiter den Tab. Wieder einschalten.
  - **V10:** Deutsches Layout (QWERTZ): V1, V2, V5 wiederholen.
  - **V11:** Aktivitätsanzeige: Gesto bleibt beim App-Wechsel nahe 0 % CPU.
  - **Aus #11/#12 noch offen – M5:** temporäre kaputte Kopie `Profiles/broken.json` mit `"action": "undoo"` anlegen, starten, Console zeigt `broken.json: bindings[…]: unknown action "undoo" (known: …)`, App läuft. Datei danach löschen, nicht committen.
- **Akzeptanzkriterien:**
  - [ ] Automatische Prüfungen grün
  - [ ] P1–P2, C1–C2, V1–V11, M5 vom Nutzer bestätigt
