import ApplicationServices
import Foundation
import Testing

/// Mutable frontmost pid for the bound test.
@MainActor
private final class PIDBox {
    var pid: pid_t
    init(_ pid: pid_t) { self.pid = pid }
}

/// Collects the reports of the reader under test.
@MainActor
private final class ReportBox {
    var reports: [SelectionReadReport] = []
}

/// One call of the `AXManualAccessibility` rule: the bundle ID and PID it was asked for.
struct RuleCall: Equatable {
    let bundleIdentifier: String?
    let pid: pid_t
}

/// Collects the calls of the `AXManualAccessibility` rule under test.
@MainActor
private final class RuleBox {
    var calls: [RuleCall] = []
}

/// Accessibility stand-in: elements are plain ids, the application element of a pid is the pid.
/// Every read is logged and advances the fake clock by `stepPerCall`.
@MainActor
private final class FakeSelectionAccessibility: SelectionAccessibility {
    typealias Element = Int
    typealias TextMarkerRange = Int

    var elements: [Int: [String: Int]] = [:]
    var strings: [Int: [String: String]] = [:]
    /// Text-marker range id per element, and the text of each range id.
    var markerRanges: [Int: Int] = [:]
    var markerStrings: [Int: String] = [:]
    /// AX result per call string ("AXSelectedText@11"); a miss without entry gives `.noValue`.
    var errors: [String: AXError] = [:]
    private(set) var lastError: AXError = .success
    private(set) var calls: [String] = []
    private(set) var manualAccessibilityCalls: [Int] = []
    var onEnableManualAccessibility: (() -> Void)?
    var manualAccessibilityResult: AXError = .success
    var elapsed: Duration = .zero
    var stepPerCall: Duration = .zero
    /// The fake clock jumps past any budget right after this many calls (nil: never).
    var jumpAfterCalls: Int?

    private func record(_ call: String) {
        calls.append(call)
        elapsed += stepPerCall
        if calls.count == jumpAfterCalls { elapsed += .seconds(1) }
    }

    /// Sets `lastError` from the outcome of one call: `.success` on a value, else its entry in `errors`.
    private func result<T>(_ value: T?, for call: String) -> T? {
        lastError = value == nil ? (errors[call] ?? .noValue) : .success
        return value
    }

    func applicationElement(pid: pid_t) -> Int {
        Int(pid)
    }

    func element(_ attribute: String, of element: Int) -> Int? {
        let call = "\(attribute)@\(element)"
        record(call)
        return result(elements[element]?[attribute], for: call)
    }

    func string(_ attribute: String, of element: Int) -> String? {
        let call = "\(attribute)@\(element)"
        record(call)
        return result(strings[element]?[attribute], for: call)
    }

    func url(_ attribute: String, of element: Int) -> URL? {
        let call = "\(attribute)@\(element)"
        record(call)
        return result(nil, for: call)
    }

    func children(of element: Int, limit: Int) -> [Int] {
        record("children@\(element)")
        return []
    }

    func selectedTextMarkerRange(of element: Int) -> Int? {
        let call = "AXSelectedTextMarkerRange@\(element)"
        record(call)
        return result(markerRanges[element], for: call)
    }

    func string(for range: Int, in element: Int) -> String? {
        let call = "AXStringForTextMarkerRange@\(element)"
        record(call)
        return result(markerStrings[range], for: call)
    }

    func enableManualAccessibility(on application: Int) -> AXError {
        manualAccessibilityCalls.append(application)
        onEnableManualAccessibility?()
        lastError = manualAccessibilityResult
        return manualAccessibilityResult
    }
}

@MainActor
@Suite("Focused selection reader")
struct FocusedSelectionReaderTests {
    private let ownPID: pid_t = 999
    private let focused = kAXFocusedUIElementAttribute as String
    private let selected = kAXSelectedTextAttribute as String
    private let subrole = kAXSubroleAttribute as String
    private let parent = kAXParentAttribute as String
    private let role = kAXRoleAttribute as String

    /// Reader with a fake clock that starts at `base` and moves only with the fake's `elapsed`.
    /// Without `manual` the default rule applies; `reports` collects the failed reads.
    private func makeReader(
        _ fake: FakeSelectionAccessibility,
        front: @escaping @MainActor () -> (bundleIdentifier: String?, pid: pid_t)? = { (bundleIdentifier: "com.apple.TextEdit", pid: 10) },
        base: ContinuousClock.Instant = .now,
        manual: (@MainActor (String?, pid_t) -> Bool)? = nil,
        reports: ReportBox? = nil
    ) -> FocusedSelectionReader<FakeSelectionAccessibility> {
        let report: @MainActor (SelectionReadReport) -> Void = { readReport in
            reports?.reports.append(readReport)
        }
        if let manual {
            return FocusedSelectionReader(
                accessibility: fake,
                frontmostApplication: front,
                ownPID: 999,
                enablesManualAccessibility: manual,
                report: report,
                now: { base.advanced(by: fake.elapsed) }
            )
        }
        return FocusedSelectionReader(
            accessibility: fake,
            frontmostApplication: front,
            ownPID: 999,
            report: report,
            now: { base.advanced(by: fake.elapsed) }
        )
    }

    /// Process 10 has a focused element 11 with the given selection.
    private func fieldWithSelection(_ fake: FakeSelectionAccessibility, _ text: String) {
        fake.elements[10] = [focused: 11]
        fake.strings[11] = [selected: text]
    }

    /// Starting at element `start`, each element's parent is the next id, and that parent has the given role.
    private func chain(_ fake: FakeSelectionAccessibility, from start: Int, roles: [String]) {
        for index in roles.indices {
            fake.elements[start + index, default: [:]][parent] = start + index + 1
            fake.strings[start + index + 1, default: [:]][role] = roles[index]
        }
    }

    @Test func returnsTheSelectedText() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "hello world")
        #expect(makeReader(fake).selectedText() == "hello world")
    }

    @Test func ownAppGivesNil() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "text")
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.gesto.app", pid: 999) })
        #expect(reader.selectedText() == nil)
        #expect(fake.calls.isEmpty)
    }

    @Test func noFrontmostAppGivesNil() {
        let fake = FakeSelectionAccessibility()
        #expect(makeReader(fake, front: { nil }).selectedText() == nil)
    }

    @Test func noFocusedElementGivesNil() {
        let fake = FakeSelectionAccessibility()
        #expect(makeReader(fake).selectedText() == nil)
    }

    @Test func emptySelectionGivesNil() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "")
        #expect(makeReader(fake).selectedText() == nil)
    }

    @Test func secureFieldIsNeverRead() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "secret")
        fake.strings[11]?[subrole] = "AXSecureTextField"
        #expect(makeReader(fake).selectedText() == nil)
        #expect(!fake.calls.contains { $0.hasPrefix(selected) })
    }

    @Test func chromiumRetriesOncePerProcess() {
        let fake = FakeSelectionAccessibility()
        // The first read finds nothing; enabling the accessibility tree makes the field appear.
        fake.onEnableManualAccessibility = { [fake] in fieldWithSelection(fake, "web text") }
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) })
        #expect(reader.selectedText() == "web text")
        #expect(reader.selectedText() == "web text")
        #expect(fake.manualAccessibilityCalls == [10])
        #expect(reader.manualAccessibilityPIDs == [10])
    }

    @Test func safariNeverGetsTheManualAttribute() {
        let fake = FakeSelectionAccessibility()
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.apple.Safari", pid: 10) })
        #expect(reader.selectedText() == nil)
        #expect(fake.manualAccessibilityCalls.isEmpty)
    }

    @Test func budgetStopsFurtherCalls() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "text")
        // One accessibility call alone costs more than the whole budget of 100 ms.
        fake.stepPerCall = .milliseconds(200)
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) })
        #expect(reader.selectedText() == nil)
        #expect(fake.calls.count == 1)
        #expect(fake.manualAccessibilityCalls.isEmpty)
    }

    @Test func rememberedPIDsAreBounded() {
        let fake = FakeSelectionAccessibility()
        let frontPID = PIDBox(100)
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: frontPID.pid) })
        for pid in 100..<140 {
            frontPID.pid = pid_t(pid)
            _ = reader.selectedText()
            #expect(reader.manualAccessibilityPIDs.count <= FocusedSelectionReader<FakeSelectionAccessibility>.maximumRememberedPIDs)
        }
        // 40 distinct PIDs were enabled. The set is emptied when it holds 32, so the last 8 remain.
        #expect(fake.manualAccessibilityCalls.count == 40)
        #expect(reader.manualAccessibilityPIDs.count == 8)
    }

    @Test func markerRangeOfTheFocusedElementGivesTheText() {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        fake.markerRanges[11] = 500
        fake.markerStrings[500] = "marker text"
        #expect(makeReader(fake).selectedText() == "marker text")
        #expect(fake.calls.contains("AXStringForTextMarkerRange@11"))
    }

    @Test func parentChainReachesTheWebArea() {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        chain(fake, from: 11, roles: ["AXGroup", "AXWebArea"])
        fake.strings[13]![selected] = "page text"
        #expect(makeReader(fake).selectedText() == "page text")
        #expect(!fake.calls.contains("AXSelectedText@12"))
    }

    @Test func markerRangeOfTheWebAreaGivesTheText() {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        chain(fake, from: 11, roles: ["AXGroup", "AXWebArea"])
        fake.markerRanges[13] = 501
        fake.markerStrings[501] = "web marker"
        #expect(makeReader(fake).selectedText() == "web marker")
    }

    @Test func parentWalkStopsAtTheWindow() {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        chain(fake, from: 11, roles: ["AXWindow"])
        #expect(makeReader(fake).selectedText() == nil)
        #expect(!fake.calls.contains("AXParent@12"))
    }

    @Test func parentWalkIsBoundedByDepth() {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        chain(fake, from: 11, roles: Array(repeating: "AXGroup", count: 40))
        #expect(makeReader(fake).selectedText() == nil)
        #expect(fake.calls.filter { $0.hasPrefix("AXParent@") }.count == 16)
    }

    @Test func secureFieldStopsEveryOtherRead() {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        fake.strings[11] = [subrole: "AXSecureTextField"]
        chain(fake, from: 11, roles: ["AXWebArea"])
        fake.strings[12]![selected] = "page"
        #expect(makeReader(fake).selectedText() == nil)
        #expect(!fake.calls.contains { $0.hasPrefix(selected) || $0.hasPrefix(parent) || $0.hasPrefix("AXSelectedTextMarkerRange") })
    }

    @Test func budgetStopsTheParentWalk() {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        chain(fake, from: 11, roles: Array(repeating: "AXGroup", count: 40))
        // Each call costs 10 ms, so the 100 ms budget allows exactly 10 calls.
        fake.stepPerCall = .milliseconds(10)
        #expect(makeReader(fake).selectedText() == nil)
        #expect(fake.calls.count == 10)
    }

    @Test func successfulReadIsNotReported() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "hello")
        let box = ReportBox()
        #expect(makeReader(fake, reports: box).selectedText() == "hello")
        #expect(box.reports.isEmpty)
    }

    @Test func failedReadReportsCodesAndNoText() {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        fake.errors["AXSelectedText@11"] = .noValue
        fake.strings[99] = [selected: "secret words"]
        let box = ReportBox()
        let reader = makeReader(
            fake,
            front: { (bundleIdentifier: "com.brave.Browser", pid: 10) },
            manual: { _, _ in false },
            reports: box
        )
        #expect(reader.selectedText() == nil)
        #expect(box.reports.count == 1)
        guard let report = box.reports.first else { return }
        #expect(report.bundleIdentifier == "com.brave.Browser")
        #expect(report.attempts.contains(SelectionReadAttempt(step: .selectedText, error: .noValue, isRetry: false)))
        #expect(!report.message.contains("secret"))
        #expect(!String(describing: report).contains("secret"))
    }

    /// A password field is not even reported: the log must not say that the user was in one (#307 review).
    @Test func secureFieldIsNotReported() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "secret")
        fake.strings[11]?[subrole] = "AXSecureTextField"
        let box = ReportBox()
        #expect(makeReader(fake, reports: box).selectedText() == nil)
        #expect(box.reports.isEmpty)
    }

    /// A password field that only appears after the wake-up (retry pass) is not reported either.
    @Test func secureFieldFoundOnRetryIsNotReported() {
        let fake = FakeSelectionAccessibility()
        fake.onEnableManualAccessibility = { [fake] in
            fieldWithSelection(fake, "secret")
            fake.strings[11]?[kAXSubroleAttribute as String] = "AXSecureTextField"
        }
        let box = ReportBox()
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) }, reports: box)
        #expect(reader.selectedText() == nil)
        #expect(box.reports.isEmpty)
    }

    /// Every Accessibility call is preceded by a deadline check: whichever call spends the budget, no call follows.
    @Test(arguments: 1...9)
    func budgetIsCheckedBeforeEveryCall(_ spentAfter: Int) {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        chain(fake, from: 11, roles: Array(repeating: "AXGroup", count: 40))
        fake.jumpAfterCalls = spentAfter
        let box = ReportBox()
        #expect(makeReader(fake, reports: box).selectedText() == nil)
        #expect(fake.calls.count == spentAfter)
        #expect(box.reports.first?.budgetExhausted == true)
    }

    /// The set call and the retry read also respect the budget.
    @Test func spentBudgetSkipsTheSetCallAndTheRetry() {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        fake.jumpAfterCalls = 3
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) }, manual: { _, _ in true })
        #expect(reader.selectedText() == nil)
        #expect(fake.calls.count == 3)
        #expect(fake.manualAccessibilityCalls.isEmpty)
    }

    /// Each failed step of a web-area read is reported with its own step name and AX code.
    @Test func failedWebAreaReadReportsEachStepWithItsCode() {
        let fake = FakeSelectionAccessibility()
        fake.elements[10] = [focused: 11]
        chain(fake, from: 11, roles: ["AXGroup", "AXWebArea"])
        fake.errors["AXSelectedText@13"] = .noValue
        fake.errors["AXSelectedTextMarkerRange@13"] = .attributeUnsupported
        let box = ReportBox()
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.brave.Browser", pid: 10) }, manual: { _, _ in false }, reports: box)
        #expect(reader.selectedText() == nil)
        #expect(box.reports.first?.message == "app=com.brave.Browser webArea=2 manual=skipped budgetExhausted=false "
            + "steps=selectedText:-25212,markerRange:-25212,webAreaSelectedText:-25212,webAreaMarkerRange:-25205 retry=none")
    }

    /// An unreadable subrole of any kind other than "no subrole" stops the read.
    @Test(arguments: [AXError.apiDisabled, AXError.cannotComplete, AXError.invalidUIElement])
    func unreadableSubroleOfAnyKindStopsTheRead(_ error: AXError) {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "secret")
        fake.errors["\(subrole)@11"] = error
        #expect(makeReader(fake).selectedText() == nil)
        #expect(!fake.calls.contains { $0.hasPrefix(selected) })
    }

    /// A subrole that cannot be read (e.g. a timeout) might hide a password field: nothing is read (#307 review).
    @Test func unreadableSubroleStopsTheRead() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "secret")
        fake.errors["\(subrole)@11"] = .cannotComplete
        let box = ReportBox()
        #expect(makeReader(fake, reports: box).selectedText() == nil)
        #expect(!fake.calls.contains { $0.hasPrefix(selected) || $0.hasPrefix("AXSelectedTextMarkerRange") || $0.hasPrefix("AXParent") })
        #expect(box.reports.count == 1)
        #expect(box.reports.first?.attempts.contains(SelectionReadAttempt(step: .secureField, error: .cannotComplete, isRetry: false)) == true)
        #expect(!String(describing: box.reports).contains("secret"))
    }

    /// A missing subrole (no such attribute) is the normal case of a plain text field and still reads.
    @Test func missingSubroleStillReads() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "plain")
        fake.errors["\(subrole)@11"] = .attributeUnsupported
        #expect(makeReader(fake).selectedText() == "plain")
    }

    @Test func ownAppIsNotReported() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "text")
        let box = ReportBox()
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.gesto.app", pid: 999) }, reports: box)
        #expect(reader.selectedText() == nil)
        #expect(box.reports.isEmpty)
    }

    @Test func ruleGetsBundleIdentifierAndPID() {
        let fake = FakeSelectionAccessibility()
        let rule = RuleBox()
        let reader = makeReader(
            fake,
            front: { (bundleIdentifier: "org.example.app", pid: 10) },
            manual: { bundleIdentifier, pid in
                rule.calls.append(RuleCall(bundleIdentifier: bundleIdentifier, pid: pid))
                return false
            }
        )
        #expect(reader.selectedText() == nil)
        #expect(rule.calls == [RuleCall(bundleIdentifier: "org.example.app", pid: 10)])
    }

    @Test func electronAppGetsManualAccessibilityByRule() {
        let fake = FakeSelectionAccessibility()
        fake.onEnableManualAccessibility = { [fake] in fieldWithSelection(fake, "electron text") }
        let reader = makeReader(fake, front: { (bundleIdentifier: "org.example.app", pid: 10) }, manual: { _, _ in true })
        #expect(reader.selectedText() == "electron text")
        #expect(fake.manualAccessibilityCalls == [10])
        #expect(reader.manualAccessibilityPIDs == [10])
    }

    @Test func rejectedManualAccessibilityIsNotRemembered() {
        let fake = FakeSelectionAccessibility()
        fake.manualAccessibilityResult = .attributeUnsupported
        let reader = makeReader(fake, front: { (bundleIdentifier: "org.example.app", pid: 10) }, manual: { _, _ in true })
        #expect(reader.selectedText() == nil)
        #expect(reader.selectedText() == nil)
        #expect(fake.manualAccessibilityCalls == [10, 10])
        #expect(reader.manualAccessibilityPIDs.isEmpty)
    }

    @Test func retryRunsEvenWhenSettingFails() {
        let fake = FakeSelectionAccessibility()
        fake.manualAccessibilityResult = .attributeUnsupported
        // The app reports an error, yet its tree appears: the retry must still read it.
        fake.onEnableManualAccessibility = { [fake] in fieldWithSelection(fake, "retry text") }
        let reader = makeReader(fake, front: { (bundleIdentifier: "org.example.app", pid: 10) }, manual: { _, _ in true })
        #expect(reader.selectedText() == "retry text")
    }

    @Test func rememberedPIDSkipsRuleAndSetting() {
        let fake = FakeSelectionAccessibility()
        let rule = RuleBox()
        fake.onEnableManualAccessibility = { [fake] in fieldWithSelection(fake, "remembered text") }
        let reader = makeReader(
            fake,
            front: { (bundleIdentifier: "org.example.app", pid: 10) },
            manual: { bundleIdentifier, pid in
                rule.calls.append(RuleCall(bundleIdentifier: bundleIdentifier, pid: pid))
                return true
            }
        )
        #expect(reader.selectedText() == "remembered text")
        fake.elements[10] = nil
        #expect(reader.selectedText() == nil)
        #expect(rule.calls.count == 1)
        #expect(fake.manualAccessibilityCalls == [10])
    }

    @Test func failureReportCarriesTheManualAccessibilityResult() {
        let fake = FakeSelectionAccessibility()
        fake.manualAccessibilityResult = .attributeUnsupported
        let box = ReportBox()
        let reader = makeReader(fake, front: { (bundleIdentifier: "org.example.app", pid: 10) }, manual: { _, _ in true }, reports: box)
        #expect(reader.selectedText() == nil)
        #expect(box.reports.count == 1)
        guard let report = box.reports.first else { return }
        #expect(report.manualAccessibility == .attributeUnsupported)
        #expect(report.message.contains("manual=-25205"))
        #expect(report.attempts.contains { $0.isRetry && $0.step == .focusedElement })
    }

    @Test func secureFieldNeverTriggersManualAccessibility() {
        let fake = FakeSelectionAccessibility()
        fieldWithSelection(fake, "secret")
        fake.strings[11]?[subrole] = "AXSecureTextField"
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) })
        #expect(reader.selectedText() == nil)
        #expect(fake.manualAccessibilityCalls.isEmpty)
    }
}
