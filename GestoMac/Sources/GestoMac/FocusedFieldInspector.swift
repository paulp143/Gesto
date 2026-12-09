import AppKit
import ApplicationServices

/// Owner and kind of the element that has keyboard focus system-wide (issue #229). Only identifiers are
/// read, never the value of the field.
struct FocusedField: Sendable, Equatable {
    let bundleIdentifier: String?
    let role: String?
    let subrole: String?
}

/// One accepted (role, subrole) pair. A `nil` subrole accepts any subrole.
struct TypingFieldKind: Sendable, Equatable {
    let role: String
    let subrole: String?
}

/// Which focused field may receive typed search text (issue #229). Values come from spike 0b
/// (`tasks/spike-229.md`, 09.12.2026). Typing goes only to a search field of one of these apps.
/// Open point: nothing checks that the focused element is not the element the selection came from.
/// Verify on a real Mac before relying on the selection staying intact (Task 18).
struct TypingTargetRule: Sendable, Equatable {
    let bundleIdentifiers: Set<String>
    let fields: [TypingFieldKind]

    func accepts(_ field: FocusedField) -> Bool {
        guard let bundleIdentifier = field.bundleIdentifier,
              bundleIdentifiers.contains(bundleIdentifier),
              let role = field.role else { return false }
        return fields.contains { kind in
            kind.role == role && (kind.subrole == nil || kind.subrole == field.subrole)
        }
    }

    /// The Spotlight panel on macOS 26 reports `com.apple.campo`; the older `com.apple.Spotlight` is kept
    /// as an alternative. The search field is `AXTextField` with subrole `AXSearchField`.
    static let spotlight = TypingTargetRule(
        bundleIdentifiers: ["com.apple.campo", "com.apple.Spotlight"],
        fields: [TypingFieldKind(role: "AXTextField", subrole: "AXSearchField")]
    )

    /// The Finder search window. The rename field is `AXTextField` without subrole and is refused.
    static let finderSearch = TypingTargetRule(
        bundleIdentifiers: ["com.apple.finder"],
        fields: [TypingFieldKind(role: "AXTextField", subrole: "AXSearchField")]
    )
}

/// Source of the focused field, faked in tests.
@MainActor
protocol FocusedFieldInspecting: AnyObject {
    /// The focused element of the frontmost app, or `nil` if it cannot be read.
    func focusedField() -> FocusedField?
    /// The focused element itself, for identity checks only (`CFEqual`). Never read for its value.
    func focusedElement() -> AXUIElement?
}

/// Reads the focused element through Accessibility, with the messaging timeout of the browser reader.
@MainActor
final class MacFocusedFieldInspector: FocusedFieldInspecting {
    init() {}

    func focusedElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, MacBrowserAccessibility.messagingTimeout)
        guard let application = copyElement(kAXFocusedApplicationAttribute as String, of: system) else { return nil }
        AXUIElementSetMessagingTimeout(application, MacBrowserAccessibility.messagingTimeout)
        return copyElement(kAXFocusedUIElementAttribute as String, of: application)
    }

    func focusedField() -> FocusedField? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, MacBrowserAccessibility.messagingTimeout)
        guard let application = copyElement(kAXFocusedApplicationAttribute as String, of: system) else { return nil }
        AXUIElementSetMessagingTimeout(application, MacBrowserAccessibility.messagingTimeout)
        var pid: pid_t = 0
        guard AXUIElementGetPid(application, &pid) == .success, pid > 0 else { return nil }
        let bundleIdentifier = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
        guard let focused = copyElement(kAXFocusedUIElementAttribute as String, of: application) else { return nil }
        AXUIElementSetMessagingTimeout(focused, MacBrowserAccessibility.messagingTimeout)
        return FocusedField(
            bundleIdentifier: bundleIdentifier,
            role: copyString(kAXRoleAttribute as String, of: focused),
            subrole: copyString(kAXSubroleAttribute as String, of: focused)
        )
    }

    private func copyElement(_ attribute: String, of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func copyString(_ attribute: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}
