# Coverage-Baseline

Messung vom 01.12.2026, lokal mit Swift 6.4.2 und Xcode mit macOS-26-SDK. Die CI-Werte stammen aus dem ersten Lauf mit Coverage-Messung (Pull Request #183, 01.12.2026). Grundlage für #158 (Lücken schließen) und #161 (Schwellenwert).

## Gesamtwerte

| Modul | Dateien | Zeilen abgedeckt | Coverage roh | nach Ausnahmen | CI | Mindestwert |
| --- | --- | --- | --- | --- | --- | --- |
| GestoCore | 66 | 3659 von 3681 | 99,40 % | 99,40 % | 99,43 % (Linux, `swift:6.0`) | 98,4 % |
| GestoMac | 85 | 9669 von 11796 roh, 10904 nach Ausnahmen | 81,97 % | 88,67 % | 88,61 % (macos-latest), 88,54 % (macos-15) | 87,5 % |

Die GestoMac-Werte enthalten die Tests für `AppKitGestureFeedbackSurface` aus Task 6 (vorher lokal 80,77 % roh und 87,38 % nach Ausnahmen, CI 87,32 % auf macos-latest). Die CI-Werte nach Task 6 stammen aus den Läufen vom 01.12.2026 auf Commit `ec0998e` (Pull Request und `workflow_dispatch` mit macos-15).

Der lokale und der CI-Wert für GestoCore weichen um eine Zeile ab (macOS gegen Linux, Swift 6.4 gegen 6.0). Der Mindestwert für GestoCore gilt für den Linux-Wert, der Gate läuft im Job `core-linux`.

## Messung wiederholen

GestoCore (Repo-Wurzel, etwa 30 Sekunden):

```bash
cd ~/projects/Gesto/GestoCore && swift test --enable-code-coverage && cd .. && scripts/ci/coverage-report.sh --module core --codecov-json "$(cd GestoCore && swift test --show-codecov-path)" --exclude scripts/ci/coverage-exclude.txt
```

GestoMac (etwa 1 Minute):

```bash
cd ~/projects/Gesto/GestoMac && rm -rf build/Gesto.xcresult && xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug -destination 'platform=macOS' -derivedDataPath build/DerivedData -enableCodeCoverage YES -resultBundlePath build/Gesto.xcresult CODE_SIGNING_ALLOWED=NO test && cd .. && scripts/ci/coverage-report.sh --module app --xcresult GestoMac/build/Gesto.xcresult --exclude scripts/ci/coverage-exclude.txt
```

Das Skript schreibt nach `build/coverage/` (ignoriert vom Git): `coverage-<modul>.md`, `.tsv` und `.json`.

## Wie gemessen wird

- **GestoCore:** Das llvm-cov-JSON, das `swift test --enable-code-coverage` selbst schreibt. Gewertet werden nur Dateien unter `GestoCore/Sources/GestoCore`. Der Gesamtwert im JSON (`totals`) enthält auch Testdateien und wird nicht benutzt.
- **GestoMac:** `xccov` auf das xcresult, nur das Target `Gesto Debug.app`. Es enthält auch App-Dateien, die `GestoMacTests` nie kompiliert (ohne Host-App, siehe `GestoMac/project.yml`), mit 0 %.
- Die Werte der Targets `GestoCore` und `GestoMacTests.xctest` im xcodebuild-Report sind bedeutungslos, sie zählen nur, was die App-Tests aufrufen. Beispiel: `MenuDirectionClassifier` zeigt dort 54 %, in `swift test` 100 %.
- Gezählt werden Zeilen, keine Verzweigungen.

## Lücken unter 60 % nach Risiko

Vor Task 6 lagen nach Ausnahmen in GestoMac sechs Dateien unter 60 %, jetzt sind es fünf. In GestoCore gibt es keine.

| Datei | Coverage | Zeilen | Art | Entscheidung | Begründung oder Test |
| --- | --- | --- | --- | --- | --- |
| `AppKitGestureFeedbackSurface.swift` | 9 % → 100 % | 155 | Logik (Guards, Layout, Hinweiszeilen) | Test, erledigt | `AppKitGestureFeedbackSurfaceTests.swift` (12 Tests) |
| `ShortcutKeyMonitor.swift` | 27 % | 81 | Systemanbindung (NSEvent-Monitor) | gemessen, kein weiterer Test | siehe unten |
| `ApplicationPicker.swift` | 32 % | 47 | Systemanbindung (NSOpenPanel) | gemessen, kein weiterer Test | siehe unten |
| `AppLauncher.swift` | 42 % | 38 | Systemanbindung (NSWorkspace) | gemessen, kein weiterer Test | siehe unten |
| `LoginItemService.swift` | 44 % | 18 | Systemanbindung (SMAppService) | gemessen, kein weiterer Test | siehe unten |
| `SystemMouseDownMonitor.swift` | 59 % | 92 | Systemanbindung (CGEventTap) | gemessen, kein weiterer Test | siehe unten |

Die Logik in den fünf Systemanbindungen ist getestet: `ShortcutKeyMonitorTests`, `LauncherAppReaderTests`, `AppLauncherTests`, `LaunchAtLoginModelTests`, `SystemMouseDownMonitorTests`. Der Rest ist Anbindung an Systemfunktionen, die nur der Smoke-Test erreicht. Die Dateien bleiben gemessen, damit der Mindestwert ihre Tests schützt.

## 60–80 % mit hohem Risiko (nicht in #158)

Kandidaten für ein eigenes Folge-Issue:

| Datei | Coverage | Zeilen |
| --- | --- | --- |
| `MacGestureEventTap.swift` | 64 % | 398 |
| `CGEventBridge.swift` | 64 % | 103 |
| `MacSystemFunctionPerformer.swift` | 63 % | 73 |
| `BrowserSiteReader.swift` | 62 % | 152 |

Dazu liegen `UserShortcutsSection.swift` (72 %), `AppsSettingsPane.swift` (75 %) und `BlockedSettingsPane.swift` (76 %) im Bereich der Views.

## GestoCore (#158)

Alle Kandidaten aus #158 sind abgedeckt, es ist nichts zu tun. Der Namensabgleich aus dem Issue hat sie nur wegen anderer Testdateinamen als Lücken gezeigt.

| Datei | Coverage | Tests |
| --- | --- | --- |
| `GestureBlocking.swift` | 100 % | `GestureBlockStateTests`, `BlockedSiteTests`, `BlockedSiteInputTests` |
| `UserShortcuts.swift` | 100 % | `UserShortcutTests`, `UserShortcutMutationTests` |
| `MenuDirectionClassifier.swift` | 100 % | `MenuDirectionClassificationTests` |
| `BundledProfiles.swift` | 98,65 % | `BundledProfileBaseTests`, `BundledProfileBindingsTests`, `BundledProfileTemplateTests`, `BundledProfileUpdateTests` |
| `ActiveSiteSource.swift` | 100 % | `ActiveSiteGateTests` |
| `StrokeFeedback.swift` | 100 % | `StrokeTrackerFeedbackTests` |

Die schwächsten GestoCore-Dateien liegen bei 96 %: `ResettableSetting`, `ShortcutRecorder`, `BundledProfileBase`, `QuitConfirmation`.

## Ausnahmen

Ausgenommen sind nur Dateien, die Unit-Tests gar nicht erreichen (reine SwiftUI-Views, App-Einstieg und Zusammensetzung, dünne Systemanbindungen). Dateien, die eine Systemanbindung mit getesteter Logik mischen, und bereits getestete Views bleiben gemessen. Die Liste mit den Gründen steht nur in [scripts/ci/coverage-exclude.txt](../scripts/ci/coverage-exclude.txt). Ein Eintrag mit veraltetem Pfad lässt die Prüfung scheitern. Der Smoke-Test ([smoke-test.md](smoke-test.md)) deckt diese Dateien von Hand ab.

## CI-Laufzeit (#157)

| Job | vorher | nachher | Zuwachs |
| --- | --- | --- | --- |
| `GestoCore (Linux)` | 84 s | 107 s | 27 % |
| `GestoMac app (macos-latest)` | 179 s | 248 s | 39 % |

Vorher: letzter Lauf auf `main` vom 30.11.2026. Nachher: Lauf des Pull Requests #183. Die beiden Läufe liegen auf unterschiedlichem Code (`main` hat dazwischen Änderungen bekommen), der Vergleich ist deshalb nur ein Richtwert. Beide Jobs bauen weiterhin nur einmal: `core-linux` ohne separaten Build-Schritt, `app-macos` baut und testet in einem `xcodebuild test`, weil `-enableCodeCoverage` bei `xcodebuild build` nicht erlaubt ist.

## Schwellenwert (#161)

Die Mindestwerte stehen in [`scripts/ci/coverage-threshold.txt`](../scripts/ci/coverage-threshold.txt). Regel: CI-Wert minus 1 Prozentpunkt, auf eine Nachkommastelle abgerundet. Der Puffer fängt kleine Schwankungen zwischen Läufen und Runnern ab (macos-latest und macos-15 liegen 0,07 Punkte auseinander).

| Modul | Grundlage | Mindestwert | geprüft in |
| --- | --- | --- | --- |
| core | 99,43 % (`core-linux`) | 98,4 % | `core-linux`, jeder Pull Request |
| app | 88,54 % (niedrigerer Wert, macos-15) | 87,5 % | `app-macos`, Pull Requests auf macos-latest, `main` und `workflow_dispatch` zusätzlich auf macos-15 |

Verglichen wird der auf zwei Nachkommastellen gerundete Wert, den der Bericht anzeigt. Liegt er darunter, scheitert der Schritt „Coverage report“ und damit der Job; der Bericht wird trotzdem als Artefakt hochgeladen.

Pflege: Wächst die Coverage spürbar, den Mindestwert im selben Pull Request anheben (Ratsche). Senken nur mit Begründung im Pull Request, zum Beispiel wenn neuer Code nur über den Smoke-Test erreichbar ist; dann eher die Datei mit Grund in die Ausnahmeliste aufnehmen.


## Anhang: alle Dateien

Lokale Messung vom 01.12.2026.

### GestoCore

| File | Lines | Coverage | Status |
| --- | --- | --- | --- |
| GestoCore/Sources/GestoCore/ActionBindings.swift | 26/26 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ActionMap.swift | 33/33 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ActionProfile.swift | 7/7 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ActionResolver.swift | 30/30 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ActiveSiteSource.swift | 26/26 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/AppMenuFeedback.swift | 5/5 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/AppMenuRing.swift | 31/31 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/AppMenuTracker.swift | 100/100 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/AppProfiles.swift | 124/124 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/BindingOverride.swift | 173/179 | 96.65 % | measured |
| GestoCore/Sources/GestoCore/BlockedSite.swift | 78/79 | 98.73 % | measured |
| GestoCore/Sources/GestoCore/BlockedSiteInput.swift | 169/171 | 98.83 % | measured |
| GestoCore/Sources/GestoCore/BoundAction.swift | 12/12 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/BundledProfileBase.swift | 48/50 | 96.00 % | measured |
| GestoCore/Sources/GestoCore/BundledProfiles.swift | 220/223 | 98.65 % | measured |
| GestoCore/Sources/GestoCore/Direction.swift | 8/8 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/DisabledSites.swift | 229/231 | 99.13 % | measured |
| GestoCore/Sources/GestoCore/FixtureFileNaming.swift | 27/27 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GestoSettings.swift | 339/339 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/Gesture.swift | 17/17 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GestureActionDispatcher.swift | 43/43 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GestureAssignment.swift | 35/35 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GestureBlocking.swift | 100/100 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GestureCapture.swift | 14/14 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GestureContinuations.swift | 33/33 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GestureFixture.swift | 56/56 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GestureInputController.swift | 70/70 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GesturePoint.swift | 5/5 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GestureRecognizer.swift | 65/65 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GestureTrigger.swift | 6/6 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/GlobalBindings.swift | 131/131 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/HelpBarActivationPolicy.swift | 8/8 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/HelpBarSelection.swift | 11/11 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/JSONValue.swift | 46/46 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/KeyCombination.swift | 58/59 | 98.31 % | measured |
| GestoCore/Sources/GestoCore/LauncherApp.swift | 28/28 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/MenuDirection.swift | 38/38 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/MenuDirectionClassifier.swift | 42/42 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/MenuDirectionConfiguration.swift | 13/13 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/MenuSlots.swift | 13/13 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/PointerEvent.swift | 5/5 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ProfileCatalog.swift | 63/63 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ProfileDecoder.swift | 151/152 | 99.34 % | measured |
| GestoCore/Sources/GestoCore/ProfileLoadError.swift | 64/64 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ProfileStorage.swift | 4/4 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ProfileSwitcher.swift | 30/30 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/QuitConfirmation.swift | 54/56 | 96.43 % | measured |
| GestoCore/Sources/GestoCore/RecognizerConfiguration.swift | 13/13 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ReleaseFeed.swift | 83/83 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ReleaseFeedTransport.swift | 6/6 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ReleaseVersion.swift | 31/31 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ResettableSetting.swift | 28/29 | 96.55 % | measured |
| GestoCore/Sources/GestoCore/SettingsStore.swift | 16/16 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/ShortcutRecorder.swift | 30/31 | 96.77 % | measured |
| GestoCore/Sources/GestoCore/StoredAppProfile.swift | 43/43 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/StrokeFeedback.swift | 11/11 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/StrokeRecorder.swift | 68/68 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/StrokeTracker.swift | 83/83 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/StrokeTrail.swift | 37/37 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/SystemFunctionBindings.swift | 8/8 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/TutorialExercise.swift | 34/34 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/TutorialProgress.swift | 56/56 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/UpdateCheck.swift | 24/24 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/UpdateCheckController.swift | 79/79 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/UserShortcut.swift | 32/32 | 100.00 % | measured |
| GestoCore/Sources/GestoCore/UserShortcuts.swift | 89/89 | 100.00 % | measured |

### GestoMac

Stand nach Task 6.

| File | Lines | Coverage | Status |
| --- | --- | --- | --- |
| GestoMac/Sources/GestoMac/ActionPickerView.swift | 362/391 | 92.58 % | measured |
| GestoMac/Sources/GestoMac/ActionPresentation.swift | 92/92 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/ActionShortcut.swift | 167/167 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/AppActivationCoordinator.swift | 55/56 | 98.21 % | measured |
| GestoMac/Sources/GestoMac/AppDelegate.swift | 0/510 | 0.00 % | excluded |
| GestoMac/Sources/GestoMac/AppKitAppMenuPanelSurface.swift | 118/119 | 99.16 % | measured |
| GestoMac/Sources/GestoMac/AppKitGestureFeedbackSurface.swift | 155/155 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/AppKitHelpBarSurface.swift | 102/102 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/AppLauncher.swift | 16/38 | 42.11 % | measured |
| GestoMac/Sources/GestoMac/AppMenuPanelController.swift | 20/20 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/AppMenuPanelLayout.swift | 14/14 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/AppMenuSettingsPane.swift | 239/246 | 97.15 % | measured |
| GestoMac/Sources/GestoMac/AppProfilesSettingsModel.swift | 784/838 | 93.56 % | measured |
| GestoMac/Sources/GestoMac/AppVersion.swift | 17/17 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/AppearanceSettingsPane.swift | 220/225 | 97.78 % | measured |
| GestoMac/Sources/GestoMac/ApplicationPicker.swift | 15/47 | 31.91 % | measured |
| GestoMac/Sources/GestoMac/AppsSettingsPane.swift | 504/672 | 75.00 % | measured |
| GestoMac/Sources/GestoMac/BindingRowViews.swift | 437/535 | 81.68 % | measured |
| GestoMac/Sources/GestoMac/BlockedSettingsModel.swift | 166/166 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/BlockedSettingsPane.swift | 389/511 | 76.13 % | measured |
| GestoMac/Sources/GestoMac/BrowserSiteReader.swift | 94/152 | 61.84 % | measured |
| GestoMac/Sources/GestoMac/BundleProfileStorage.swift | 24/30 | 80.00 % | measured |
| GestoMac/Sources/GestoMac/CGEventBridge.swift | 66/103 | 64.08 % | measured |
| GestoMac/Sources/GestoMac/DebugMenuBarIcon.swift | 11/11 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/FixtureDirectoryWriter.swift | 33/34 | 97.06 % | measured |
| GestoMac/Sources/GestoMac/ForegroundAppTracker.swift | 19/24 | 79.17 % | measured |
| GestoMac/Sources/GestoMac/GeneralSettingsPane.swift | 232/255 | 90.98 % | measured |
| GestoMac/Sources/GestoMac/GestoApp.swift | 0/37 | 0.00 % | excluded |
| GestoMac/Sources/GestoMac/GestureCaptureController.swift | 52/52 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/GestureFeedbackController.swift | 115/115 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/GestureOverview.swift | 94/96 | 97.92 % | measured |
| GestoMac/Sources/GestoMac/GesturePresentation.swift | 27/27 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/GestureStatusModel.swift | 2/2 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/GestureStatusPresentation.swift | 16/16 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/GesturesSettingsPane.swift | 181/199 | 90.95 % | measured |
| GestoMac/Sources/GestoMac/GitHubReleaseFeedTransport.swift | 69/73 | 94.52 % | measured |
| GestoMac/Sources/GestoMac/GlobalBindingCardView.swift | 336/399 | 84.21 % | measured |
| GestoMac/Sources/GestoMac/GlobalBindingsSection.swift | 367/388 | 94.59 % | measured |
| GestoMac/Sources/GestoMac/GlobalBindingsSettingsModel.swift | 702/722 | 97.23 % | measured |
| GestoMac/Sources/GestoMac/HelpBarController.swift | 36/36 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/HelpBarLayout.swift | 56/58 | 96.55 % | measured |
| GestoMac/Sources/GestoMac/KeyboardLayoutResolver.swift | 90/90 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/LaunchAtLoginModel.swift | 39/39 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/LauncherIconCache.swift | 40/43 | 93.02 % | measured |
| GestoMac/Sources/GestoMac/LegacyDefaultsMigration.swift | 12/12 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/LoginItemService.swift | 8/18 | 44.44 % | measured |
| GestoMac/Sources/GestoMac/MacAccessibilityPermission.swift | 0/62 | 0.00 % | excluded |
| GestoMac/Sources/GestoMac/MacGestureEventTap.swift | 255/398 | 64.07 % | measured |
| GestoMac/Sources/GestoMac/MacShortcutActionPerformer.swift | 51/66 | 77.27 % | measured |
| GestoMac/Sources/GestoMac/MacSystemFunctionPerformer.swift | 46/73 | 63.01 % | measured |
| GestoMac/Sources/GestoMac/NewUserShortcutSheet.swift | 0/129 | 0.00 % | excluded |
| GestoMac/Sources/GestoMac/OneShotTimer.swift | 23/23 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/OverlayBackground.swift | 29/29 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/OverlayGeometry.swift | 119/119 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/OverlayMaterial.swift | 7/7 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/OverlayPanel.swift | 40/40 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/PermissionOnboarding.swift | 11/11 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/PermissionsSettingsPane.swift | 71/72 | 98.61 % | measured |
| GestoMac/Sources/GestoMac/RoutingActionPerformer.swift | 20/22 | 90.91 % | measured |
| GestoMac/Sources/GestoMac/SettingsComponents.swift | 128/134 | 95.52 % | measured |
| GestoMac/Sources/GestoMac/SettingsModel.swift | 218/218 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/SettingsTab.swift | 26/26 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/SettingsView.swift | 163/166 | 98.19 % | measured |
| GestoMac/Sources/GestoMac/SettingsWindow.swift | 69/77 | 89.61 % | measured |
| GestoMac/Sources/GestoMac/SettingsWindowController.swift | 29/29 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/ShortcutKeyMonitor.swift | 22/81 | 27.16 % | measured |
| GestoMac/Sources/GestoMac/SiteDetectionDiagnostics.swift | 100/102 | 98.04 % | measured |
| GestoMac/Sources/GestoMac/SpecialKeyCode.swift | 41/41 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/StatusMenu.swift | 0/72 | 0.00 % | excluded |
| GestoMac/Sources/GestoMac/StrokeRecordingController.swift | 0/82 | 0.00 % | excluded |
| GestoMac/Sources/GestoMac/SystemMouseDownMonitor.swift | 54/92 | 58.70 % | measured |
| GestoMac/Sources/GestoMac/TutorialAppMenuStep.swift | 236/238 | 99.16 % | measured |
| GestoMac/Sources/GestoMac/TutorialController.swift | 57/57 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/TutorialModel.swift | 79/81 | 97.53 % | measured |
| GestoMac/Sources/GestoMac/TutorialOnboarding.swift | 13/13 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/TutorialPresentation.swift | 95/96 | 98.96 % | measured |
| GestoMac/Sources/GestoMac/TutorialSettingsStep.swift | 117/120 | 97.50 % | measured |
| GestoMac/Sources/GestoMac/TutorialView.swift | 313/329 | 95.14 % | measured |
| GestoMac/Sources/GestoMac/TutorialWindow.swift | 60/60 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/USANSIKeyCode.swift | 52/52 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/UpdateCheckModel.swift | 80/82 | 97.56 % | measured |
| GestoMac/Sources/GestoMac/UserDefaultsSettingsStorage.swift | 9/9 | 100.00 % | measured |
| GestoMac/Sources/GestoMac/UserShortcutsSection.swift | 222/309 | 71.84 % | measured |
| GestoMac/Sources/GestoMac/UserShortcutsSettingsModel.swift | 188/194 | 96.91 % | measured |
| GestoMac/Sources/GestoMac/WorkspaceActivationObserver.swift | 33/33 | 100.00 % | measured |
