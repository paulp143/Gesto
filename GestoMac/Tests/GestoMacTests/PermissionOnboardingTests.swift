import Foundation
import Testing

@MainActor
@Suite("Permission onboarding")
struct PermissionOnboardingTests {
    @Test("first launch without permission opens once")
    func firstLaunchWithoutPermissionOpensOnce() {
        withTestDefaults { defaults in
            #expect(PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: false))
            #expect(!PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: false))
        }
    }

    @Test("first launch with permission never opens later")
    func firstLaunchWithPermissionNeverOpensLater() {
        withTestDefaults { defaults in
            #expect(!PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: true))
            #expect(!PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: false))
        }
    }

    @Test("marks the first launch as completed", arguments: [true, false])
    func marksFirstLaunchCompleted(_ isGranted: Bool) {
        withTestDefaults { defaults in
            _ = PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: isGranted)
            #expect(defaults.bool(forKey: "firstLaunchCompleted"))
        }
    }

    @Test("independent of the system prompt flag")
    func independentOfPromptFlag() {
        withTestDefaults { defaults in
            defaults.set(true, forKey: "accessibilityPromptShown")
            #expect(PermissionOnboarding(defaults: defaults).shouldOpenPermissionsTab(isPermissionGranted: false))
        }
    }
}
