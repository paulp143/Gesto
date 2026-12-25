import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("New gesture sheet")
struct NewGestureSheetTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private func makeSettings() -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    }

    private func makeModel(_ settings: SettingsModel) -> NewGestureModel {
        NewGestureModel(scope: .global, settings: settings, defaults: .globalDefaults, appPicker: FakeApplicationPicker())
    }

    /// Lays the sheet out in a hosting view and returns the size it asks for.
    private func layOut(_ model: NewGestureModel, _ settings: SettingsModel) -> CGSize {
        let sheet = NewGestureSheet(model: model, settings: settings, presence: GestureDialogPresence())
        let hosting = NSHostingController(rootView: sheet)
        hosting.view.layoutSubtreeIfNeeded()
        return hosting.view.fittingSize
    }

    private func expectFits(_ size: CGSize, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(size.width == NewGestureSheet.width, sourceLocation: sourceLocation)
        #expect(size.height > StrokeDrawingArea.size.height, sourceLocation: sourceLocation)
        #expect(size.height <= SettingsView.windowHeight, sourceLocation: sourceLocation)
    }

    @Test(arguments: [Language.german, Language.english])
    func anEmptyDialogFitsIntoTheSettingsWindow(language: Language) {
        Localization.$override.withValue(language) {
            let settings = makeSettings()
            expectFits(layOut(makeModel(settings), settings))
        }
    }

    @Test(arguments: [Language.german, Language.english])
    func aConflictWithNotesFits(language: Language) {
        Localization.$override.withValue(language) {
            let settings = makeSettings()
            settings.setAction(.back, enabled: false)
            let model = makeModel(settings)
            model.choose(.builtIn(.back))
            model.append(.right)
            #expect(model.conflict != nil && model.notes.count == 2)
            expectFits(layOut(model, settings))
        }
    }

    @Test(arguments: [Language.german, Language.english])
    func theLockedGestureFits(language: Language) {
        Localization.$override.withValue(language) {
            let settings = makeSettings()
            let model = makeModel(settings)
            for direction in QuitConfirmation.defaultGesture.directions {
                model.append(direction)
            }
            model.choose(.builtIn(.quitApp))
            #expect(model.lockedMessage != nil)
            expectFits(layOut(model, settings))
        }
    }

    @Test(arguments: [Language.german, Language.english])
    func aRecordedShortcutWithAConflictFits(language: Language) {
        Localization.$override.withValue(language) {
            let settings = makeSettings()
            let keys = FakeShortcutKeyDriver()
            let model = NewGestureModel(
                scope: .global, settings: settings, defaults: .globalDefaults,
                appPicker: FakeApplicationPicker(), driver: keys.driver
            )
            model.append(.right)
            model.toggleRecording()
            keys.send(.key(character: "k", modifiers: .command))
            #expect(model.recordedKeysText != nil && model.conflict != nil)
            expectFits(layOut(model, settings))
        }
    }

    @Test func theEmptyFieldCarriesTheHintAndAGestureRemovesIt() throws {
        let settings = makeSettings()
        let model = makeModel(settings)
        func hint() throws -> String? {
            let hosting = NSHostingView(rootView: NewGestureSheet(
                model: model, settings: settings, presence: GestureDialogPresence()
            ))
            hosting.frame = NSRect(origin: .zero, size: hosting.fittingSize)
            hosting.layoutSubtreeIfNeeded()
            func find(_ view: NSView) -> StrokeDrawingView? {
                (view as? StrokeDrawingView) ?? view.subviews.lazy.compactMap(find).first
            }
            return try #require(find(hosting)).hint
        }
        #expect(try hint() == NewGestureSheet.drawingHint)
        model.append(.up)
        #expect(try hint() == nil)
    }

    /// Eight directions that are bound nowhere; `replaced` puts a long action on them.
    private let longest = Gesture(.up, .right, .down, .left, .up, .right, .down, .left)

    private enum Occupancy: CaseIterable {
        /// The dialog shows the conflict.
        case occupied
        /// In a profile a global gesture is only announced.
        case globalOnly
        /// The confirmation gesture: locked.
        case locked
    }

    private enum Action: CaseIterable {
        case recorded, invalidName, builtInOff
    }

    /// The tallest the dialog gets: a message below the field, a conflict or a note about the gesture, every
    /// note about the action, the name field and a two-line message of the recording.
    private func tallest(_ occupancy: Occupancy, _ action: Action, profile: Bool) -> CGSize {
        let settings = makeSettings()
        settings.setAction(.back, enabled: false)
        let keys = FakeShortcutKeyDriver()
        let app = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
        settings.addAppProfile(app, reservedBundleIdentifiers: [])
        let shortcut = KeyCombination(key: "k", modifiers: .command)!
        settings.addUserShortcut(title: "A rather long shortcut name of forty chr", keys: shortcut, id: "long")
        let scope: GestureBindingScope = profile ? .userProfile(bundleIdentifier: "com.apple.safari") : .global
        let others = [Gesture(.right, .down, .right), Gesture(.right, .down, .left, .down),
                      Gesture(.left, .down, .right, .up, .left)]
        let reference: ActionReference = action == .builtInOff ? .builtIn(.back) : .userShortcut(id: "long")
        for gesture in others + (occupancy == .occupied ? [longest] : []) {
            let bound: ActionReference = gesture == longest ? .activateApp(app) : reference
            if profile {
                settings.setAppProfileBinding(bound, for: gesture, bundleIdentifier: "com.apple.safari")
            } else {
                settings.setGlobalBinding(bound, for: gesture, defaults: .globalDefaults)
            }
        }
        var gesture = longest
        if occupancy == .locked {
            gesture = QuitConfirmation.defaultGesture
        } else if occupancy == .globalOnly {
            settings.setGlobalBinding(.activateApp(app), for: longest, defaults: .globalDefaults)
        }
        let model = NewGestureModel(
            scope: scope, settings: settings, defaults: .globalDefaults,
            appPicker: FakeApplicationPicker(), driver: keys.driver
        )
        for direction in gesture.directions {
            model.append(direction)
        }
        if action == .builtInOff {
            model.choose(.builtIn(.back))
        } else {
            model.toggleRecording()
            keys.send(.key(character: "k", modifiers: .command))
            if action == .invalidName {
                model.shortcutTitle = "a\u{7}"
            }
        }
        // A click in the field and a second recording with a refused key: both messages stay.
        model.draw(.began, x: 1, y: 1)
        model.draw(.ended, x: 1, y: 1)
        model.toggleRecording()
        keys.send(.key(character: nil, modifiers: .command))
        return layOut(model, settings)
    }

    @Test(arguments: [Language.german, Language.english])
    func theTallestDialogStillFitsIntoTheSettingsWindow(language: Language) {
        Localization.$override.withValue(language) {
            var tallestHeight: CGFloat = 0
            for occupancy in Occupancy.allCases {
                for action in Action.allCases {
                    for profile in [false, true] {
                        tallestHeight = max(tallestHeight, tallest(occupancy, action, profile: profile).height)
                    }
                }
            }
            #expect(tallestHeight <= SettingsView.windowHeight)
        }
    }
}
