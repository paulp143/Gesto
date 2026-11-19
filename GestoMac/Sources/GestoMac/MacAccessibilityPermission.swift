import AppKit
import ApplicationServices
import GestoCore
import os

/// macOS Accessibility permission: `AXIsProcessTrusted`, a one-time system prompt, the
/// settings deep link and event-driven change detection (no polling).
@MainActor
final class MacAccessibilityPermission: NSObject, GestureInputPermission {
    private static let logger = Logger(subsystem: "com.gesto.app", category: "permission")
    /// Undocumented distributed notification posted when the Accessibility trust list changes.
    private static let trustListChanged = Notification.Name("com.apple.accessibility.api")
    /// Value of `kAXTrustedCheckOptionPrompt`. The C global is declared without `const`
    /// (AXUIElement.h), so Swift 6 imports it as a mutable global and rejects the access.
    private static let promptOptionKey = "AXTrustedCheckOptionPrompt"
    private static let promptShownDefaultsKey = LegacyDefaultsMigration.accessibilityPromptShownKey
    private static let settingsURLString = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    /// `AXIsProcessTrusted()` can lag behind the notification; one delayed re-check covers that.
    private static let recheckDelay: Duration = .seconds(1)

    private var onChange: (@MainActor () -> Void)?
    private var pendingRecheck: Task<Void, Never>?

    var isGranted: Bool { AXIsProcessTrusted() }

    var hasRequestedGrant: Bool {
        UserDefaults.standard.bool(forKey: Self.promptShownDefaultsKey)
    }

    func requestGrant() {
        UserDefaults.standard.set(true, forKey: Self.promptShownDefaultsKey)
        let options = [Self.promptOptionKey: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func openSettings() {
        guard let url = URL(string: Self.settingsURLString), NSWorkspace.shared.open(url) else {
            Self.logger.error("Could not open the Accessibility settings pane")
            return
        }
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) {
        stopObserving()
        self.onChange = onChange
        // `.deliverImmediately`: AppKit suspends distributed notifications while the app is
        // inactive, and an LSUIElement app is practically never active.
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(trustListDidChange(_:)),
            name: Self.trustListChanged,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    func stopObserving() {
        DistributedNotificationCenter.default().removeObserver(self, name: Self.trustListChanged, object: nil)
        pendingRecheck?.cancel()
        pendingRecheck = nil
        onChange = nil
    }

    /// The delivery thread is not guaranteed by the API, so hop to the main actor instead of
    /// assuming isolation. Rare event; the hop costs nothing measurable.
    @objc private nonisolated func trustListDidChange(_ notification: Notification) {
        Task { @MainActor [weak self] in
            self?.handleTrustListChange()
        }
    }

    private func handleTrustListChange() {
        onChange?()
        pendingRecheck?.cancel()
        pendingRecheck = Task { [weak self] in
            do {
                try await Task.sleep(for: Self.recheckDelay)
            } catch {
                return
            }
            self?.onChange?()
        }
    }
}
