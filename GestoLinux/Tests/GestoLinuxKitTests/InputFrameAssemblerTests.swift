import Testing
@testable import GestoLinuxKit

@Suite("InputFrameAssembler")
struct InputFrameAssemblerTests {
    private static let motion = InputEvent(type: EventType.rel, code: EventCode.relX, value: 4)
    private static let dropped = InputEvent(type: EventType.syn, code: EventCode.synDropped, value: 0)

    @Test func completesAtSynReportIncludingIt() {
        var assembler = InputFrameAssembler()
        #expect(assembler.append(Self.motion) == .incomplete)
        #expect(assembler.append(.synReport()) == .complete)
        #expect(assembler.frame == [Self.motion, .synReport()])
    }

    @Test func motionWithoutSynStaysIncomplete() {
        var assembler = InputFrameAssembler()
        #expect(assembler.append(Self.motion) == .incomplete)
        #expect(assembler.append(Self.motion) == .incomplete)
    }

    @Test func synDroppedReportsDroppedOnceAndDiscardsUntilNextReport() {
        var assembler = InputFrameAssembler()
        _ = assembler.append(Self.motion)
        #expect(assembler.append(Self.dropped) == .dropped)
        #expect(assembler.frame.isEmpty)
        #expect(assembler.append(Self.motion) == .incomplete)
        #expect(assembler.append(.synReport()) == .incomplete)
        #expect(assembler.frame.isEmpty)
    }

    @Test func frameAfterDropIsReportedNormally() {
        var assembler = InputFrameAssembler()
        _ = assembler.append(Self.dropped)
        _ = assembler.append(.synReport())
        #expect(assembler.append(Self.motion) == .incomplete)
        #expect(assembler.append(.synReport()) == .complete)
        #expect(assembler.frame == [Self.motion, .synReport()])
    }

    @Test func clearKeepsCapacity() {
        var assembler = InputFrameAssembler(capacity: 64)
        _ = assembler.append(Self.motion)
        _ = assembler.append(.synReport())
        assembler.clear()
        #expect(assembler.frame.isEmpty)
        #expect(assembler.frame.capacity >= 64)
    }

    @Test func missingClearStartsNextFrameFresh() {
        var assembler = InputFrameAssembler()
        _ = assembler.append(Self.motion)
        _ = assembler.append(.synReport())
        #expect(assembler.append(Self.motion) == .incomplete)
        #expect(assembler.append(.synReport()) == .complete)
        #expect(assembler.frame == [Self.motion, .synReport()])
    }

    @Test func secondSynDroppedWhileDiscardingStaysIncomplete() {
        var assembler = InputFrameAssembler()
        #expect(assembler.append(Self.dropped) == .dropped)
        #expect(assembler.append(Self.dropped) == .incomplete)
        #expect(assembler.append(.synReport()) == .incomplete)
        #expect(assembler.append(Self.motion) == .incomplete)
        #expect(assembler.append(.synReport()) == .complete)
    }

    @Test func synDroppedAsFirstEventOfAFrameIsReported() {
        var assembler = InputFrameAssembler()
        #expect(assembler.append(Self.dropped) == .dropped)
        #expect(assembler.frame.isEmpty)
    }

    @Test func otherSynCodesDoNotCompleteAFrame() {
        var assembler = InputFrameAssembler()
        let config = InputEvent(type: EventType.syn, code: 1, value: 0) // SYN_CONFIG
        let mtReport = InputEvent(type: EventType.syn, code: 2, value: 0) // SYN_MT_REPORT
        #expect(assembler.append(config) == .incomplete)
        #expect(assembler.append(mtReport) == .incomplete)
        #expect(assembler.append(.synReport()) == .complete)
        #expect(assembler.frame == [config, mtReport, .synReport()])
    }
}
