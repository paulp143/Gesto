import Foundation
import Testing
@testable import GestoLinuxKit

/// Switching the accessibility services on for the website list (issue #336) and back. Only fakes are used here: a
/// test never reaches the real bus. The state file says that Gesto, and nobody else, switched the services on.
@Suite("Accessibility switch")
struct AccessibilitySwitchTests {
    final class FakeBus: AccessibilityStatusBus {
        var enabled: Bool?
        var refusesToSet = false
        private(set) var writes: [Bool] = []

        init(enabled: Bool?) { self.enabled = enabled }

        func isEnabled() -> Bool? { enabled }

        func setEnabled(_ value: Bool) -> Bool {
            writes.append(value)
            guard !refusesToSet else { return false }
            enabled = value
            return true
        }
    }

    final class FakeStore: AccessibilityStateStore {
        var exists: Bool
        var refusesToCreate = false
        var refusesToRemove = false
        /// What the store held when the bus was written, to see the order.
        var log: [String] = []

        init(exists: Bool = false) { self.exists = exists }

        func create() -> Bool {
            log.append("create")
            guard !refusesToCreate else { return false }
            exists = true
            return true
        }

        func remove() -> Bool {
            log.append("remove")
            guard !refusesToRemove else { return false }
            exists = false
            return true
        }
    }

    // MARK: Before the switch goes on

    @Test func servicesThatAreOnAlreadyAreLeftAlone() {
        let bus = FakeBus(enabled: true)
        #expect(AccessibilitySwitch.prepare(bus: bus) == .alreadyOn)
        #expect(bus.writes.isEmpty)
    }

    @Test func servicesThatAreOffNeedTheConfirmationOfTheUser() {
        let bus = FakeBus(enabled: false)
        #expect(AccessibilitySwitch.prepare(bus: bus) == .needsConfirmation)
        #expect(bus.writes.isEmpty)
    }

    @Test func aBusThatDoesNotAnswerIsUnavailable() {
        let bus = FakeBus(enabled: nil)
        #expect(AccessibilitySwitch.prepare(bus: bus) == .unavailable)
        #expect(bus.writes.isEmpty)
    }

    // MARK: After the yes

    @Test func theFileComesBeforeTheValue() {
        let bus = FakeBus(enabled: false)
        let store = FakeStore()
        var order: [String] = []
        let tracing = TracingBus(bus: bus, store: store) { order.append($0) }
        #expect(AccessibilitySwitch.enable(bus: tracing, store: store) == .enabled)
        #expect(order == ["file exists before the write", "write true"])
        #expect(store.exists)
        #expect(bus.enabled == true)
    }

    @Test func aValueThatCannotBeSetTakesTheFileBack() {
        let bus = FakeBus(enabled: false)
        bus.refusesToSet = true
        let store = FakeStore()
        #expect(AccessibilitySwitch.enable(bus: bus, store: store) == .failed)
        #expect(!store.exists)
        #expect(store.log == ["create", "remove"])
        #expect(bus.enabled == false)
    }

    @Test func noFileMeansNoWrite() {
        let bus = FakeBus(enabled: false)
        let store = FakeStore()
        store.refusesToCreate = true
        #expect(AccessibilitySwitch.enable(bus: bus, store: store) == .failed)
        #expect(bus.writes.isEmpty)
    }

    // MARK: Switching back

    @Test func theServicesGoBackOnlyWithTheFile() {
        let bus = FakeBus(enabled: true)
        let store = FakeStore(exists: false)
        #expect(AccessibilitySwitch.resetIfOurs(bus: bus, store: store) == .nothingToReset)
        #expect(bus.writes.isEmpty)
        #expect(bus.enabled == true)
        #expect(store.log.isEmpty)
    }

    @Test func theFileAndTheValueGoTogether() {
        let bus = FakeBus(enabled: true)
        let store = FakeStore(exists: true)
        #expect(AccessibilitySwitch.resetIfOurs(bus: bus, store: store) == .reset)
        #expect(bus.writes == [false])
        #expect(!store.exists)
    }

    @Test func aResetThatFailsKeepsTheFileForTheNextTry() {
        let bus = FakeBus(enabled: true)
        bus.refusesToSet = true
        let store = FakeStore(exists: true)
        #expect(AccessibilitySwitch.resetIfOurs(bus: bus, store: store) == .failed)
        #expect(store.exists)
        #expect(bus.enabled == true)
    }

    @Test func aFileThatCannotBeRemovedIsReported() {
        let bus = FakeBus(enabled: true)
        let store = FakeStore(exists: true)
        store.refusesToRemove = true
        #expect(AccessibilitySwitch.resetIfOurs(bus: bus, store: store) == .failed)
    }

    /// Only the value `IsEnabled` is ever set; `ScreenReaderEnabled` belongs to the user's screen reader.
    @Test func theProtocolKnowsNoScreenReaderValue() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        for file in [
            "Sources/GestoLinuxKit/AccessibilitySwitch.swift",
            "Desktop/Sources/CGestoGtk/gesto_a11y_status.c",
            "Desktop/Sources/GestoLinuxSettings/SitesPane.swift",
        ] {
            let text = try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
            let code = text.split(separator: "\n").filter {
                let line = $0.trimmingCharacters(in: .whitespaces)
                return !line.hasPrefix("//") && !line.hasPrefix("*") && !line.hasPrefix("/*")
            }.joined(separator: "\n")
            #expect(!code.contains("ScreenReaderEnabled"), "\(file) touches ScreenReaderEnabled")
        }
        let source = try String(contentsOf: root.appendingPathComponent("Desktop/Sources/CGestoGtk/gesto_a11y_status.c"), encoding: .utf8)
        #expect(source.contains("\"IsEnabled\""))
    }

    /// Wraps the bus to record what the state file looked like at the time of the write.
    private final class TracingBus: AccessibilityStatusBus {
        let bus: FakeBus
        let store: FakeStore
        let record: (String) -> Void

        init(bus: FakeBus, store: FakeStore, record: @escaping (String) -> Void) {
            self.bus = bus
            self.store = store
            self.record = record
        }

        func isEnabled() -> Bool? { bus.isEnabled() }

        func setEnabled(_ value: Bool) -> Bool {
            if store.exists { record("file exists before the write") }
            record("write \(value)")
            return bus.setEnabled(value)
        }
    }
}
