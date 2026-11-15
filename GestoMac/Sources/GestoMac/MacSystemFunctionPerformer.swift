import AppKit
import GestoCore
import IOKit.hidsystem
import os

/// Platform seam for the global `SystemFunction`s the user binds to own gestures (issue #25).
/// Faked in tests.
@MainActor
protocol SystemFunctionPerformer: AnyObject {
    func perform(_ function: SystemFunction)
}

/// macOS implementation. Volume and brightness are simulated media keys (the system shows its own
/// HUD); Mission Control is started by opening its app. The two media-key groups do not share an
/// API: volume keys act on the default output device, brightness keys only reach the built-in
/// display and Apple displays (see README, "System functions").
@MainActor
final class MacSystemFunctionPerformer: SystemFunctionPerformer {
    nonisolated private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "action")

    static let missionControlBundleIdentifier = "com.apple.exposelauncher"
    static let missionControlFallbackPath = "/System/Applications/Mission Control.app"

    private let postMediaKey: @MainActor (Int32) -> Void
    private let openMissionControl: @MainActor () -> Void

    /// The defaults post the real events and start the real app. Tests pass recording closures:
    /// posting a media key would change the volume of the machine running them.
    init(
        postMediaKey: @escaping @MainActor (Int32) -> Void = { MacSystemFunctionPerformer.postMediaKey($0) },
        openMissionControl: @escaping @MainActor () -> Void = { MacSystemFunctionPerformer.openMissionControl() }
    ) {
        self.postMediaKey = postMediaKey
        self.openMissionControl = openMissionControl
    }

    func perform(_ function: SystemFunction) {
        // Deferred so the event-tap callback returns first and the mouse-up is handled before the
        // system function starts. The task inherits the main actor.
        if let keyType = Self.mediaKeyType(for: function) {
            Task { [postMediaKey] in postMediaKey(keyType) }
        } else {
            Task { [openMissionControl] in openMissionControl() }
        }
    }

    /// `NX_KEYTYPE_*` of the media key behind `function`; `nil` for `.missionControl`.
    nonisolated static func mediaKeyType(for function: SystemFunction) -> Int32? {
        switch function {
        case .volumeUp: NX_KEYTYPE_SOUND_UP
        case .volumeDown: NX_KEYTYPE_SOUND_DOWN
        case .toggleMute: NX_KEYTYPE_MUTE
        case .brightnessUp: NX_KEYTYPE_BRIGHTNESS_UP
        case .brightnessDown: NX_KEYTYPE_BRIGHTNESS_DOWN
        case .missionControl: nil
        case .playPause: NX_KEYTYPE_PLAY
        }
    }

    /// `data1` of an auxiliary-control-button event: `(keyType << 16) | (state << 8)`.
    nonisolated static func mediaKeyData1(keyType: Int32, isDown: Bool) -> Int {
        let state = isDown ? NX_KEYDOWN : NX_KEYUP
        return Int((keyType << 16) | (state << 8))
    }

    /// A system-defined media key event, marked as synthetic so the event tap ignores it. `nil` if
    /// the system cannot create it.
    static func mediaKeyEvent(keyType: Int32, isDown: Bool) -> CGEvent? {
        let state = isDown ? NX_KEYDOWN : NX_KEYUP
        guard let event = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: Int16(NX_SUBTYPE_AUX_CONTROL_BUTTONS),
            data1: mediaKeyData1(keyType: keyType, isDown: isDown),
            data2: -1
        )?.cgEvent else { return nil }
        event.setIntegerValueField(.eventSourceUserData, value: CGEventBridge.syntheticEventMarker)
        return event
    }

    /// One key press: creates down and up before posting either, so a key is never left pressed.
    private static func postMediaKey(_ keyType: Int32) {
        guard let down = mediaKeyEvent(keyType: keyType, isDown: true),
              let up = mediaKeyEvent(keyType: keyType, isDown: false) else {
            logger.error("Could not create a media key event")
            return
        }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private static func openMissionControl() {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: missionControlBundleIdentifier)
            ?? URL(fileURLWithPath: missionControlFallbackPath)
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error {
                logger.error("Could not open Mission Control: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
