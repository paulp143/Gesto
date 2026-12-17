import ApplicationServices
import Foundation
import Testing

/// Fake for the activator: element is the PID, every call is recorded as "name@element" (issue #307).
@MainActor
private final class FakeWakeUpAccessibility: AccessibilityWakeUp {
    typealias Element = Int

    var calls: [String] = []
    var manualResult: AXError = .success
    var enhancedResult: AXError = .notImplemented

    func applicationElement(pid: pid_t) -> Int {
        Int(pid)
    }

    func element(_ attribute: String, of element: Int) -> Int? {
        nil
    }

    func string(_ attribute: String, of element: Int) -> String? {
        nil
    }

    func url(_ attribute: String, of element: Int) -> URL? {
        nil
    }

    func children(of element: Int, limit: Int) -> [Int] {
        []
    }

    func enableManualAccessibility(on application: Int) -> AXError {
        calls.append("manual@\(application)")
        return manualResult
    }

    func enableEnhancedUserInterface(on application: Int) -> AXError {
        calls.append("enhanced@\(application)")
        return enhancedResult
    }
}

/// Collects the wake-up reports of the activator under test.
@MainActor
private final class WakeUpReportBox {
    var reports: [(bundleIdentifier: String?, result: AccessibilityWakeUpResult)] = []
}

/// Collects the arguments the enabling rule was called with.
@MainActor
private final class RuleCallBox {
    var calls: [(bundleIdentifier: String?, pid: pid_t)] = []
}

@MainActor
@Suite("Manual accessibility activator")
struct ManualAccessibilityActivatorTests {
    private func makeActivator(
        fake: FakeWakeUpAccessibility,
        isActive: @escaping @MainActor () -> Bool = { true },
        rule: @escaping @MainActor (String?, pid_t) -> Bool = { _, _ in true },
        reports: WakeUpReportBox = WakeUpReportBox()
    ) -> ManualAccessibilityActivator<FakeWakeUpAccessibility> {
        ManualAccessibilityActivator(
            accessibility: fake,
            ownPID: 999,
            isActive: isActive,
            enablesManualAccessibility: rule,
            report: { bundleIdentifier, result in
                reports.reports.append((bundleIdentifier: bundleIdentifier, result: result))
            }
        )
    }

    @Test func electronAppGetsOnlyManualAccessibility() {
        let fake = FakeWakeUpAccessibility()
        let reports = WakeUpReportBox()
        let activator = makeActivator(fake: fake, reports: reports)
        #expect(activator.appDidActivate(bundleIdentifier: "org.example.app", pid: 10)
            == AccessibilityWakeUpResult(manual: .success, enhanced: nil))
        #expect(fake.calls == ["manual@10"])
        #expect(reports.reports.isEmpty)
    }

    @Test func rejectingBrowserGetsEnhancedUserInterface() {
        let fake = FakeWakeUpAccessibility()
        fake.manualResult = .attributeUnsupported
        let reports = WakeUpReportBox()
        let activator = makeActivator(fake: fake, reports: reports)
        let expected = AccessibilityWakeUpResult(manual: .attributeUnsupported, enhanced: .notImplemented)
        #expect(activator.appDidActivate(bundleIdentifier: "com.brave.Browser", pid: 10) == expected)
        #expect(fake.calls == ["manual@10", "enhanced@10"])
        #expect(reports.reports.count == 1)
        #expect(reports.reports.first?.bundleIdentifier == "com.brave.Browser")
        #expect(reports.reports.first?.result == expected)
    }

    @Test func secondActivationMakesNoCall() {
        let fake = FakeWakeUpAccessibility()
        let activator = makeActivator(fake: fake)
        _ = activator.appDidActivate(bundleIdentifier: "org.example.app", pid: 10)
        #expect(activator.appDidActivate(bundleIdentifier: "org.example.app", pid: 10) == nil)
        #expect(fake.calls == ["manual@10"])
    }

    @Test func rejectionIsAttemptedOnce() {
        let fake = FakeWakeUpAccessibility()
        fake.manualResult = .attributeUnsupported
        let reports = WakeUpReportBox()
        let activator = makeActivator(fake: fake, reports: reports)
        _ = activator.appDidActivate(bundleIdentifier: "com.brave.Browser", pid: 10)
        _ = activator.appDidActivate(bundleIdentifier: "com.brave.Browser", pid: 10)
        #expect(fake.calls == ["manual@10", "enhanced@10"])
        #expect(reports.reports.count == 1)
    }

    @Test func inactiveSearchMenuMakesNoCall() {
        let fake = FakeWakeUpAccessibility()
        let activator = makeActivator(fake: fake, isActive: { false })
        #expect(activator.appDidActivate(bundleIdentifier: "org.example.app", pid: 10) == nil)
        #expect(fake.calls.isEmpty)
        #expect(activator.attemptedPIDs.isEmpty)
    }

    @Test func ruleDecides() {
        let fake = FakeWakeUpAccessibility()
        let rule = RuleCallBox()
        let activator = makeActivator(fake: fake, rule: { bundleIdentifier, pid in
            rule.calls.append((bundleIdentifier: bundleIdentifier, pid: pid))
            return false
        })
        #expect(activator.appDidActivate(bundleIdentifier: "org.example.app", pid: 10) == nil)
        #expect(fake.calls.isEmpty)
        #expect(rule.calls.count == 1)
        #expect(rule.calls.first?.bundleIdentifier == "org.example.app")
        #expect(rule.calls.first?.pid == 10)
    }

    @Test func ownAndInvalidPIDsAreIgnored() {
        let fake = FakeWakeUpAccessibility()
        let rule = RuleCallBox()
        let activator = makeActivator(fake: fake, rule: { bundleIdentifier, pid in
            rule.calls.append((bundleIdentifier: bundleIdentifier, pid: pid))
            return true
        })
        #expect(activator.appDidActivate(bundleIdentifier: "org.example.app", pid: 999) == nil)
        #expect(activator.appDidActivate(bundleIdentifier: "org.example.app", pid: 0) == nil)
        #expect(rule.calls.isEmpty)
        #expect(fake.calls.isEmpty)
    }

    @Test func rememberedPIDsAreBounded() {
        let fake = FakeWakeUpAccessibility()
        let activator = makeActivator(fake: fake)
        for pid: pid_t in 100..<140 {
            _ = activator.appDidActivate(bundleIdentifier: "org.example.app", pid: pid)
        }
        #expect(fake.calls.count == 40)
        #expect(activator.attemptedPIDs.count == 8)
    }

    /// Permission not yet granted or an app that does not answer yet: the next activation tries again (#307 review).
    @Test(arguments: [AXError.apiDisabled, AXError.cannotComplete])
    func transientFailureIsRetriedOnNextActivation(_ error: AXError) {
        let fake = FakeWakeUpAccessibility()
        fake.manualResult = error
        fake.enhancedResult = error
        let activator = makeActivator(fake: fake)
        activator.appDidActivate(bundleIdentifier: "com.brave.Browser", pid: 10)
        activator.appDidActivate(bundleIdentifier: "com.brave.Browser", pid: 10)
        #expect(fake.calls == ["manual@10", "enhanced@10", "manual@10", "enhanced@10"])
        #expect(activator.attemptedPIDs.isEmpty)
    }
}
