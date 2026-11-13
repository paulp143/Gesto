# Plan: Finder-Profil (Phase 3, Issues #16–#20)

Branch: `feat/16-20-finder-profile`, neu von aktuellem `main`. `main` enthält #63, #64 und #65 (Profil-Mechanismus und VS-Code-Profil), geprüft mit `git merge-base --is-ancestor 134ec04 origin/main`.

```bash
cd /Users/paul/projects/Gesto && git fetch -q origin && git checkout main && git pull -q --ff-only && git checkout -b feat/16-20-finder-profile
```

Die lokale Änderung an `GestoMac/Gesto.xcodeproj/xcshareddata/xcschemes/Gesto.xcscheme` wandert beim Checkout mit. Sie gehört nicht zu diesem Feature: **nie stagen**. `GestoMac/Signing.xcconfig` nie committen. Nie `git add -A` oder `git add .`, Dateien einzeln adden.
Vor dem ersten Commit: `git config user.email` muss `283554802+paulp143@users.noreply.github.com` sein.
Commit-Trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` (oder das jeweils aktive Modell laut System-Hinweis).

## Ziel

Zweites App-Profil ausliefern: Finder (`com.apple.finder`). Nur Daten (`Profiles/com.apple.finder.json`), Tests und Doku. **Kein neuer Swift-Code in `GestoCore` oder in den App-Quellen.**

- **#17:** Profildatei mit Bundle-ID `com.apple.finder`. Wird bei aktivem Finder geladen, alle globalen Gesten bleiben verfügbar (das Profil überschreibt keine).
- **#18 Vorheriger Ordner:** kein Profileintrag. Die globale Geste ← (eingebautes `back`, ⌘[ mit Rückfall ⌘Ö auf deutscher Tastatur, `GestoMac/Sources/GestoMac/ActionShortcut.swift:22-28`) ist im Finder schon „Zurück“. Nur dokumentiert.
- **#19 Info:** ↓↑ sendet ⌘I, ohne Prüfung der Auswahl. Abweichung vom Issue-Kriterium („ohne Auswahl passiert nichts“): Ohne Auswahl zeigt der Finder die Informationen des aktuellen Ordners. Dokumentiert.
- **#20 Ausschneiden:** zwei Gesten statt Befehlskette. ←↓ „Copy“ (⌘C), dann im Zielordner →↓ „Move Item Here“ (⌥⌘V). Gesto speichert keinen Zustand zwischen den Gesten und löscht nichts.

## Nutzerentscheidungen (fest, 2026-11-13)

| Geste | Titel (HUD) | Kürzel | Finder-Menü |
|---|---|---|---|
| ↓↑ | Get Info | ⌘I | File > Get Info |
| ←↓ | Copy | ⌘C | Edit > Copy |
| →↓ | Move Item Here | ⌥⌘V | Edit > Move Item Here (mit ⌥) |
| ← | (global) Zurück | ⌘[ / ⌘Ö | Go > Back, **kein Profileintrag** |

Gleiche Gestenplätze wie im VS-Code-Profil. Englische Titel nach Finder-Menü.

## Architekturentscheidungen

- **D1 Reines Datenprofil.** Alles, was der Finder braucht (eigene ⌘- und ⌥⌘-Kürzel, Overlay, Zuordnung per Bundle-ID), existiert schon und wird vom VS-Code-Profil genutzt. ⌥⌘V ist gültig, weil ⌘ enthalten ist (`GestoCore/Sources/GestoCore/KeyCombination.swift:39-43`). Der Hot Path bleibt ein Dictionary-Lookup (`ActionResolver.swift:47-53`).
- **D2 Kein Eintrag für ←.** Ein eigenes Kürzel ⌘[ hätte den ⌘Ö-Rückfall nicht. Auf deutschem Layout würde der US-Keycode gesendet, also ⌘Ü. Ein Eintrag `"action": "back"` wäre redundant (Overlay behält die globale Geste).
- **D3 Finder-Tests im Mac-Target** nach dem Muster von `VSCodeProfileTests.swift` und `VSCodeProfileBehaviorTests.swift`. Sie laden die Profile über `BundleProfileStorage` wie die App.
- **D4 README-Abschnittsleser reparieren.** `ShippedProfileConsistencyTests.vsCodeReadmeSection()` liest bis zur nächsten `\n## ` (`ShippedProfileConsistencyTests.swift:14-20`). Ein `### Finder` nach `### VS Code` würde mitgelesen, und `rows == 6` schlüge fehl. Neuer generischer Helper `readmeSection(named:)` endet bei der jeweils ersten `\n## ` oder `\n### `. Verworfen: Finder vor VS Code setzen (versteckt das Problem) oder ein festes Endmarker-Heading.
- **D5 Gemeinsamer Katalog-Loader** `ShippedProfilesTests.loadCatalog()`. `VSCodeProfileTests.loadCatalog()` bleibt unverändert, damit bestehende Tests unangetastet bleiben.
- **D6 README ist auf Englisch** (entgegen der Angabe in CLAUDE.md, die Datei ist faktisch Englisch, `README.md:126-179`). Neuer Abschnitt auf Englisch im Stil von `### VS Code`. `gesto_features.md` auf Deutsch.
- **D7 Unverändert bleibt** `VSCodeProfileBehaviorTests.leavingVSCodeRestoresBackAndComingBackReappliesTheProfile` (aktiviert `com.apple.finder` als „andere App“). Er bleibt grün, weil `activate` beim Wechsel von vscode zu finder `true` liefert (`ProfileSwitcher.swift:24-35`) und ← im Finder `.builtIn(.back)` bleibt.
- **D8 Keine UI-Änderung.** Der Tab „Gesten“ zeigt nur globale und geplante Gesten (`GestureOverview.swift:57-79`). `PlannedAction.catalog` (geplantes globales „copy“, `PlannedAction.swift:19`) bleibt unverändert.

## Befehle

- **Core:** `cd /Users/paul/projects/Gesto/GestoCore && swift build && swift test`
- **Mac (alle):** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO test 2>&1 | grep -E "Test run with|TEST (SUCCEEDED|FAILED)|✘|: error:|swift.*: warning:"`
- **Mac gefiltert:** gleicher Befehl, mit `-only-testing:GestoMacTests/<SuiteTypeName>` (mehrfach möglich) direkt vor `test`.
- **Release ohne Warnungen:** `cd /Users/paul/projects/Gesto/GestoMac && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Release -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "warning:|error:|BUILD" | grep -v appintents`

`xcodegen generate` überschreibt auch `Gesto.xcscheme`; das bleibt ungestaged. `project.pbxproj` ist versioniert. Nach neuen Testdateien immer `xcodegen generate` ausführen und `project.pbxproj` mitcommitten. Neue Testdateien werden über den Ordnerpfad `Tests/GestoMacTests` aufgenommen (`project.yml:53-54`), die neue JSON-Datei über die Ordnerreferenz `../Profiles` (keine pbxproj-Änderung nötig).

Baseline vor Beginn: Core 293 Tests, Mac 215 Tests, alle grün.

---

### Task 1: README-Abschnittsleser auf Unterabschnitte begrenzen (Refactor, grün bleibt grün)

- **Zweck & Ziel:** Der Konsistenztest liest einen README-Profilabschnitt nur noch bis zum nächsten `###`, damit ein folgender `### Finder` den VS-Code-Test nicht bricht.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Tests/GestoMacTests/ShippedProfilesTests.swift`
  - Ändern: `GestoMac/Tests/GestoMacTests/ShippedProfileConsistencyTests.swift`
- **Imports & Abhängigkeiten:** unverändert (`Foundation`, `GestoCore`, `Testing`).
- **Exakte Schnittstellen:**
  - In `ShippedProfilesTests` (nach `profilesDirectory`, vor dem ersten `@Test`) einfügen:
    ```swift
    /// Shipped profiles loaded like the app does at launch.
    static func loadCatalog() -> ProfileCatalog {
        let files = BundleProfileStorage(directory: profilesDirectory).loadProfileFiles()
        return ProfileCatalog.load(files, global: .globalDefaults).catalog
    }
    ```
  - In `ShippedProfileConsistencyTests`:
    ```swift
    private static func readmeSection(named name: String) throws -> String
    private static func shippedBindings(for bundleIdentifier: String) throws -> ActionBindings
    private static func checkReadmeTable(_ section: String, against bindings: ActionBindings) throws -> Int
    ```
- **Schritt-für-Schritt-Implementierungslogik:**
  1. Type-Doc der Suite ersetzen durch:
     `/// Ties the README sections of the shipped profiles ("VS Code", "Finder") and the project spec to the shipped profiles, so the documentation cannot drift from the data and a profile cannot silently drop out of the app.`
  2. `vsCodeReadmeSection()` samt Doc-Kommentar ersetzen durch:
     ```swift
     /// Text of README.md between "### <name>" and the next heading ("## " or "### "), so a
     /// following profile subsection is never read as part of this one.
     private static func readmeSection(named name: String) throws -> String {
         let readme = try String(contentsOf: repositoryRoot.appendingPathComponent("README.md"), encoding: .utf8)
         let start = try #require(readme.range(of: "### \(name)\n"))
         let rest = readme[start.upperBound...]
         let end = ["\n## ", "\n### "].compactMap { rest.range(of: $0)?.lowerBound }.min() ?? rest.endIndex
         return String(rest[..<end])
     }
     ```
  3. `gesture(fromArrows:)` unverändert lassen.
  4. `shippedBindings()` ersetzen durch:
     ```swift
     private static func shippedBindings(for bundleIdentifier: String) throws -> ActionBindings {
         try #require(ShippedProfilesTests.loadCatalog().profile(forBundleIdentifier: bundleIdentifier)).bindings
     }
     ```
  5. Neuen Helper direkt danach einfügen. Der Schleifenkörper wird **unverändert** aus `readmeTableMatchesTheShippedProfile` übernommen:
     ```swift
     /// Checks every README table row that starts with arrows against `bindings` (title and
     /// shortcut) and returns the number of checked rows.
     private static func checkReadmeTable(_ section: String, against bindings: ActionBindings) throws -> Int {
         var rows = 0
         for line in section.split(separator: "\n") where line.hasPrefix("|") {
             let cells = line.split(separator: "|", omittingEmptySubsequences: false)
                 .map { $0.trimmingCharacters(in: .whitespaces) }
                 .filter { !$0.isEmpty }
             guard cells.count >= 3, let gesture = gesture(fromArrows: cells[0]) else { continue }
             rows += 1
             let action = try #require(bindings.action(for: gesture), "README row \(cells[0]) has no binding")
             guard case .custom(let custom) = action else {
                 Issue.record("README row \(cells[0]) is not a custom action")
                 continue
             }
             #expect(custom.title == cells[1], "title of \(cells[0])")
             let shortcut = try #require(ActionShortcut.shortcut(for: action))
             #expect(shortcut.displayText == cells[2], "shortcut of \(cells[0])")
         }
         return rows
     }
     ```
  6. `readmeTableMatchesTheShippedProfile` wird zu:
     ```swift
     @Test func readmeTableMatchesTheShippedProfile() throws {
         let section = try Self.readmeSection(named: "VS Code")
         let bindings = try Self.shippedBindings(for: VSCodeProfileTests.bundleIdentifier)
         let rows = try Self.checkReadmeTable(section, against: bindings)
         #expect(rows == bindings.actions.count, "README lists \(rows) rows for \(bindings.actions.count) bindings")
         #expect(rows == 6)
     }
     ```
  7. In `readmeKeybindingsSnippetCoversTheCustomChords` nur zwei Zeilen ändern: `let section = try Self.vsCodeReadmeSection()` → `let section = try Self.readmeSection(named: "VS Code")` und `let bindings = try Self.shippedBindings()` → `let bindings = try Self.shippedBindings(for: VSCodeProfileTests.bundleIdentifier)`. Alle Assertions und Kommentare bleiben.
  8. `projectSpecCopiesTheProfilesFolderIntoTheApp` unverändert.
- **Randfälle:** Fehlt ein Abschnitt, schlägt `#require` fehl (gewollt). Ist kein weiterer Heading vorhanden, endet der Abschnitt am Dateiende (`?? rest.endIndex`).
- **Konkrete Test-Spezifikation:** Keine neuen Tests in diesem Task. Die drei bestehenden Tests der Suite und `ShippedProfilesTests` bleiben grün und unverändert in der Anzahl.
- **Verifikationsbefehl:** Mac gefiltert mit `-only-testing:GestoMacTests/ShippedProfileConsistencyTests -only-testing:GestoMacTests/ShippedProfilesTests`.
- **Commit:** `Read README profile sections up to the next subsection` (nur die zwei Testdateien).
- **Akzeptanzkriterien:**
  - [ ] Signaturen wie oben
  - [ ] Bestehende Tests grün, keine Warnungen
  - [ ] Kein Test und kein Kommentar entfernt

---

### Task 2: Finder-Inhaltstests (RED)

- **Zweck & Ziel:** Pinnt das ausgelieferte Finder-Profil: Gesten, Titel, Kürzel, Flags, Overlay.
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Tests/GestoMacTests/FinderProfileTests.swift`
  - Regeneriert: `GestoMac/Gesto.xcodeproj/project.pbxproj` (per `xcodegen generate`)
- **Imports:** `import Carbon.HIToolbox`, `import CoreGraphics`, `import Foundation`, `import GestoCore`, `import Testing`. Kein `@testable import` (die App-Quellen sind direkt ins Test-Bundle kompiliert).
- **Exakter Inhalt:**
  ```swift
  import Carbon.HIToolbox
  import CoreGraphics
  import Foundation
  import GestoCore
  import Testing

  /// Pins the shipped Finder profile (issues #16–#20). A typo in
  /// `Profiles/com.apple.finder.json` would only change a gesture silently, so it must fail here.
  @Suite("Finder profile")
  struct FinderProfileTests {
      static let bundleIdentifier = "com.apple.finder"

      static func loadCatalog() -> ProfileCatalog {
          ShippedProfilesTests.loadCatalog()
      }

      private static func custom(_ title: String, _ key: Character, _ modifiers: ShortcutModifiers) throws -> BoundAction {
          let keys = try #require(KeyCombination(key: key, modifiers: modifiers))
          return .custom(CustomAction(title: title, keys: keys))
      }

      /// The three Finder gestures exactly as documented in README.md (App profiles > Finder).
      static func expectedBindings() throws -> ActionBindings {
          try ActionBindings([
              Gesture(.down, .up): custom("Get Info", "i", [.command]),
              Gesture(.left, .down): custom("Copy", "c", [.command]),
              Gesture(.right, .down): custom("Move Item Here", "v", [.option, .command]),
          ])
      }

      @Test func profileShipsUnderItsBundleIdentifierFileName() {
          let profile = Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier)
          #expect(profile?.source == "com.apple.finder.json")
          #expect(profile?.bundleIdentifier == Self.bundleIdentifier)
      }

      @Test func profileBindsExactlyTheDocumentedGestures() throws {
          let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
          #expect(profile.bindings == (try Self.expectedBindings()))
      }

      /// Issue #18: the previous folder is the global ← (⌘[ / ⌘Ö), so the profile must not bind ←
      /// or reuse a built-in action.
      @Test func profileDoesNotOverrideBack() throws {
          let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
          #expect(profile.bindings.action(for: Gesture(.left)) == nil)
          for (gesture, action) in profile.bindings.actions {
              if case .builtIn = action {
                  Issue.record("\(gesture) is bound to a built-in action")
              }
          }
      }

      @Test func overlayKeepsAllGlobalGestures() throws {
          let bindings = Self.loadCatalog().bindings(forBundleIdentifier: Self.bundleIdentifier)
          let expected = try Self.expectedBindings()
          #expect(bindings == ActionBindings(.globalDefaults).overlaid(with: expected))
          #expect(bindings.actions.count == 8)
          #expect(bindings.action(for: Gesture(.left)) == .builtIn(.back))
          #expect(bindings.action(for: Gesture(.up, .left)) == .builtIn(.undo))
          #expect(bindings.action(for: Gesture(.up, .right)) == .builtIn(.redo))
          #expect(bindings.action(for: Gesture(.down, .right)) == .builtIn(.closeWindow))
          #expect(bindings.action(for: Gesture(.up, .down)) == .builtIn(.openSettings))
          for (gesture, action) in expected.actions {
              #expect(bindings.action(for: gesture) == action, "\(gesture)")
          }
      }

      @Test func otherAppsKeepTheirBindings() throws {
          let catalog = Self.loadCatalog()
          #expect(catalog.bindings(forBundleIdentifier: "com.apple.TextEdit") == ActionBindings(.globalDefaults))
          #expect(catalog.bindings(forBundleIdentifier: "com.cocoatech.PathFinder") == ActionBindings(.globalDefaults))
          let vsCode = ActionBindings(.globalDefaults).overlaid(with: try VSCodeProfileTests.expectedBindings())
          #expect(catalog.bindings(forBundleIdentifier: VSCodeProfileTests.bundleIdentifier) == vsCode)
      }

      @Test(arguments: [
          (Gesture(.down, .up), "⌘I"),
          (Gesture(.left, .down), "⌘C"),
          (Gesture(.right, .down), "⌥⌘V"),
      ] as [(Gesture, String)])
      func postsTheDocumentedShortcut(gesture: Gesture, displayText: String) throws {
          let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
          let action = try #require(profile.bindings.action(for: gesture))
          let shortcut = try #require(ActionShortcut.shortcut(for: action))
          #expect(shortcut.displayText == displayText)
      }

      /// Not parameterized: `CGEventFlags` stays out of test arguments under strict concurrency.
      @Test func postedKeysAndFlagsAreExact() throws {
          let profile = try #require(Self.loadCatalog().profile(forBundleIdentifier: Self.bundleIdentifier))
          func shortcut(_ gesture: Gesture) throws -> ActionShortcut {
              let action = try #require(profile.bindings.action(for: gesture))
              return try #require(ActionShortcut.shortcut(for: action))
          }

          let getInfo = try shortcut(Gesture(.down, .up))
          #expect(getInfo.modifiers == [.maskCommand])
          #expect(getInfo.characters == Array("i".utf16))
          #expect(getInfo.fallbackKeyCode == CGKeyCode(kVK_ANSI_I))

          let copy = try shortcut(Gesture(.left, .down))
          #expect(copy.modifiers == [.maskCommand])
          #expect(copy.characters == Array("c".utf16))
          #expect(copy.fallbackKeyCode == CGKeyCode(kVK_ANSI_C))

          let moveHere = try shortcut(Gesture(.right, .down))
          #expect(moveHere.modifiers == [.maskCommand, .maskAlternate])
          #expect(!moveHere.modifiers.contains(.maskShift))
          #expect(!moveHere.modifiers.contains(.maskControl))
          #expect(moveHere.characters == Array("v".utf16))
          #expect(moveHere.fallbackKeyCode == CGKeyCode(kVK_ANSI_V))
      }
  }
  ```
- **Randfälle:** `ActionBindings([...])` mit `try` vor dem Literal, wie in `VSCodeProfileTests.swift:24`. Kompiliert `#expect(profile.bindings == (try …))` nicht warnungsfrei, dann vorher `let expected = try Self.expectedBindings()` und `#expect(profile.bindings == expected)` schreiben (wie VS Code).
- **Test-Spezifikation:** 7 Testfunktionen (eine davon mit 3 Argumenten). Erwartung in diesem Task: **kompiliert ohne Warnung, schlägt fehl**, weil das Profil fehlt (`#require` nil bzw. Vergleiche gegen globale Bindings).
- **Verifikationsbefehl:** `cd /Users/paul/projects/Gesto/GestoMac && xcodegen generate`, dann Mac gefiltert mit `-only-testing:GestoMacTests/FinderProfileTests`. Erwartet: `TEST FAILED`, keine `error:`-Zeilen vom Compiler.
- **Commit:** keiner (zusammen mit Task 4).
- **Akzeptanzkriterien:**
  - [ ] Datei exakt wie oben
  - [ ] Kompiliert ohne Fehler und Warnungen
  - [ ] Tests rot aus dem richtigen Grund (Profil fehlt)

---

### Task 3: Finder-Verhaltenstests (RED)

- **Zweck & Ziel:** Prüft den Weg Katalog → `ProfileSwitcher` → `GestureActionDispatcher` wie in `AppDelegate` (#17–#20).
- **Betroffene Dateien:**
  - Erstellen: `GestoMac/Tests/GestoMacTests/FinderProfileBehaviorTests.swift`
  - Regeneriert: `GestoMac/Gesto.xcodeproj/project.pbxproj`
- **Imports:** `import Foundation`, `import GestoCore`, `import Testing`.
- **Exakter Inhalt:**
  ```swift
  import Foundation
  import GestoCore
  import Testing

  /// Records performed actions instead of sending shortcuts.
  @MainActor
  private final class FinderRecordingPerformer: GestureActionPerformer {
      private(set) var performed: [BoundAction] = []

      func perform(_ action: BoundAction) {
          performed.append(action)
      }
  }

  /// The shipped Finder profile on its way from the catalog through the switcher and the
  /// dispatcher, as `AppDelegate` wires it (issues #17–#20).
  @MainActor
  @Suite("Finder profile behavior")
  struct FinderProfileBehaviorTests {
      private let finder = FinderProfileTests.bundleIdentifier

      private func makeSwitcher() -> (ProfileSwitcher, GestureActionDispatcher, FinderRecordingPerformer) {
          let performer = FinderRecordingPerformer()
          let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
          let switcher = ProfileSwitcher(catalog: FinderProfileTests.loadCatalog(), dispatcher: dispatcher)
          return (switcher, dispatcher, performer)
      }

      private func expected(_ gesture: Gesture) throws -> BoundAction {
          try #require(try FinderProfileTests.expectedBindings().action(for: gesture))
      }

      @Test func activatingFinderRoutesGesturesToTheProfile() throws {
          let (switcher, dispatcher, performer) = makeSwitcher()
          let getInfo = try expected(Gesture(.down, .up))
          let copy = try expected(Gesture(.left, .down))
          let moveHere = try expected(Gesture(.right, .down))

          #expect(switcher.activate(bundleIdentifier: finder))
          #expect(switcher.activeProfile?.source == "com.apple.finder.json")
          dispatcher.dispatch(Gesture(.down, .up))
          dispatcher.dispatch(Gesture(.left, .down))
          dispatcher.dispatch(Gesture(.right, .down))
          dispatcher.dispatch(Gesture(.left))
          dispatcher.dispatch(Gesture(.up, .left))
          #expect(performer.performed == [getInfo, copy, moveHere, .builtIn(.back), .builtIn(.undo)])
      }

      @Test func leavingFinderRestoresTheGlobalGesturesAndComingBackReappliesTheProfile() throws {
          let (switcher, dispatcher, performer) = makeSwitcher()
          let getInfo = try expected(Gesture(.down, .up))

          switcher.activate(bundleIdentifier: finder)
          #expect(switcher.activate(bundleIdentifier: "com.apple.TextEdit"))
          #expect(switcher.activeProfile == nil)
          #expect(dispatcher.dispatch(Gesture(.down, .up)) == .unbound)
          #expect(dispatcher.dispatch(Gesture(.left, .down)) == .unbound)
          #expect(dispatcher.dispatch(Gesture(.right, .down)) == .unbound)
          dispatcher.dispatch(Gesture(.left))
          #expect(switcher.activate(bundleIdentifier: finder))
          dispatcher.dispatch(Gesture(.down, .up))
          #expect(performer.performed == [.builtIn(.back), getInfo])
      }

      @Test func switchingBetweenVSCodeAndFinderAppliesEachProfile() throws {
          let (switcher, dispatcher, performer) = makeSwitcher()
          let vsCode = try VSCodeProfileTests.expectedBindings()
          let reload = try #require(vsCode.action(for: Gesture(.down, .up)))
          let newFile = try #require(vsCode.action(for: Gesture(.left, .down)))
          let getInfo = try expected(Gesture(.down, .up))
          let copy = try expected(Gesture(.left, .down))

          switcher.activate(bundleIdentifier: VSCodeProfileTests.bundleIdentifier)
          dispatcher.dispatch(Gesture(.down, .up))
          dispatcher.dispatch(Gesture(.left, .down))
          switcher.activate(bundleIdentifier: finder)
          dispatcher.dispatch(Gesture(.down, .up))
          dispatcher.dispatch(Gesture(.left, .down))
          dispatcher.dispatch(Gesture(.left))
          #expect(performer.performed == [reload, newFile, getInfo, copy, .builtIn(.back)])
      }

      /// Issue #18: the previous folder is the global Back, with its built-in title.
      @Test func backInFinderIsTheGlobalBack() {
          let (switcher, dispatcher, _) = makeSwitcher()
          switcher.activate(bundleIdentifier: finder)
          #expect(dispatcher.resolver.resolve(Gesture(.left)) == .enabled(.builtIn(.back)))
          #expect(ActionPresentation.title(for: .builtIn(.back)) == "Zurück")
      }

      @Test func backSwitchTurnsOffBackInFinder() throws {
          let (switcher, dispatcher, performer) = makeSwitcher()
          let getInfo = try expected(Gesture(.down, .up))
          dispatcher.resolver.disabledActions = [.back]
          switcher.activate(bundleIdentifier: finder)

          #expect(dispatcher.dispatch(Gesture(.left)) == .disabled(.back))
          #expect(performer.performed.isEmpty)
          dispatcher.dispatch(Gesture(.down, .up))
          #expect(performer.performed == [getInfo])
          dispatcher.resolver.disabledActions = []
          dispatcher.dispatch(Gesture(.left))
          #expect(performer.performed == [getInfo, .builtIn(.back)])
      }

      @Test func actionSwitchesDoNotTurnOffFinderGestures() throws {
          let (switcher, dispatcher, _) = makeSwitcher()
          dispatcher.resolver.disabledActions = Set(GestureAction.allCases)
          switcher.activate(bundleIdentifier: finder)

          for (gesture, action) in try FinderProfileTests.expectedBindings().actions {
              #expect(dispatcher.resolver.resolve(gesture) == .enabled(action), "\(gesture)")
          }
          #expect(dispatcher.resolver.resolve(Gesture(.left)) == .disabled(.back))
          #expect(dispatcher.resolver.resolve(Gesture(.up, .left)) == .disabled(.undo))
          #expect(dispatcher.resolver.resolve(Gesture(.down, .right)) == .disabled(.closeWindow))
      }

      /// Issue #20: moving is two independent gestures. Copy never pastes on its own, and
      /// Move Item Here does not depend on a previous gesture, so Gesto keeps no state.
      @Test func moveIsTwoIndependentGesturesWithoutState() throws {
          let copy = try expected(Gesture(.left, .down))
          let moveHere = try expected(Gesture(.right, .down))

          let (switcher, dispatcher, performer) = makeSwitcher()
          switcher.activate(bundleIdentifier: finder)
          dispatcher.dispatch(Gesture(.left, .down))
          #expect(performer.performed == [copy])
          dispatcher.dispatch(Gesture(.right, .down))
          #expect(performer.performed == [copy, moveHere])

          let (freshSwitcher, freshDispatcher, freshPerformer) = makeSwitcher()
          freshSwitcher.activate(bundleIdentifier: finder)
          freshDispatcher.dispatch(Gesture(.right, .down))
          #expect(freshPerformer.performed == [moveHere])
      }

      /// Issue #19: Get Info is a plain ⌘I. The selection check was left out on purpose
      /// (without a selection Finder shows the info of the current folder, see README).
      @Test func getInfoIsAPlainShortcutWithoutSelectionCheck() throws {
          let (switcher, dispatcher, performer) = makeSwitcher()
          let getInfo = try expected(Gesture(.down, .up))
          switcher.activate(bundleIdentifier: finder)
          #expect(dispatcher.dispatch(Gesture(.down, .up)) == .enabled(getInfo))
          #expect(performer.performed == [getInfo])
      }

      @Test func onlyTheExactBundleIdentifierMatches() {
          let catalog = FinderProfileTests.loadCatalog()
          #expect(catalog.profile(forBundleIdentifier: "COM.APPLE.FINDER")?.source == "com.apple.finder.json")
          for other in ["com.apple.finder.Open", "com.cocoatech.PathFinder", "com.binarynights.ForkLift", "com.apple.TextEdit", ""] {
              #expect(catalog.profile(forBundleIdentifier: other) == nil, "\(other)")
          }
          #expect(catalog.profile(forBundleIdentifier: nil) == nil)
      }

      @Test func hudTitlesAreTheProfileTitles() throws {
          let titles = try FinderProfileTests.expectedBindings().actions.values.map(ActionPresentation.title(for:))
          #expect(Set(titles) == ["Get Info", "Copy", "Move Item Here"])
      }
  }
  ```
- **Randfälle:** Liefert `try #require(try …)` eine Warnung („no calls to throwing function occur within 'try'“ o. Ä.), in `expected(_:)` erst `let bindings = try FinderProfileTests.expectedBindings()` und dann `try #require(bindings.action(for: gesture))` schreiben. Der Typ-Name `FinderRecordingPerformer` muss sich von `BehaviorRecordingPerformer` (VS Code) unterscheiden; beide sind `private`, aber unterschiedliche Namen helfen beim Lesen.
- **Test-Spezifikation:** 10 Tests. Erwartung: kompiliert ohne Warnung, die meisten Tests rot (Profil fehlt). `backInFinderIsTheGlobalBack`, `backSwitchTurnsOffBackInFinder` (bis auf `getInfo`-`#require`) und `onlyTheExactBundleIdentifierMatches` können teilweise schon grün oder rot sein, das ist in Ordnung.
- **Verifikationsbefehl:** `xcodegen generate`, dann Mac gefiltert mit `-only-testing:GestoMacTests/FinderProfileBehaviorTests`. Erwartet: `TEST FAILED`, keine Compilerfehler.
- **Commit:** keiner (zusammen mit Task 4).
- **Akzeptanzkriterien:**
  - [ ] Datei exakt wie oben
  - [ ] Kompiliert ohne Fehler und Warnungen
  - [ ] Tests rot, weil das Profil fehlt

---

### Task 4: Finder-Profil ausliefern (GREEN)

- **Zweck & Ziel:** Die JSON-Datei, die Tasks 2 und 3 grün macht.
- **Betroffene Dateien:**
  - Erstellen: `Profiles/com.apple.finder.json`
- **Exakter Inhalt** (2 Leerzeichen Einrückung wie `Profiles/com.microsoft.VSCode.json`, Zeilenende `\n` am Schluss):
  ```json
  {
    "formatVersion": 1,
    "bundleIdentifier": "com.apple.finder",
    "comment": "Back (left) stays the global gesture. Moving a file takes two gestures: Copy (command C) on the selected items, then Move Item Here (option command V) in the target folder. Gesto keeps no state between them. See README.md (App profiles > Finder).",
    "bindings": [
      {
        "gesture": ["down", "up"],
        "title": "Get Info",
        "shortcut": { "key": "i", "modifiers": ["command"] }
      },
      {
        "gesture": ["left", "down"],
        "title": "Copy",
        "shortcut": { "key": "c", "modifiers": ["command"] }
      },
      {
        "gesture": ["right", "down"],
        "title": "Move Item Here",
        "shortcut": { "key": "v", "modifiers": ["option", "command"] }
      }
    ]
  }
  ```
- **Randfälle:** Der Decoder ignoriert `"comment"` (`ProfileDecoder.swift:27-39`). Kein `←`-Eintrag (D2).
- **Test-Spezifikation:** `FinderProfileTests`, `FinderProfileBehaviorTests`, `VSCodeProfileTests`, `VSCodeProfileBehaviorTests` (inkl. `leavingVSCodeRestoresBackAndComingBackReappliesTheProfile`), `ShippedProfilesTests` (`profiles.count == files.count`, jetzt 2) grün.
- **Verifikationsbefehl:** Mac (alle). Erwartet: `TEST SUCCEEDED`, 215 + 17 Testfunktionen (bzw. die von Xcode gemeldete Zahl inkl. Argumentfälle), 0 Fehler, keine `warning:`-Zeilen.
- **Commit:** `Ship Finder profile (#17, #18, #19, #20)`. Dateien einzeln: `Profiles/com.apple.finder.json`, `GestoMac/Tests/GestoMacTests/FinderProfileTests.swift`, `GestoMac/Tests/GestoMacTests/FinderProfileBehaviorTests.swift`, `GestoMac/Gesto.xcodeproj/project.pbxproj`. **Nicht** `Gesto.xcscheme`.
- **Akzeptanzkriterien:**
  - [ ] JSON exakt wie oben
  - [ ] Alle Mac-Tests grün, keine Warnungen
  - [ ] `git status` zeigt `Gesto.xcscheme` weiterhin als ungestaged

---

### Task 5: Tastenlage I, C, V auf deutschem Layout pinnen

- **Zweck & Ziel:** Belegt, dass ⌘I, ⌘C und ⌥⌘V auf QWERTZ die richtigen Tasten treffen und ⌥ die Tastensuche nicht beeinflusst (`KeyboardLayoutResolver.swift:12-13` sucht nur mit ⌘).
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Tests/GestoMacTests/KeyboardLayoutResolverTests.swift` (nur ergänzen, nach `noLayoutsUseTheMinusFallback`, vor `currentLayoutsIsNotEmpty`)
- **Exakter Inhalt:**
  ```swift
  /// Shortcuts of the Finder profile (⌘I, ⌘C, ⌥⌘V).
  private func finderShortcut(_ key: Character, _ modifiers: ShortcutModifiers) throws -> ActionShortcut {
      let keys = try #require(KeyCombination(key: key, modifiers: modifiers))
      return try #require(ActionShortcut(keys: keys))
  }

  @Test func germanFinderKeysStayOnTheirUSPositions() throws {
      let german = [try layout("com.apple.keylayout.German")]
      let info = KeyboardLayoutResolver.keyCode(
          for: try finderShortcut("i", [.command]), in: german, keyboardType: Self.keyboardType)
      let copy = KeyboardLayoutResolver.keyCode(
          for: try finderShortcut("c", [.command]), in: german, keyboardType: Self.keyboardType)
      let move = KeyboardLayoutResolver.keyCode(
          for: try finderShortcut("v", [.option, .command]), in: german, keyboardType: Self.keyboardType)
      #expect(info == 34)
      #expect(copy == 8)
      #expect(move == 9)
  }

  /// The lookup uses only the ⌘ state, so ⌥ in a profile shortcut never changes the key.
  @Test func optionDoesNotChangeTheResolvedKey() throws {
      for id in ["com.apple.keylayout.German", "com.apple.keylayout.US"] {
          let layouts = [try layout(id)]
          let plain = KeyboardLayoutResolver.keyCode(
              for: try finderShortcut("v", [.command]), in: layouts, keyboardType: Self.keyboardType)
          let withOption = KeyboardLayoutResolver.keyCode(
              for: try finderShortcut("v", [.option, .command]), in: layouts, keyboardType: Self.keyboardType)
          #expect(plain == 9, "\(id)")
          #expect(withOption == plain, "\(id)")
      }
  }
  ```
  (34 = `kVK_ANSI_I`, 8 = `kVK_ANSI_C`, 9 = `kVK_ANSI_V`.)
- **Randfälle:** Die Suite ist `@MainActor`; die neuen Funktionen erben das. Keine bestehenden Tests ändern.
- **Test-Spezifikation:** 2 neue Tests, sofort grün (Pinning).
- **Verifikationsbefehl:** Mac gefiltert mit `-only-testing:GestoMacTests/KeyboardLayoutResolverTests`.
- **Commit:** `Pin Finder shortcut keys on German layout`.
- **Akzeptanzkriterien:**
  - [ ] Beide Tests grün, keine Warnungen
  - [ ] Bestehende Tests der Suite unverändert und grün

---

### Task 6: README-Konsistenztests für Finder (RED)

- **Zweck & Ziel:** README-Tabelle „Finder“ muss zum ausgelieferten Profil passen; Abschnitte dürfen sich nicht überlappen.
- **Betroffene Dateien:**
  - Ändern: `GestoMac/Tests/GestoMacTests/ShippedProfileConsistencyTests.swift` (drei Tests nach `readmeKeybindingsSnippetCoversTheCustomChords`, vor `projectSpecCopiesTheProfilesFolderIntoTheApp`)
- **Exakter Inhalt:**
  ```swift
  @Test func finderReadmeTableMatchesTheShippedProfile() throws {
      let section = try Self.readmeSection(named: "Finder")
      let bindings = try Self.shippedBindings(for: FinderProfileTests.bundleIdentifier)
      let rows = try Self.checkReadmeTable(section, against: bindings)
      #expect(rows == bindings.actions.count, "README lists \(rows) rows for \(bindings.actions.count) bindings")
      #expect(rows == 3)
  }

  /// Finder uses only its default shortcuts, so its README section needs no setup snippet.
  @Test func finderReadmeSectionNeedsNoSetupSnippet() throws {
      let section = try Self.readmeSection(named: "Finder")
      #expect(!section.contains("```"))
  }

  /// Regression guard: a profile subsection must end at the next one.
  @Test func readmeProfileSectionsDoNotOverlap() throws {
      #expect(!(try Self.readmeSection(named: "VS Code")).contains("Get Info"))
      #expect(!(try Self.readmeSection(named: "Finder")).contains("Reload Window"))
  }
  ```
- **Randfälle:** Wenn `#expect(!(try …))` eine Warnung oder einen Fehler erzeugt, vorher `let vsCode = try Self.readmeSection(named: "VS Code")` und `let finder = try Self.readmeSection(named: "Finder")` binden.
- **Test-Spezifikation:** 3 Tests, rot, weil `### Finder` im README fehlt (`#require` schlägt fehl).
- **Verifikationsbefehl:** Mac gefiltert mit `-only-testing:GestoMacTests/ShippedProfileConsistencyTests`. Erwartet: 3 rot, die bestehenden grün.
- **Commit:** keiner (zusammen mit Task 7).
- **Akzeptanzkriterien:**
  - [ ] Tests wie oben, kompilieren ohne Warnung
  - [ ] Rot aus dem richtigen Grund

---

### Task 7: README – Finder-Abschnitt (GREEN)

- **Zweck & Ziel:** Nutzerdoku für das Finder-Profil; macht Task 6 grün.
- **Betroffene Dateien:**
  - Ändern: `README.md`
- **Schritt-für-Schritt:**
  1. Zeile 9: `The first app profile (VS Code) ships with the app;` → `App profiles for VS Code and Finder ship with the app;`
  2. Zeile 20: `(first profile: VS Code, see below)` → `(VS Code and Finder so far, see below)`
  3. Zeile 49: `(VS Code so far)` → `(VS Code and Finder so far)`
  4. Nach dem letzten Bullet des Abschnitts `### VS Code` (Zeile „- VS Code Insiders …“) und **vor** `## Permissions` eine Leerzeile und dann exakt einfügen:
     ```markdown
     ### Finder

     `Profiles/com.apple.finder.json` adds three gestures in Finder. It replaces no global gesture, so ← (Back) and all other global gestures keep working.

     | Gesture | HUD title | Shortcut | Finder menu item |
     |---|---|---|---|
     | ↓↑ | Get Info | ⌘I | File > Get Info |
     | ←↓ | Copy | ⌘C | Edit > Copy |
     | →↓ | Move Item Here | ⌥⌘V | Edit > Move Item Here (shown while ⌥ is held) |

     No setup is needed: all three are Finder's default shortcuts. The gestures act on the current selection, not on the item under the pointer; drawing a gesture does not change the selection.

     - **Previous folder:** the global ← (Back) sends ⌘[ (⌘Ö on German keyboards), which is Go > Back in Finder. The profile has no entry for it. The "Zurück" switch in the settings turns it off in Finder too.
     - **Get Info:** sends ⌘I without checking the selection. With items selected, Finder opens one info window per item, so many selected items open many windows. With nothing selected, Finder shows the info of the current folder.
     - **Move (cut and paste):** Finder has no cut for files, so moving takes two gestures. Select the items and draw ←↓ (Copy), then open the target folder and draw →↓ (Move Item Here). Gesto keeps no state between the two gestures and never pastes on its own. Finder removes the items from their old place only as part of the move. If the clipboard holds no Finder items or the move fails, nothing happens and the originals stay where they were. Gesto deletes nothing. If an item with the same name exists in the target, Finder asks before replacing it. ↑← (Undo, ⌘Z) undoes the move in Finder.
     - Mix-ups are harmless: →↓ is the mirror image of ↓→ (close window), ↓↑ of ↑↓ (Finder settings).
     - Open and save dialogs in other apps belong to those apps and keep their gestures. The Gestures tab in the settings lists only the global gestures.
     ```
- **Randfälle:** Die Tabelle hat bewusst **keine** ←-Zeile (der Konsistenztest verlangt, dass jede Pfeilzeile eine Profilbindung ist). Kein ```` ``` ```` im Finder-Abschnitt. Im VS-Code-Abschnitt nichts ändern.
- **Test-Spezifikation:** Task-6-Tests grün; `readmeTableMatchesTheShippedProfile` (VS Code) weiter `rows == 6`.
- **Verifikationsbefehl:** Mac gefiltert mit `-only-testing:GestoMacTests/ShippedProfileConsistencyTests`.
- **Commit:** `Document the Finder profile (#16–#20)` (README.md + ShippedProfileConsistencyTests.swift).
- **Akzeptanzkriterien:**
  - [ ] Alle Tests der Suite grün
  - [ ] Text exakt wie oben, Englisch

---

### Task 8: gesto_features.md – Entscheidungen festhalten

- **Zweck & Ziel:** Produktdoku (Deutsch) nennt die Finder-Entscheidungen.
- **Betroffene Dateien:**
  - Ändern: `gesto_features.md`
- **Schritt-für-Schritt:**
  1. Unter `### Finder` die drei Zeilen ersetzen durch:
     ```
     - Vorheriger Ordner (globale Geste ←, kein Profileintrag)
     - Info zur fokussierten Datei (⌘I)
     - Fokussierte Datei ausschneiden (zwei Gesten: Kopieren ⌘C, dann Objekt hierher bewegen ⌥⌘V)
     ```
  2. Im Abschnitt `## Offene Entscheidungen` direkt nach der Zeile `- **VS-Code-Profil (entschieden, Issues #13–#15):** …` einfügen:
     ```
     - **Finder-Profil (entschieden, Issues #16–#20):** ↓↑ Informationen (⌘I), ←↓ Kopieren (⌘C), →↓ Objekt hierher bewegen (⌥⌘V). Vorheriger Ordner braucht keinen Profileintrag: Die globale Geste ← (⌘[, auf deutscher Tastatur ⌘Ö) ist im Finder „Zurück“. ⌘I ohne Prüfung der Auswahl; ohne Auswahl zeigt der Finder die Informationen des aktuellen Ordners (Abweichung vom Issue-Kriterium „ohne Auswahl passiert nichts“). Ausschneiden in zwei Gesten statt einer Befehlskette: erst Kopieren, dann im Zielordner „Objekt hierher bewegen“. Gesto speichert keinen Zustand; schlägt das Einfügen fehl, bleibt die Quelle erhalten, nichts wird gelöscht. Bei Namenskonflikten fragt der Finder vor dem Ersetzen. Titel im Profil auf Englisch.
     ```
- **Test-Spezifikation:** keine (reine Doku).
- **Verifikationsbefehl:** `git diff gesto_features.md` sichten.
- **Commit:** `Record Finder profile decisions (#16–#20)`.
- **Akzeptanzkriterien:**
  - [ ] Beide Änderungen vorhanden, Deutsch, sonst nichts geändert

---

### Task 9: Abschlussprüfung und manueller Test

- **Zweck & Ziel:** Gesamtverifikation; manuelle Checkliste für den Nutzer.
- **Schritte:**
  1. Core: `swift build && swift test`, erwartet unverändert 293 Tests grün.
  2. Mac (alle): erwartet 215 + neue Tests, 0 Fehler, keine `warning:`.
  3. Release-Build: keine Warnungen, `BUILD SUCCEEDED`.
  4. `git status`: nur `Gesto.xcscheme` ungestaged, sonst sauber.
  5. `tasks/todo.md` abhaken, Ergebniszahlen eintragen. Commit: `Record final checks for Finder profile (#16–#20)`.
- **Manuelle Tests (Nutzer, signierter Build, Accessibility erteilt):**
  - **F1 Vorheriger Ordner:** drei Ordner nacheinander öffnen, ← zeichnen → je ein Ordner zurück. Auf deutschem Layout gleich (⌘Ö). Schalter „Zurück“ aus → ← tut im Finder nichts.
  - **F2 Info, eine Datei:** Datei auswählen, ↓↑ → Info-Fenster der Datei.
  - **F3 Info, mehrere:** 3 Objekte auswählen, ↓↑ → drei Fenster.
  - **F4 Info ohne Auswahl:** ↓↑ in einem Fenster → Info des aktuellen Ordners. Auch auf dem Schreibtisch ohne Fenster probieren und Ergebnis notieren (README ggf. anpassen).
  - **F5 Auswahl unverändert:** Geste über einer nicht ausgewählten Datei starten, während eine andere ausgewählt ist → Copy und Info wirken auf die ausgewählte.
  - **F6 Verschieben:** Datei auswählen, ←↓, Zielordner öffnen, →↓ → Datei verschoben, Quelle leer. ↑← (⌘Z) macht es rückgängig.
  - **F7 Einfügen scheitert:** Text in TextEdit kopieren, im Finder →↓ → nichts passiert, keine Datei verändert. Zusätzlich: Datei kopieren, Quelle manuell löschen, →↓ → Fehler oder nichts, sonst nichts gelöscht.
  - **F8 Namenskonflikt:** in Ordner mit gleichnamiger Datei verschieben → Finder fragt; „Stopp“ → beide bleiben.
  - **F9 Profilwechsel:** VS Code ↓↑ lädt neu, Finder ↓↑ öffnet Info, TextEdit ↓↑ tut nichts. Console.app (`com.paulp143.gesto`, Kategorie `profile`): „Loaded 2 profiles“, keine Fehler.
  - **F10 HUD:** Finder zeigt „Get Info“, „Copy“, „Move Item Here“; ← zeigt „Zurück“.
  - **F11 Deutsches Layout:** F2 und F6 auf QWERTZ wiederholen.
  - **F12 Öffnen-/Sichern-Dialog in TextEdit:** ↓↑ öffnet keine Finder-Info.
- **Nach Freigabe durch den Nutzer (nicht Teil von `/build`):** Akzeptanzkriterium in Issue #19 („Ohne Auswahl passiert nichts“) und den offenen Punkt in #18/#20 per Issue-Kommentar an die Entscheidungen anpassen.
- **Akzeptanzkriterien:**
  - [ ] Core, Mac und Release grün und ohne Warnungen, Zahlen in `tasks/todo.md`
  - [ ] Manuelle Tests F1–F12 als offener Nutzerpunkt in `tasks/todo.md`

## Risiken

- ⌥⌘V verschiebt nur, wenn die Zwischenablage Finder-Objekte enthält; sonst tut der Finder nichts.
- ⌘I mit vielen ausgewählten Objekten öffnet viele Fenster (dokumentiert).
- →↓ ist das Spiegelbild von ↓→ (Fenster schließen), ↓↑ von ↑↓ (Einstellungen). Verwechslungen sind im Finder harmlos.
- Menünamen im README sind die englischen. Mit deutscher Oberfläche: „Informationen“, „Kopieren“, „Objekt hierher bewegen“.
