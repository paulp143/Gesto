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
}
