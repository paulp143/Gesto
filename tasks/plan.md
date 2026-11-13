# Plan: Globale Vorwärts-Geste → (Gegenstück zu ←)

Branch: bleibt `feat/16-20-finder-profile` (Entscheidung des Nutzers, kein neuer Branch). Die Arbeit liegt als eigene Commits über der Finder-Arbeit. Vor dem ersten Commit: `git config user.email` muss `283554802+paulp143@users.noreply.github.com` sein. `GestoMac/Signing.xcconfig` nie committen, nie `git add -A`, Dateien einzeln adden. `Gesto.xcscheme` nie stagen (xcodegen schreibt sie um).
Commit-Trailer: `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>` (oder das jeweils aktive Modell laut System-Hinweis).

## Ziel

Neue globale Aktion `forward` auf der Geste → (`Gesture(.right)`), das Gegenstück zu `back` auf ←.

- Kürzel ⌘]. Auf deutscher Tastatur erwarten Finder und Safari ⌘Ä: Gesto probiert „]“, dann „ä“ (Muster von `back`: „[“, dann „ö“). Rückfall: US-Tastencode `kVK_ANSI_RightBracket` (30).
- Titel in den Einstellungen und im HUD: „Vorwärts“. Einzeln abschaltbar im Tab „Gesten“ wie „Zurück“, Standard an (Issue #53).
- **VS-Code-Profil überschreibt → mit „Go Forward“ ⌃⇧-** (`workbench.action.navigateForward`, VS-Code-Standard, keine Einrichtung nötig). Grund: ⌘] ist in VS Code „Zeile einrücken“ und würde Code ändern (Spiegel des ←-Overrides „Go Back“ ⌃-).
- Das Finder-Profil bleibt unverändert und erbt das globale →.

## Nutzerentscheidungen (fest, 2026-11-13)

- Global + VS-Code-Override (nicht nur Finder, nicht ohne Override).
- Arbeit auf dem bestehenden Branch.
- Es gibt kein GitHub-Issue dafür. In der Doku wird keine Issue-Nummer genannt.

## Architekturentscheidungen

- **D1 Reihenfolge: erst VS-Code-Override, dann globales →.** Kein Commit sendet je ⌘] in VS Code. Die VS-Code-Overlay-Zahl ist vorher und nachher 11 (vorher 5 Globale + 7 Profileinträge − 1 Überlappung, nachher 6 + 7 − 2).
- **D2 Reines Anhängen:** `case forward` direkt nach `back` im Enum. Die Reihenfolge von `GestureAction.allCases` bestimmt die Reihenfolge in der Übersicht (`GestureOverview.swift:80-88`), „Vorwärts“ steht damit direkt unter „Zurück“. Keine Änderung an `ActionResolver`, `ActionBindings`, `GestoSettings`, `SettingsStore`, `GestureOverview`, `GesturesSettingsPane`, `PlannedAction`, `SettingsModel`, `AppDelegate`, `ProfileDecoder` (der Name „forward“ wird dort über `GestureAction(rawValue:)` automatisch gültig).
- **D3 Nur zwei erschöpfende `switch` auf `GestureAction`** (ohne `default`, brechen beim neuen Case den Build): `GestoMac/Sources/GestoMac/ActionShortcut.swift:19-53` und `ActionPresentation.swift:6-14`. Deshalb ist Slice 2 atomar über Core und Mac.
- **D4 Fixtures von Hand ändern, nicht regenerieren.** Sechs →-Fixtures haben kein `expectedAction` und würden nach der Bindung fehlschlagen (`FixtureTests.resolvesExpectedAction`, `FixtureTests.swift:67-72`). `reencodingMatchesCommittedBytes` (`:60-65`) vergleicht Bytes exakt, deshalb pro Datei genau eine eingefügte Zeile. Das Skript `generate_fixtures.swift` wird nur in den Spezifikationen angepasst. Ein Neugenerieren könnte Gleitkomma-Bytes der übrigen Dateien ändern.
- **D5 Zwei weitere Tests setzen ein ungebundenes → voraus:** `GestureFixtureTests.recordedInitOmitsNilExpectedAction` (`:99-106`) bekommt einen ↓-Strich, `ProfileSwitcherTests.alternatingProfilesAlwaysApplyTheLatest` (`:78-99`) nimmt ↑ statt →. Die Testabsicht bleibt gleich. Für → entstehen neue Tests.
- **D6 Settings-Kompatibilität ohne Code:** gespeichert wird die Menge der abgeschalteten Aktionen (`GestoSettings.swift:19-23`), eine neue Aktion ist standardmäßig an. Unbekannte Rohwerte werden beim Dekodieren verworfen (`:55-59,87-95`), ein älterer Build stürzt bei „forward“ nicht ab.
- **D7 CLAUDE.md wird NICHT geändert.** Der Abschnitt „Offene Entscheidungen“ listet die entschiedenen Kernaktionen ohne ⌘]. Das ist eine Änderung der Projektanweisungen und braucht die ausdrückliche Freigabe des Nutzers (siehe Hinweis am Ende des Plans).
- Verworfen: globales → zuerst (Zwischenstand würde in VS Code Code einrücken); getrennte `ActionMap` in `FixtureTests` (versteckt, dass Fixtures die ausgelieferten Defaults spiegeln); alle Fixtures neu erzeugen; `ProfileSwitcherTests` auf `.forward` umstellen (verliert die Unterscheidung „Profilbindung“ gegen „global“).

## Risiken

- **Versehentliches Auslösen:** Bisher tat ein reines → nichts. Jetzt sendet jeder Rechts-Zug ab 20 pt, der als → erkannt wird, ⌘]. Betroffen sind auch wackelige Striche, Striche mit Pause, flache Diagonalen (ca. 27–42°) und abgebrochene →↓/→↑ (zweites Stück unter 20 pt, Fixture `right_hook`). Das ist spiegelbildlich zum bestehenden Risiko bei ← gegen ←↓/←→. In VS Code landet ein abgebrochenes →↓ („Run in Terminal“) nun auf „Go Forward“, was harmlos ist (Cursorverlauf). Reine Rechtsklicks unter 20 pt spielen weiter den Klick nach (`StrokeTracker.swift:104-110`).
- **Xcode:** ⌘] ist „Shift Right“ (einrücken), Spiegel des bestehenden ⌘[. Rückgängig per ↑←, abschaltbar über den Schalter „Vorwärts“.
- Die Tastencodes für „ä“ (39) und „]“ auf deutschem Layout (nil unter ⌘) und der Rückfall auf Französisch sind erwartet, aber nicht gelaufen. Sie werden in den ersten Läufen von Slice 1 und 2 bestätigt. Liefert Französisch unerwartet „]“, den Test auf den eigenen Code des Layouts ändern statt entfernen.

## Befehle

- **CORE:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test 2>&1 | tail -5`
- **MAC:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test 2>&1 | grep -E "Test run with|TEST (SUCCEEDED|FAILED)|✘|: error:|swift.*: warning:"` (mit `-only-testing:GestoMacTests/<Suite>` vor `test` filtern)
- **REL:** `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Release -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "warning:|error:|BUILD" | grep -v appintents`

Baseline: Core 293, Mac 249, alle grün. „Test run with N tests“ zählt `@Test`-Funktionen, keine Argumentfälle (in Task 1 gegen die Baseline prüfen). Erwartete Summen: nach Task 1 Mac 252, nach Task 2 Core 298 und Mac 259, nach Task 3 Mac 264. Weichen die Zahlen ab, Ursache klären, nicht anpassen.

---

### Task 1: VS-Code-Profil – „Go Forward“ (⌃⇧-) (atomar: JSON + README-Zeile + Zähler)

- **Zweck & Ziel:** → in VS Code sendet ⌃⇧- („Go Forward“), schon bevor es das globale → gibt.
- **Betroffene Dateien:**
  - Ändern: `Profiles/com.microsoft.VSCode.json`, `README.md` (nur Tabelle und Einleitungssatz des VS-Code-Abschnitts)
  - Tests ändern: `GestoMac/Tests/GestoMacTests/VSCodeProfileTests.swift`, `VSCodeProfileBehaviorTests.swift`, `CustomActionShortcutTests.swift`, `KeyboardLayoutResolverTests.swift`, `ShippedProfileConsistencyTests.swift`
- **Imports:** `VSCodeProfileTests.swift` bekommt `import Carbon.HIToolbox` und `import CoreGraphics`.
- **Schritt-für-Schritt (RED zuerst, dann GREEN):**
  1. **RED, `VSCodeProfileTests`:**
     - Doc-Kommentar der Funktion `expectedBindings` (Zeile ca. 21): „six“ → „seven“.
     - In `expectedBindings()` direkt nach der ←-Zeile `Gesture(.right): custom("Go Forward", "-", [.control, .shift]),` einfügen.
     - Zähler `bindings.actions.count == 10` → `== 11`.
     - Nach der Zeile, die ← gegen `expectedProfile` prüft: `#expect(bindings.action(for: Gesture(.right)) == expectedProfile.action(for: Gesture(.right)))`.
     - Argumentliste von `postsTheDocumentedShortcut`: `(Gesture(.right), "⌃⇧-"),` ergänzen.
     - Neuer Test:
       ```swift
       /// ⌘] is "Indent Line" in VS Code; Go Forward must be ⌃⇧- without ⌘.
       @Test func goForwardPostsControlShiftMinusWithoutCommand() throws {
           let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
           let action = try #require(profile.bindings.action(for: Gesture(.right)))
           let shortcut = try #require(ActionShortcut.shortcut(for: action))
           #expect(shortcut.modifiers == [.maskControl, .maskShift])
           #expect(!shortcut.modifiers.contains(.maskCommand))
           #expect(shortcut.characters == Array("-".utf16))
           #expect(shortcut.fallbackKeyCode == CGKeyCode(kVK_ANSI_Minus))
       }
       ```
  2. **RED, `VSCodeProfileBehaviorTests`:**
     - In `activatingVSCodeRoutesGesturesToTheProfile`: `let goForward = try #require(profile.action(for: Gesture(.right)))` ergänzen, `dispatcher.dispatch(Gesture(.right))` direkt nach dem ←-Dispatch, Erwartung `[goBack, goForward, reload, .builtIn(.undo)]`.
     - In `hudTitlesAreTheProfileTitles`: `"Go Forward"` in die erwartete Menge.
  3. **RED, `CustomActionShortcutTests`:**
     ```swift
     @Test func controlShiftMinusForGoForward() throws {
         let keys = try #require(KeyCombination(key: "-", modifiers: [.control, .shift]))
         let shortcut = try #require(ActionShortcut(keys: keys))
         #expect(shortcut.characters == Array("-".utf16))
         #expect(shortcut.fallbackKeyCode == CGKeyCode(kVK_ANSI_Minus))
         #expect(shortcut.modifiers == [.maskControl, .maskShift])
         #expect(shortcut.displayText == "⌃⇧-")
     }
     ```
     Falls die Datei `Carbon.HIToolbox` oder `CoreGraphics` noch nicht importiert, ergänzen.
  4. **RED, `KeyboardLayoutResolverTests`** (neben `noLayoutsUseTheMinusFallback`, die Suche ignoriert ⇧):
     ```swift
     @Test func goForwardResolvesLikeGoBack() throws {
         let keys = try #require(KeyCombination(key: "-", modifiers: [.control, .shift]))
         let goForward = try #require(ActionShortcut(keys: keys))
         let german = KeyboardLayoutResolver.keyCode(
             for: goForward, in: [try layout("com.apple.keylayout.German")], keyboardType: Self.keyboardType)
         let us = KeyboardLayoutResolver.keyCode(
             for: goForward, in: [try layout("com.apple.keylayout.US")], keyboardType: Self.keyboardType)
         #expect(german == 44)
         #expect(us == 27)
     }
     ```
  5. **RED, `ShippedProfileConsistencyTests`:** `#expect(rows == 6)` → `#expect(rows == 7)`.
  6. **Rot prüfen:** MAC gefiltert mit `-only-testing:GestoMacTests/VSCodeProfileTests -only-testing:GestoMacTests/VSCodeProfileBehaviorTests -only-testing:GestoMacTests/CustomActionShortcutTests -only-testing:GestoMacTests/KeyboardLayoutResolverTests -only-testing:GestoMacTests/ShippedProfileConsistencyTests`. Kompiliert ohne Warnung, die VS-Code- und Konsistenztests sind rot.
  7. **GREEN, JSON:** In `Profiles/com.microsoft.VSCode.json` direkt nach dem „Go Back“-Eintrag (endet mit `},`) einfügen:
     ```json
         {
           "gesture": ["right"],
           "title": "Go Forward",
           "shortcut": { "key": "-", "modifiers": ["control", "shift"] }
         },
     ```
     (gleiche Einrückung wie der Eintrag „Go Back“).
  8. **GREEN, README:** Im Abschnitt `### VS Code`:
     - Satz „`Profiles/com.microsoft.VSCode.json` adds six gestures in VS Code.“ → „… adds seven gestures in VS Code.“ (Rest der Zeile in Task 4).
     - Neue Tabellenzeile direkt nach der Zeile `| ← | Go Back | ⌃- | … |`: `| → | Go Forward | ⌃⇧- | \`workbench.action.navigateForward\` (default, no setup) |`
- **Randfälle:** `KeyCombination` erlaubt „-“ mit ⌃ (`KeyCombination.swift:33,39-43`). Die Keybindings-Snippet-Prüfung verlangt Einträge nur für Chords mit ⌃⌥⌘, ⌃⇧- braucht keinen (`entries.count == 4` bleibt). Kein Test oder Kommentar wird entfernt.
- **Verifikationsbefehl:** gefilterter MAC-Lauf von Schritt 6 (grün), dann MAC voll. Erwartet 252 Tests, 0 Fehler, keine Warnungen.
- **Commit:** `Add Go Forward to the VS Code profile` (JSON, README, die fünf Testdateien).
- **Akzeptanzkriterien:**
  - [ ] Profil exakt wie oben, Tests rot vor und grün nach der JSON-Änderung
  - [ ] Mac 252 grün, keine Warnungen
  - [ ] `Gesto.xcscheme` nicht gestaged

---

### Task 2: Globale Aktion `forward` (atomar über Core und Mac)

- **Zweck & Ziel:** → löst überall „Vorwärts“ (⌘] / ⌘Ä) aus, abschaltbar, mit Titel und Übersichtszeile.
- **Warum atomar:** Der neue Case bricht `ActionShortcut.swift:20` und `ActionPresentation.swift:7`; die neue Bindung bricht sechs Fixtures und mehrere Zähler. Ein Core-Commit allein ließe GestoMac nicht kompilieren.
- **Betroffene Dateien (Quellen):**
  - `GestoCore/Sources/GestoCore/GestureAction.swift`
  - `GestoCore/Sources/GestoCore/ActionMap.swift`
  - `GestoMac/Sources/GestoMac/ActionShortcut.swift`
  - `GestoMac/Sources/GestoMac/ActionPresentation.swift`
  - `GestoCore/Scripts/generate_fixtures.swift`
  - Fixtures: `GestoCore/Tests/GestoCoreTests/Fixtures/{right,right_wobbly,diagonal_dominant,diagonal_ambiguous,right_pause_right,right_hook}.json`
- **Betroffene Dateien (Tests):** `ActionMapTests`, `ActionResolverTests`, `GestoSettingsTests`, `ProfileLoadErrorTests`, `ActionBindingsTests`, `ProfileCatalogTests`, `ProfileSwitcherTests`, `GestureFixtureTests` (alle in `GestoCore/Tests/GestoCoreTests/`); `ActionShortcutTests`, `ActionPresentationTests`, `GestureOverviewTests`, `KeyboardLayoutResolverTests`, `FinderProfileTests`, `FinderProfileBehaviorTests`, `VSCodeProfileBehaviorTests` (alle in `GestoMac/Tests/GestoMacTests/`).
- **Schritt-für-Schritt:**
  1. **RED, Tests ändern (Zeilennummern nach Task 1 per `grep` neu bestimmen):**
     - `ActionMapTests`: Argument `(Gesture(.right), .forward)` in die Bindungstabelle (Zeile ca. 7); die Liste der Rohwerte (Zeile ca. 45) wird `["back", "forward", "undo", "redo", "closeWindow", "openSettings"]`; neuer Test:
       ```swift
       /// ← and → are the only single-direction bindings; ↑ and ↓ stay free.
       @Test func singleDirectionGesturesBindOnlyBackAndForward() {
           #expect(ActionMap.globalDefaults.action(for: Gesture(.left)) == .back)
           #expect(ActionMap.globalDefaults.action(for: Gesture(.right)) == .forward)
           #expect(ActionMap.globalDefaults.action(for: Gesture(.up)) == nil)
           #expect(ActionMap.globalDefaults.action(for: Gesture(.down)) == nil)
       }
       ```
     - `ActionResolverTests`:
       ```swift
       @Test func disablingForwardKeepsBack() {
           let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.forward])
           #expect(resolver.resolve(Gesture(.right)) == .disabled(.forward))
           #expect(resolver.resolve(Gesture(.left)) == .enabled(.builtIn(.back)))
       }
       ```
       Passt der Initialisierer nicht, die in der Datei übliche Konstruktion (`ActionResolver(...)`) übernehmen.
     - `GestoSettingsTests` (Hilfsfunktionen `decode`, `encodedData`, `decoded` wie in der Datei vorhanden verwenden; passen die Namen nicht, die Nachbartests als Muster nehmen):
       ```swift
       @Test("stored data from before forward keeps forward on")
       func storedDataFromBeforeForwardKeepsForwardOn() {
           let settings = decode(#"{"disabledActions":["back","undo"],"gesturesEnabled":true}"#)
           #expect(settings.disabledActions == [.back, .undo])
           #expect(settings.isActionEnabled(.forward))
       }

       @Test("forward round-trips")
       func forwardRoundTrips() throws {
           let settings = GestoSettings(disabledActions: [.forward, .back])
           let data = try settings.encodedData()
           #expect(String(decoding: data, as: UTF8.self) == #"{"disabledActions":["back","forward"],"gesturesEnabled":true}"#)
           #expect(GestoSettings.decoded(from: data) == settings)
       }
       ```
     - `ProfileLoadErrorTests` (Zeile ca. 22): Text `(known: back, forward, undo, redo, closeWindow, openSettings)`.
     - `ActionBindingsTests`: Zähler 5 → 6 (Zeile ca. 32), 6 → 7 (Zeile ca. 38); nach Zeile ca. 28 `#expect(merged.action(for: Gesture(.right)) == .builtIn(.forward))`.
     - `ProfileCatalogTests`: Zähler 8 → 9 (Zeilen ca. 29 und 35; `valid_full` hat 4 Einträge, ↑← überlappt: 6 + 4 − 1 = 9).
     - `ProfileSwitcherTests.alternatingProfilesAlwaysApplyTheLatest`: in `other.json` `"gesture": ["up"]`; Kommentar „resolution of ↑“; Schleifenvariable `right` → `up`; `dispatcher.dispatch(Gesture(.up))`. Die Schritttabelle behält ihre Werte (↑ ist global und in `valid_full` ungebunden).
     - `GestureFixtureTests.recordedInitOmitsNilExpectedAction`: ↓-Strich `points([(2100, 1500), (2100, 1700)], startTime: 5000)`, Erwartung `fixture.expected == [.down]`, Rest unverändert. Neuer Test:
       ```swift
       @Test func recordedRightStrokeExpectsForward() throws {
           let fixture = GestureFixture(name: "recording_001", recordedPoints: points([(2100, 1500), (2300, 1500)], startTime: 5000))
           #expect(fixture.expected == [.right])
           #expect(fixture.expectedAction == .forward)
           #expect(String(decoding: try fixture.encodedJSON(), as: UTF8.self).contains(#""expectedAction" : "forward""#))
       }
       ```
     - `ActionShortcutTests`: Tabellenzeile `Row(action: .forward, character: "]", keyCode: kVK_ANSI_RightBracket, modifiers: [.maskCommand])` nach der `back`-Zeile; Anzeige-Argument `(GestureAction.forward, "⌘] / ⌘Ä")` nach dem `back`-Argument; zwei Tests:
       ```swift
       @Test func forwardFallsBackToLocalizedCharacterOfGermanApps() throws {
           // Finder and Safari use ⌘Ä for Forward on German keyboards, where "]" is not typable.
           let forward = try #require(ActionShortcut.shortcut(for: .forward))
           #expect(forward.characters == Array("]ä".utf16))
       }

       @Test func backAndForwardDifferOnlyInTheKey() throws {
           let back = try #require(ActionShortcut.shortcut(for: .back))
           let forward = try #require(ActionShortcut.shortcut(for: .forward))
           #expect(back.modifiers == forward.modifiers)
           #expect(back.fallbackKeyCode != forward.fallbackKeyCode)
       }
       ```
     - `ActionPresentationTests`: Argument `(GestureAction.forward, "Vorwärts")` nach dem `back`-Argument.
     - `GestureOverviewTests` (Zeilen ca. 19-20): Titel `["Zurück", "Vorwärts", "Rückgängig", "Wiederholen", "Fenster schließen", "Einstellungen öffnen"]`, Symbole `["←", "→", "↑←", "↑→", "↓→", "↑↓"]`; neuer Test:
       ```swift
       @Test("forward row follows back with its shortcut")
       func forwardRowFollowsBack() {
           let rows = defaultSections[0].rows
           #expect(rows.map(\.action).prefix(2) == [.back, .forward])
           let forward = rows.first { $0.action == .forward }
           #expect(forward?.id == "global.right")
           #expect(forward?.shortcutText == "⌘] / ⌘Ä")
           #expect(forward?.accessibilityLabel == "Vorwärts, Geste nach rechts, Kürzel ⌘] / ⌘Ä")
       }
       ```
       (`defaultSections`, Feldnamen und Label-Format an die vorhandenen Nachbartests angleichen.)
     - `KeyboardLayoutResolverTests`: `Expectation(character: "]", keyCode: 30)` in die US-Argumente, `Expectation(character: "]", keyCode: nil)` in die deutschen Argumente (Muster der vorhandenen „[“-Zeilen); neue Tests `germanForwardResolvesToLocalizedAeKey` (Deutsch, `shortcut(.forward)`, erwartet 39), `usForwardResolvesToBracketKey` (US, 30), `noLayoutsUseFallbackForForward` (`in: []`, 30), `secondLayoutIsUsedForForwardWhenFirstHasNoMatch` (Französisch, dann US, 30; Muster des Tests um Zeile 111-116).
     - `FinderProfileTests`: Zähler 8 → 9; nach der ←-Zeile `#expect(bindings.action(for: Gesture(.right)) == .builtIn(.forward))`.
     - `FinderProfileBehaviorTests`: in `actionSwitchesDoNotTurnOffFinderGestures` nach der `.disabled(.back)`-Zeile `#expect(dispatcher.resolver.resolve(Gesture(.right)) == .disabled(.forward))`.
     - `VSCodeProfileBehaviorTests`: in `leavingVSCodeRestoresBackAndComingBackReappliesTheProfile` nach dem ←-Dispatch im Finder zusätzlich `dispatcher.dispatch(Gesture(.right))`, Erwartung `[.builtIn(.back), .builtIn(.forward), goBack]`; Kommentar in `actionSwitchesDoNotTurnOffProfileGestures`: `// The overridden ← and → no longer depend on the "back" and "forward" switches; the other globals still do.`
  2. **Rot prüfen:** `swift build` im Core scheitert beim Kompilieren der Tests (`.forward` fehlt). Das ist der RED-Zustand.
  3. **GREEN, `GestureAction.swift`:** `case forward` direkt nach `case back`.
  4. **GREEN, `ActionMap.swift`:** in `globalDefaults` nach der ←-Zeile `Gesture(.right): .forward,`.
  5. **GREEN, `ActionShortcut.swift`:** neuer Arm nach `.back`:
     ```swift
     case .forward:
         ActionShortcut(
             // Finder and Safari localize Forward to ⌘Ä on German keyboards, where "]" is not typable.
             characters: Array("]ä".utf16),
             fallbackKeyCode: CGKeyCode(kVK_ANSI_RightBracket),
             modifiers: [.maskCommand]
         )
     ```
     Doc-Kommentar zu `displayText` (Zeile ca. 57-58) erweitern auf: `so Back reads "⌘[ / ⌘Ö" and Forward "⌘] / ⌘Ä"`. Bestehenden Text nicht kürzen.
  6. **GREEN, `ActionPresentation.swift`:** `case .forward: "Vorwärts"` direkt nach `.back`.
  7. **GREEN, Fixtures:** In jede der sechs Dateien `right`, `right_wobbly`, `diagonal_dominant`, `diagonal_ambiguous`, `right_pause_right`, `right_hook` als neue Zeile 5, direkt nach `  ],` (Zeile 4), genau `  "expectedAction" : "forward",` einfügen (Format wie `left.json` Zeile 5). Sonst nichts ändern (kein Trailing-Whitespace, Zeilenende unverändert).
  8. **GREEN, `generate_fixtures.swift`:** bei den Spezifikationen `right`, `right_wobbly`, `diagonal_dominant`, `diagonal_ambiguous`, `right_pause_right`, `right_hook` `expectedAction: nil` → `expectedAction: "forward"`.
  9. **Optional, ohne Repo-Änderung:** `swift Scripts/generate_fixtures.swift <Scratch-Ordner>` und `diff` der sechs Dateien gegen die eingecheckten. Sind sie gleich, gut. Weichen sie ab, bleibt die Handänderung.
- **Randfälle:** Alle Mac-Tests, die `GestureAction.allCases` oder die Zahl der Globalen nutzen, per Lauf prüfen (die Tests in `GesturesSettingsPaneTests`, `SettingsModelTests`, `PlannedActionTests` brauchen laut Blueprint keine Änderung; schlagen sie fehl, Ursache klären, nicht abschwächen). Kein Test, kein Kommentar wird entfernt.
- **Verifikationsbefehl:** CORE (erwartet 298), MAC voll (erwartet 259), REL ohne Warnungen.
- **Commit:** `Add global Forward gesture` (alle geänderten Quellen, Fixtures, Skript und Testdateien, einzeln gelistet).
- **Akzeptanzkriterien:**
  - [ ] Core 298, Mac 259 grün, Release ohne Warnungen
  - [ ] Genau sechs Fixtures mit einer eingefügten Zeile, `reencodingMatchesCommittedBytes` grün
  - [ ] ActionShortcut zeigt „⌘] / ⌘Ä“, Titel „Vorwärts“, Zeile steht direkt unter „Zurück“

---

### Task 3: Pins für Finder, Einstellungen und VS Code (nur ergänzend)

- **Zweck & Ziel:** Hält fest, dass → im Finder die globale Aktion bleibt, der Schalter wirkt und in VS Code nicht gilt. Diese Tests sollten sofort grün sein (Pinning, wie `f80adaf`). Schlägt einer fehl, ist es ein echter Fehler.
- **Betroffene Dateien:** `GestoMac/Tests/GestoMacTests/FinderProfileTests.swift`, `FinderProfileBehaviorTests.swift`, `VSCodeProfileBehaviorTests.swift`, `SettingsModelTests.swift` (Suite `SettingsDispatcherWiringTests`).
- **Neue Tests:**
  - `FinderProfileTests`:
    ```swift
    /// The next folder is the global → (⌘] / ⌘Ä); the profile must not bind →.
    @Test func profileDoesNotOverrideForward() throws {
        let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
        #expect(profile.bindings.action(for: Gesture(.right)) == nil)
    }
    ```
  - `FinderProfileBehaviorTests`:
    - `forwardInFinderIsTheGlobalForward`: Finder aktivieren; `resolve(Gesture(.right)) == .enabled(.builtIn(.forward))`; `ActionPresentation.title(for: .builtIn(.forward)) == "Vorwärts"`.
    - `forwardSwitchTurnsOffForwardInFinder`: `disabledActions = [.forward]`; Finder aktivieren; `dispatch(→) == .disabled(.forward)`; `performer.performed.isEmpty`; `dispatch(←) == .enabled(.builtIn(.back))`; `disabledActions = []`; `dispatch(→)`; Erwartung `performed == [.builtIn(.back), .builtIn(.forward)]`.
  - `VSCodeProfileBehaviorTests`:
    ```swift
    @Test func forwardSwitchDoesNotTurnOffGoForward() throws {
        let (switcher, dispatcher, _) = makeSwitcher()
        let bindings = try VSCodeProfileTests.expectedBindings()
        let goForward = try #require(bindings.action(for: Gesture(.right)))
        dispatcher.resolver.disabledActions = [.forward]
        switcher.activate(bundleIdentifier: vsCode)
        #expect(dispatcher.resolver.resolve(Gesture(.right)) == .enabled(goForward))
        switcher.activate(bundleIdentifier: "com.apple.TextEdit")
        #expect(dispatcher.resolver.resolve(Gesture(.right)) == .disabled(.forward))
    }
    ```
  - `SettingsDispatcherWiringTests` (Hilfsfunktion `wire` und `InMemorySettingsStorage` wie in den Nachbartests):
    ```swift
    @Test("switching Vorwärts off disables → and keeps ←")
    func forwardSwitchDisablesOnlyForward() {
        let (model, dispatcher, performer) = wire(InMemorySettingsStorage())
        model.setAction(.forward, enabled: false)
        #expect(dispatcher.dispatch(Gesture(.right)) == .disabled(.forward))
        dispatcher.dispatch(Gesture(.left))
        #expect(performer.performed == [.builtIn(.back)])
    }
    ```
    Passen Rückgabewerte oder Namen von `wire` nicht, den Nachbartest in der Datei als Muster nehmen.
- **Verifikationsbefehl:** MAC voll (erwartet 264), CORE (298).
- **Commit:** `Pin Forward in Finder, settings and VS Code`.
- **Akzeptanzkriterien:**
  - [ ] Alle neuen Tests grün, keine Warnungen
  - [ ] Bestehende Tests unverändert

---

### Task 4: Doku (README.md und gesto_features.md)

- **Zweck & Ziel:** Nutzer- und Produktdoku nennen → Vorwärts, den VS-Code-Override und den Finder-Fall.
- **Betroffene Dateien:** `README.md` (Englisch), `gesto_features.md` (Deutsch). Zeilennummern per `grep -n` prüfen, sie verschieben sich durch Task 1.
- **README.md:**
  1. Feature-Liste (Zeile ca. 16): `- Global core actions: back, forward, undo, redo, close window, open settings (each can be switched off individually)`
  2. Zeile ca. 83: Aktionsliste `` (`back`, `forward`, `undo`, `redo`, `closeWindow`, `openSettings`) ``
  3. Zeile ca. 99: `← back (⌘[), → forward (⌘]), ↑← undo (⌘Z), ↑→ redo (⌘⇧Z), ↓→ close window (⌘W), ↑↓ open settings (⌘,).`
  4. Zeile ca. 101: Satz zu „Back tries „[“ first and then „ö““ erweitern: `Back tries "[" first and then "ö", Forward tries "]" first and then "ä", because Finder and Safari use ⌘Ö and ⌘Ä on German keyboards.`
  5. Zeile ca. 132: `forward` in die Liste der bekannten Aktionsnamen aufnehmen (nach `back`).
  6. Zeile ca. 152: `` `Profiles/com.microsoft.VSCode.json` adds seven gestures in VS Code. ← (Go Back) and → (Go Forward) replace the global ← (Back) and → (Forward). The other global gestures keep working. ``
  7. Neuer Aufzählungspunkt direkt nach „- **Go Back:** …“: `- **Go Forward:** replaces the global → (⌘]), which is "Indent Line" in VS Code and would change your code. ⌃⇧- is VS Code's default shortcut for navigating forward through the cursor history. The "Vorwärts" switch in the settings does not apply to Go Forward in VS Code, and the Gestures tab in the settings still lists the global → (⌘]).`
  8. Finder-Abschnitt: Satz „It replaces no global gesture, so ← (Back) and all other global gestures keep working.“ → „… so ← (Back), → (Forward) and all other global gestures keep working.“ Neuer Aufzählungspunkt nach „- **Previous folder:** …“: `- **Next folder:** the global → (Forward) sends ⌘] (⌘Ä on German keyboards), which is Go > Forward in Finder. The profile has no entry for it. The "Vorwärts" switch in the settings turns it off in Finder too.` **Keine** → Zeile in der Finder-Tabelle (der Tabellentest verlangt eigene Aktionen und `rows == 3`) und keine Dreifach-Backticks im Finder-Abschnitt.
- **gesto_features.md:**
  1. Abschnitt „Globale Gesten“: Punkt `- Zurück (⌘[) und Vorwärts (⌘])` ergänzen (an der Stelle, an der Zurück genannt ist; ist dort nur „Zurück“ aufgeführt, dieses ersetzen).
  2. Abschnitt „VS Code“: `- Zurück und Vorwärts im Cursorverlauf (⌃-, ⌃⇧-)`.
  3. Abschnitt „Finder“: `- Nächster Ordner (globale Geste →, kein Profileintrag)`.
  4. Abschnitt „Mac-Gesten“: `- Zurück (←, ⌘[) und Vorwärts (→, ⌘]) wie in Finder und Safari.`
  5. Entscheidungszeile „Globale Kernaktionen (entschieden, Issue #7)“: Liste wird `Zurück ⌘[, Vorwärts ⌘], Rückgängig ⌘Z, …`; Satz zur deutschen Tastatur: `Auf deutscher Tastatur erwarten Finder und Safari für „Zurück“ ⌘Ö statt ⌘[ und für „Vorwärts“ ⌘Ä statt ⌘]; Gesto probiert „[“, dann „ö“ bzw. „]“, dann „ä“.` Ergänzen: `Ein einzelnes → löst seitdem Vorwärts aus, auch ein abgebrochenes →↓ oder →↑ mit zu kurzem zweitem Strich.`
  6. VS-Code-Entscheidungszeile: nach dem ←-Teil `, → Vorwärts (⌃⇧-, überschreibt die globale Geste ⌘], weil das in VS Code „Zeile einrücken“ ist)`.
  7. Finder-Entscheidungszeile: nach dem Vorheriger-Ordner-Satz `Nächster Ordner ebenso: globale Geste → (⌘], auf deutscher Tastatur ⌘Ä).`
  8. Keine Issue-Nummer nennen (es gibt kein Issue).
- **Verifikationsbefehl:** MAC voll (die README-Konsistenztests lesen die Datei), CORE, REL. Zusätzlich `git grep -n "back, undo"`: findet danach höchstens den Doc-Kommentar in `ActionShortcut.swift`.
- **Commit:** `Document the Forward gesture`.
- **Akzeptanzkriterien:**
  - [ ] Mac 264, Core 298 grün, Release ohne Warnungen
  - [ ] README bleibt Englisch, gesto_features.md Deutsch, nichts anderes geändert
  - [ ] `CLAUDE.md` unverändert

---

### Task 5: Abschlussprüfung und manueller Test

- **Schritte:** CORE, MAC voll, REL. `git status` zeigt nur `tasks/plan.md` und `tasks/todo.md` (und höchstens `Gesto.xcscheme`, nie stagen). `tasks/todo.md` abhaken, Zahlen eintragen, Commit `Record Forward gesture plan and final checks`.
- **Manuelle Tests (Nutzer, signierter Build, Accessibility erteilt):**
  1. **Finder (US):** Ordner öffnen, Unterordner öffnen, ←, dann →: Finder geht zum Unterordner zurück. HUD zeigt „Vorwärts“.
  2. **Finder (Deutsch):** dasselbe mit deutschem Layout (⌘Ä).
  3. **Safari (Deutsch):** zwei Seiten, ← und →: Verlauf geht zurück und vor.
  4. **VS Code:** Cursor in Datei, Definition anspringen (F12), ← (Go Back), dann →: Cursor springt zurück zur Definition; die Zeile wird **nicht** eingerückt, die Datei bleibt unverändert. HUD „Go Forward“. Auf deutschem Layout wiederholen.
  5. **VS Code ohne Einrichtung:** → funktioniert ohne Eintrag in `keybindings.json`.
  6. **Einstellungen > Gesten:** Zeile „Vorwärts“ direkt unter „Zurück“ mit „→“ und „⌘] / ⌘Ä“. Ausschalten: → in Finder und Safari tut nichts, HUD „Vorwärts (aus)“, ← geht weiter, in VS Code geht → weiter. Gesto neu starten: Schalter bleibt aus. Wieder einschalten: → geht.
  7. **Alte Einstellungen:** Mit Einstellungen des Vorgänger-Builds (einige Schalter aus) ist „Vorwärts“ nach dem Update an.
  8. **Kontextmenü:** Ein normaler Rechtsklick (auch mit kleinem Rechts-Versatz unter 20 pt) öffnet das Kontextmenü und sendet kein ⌘].
  9. **Xcode (Bewusstsein):** → im Editor rückt Zeilen ein (⌘]), ↑← macht es rückgängig. Wenn unerwünscht, „Vorwärts“ ausschalten oder später ein Xcode-Profil.
  10. **Abbruch-Strich:** Im Finder ein →↓ (Move Item Here) mit zu kurzem zweitem Strich zeichnen und beobachten: löst „Vorwärts“ aus (erwartet, siehe Risiken).
- **Akzeptanzkriterien:**
  - [ ] Core 298, Mac 264, Release ohne Warnungen, Zahlen in `tasks/todo.md`
  - [ ] Manuelle Tests 1–10 als offener Nutzerpunkt in `tasks/todo.md`

## Hinweise an den Nutzer (nicht Teil von `/build`)

- **CLAUDE.md:** Der Abschnitt „Offene Entscheidungen“ nennt die entschiedenen Kernaktionen ohne ⌘]. Soll ⌘] dort ergänzt werden? Das ändert eine Projektanweisung und passiert nur auf deine Freigabe.
- **Issue:** Für Vorwärts gibt es kein GitHub-Issue. Wenn du eines willst, den Skill `/create-issues` nutzen. Die Doku nennt bewusst keine Nummer.
