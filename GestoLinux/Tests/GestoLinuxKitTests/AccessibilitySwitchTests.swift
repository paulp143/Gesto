import Foundation
import Testing
@testable import GestoLinuxKit

/// Switching the accessibility services on for the website list (issue #336) and back. Only fakes are used here: a
/// test never reaches the real bus. The state file says that Gesto, and nobody else, switched the services on.
@Suite("Accessibility switch")
struct AccessibilitySwitchTests {
    final class FakeBus: AccessibilityStatusBus {
        var enabled: Bool?
        /// A screen reader runs (`true`), does not (`false`) or the bus cannot say (`nil`). Only ever read.
        var screenReader: Bool? = false
        var refusesToSet = false
        /// The call times out, but the value is set all the same (the answer got lost).
        var setsButReportsFailure = false
        /// The value cannot be read once a write was made (the bus stops answering after it).
        var unreadableAfterWrite = false
        private(set) var writes: [Bool] = []

        init(enabled: Bool?) { self.enabled = enabled }

        func isEnabled() -> Bool? { unreadableAfterWrite && !writes.isEmpty ? nil : enabled }

        func isScreenReaderRunning() -> Bool? { screenReader }

        func setEnabled(_ value: Bool) -> Bool {
            writes.append(value)
            if setsButReportsFailure {
                enabled = value
                return false
            }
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

    /// A write that reports a failure but took effect (the answer got lost): the services are on, so they are treated as
    /// on, and the file stays.
    @Test func aWriteThatFailedButTookEffectCountsAsEnabledAndKeepsTheFile() {
        let bus = FakeBus(enabled: false)
        bus.setsButReportsFailure = true
        let store = FakeStore()
        #expect(AccessibilitySwitch.enable(bus: bus, store: store) == .enabled)
        #expect(store.exists)
        #expect(store.log == ["create"])
    }

    /// A failed write whose value cannot be read afterwards: unknown, so the file stays and the failure is reported.
    @Test func aFailedWriteWithAnUnreadableValueKeepsTheFile() {
        let bus = FakeBus(enabled: false)
        bus.refusesToSet = true
        bus.unreadableAfterWrite = true
        let store = FakeStore()
        #expect(AccessibilitySwitch.enable(bus: bus, store: store) == .failed)
        #expect(store.exists)
        #expect(store.log == ["create"])
    }

    /// The user said yes some time after the question: if the services came on meanwhile (by themselves or by
    /// someone else), they are not Gesto's, so no file is made and nothing is written.
    @Test func servicesThatCameOnWhileTheQuestionWasOpenAreNotRememberedAsOurs() {
        let bus = FakeBus(enabled: true)
        let store = FakeStore()
        #expect(AccessibilitySwitch.enable(bus: bus, store: store) == .wasAlreadyOn)
        #expect(store.log.isEmpty)
        #expect(bus.writes.isEmpty)
    }

    @Test func aBusThatStopsAnsweringBeforeTheWriteFailsTheSwitchOn() {
        let bus = FakeBus(enabled: nil)
        let store = FakeStore()
        #expect(AccessibilitySwitch.enable(bus: bus, store: store) == .failed)
        #expect(store.log.isEmpty)
        #expect(bus.writes.isEmpty)
    }

    // MARK: Switching back

    @Test func aScreenReaderThatRunsKeepsTheServicesOnAndTheFileGoes() {
        let bus = FakeBus(enabled: true)
        bus.screenReader = true
        let store = FakeStore(exists: true)
        #expect(AccessibilitySwitch.resetIfOurs(bus: bus, store: store) == .leftOnForScreenReader)
        #expect(bus.writes.isEmpty, "IsEnabled stays on")
        #expect(!store.exists, "the file goes, so Gesto never turns them off later")
    }

    @Test func aScreenReaderThatCannotBeAskedAboutKeepsEverythingAsItIs() {
        let bus = FakeBus(enabled: true)
        bus.screenReader = nil
        let store = FakeStore(exists: true)
        #expect(AccessibilitySwitch.resetIfOurs(bus: bus, store: store) == .failed)
        #expect(bus.writes.isEmpty)
        #expect(store.exists, "kept for the next try")
    }

    @Test func aScreenReaderThatRunsAndAFileThatCannotGoIsReported() {
        let bus = FakeBus(enabled: true)
        bus.screenReader = true
        let store = FakeStore(exists: true)
        store.refusesToRemove = true
        #expect(AccessibilitySwitch.resetIfOurs(bus: bus, store: store) == .failed)
        #expect(bus.writes.isEmpty)
    }

    /// The call ran out of time, but the value is off: the file goes (it says nothing but what is so).
    @Test func aSetThatTimesOutButTookEffectRemovesTheFile() {
        let bus = FakeBus(enabled: true)
        bus.setsButReportsFailure = true
        let store = FakeStore(exists: true)
        #expect(AccessibilitySwitch.resetIfOurs(bus: bus, store: store) == .reset)
        #expect(!store.exists)
    }

    @Test func aSetThatReportsSuccessButLeavesTheValueOnKeepsTheFile() {
        let bus = FakeBus(enabled: true)
        let store = FakeStore(exists: true)
        let stubborn = StubbornBus(bus: bus)
        #expect(AccessibilitySwitch.resetIfOurs(bus: stubborn, store: store) == .failed)
        #expect(store.exists)
    }

    /// The value is read again after the set: only a value that really is off lets the file go.
    private final class StubbornBus: AccessibilityStatusBus {
        let bus: FakeBus
        init(bus: FakeBus) { self.bus = bus }
        func isEnabled() -> Bool? { bus.isEnabled() }
        func isScreenReaderRunning() -> Bool? { bus.isScreenReaderRunning() }
        func setEnabled(_ value: Bool) -> Bool { true }
    }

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

    /// Only the value `IsEnabled` is ever set; `ScreenReaderEnabled` belongs to the user's screen reader and is only
    /// read, in one function of the C file, before the services are turned off again.
    @Test func theScreenReaderValueIsOnlyReadNeverSet() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cFile = try String(contentsOf: root.appendingPathComponent("Desktop/Sources/CGestoGtk/gesto_a11y_status.c"), encoding: .utf8)
        let cCode = cFile.split(separator: "\n").filter {
            let line = $0.trimmingCharacters(in: .whitespaces)
            return !line.hasPrefix("//") && !line.hasPrefix("*") && !line.hasPrefix("/*")
        }.joined(separator: "\n")
        #expect(cCode.components(separatedBy: "ScreenReaderEnabled").count == 2, "named once")
        let reader = try #require(cCode.range(of: "gesto_a11y_status_screen_reader_get"))
        let named = try #require(cCode.range(of: "ScreenReaderEnabled"))
        let setter = try #require(cCode.range(of: "int gesto_a11y_status_set"))
        #expect(reader.lowerBound < named.lowerBound && named.lowerBound < setter.lowerBound, "only in the reader")
        #expect(cCode[reader.lowerBound..<named.lowerBound].contains("\"Get\""), "the call is a Get")
        #expect(!cCode[reader.lowerBound..<setter.lowerBound].contains("\"Set\""))
        for file in [
            "Sources/GestoLinuxKit/AccessibilitySwitch.swift",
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

        func isScreenReaderRunning() -> Bool? { bus.isScreenReaderRunning() }

        func setEnabled(_ value: Bool) -> Bool {
            if store.exists { record("file exists before the write") }
            record("write \(value)")
            return bus.setEnabled(value)
        }
    }
}
