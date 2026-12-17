import ApplicationServices
import Foundation
import Testing

/// Mutable frontmost pid for the bound test.
@MainActor
private final class PIDBox {
    var pid: pid_t
    init(_ pid: pid_t) { self.pid = pid }
}

/// Accessibility stand-in: elements are plain ids, the application element of a pid is the pid.
/// Every read is logged and advances the fake clock by `stepPerCall`.
@MainActor
private final class FakeSelectionAccessibility: BrowserAccessibility {
    typealias Element = Int

    var elements: [Int: [String: Int]] = [:]
    var strings: [Int: [String: String]] = [:]
    private(set) var calls: [String] = []
    private(set) var manualAccessibilityCalls: [Int] = []
    var onEnableManualAccessibility: (() -> Void)?
    var manualAccessibilityResult: AXError = .success
    var elapsed: Duration = .zero
    var stepPerCall: Duration = .zero

    private func record(_ call: String) {
        calls.append(call)
        elapsed += stepPerCall
    }

    func applicationElement(pid: pid_t) -> Int {
        Int(pid)
    }

    func element(_ attribute: String, of element: Int) -> Int? {
        record("\(attribute)@\(element)")
        return elements[element]?[attribute]
    }

    func string(_ attribute: String, of element: Int) -> String? {
        record("\(attribute)@\(element)")
        return strings[element]?[attribute]
    }

    func url(_ attribute: String, of element: Int) -> URL? {
        record("\(attribute)@\(element)")
        return nil
    }

    func children(of element: Int, limit: Int) -> [Int] {
        record("children@\(element)")
        return []
    }

    func enableManualAccessibility(on application: Int) -> AXError {
        manualAccessibilityCalls.append(application)
        onEnableManualAccessibility?()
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

    /// Reader with a fake clock that starts at `base` and moves only with the fake's `elapsed`.
    private func makeReader(
        _ fake: FakeSelectionAccessibility,
        front: @escaping @MainActor () -> (bundleIdentifier: String?, pid: pid_t)? = { (bundleIdentifier: "com.apple.TextEdit", pid: 10) },
        base: ContinuousClock.Instant = .now
    ) -> FocusedSelectionReader<FakeSelectionAccessibility> {
        FocusedSelectionReader(
            accessibility: fake,
            frontmostApplication: front,
            ownPID: 999,
            now: { base.advanced(by: fake.elapsed) }
        )
    }

    /// Process 10 has a focused element 11 with the given selection.
    private func fieldWithSelection(_ fake: FakeSelectionAccessibility, _ text: String) {
        fake.elements[10] = [focused: 11]
        fake.strings[11] = [selected: text]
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
}
