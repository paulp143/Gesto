import GestoCore
import Testing

/// Verifies issue #78: all 26 gestures from `gesten-standard-vorschlag.md` are set as defaults,
/// every default gesture is valid and unique, and none collide with each other or with the quit
/// confirmation gesture.
@Suite("Default bindings validation")
struct DefaultBindingsValidationTests {
    private static let proposedEntries: [(gesture: Gesture, reference: ActionReference)] = [
        // Dateien und Ablage
        (Gesture(.up, .down, .right), .builtIn(.newWindow)),
        (Gesture(.down, .left, .up), .builtIn(.save)),
        (Gesture(.up, .right, .down), .builtIn(.saveAs)),
        (Gesture(.down, .left), .builtIn(.newFolder)),
        (Gesture(.left, .up), .builtIn(.rename)),
        (Gesture(.left, .right, .up), .activateApp(.finder)),
        // Bearbeiten
        (Gesture(.down, .left, .right), .builtIn(.selectAll)),
        (Gesture(.left, .up, .down), .builtIn(.copy)),
        (Gesture(.up, .right, .up), .builtIn(.paste)),
        (Gesture(.right, .up, .left), .builtIn(.cut)),
        (Gesture(.left, .up, .right), .builtIn(.italic)),
        // Ansicht und Fenster
        (Gesture(.left, .right, .down), .builtIn(.toggleSidebar)),
        (Gesture(.right, .left, .up), .builtIn(.openHelp)),
        // Suche und Apps
        (Gesture(.right, .left, .down), .builtIn(.spotlight)),
        (Gesture(.down, .up, .down), .builtIn(.find)),
        (Gesture(.up, .right, .left), .builtIn(.switchApp)),
        // Medien und System
        (Gesture(.left, .down, .up), .system(.playPause)),
        (Gesture(.up, .right, .down, .left), .system(.volumeUp)),
        (Gesture(.down, .left, .up, .right), .system(.volumeDown)),
        (Gesture(.right, .left, .up, .down), .system(.toggleMute)),
        (Gesture(.left, .up, .right, .down), .system(.brightnessUp)),
        (Gesture(.down, .right, .left, .up), .system(.brightnessDown)),
        (Gesture(.down, .up), .builtIn(.screenshot)),
        // Gesto
        (Gesture(.right, .down, .left, .up), .builtIn(.openGestoSettings)),
        // Bestätigung: App beenden
        (Gesture(.up, .down, .up, .left), .builtIn(.quitApp)),
    ]

    @Test("all 26 gestures from the proposal are present and unique")
    func allTwentySixProposedGesturesArePresentAndUnique() {
        let allProposedGestures = Self.proposedEntries.map(\.gesture) + [QuitConfirmation.defaultGesture]
        #expect(allProposedGestures.count == 26)
        #expect(Set(allProposedGestures).count == 26)

        let defaults = ActionMap.globalDefaults
        for (gesture, reference) in Self.proposedEntries {
            #expect(defaults.reference(for: gesture) == reference)
        }
    }

    @Test("every default gesture is valid, non-empty, and has no duplicate consecutive directions")
    func everyDefaultGestureIsValid() {
        let allGestures = Array(ActionMap.globalDefaults.allReferences.keys) + [QuitConfirmation.defaultGesture]
        #expect(Set(allGestures).count == allGestures.count)

        for gesture in allGestures {
            #expect(!gesture.isEmpty)
            #expect(gesture.directions.count <= RecognizerConfiguration.defaultMaximumDirections)
            for pair in zip(gesture.directions, gesture.directions.dropFirst()) {
                #expect(pair.0 != pair.1)
            }
        }
    }

    @Test("built-in, system and app default bindings are disjoint and exclude quit confirmation")
    func builtInSystemAndQuitConfirmationAreDisjoint() {
        let defaults = ActionMap.globalDefaults
        let builtInKeys = Set(defaults.bindings.keys)
        let systemKeys = Set(defaults.systemBindings.keys)
        let appKeys = Set(defaults.appBindings.keys)
        #expect(defaults.allReferences.count == 32)
        #expect(!defaults.systemBindings.values.contains(.missionControl))
        #expect(builtInKeys.isDisjoint(with: systemKeys))
        #expect(builtInKeys.isDisjoint(with: appKeys))
        #expect(systemKeys.isDisjoint(with: appKeys))
        #expect(!builtInKeys.contains(QuitConfirmation.defaultGesture))
        #expect(!systemKeys.contains(QuitConfirmation.defaultGesture))
        #expect(!appKeys.contains(QuitConfirmation.defaultGesture))
    }

    @Test("default system function gestures behave as standard global entries and can be overridden, moved, and reset")
    func defaultSystemFunctionsAreStandardAndResettable() {
        var settings = GestoSettings()
        let playPauseGesture = Gesture(.left, .down, .up)
        let initial = settings.globalBindingEntries(defaults: .globalDefaults)
            .first { $0.gesture == playPauseGesture }
        #expect(initial?.origin == .standard)
        #expect(initial?.reference == .system(.playPause))

        // Override with another action, then restore back to default via setGlobalBinding
        settings.setGlobalBinding(.builtIn(.undo), for: playPauseGesture, defaults: .globalDefaults)
        let changed = settings.globalBindingEntries(defaults: .globalDefaults)
            .first { $0.gesture == playPauseGesture }
        #expect(changed?.origin == .changed(default: .system(.playPause)))
        #expect(changed?.reference == .builtIn(.undo))

        settings.setGlobalBinding(.system(.playPause), for: playPauseGesture, defaults: .globalDefaults)
        let normalized = settings.globalBindingEntries(defaults: .globalDefaults)
            .first { $0.gesture == playPauseGesture }
        #expect(normalized?.origin == .standard)

        // Move default system function to an unbound gesture
        let movedGesture = Gesture(.up, .right, .up, .right)
        settings.moveGlobalBinding(from: playPauseGesture, to: movedGesture, defaults: .globalDefaults)
        let afterMoveOld = settings.globalBindingEntries(defaults: .globalDefaults)
            .first { $0.gesture == playPauseGesture }
        let afterMoveNew = settings.globalBindingEntries(defaults: .globalDefaults)
            .first { $0.gesture == movedGesture }
        #expect(afterMoveOld?.origin == .removed(default: .system(.playPause)))
        #expect(afterMoveNew?.reference == .system(.playPause))
        #expect(afterMoveNew?.origin == .added)

        // Remove and reset
        settings.setGlobalBinding(nil, for: playPauseGesture, defaults: .globalDefaults)
        let removed = settings.globalBindingEntries(defaults: .globalDefaults)
            .first { $0.gesture == playPauseGesture }
        #expect(removed?.origin == .removed(default: .system(.playPause)))

        settings.resetGlobalBinding(for: playPauseGesture)
        let restored = settings.globalBindingEntries(defaults: .globalDefaults)
            .first { $0.gesture == playPauseGesture }
        #expect(restored?.origin == .standard)
        #expect(restored?.reference == .system(.playPause))
    }
}
