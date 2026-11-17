import AppKit
import GestoCore
import SwiftUI
import Testing

/// Builds a key event as AppKit delivers it to `performKeyEquivalent`.
private func keyEvent(
    _ type: NSEvent.EventType = .keyDown,
    characters: String,
    modifiers: NSEvent.ModifierFlags,
    keyCode: UInt16
) throws -> NSEvent {
    try #require(NSEvent.keyEvent(
        with: type,
        location: .zero,
        modifierFlags: modifiers,
        timestamp: 0,
        windowNumber: 0,
        context: nil,
        characters: characters,
        charactersIgnoringModifiers: characters,
        isARepeat: false,
        keyCode: keyCode
    ))
}

private struct OtherKey: Sendable, CustomTestStringConvertible {
    let name: String
    let characters: String
    let modifiers: NSEvent.ModifierFlags
    let keyCode: UInt16

    var testDescription: String { name }
}

private let otherKeys: [OtherKey] = [
    OtherKey(name: "⌘⇧W", characters: "W", modifiers: [.command, .shift], keyCode: 13),
    OtherKey(name: "⌘Q", characters: "q", modifiers: [.command], keyCode: 12),
]

@MainActor
private func makeModel(_ exercises: [TutorialExercise]) -> TutorialModel {
    TutorialModel(progress: TutorialProgress(basicExercises: exercises), capture: GestureCaptureController())
}

@MainActor
private func makeView(_ model: TutorialModel, dependencies: TutorialDependencies = makeTestTutorialDependencies()) -> TutorialView {
    TutorialView(
        model: model,
        appMenu: AppMenuSettingsModel(settings: dependencies.settings, picker: dependencies.applicationPicker),
        dependencies: dependencies
    )
}

@MainActor
@Suite("Tutorial window", .serialized)
struct TutorialWindowTests {
    init() {
        // The test bundle has no host app; make sure an application object exists before
        // AppKit windows are created.
        _ = NSApplication.shared
    }

    @Test("window is configured as specified")
    func windowConfiguration() {
        let handle = AppKitTutorialWindow(model: makeModel([.anyGesture]), dependencies: makeTestTutorialDependencies())
        #expect(handle.window.title == "Gesto-Einführung")
        #expect(handle.window.styleMask == [.titled, .closable])
        #expect(handle.window.titlebarAppearsTransparent)
        #expect(handle.window.titleVisibility == .hidden)
        #expect(!handle.window.isReleasedWhenClosed)
        #expect(handle.window.delegate === handle)
    }

    @Test("⌘W closes and fires onClose once")
    func commandWClosesOnce() throws {
        let handle = AppKitTutorialWindow(model: makeModel([.anyGesture]), dependencies: makeTestTutorialDependencies())
        var calls = 0
        handle.onClose = { calls += 1 }
        let event = try keyEvent(characters: "w", modifiers: [.command], keyCode: 13)
        #expect(handle.window.performKeyEquivalent(with: event))
        #expect(calls == 1)
        let notification = Notification(name: NSWindow.willCloseNotification, object: handle.window)
        handle.windowWillClose(notification)
        #expect(calls == 1)
    }

    @Test("other shortcuts do not close the window", arguments: otherKeys)
    private func otherShortcutsDoNotClose(_ key: OtherKey) throws {
        let handle = AppKitTutorialWindow(model: makeModel([.anyGesture]), dependencies: makeTestTutorialDependencies())
        var calls = 0
        handle.onClose = { calls += 1 }
        let event = try keyEvent(characters: key.characters, modifiers: key.modifiers, keyCode: key.keyCode)
        #expect(!handle.window.performKeyEquivalent(with: event))
        #expect(calls == 0)
    }

    @Test("programmatic close fires onClose")
    func programmaticCloseFiresOnClose() {
        let handle = AppKitTutorialWindow(model: makeModel([.anyGesture]), dependencies: makeTestTutorialDependencies())
        var calls = 0
        handle.onClose = { calls += 1 }
        handle.close()
        #expect(calls == 1)
    }

    @Test("key callbacks are forwarded")
    func keyCallbacksAreForwarded() {
        let handle = AppKitTutorialWindow(model: makeModel([.anyGesture]), dependencies: makeTestTutorialDependencies())
        var received: [Bool] = []
        handle.onKeyChange = { received.append($0) }
        handle.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification, object: handle.window))
        handle.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: handle.window))
        #expect(received == [true, false])
    }

    @Test("closing clears the key callback")
    func closingClearsKeyCallback() {
        let handle = AppKitTutorialWindow(model: makeModel([.anyGesture]), dependencies: makeTestTutorialDependencies())
        handle.onKeyChange = { _ in }
        handle.onClose = {}
        handle.windowWillClose(Notification(name: NSWindow.willCloseNotification, object: handle.window))
        #expect(handle.onKeyChange == nil)
    }

    @Test("the factory builds an AppKit window")
    func factoryBuildsAppKitWindow() {
        let factory = AppKitTutorialWindowFactory(dependencies: makeTestTutorialDependencies())
        #expect(factory.makeWindow(model: makeModel([.anyGesture])) is AppKitTutorialWindow)
    }

    @Test("the view lays out for every step")
    func viewLaysOutForEveryStep() {
        // Step 1 has one exercise; step 2 is the app-menu grid and step 3 a text page, both without exercises.
        let model = makeModel([.anyGesture])
        for _ in 0..<TutorialStep.allCases.count {
            let host = NSHostingController(rootView: makeView(model))
            let size = host.view.fittingSize
            #expect(size == NSSize(width: TutorialView.width, height: TutorialView.height))
            model.continueToNextStep()
            model.continueToNextStep()
        }
    }

    @Test("the window keeps the fixed content size")
    func windowKeepsFixedContentSize() {
        let handle = AppKitTutorialWindow(model: makeModel([.anyGesture]), dependencies: makeTestTutorialDependencies())
        #expect(handle.window.contentLayoutRect.size == NSSize(width: TutorialView.width, height: TutorialView.height))
    }

    @Test("a shown window settles without a layout loop")
    func shownWindowSettles() {
        // The layout loop only happens on screen: AppKit aborts the app when a display cycle
        // does not settle. Showing the window and running the run loop reproduces that path.
        let handle = AppKitTutorialWindow(model: makeModel([.anyGesture]), dependencies: makeTestTutorialDependencies())
        handle.show()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
        #expect(handle.window.contentLayoutRect.size == NSSize(width: TutorialView.width, height: TutorialView.height))
        handle.close()
    }

    @Test("the app-menu step keeps the fixed size with eight apps and an error")
    func appMenuStepKeepsFixedSize() throws {
        let picker = FakeApplicationPicker(result: .invalid)
        let dependencies = makeTestTutorialDependencies(picker: picker)
        for (index, direction) in MenuDirection.allCases.enumerated() {
            let app = try #require(LauncherApp(bundleIdentifier: "com.example.app\(index)", name: "Very Long Application Name \(index)"))
            dependencies.settings.setLauncherApp(app, for: direction)
        }
        let model = makeModel([])
        model.continueToNextStep()
        let appMenu = AppMenuSettingsModel(settings: dependencies.settings, picker: picker)
        appMenu.chooseApp(for: .up)
        let host = NSHostingController(rootView: TutorialView(model: model, appMenu: appMenu, dependencies: dependencies))
        #expect(host.view.fittingSize == NSSize(width: TutorialView.width, height: TutorialView.height))
        #expect(appMenu.errorMessage == AppMenuSettingsModel.invalidAppMessage)
    }

    @Test("a pick that finishes after the window closed is still stored")
    func latePickIsStoredAfterWindowClosed() throws {
        let mail = try #require(LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail"))
        let picker = FakeApplicationPicker(result: .picked(mail))
        picker.defersCompletion = true
        let dependencies = makeTestTutorialDependencies(picker: picker)
        let handle = AppKitTutorialWindow(model: makeModel([]), dependencies: dependencies)
        let appMenu = AppMenuSettingsModel(settings: dependencies.settings, picker: picker)
        appMenu.chooseApp(for: .up)
        #expect(picker.requests == 1)
        handle.close()
        picker.finish()
        #expect(dependencies.settings.launcherApps[.up] == mail)
    }

    @Test("the app-menu step can be passed without an app")
    func appMenuStepCanBePassedWithoutApp() {
        let model = makeModel([])
        model.continueToNextStep()
        #expect(model.progress.currentStep == .appMenu)
        #expect(model.progress.canContinue)
        model.continueToNextStep()
        #expect(model.progress.currentStep == .settings)
    }

    @Test("skipping on the app-menu step ends the tutorial")
    func skippingOnAppMenuStepEndsTutorial() {
        let model = makeModel([])
        model.continueToNextStep()
        model.skip()
        #expect(model.progress.end == .skipped)
    }

    @Test("the settings step changes no settings and keeps the fixed size")
    func settingsStepChangesNothing() {
        let storage = InMemorySettingsStorage()
        var opened: [SettingsTab] = []
        let dependencies = makeTestTutorialDependencies(
            settings: SettingsModel(store: SettingsStore(storage: storage)),
            openSettings: { opened.append($0) }
        )
        let model = makeModel([])
        model.continueToNextStep()
        model.continueToNextStep()
        let before = storage.data
        let host = NSHostingController(rootView: makeView(model, dependencies: dependencies))
        #expect(host.view.fittingSize == NSSize(width: TutorialView.width, height: TutorialView.height))
        #expect(storage.data == before)
        #expect(opened.isEmpty)
    }
}
