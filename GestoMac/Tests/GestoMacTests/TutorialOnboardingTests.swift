import Foundation
import Testing

@MainActor
@Suite("Tutorial onboarding")
struct TutorialOnboardingTests {
    @Test("fresh install starts when permission is granted")
    func freshInstallStartsWhenGranted() {
        withTestDefaults { defaults in
            #expect(TutorialOnboarding(defaults: defaults).shouldStart(isPermissionGranted: true))
        }
    }

    @Test("no start without permission, flag stays unset")
    func noStartWithoutPermission() {
        withTestDefaults { defaults in
            let onboarding = TutorialOnboarding(defaults: defaults)
            #expect(!onboarding.shouldStart(isPermissionGranted: false))
            #expect(!onboarding.isFinished)
        }
    }

    @Test("shouldStart has no side effect")
    func shouldStartHasNoSideEffect() {
        withTestDefaults { defaults in
            let onboarding = TutorialOnboarding(defaults: defaults)
            #expect(onboarding.shouldStart(isPermissionGranted: true))
            #expect(onboarding.shouldStart(isPermissionGranted: true))
            #expect(defaults.object(forKey: "tutorialFinished") == nil)
        }
    }

    @Test("marking finished stops the start forever")
    func markFinishedStopsStartForever() {
        withTestDefaults { defaults in
            TutorialOnboarding(defaults: defaults).markFinished()
            let later = TutorialOnboarding(defaults: defaults)
            #expect(!later.shouldStart(isPermissionGranted: true))
            #expect(!later.shouldStart(isPermissionGranted: false))
            #expect(later.isFinished)
        }
    }

    @Test("the key is version independent")
    func keyIsVersionIndependent() {
        withTestDefaults { defaults in
            TutorialOnboarding(defaults: defaults).markFinished()
            #expect(defaults.bool(forKey: "tutorialFinished"))
        }
    }

    @Test("independent of the permission onboarding flag")
    func independentOfPermissionOnboarding() {
        withTestDefaults { defaults in
            defaults.set(true, forKey: PermissionOnboarding.firstLaunchCompletedKey)
            #expect(TutorialOnboarding(defaults: defaults).shouldStart(isPermissionGranted: true))
        }
    }

    @Test("marking finished is idempotent")
    func markFinishedIsIdempotent() {
        withTestDefaults { defaults in
            let onboarding = TutorialOnboarding(defaults: defaults)
            onboarding.markFinished()
            onboarding.markFinished()
            #expect(onboarding.isFinished)
        }
    }
}
