import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Reader control protocol (issues #177, #282)")
struct ReaderControlDecoderTests {
    private static func decode(_ bytes: [UInt8]) -> [ReaderControlMessage] {
        var decoder = ReaderControlDecoder()
        var messages: [ReaderControlMessage] = []
        decoder.append(bytes, into: &messages)
        return messages
    }

    @Test func toleranceRoundTrips() {
        #expect(Self.decode(ReaderControlDecoder.encode(.tolerance(80))) == [.tolerance(80)])
    }

    @Test func theToleranceEncodingIsTheLittleEndianBitPattern() {
        // Tag 1, then 1.0 as 0x3FF0000000000000 with the low bytes first.
        #expect(ReaderControlDecoder.encode(.tolerance(1)) == [1, 0, 0, 0, 0, 0, 0, 0xF0, 0x3F])
    }

    @Test func messagesKeepTheirOrder() {
        let bytes = ReaderControlDecoder.encode(.tolerance(40))
            + ReaderControlDecoder.encode(.tolerance(60))
            + ReaderControlDecoder.encode(.tolerance(160))
        #expect(Self.decode(bytes) == [.tolerance(40), .tolerance(60), .tolerance(160)])
    }

    @Test func aSplitMessageWaitsForItsRest() {
        var decoder = ReaderControlDecoder()
        var messages: [ReaderControlMessage] = []
        let bytes = ReaderControlDecoder.encode(.tolerance(120))
        decoder.append(bytes.prefix(4), into: &messages)
        #expect(messages.isEmpty)
        decoder.append(bytes.dropFirst(4), into: &messages)
        #expect(messages == [.tolerance(120)])
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, 0, -20])
    func unusableTolerancesAreIgnored(value: Double) {
        #expect(Self.decode(ReaderControlDecoder.encode(.tolerance(value))).isEmpty)
    }

    @Test func unknownTagIsSkipped() {
        let unknown: [UInt8] = [9, 1, 2, 3, 4, 5, 6, 7, 8]
        let bytes = unknown + ReaderControlDecoder.encode(.tolerance(40))
        #expect(Self.decode(bytes) == [.tolerance(40)])
    }

    @Test func buttonTriggerRoundTrips() throws {
        let trigger = try #require(GestureTrigger(button: .other(3), modifiers: [.control, .command]))
        let messages = Self.decode(ReaderControlDecoder.encode(.trigger(ReaderTriggerSpec(trigger))))
        #expect(messages.count == 1)
        guard case .trigger(let spec)? = messages.first else {
            Issue.record("expected a trigger message")
            return
        }
        #expect(spec.trigger() == trigger)
    }

    @Test func keyTriggerKeepsItsCodeAndModifiers() throws {
        let trigger = GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9")), modifiers: [.option])
        guard case .trigger(let spec)? = Self.decode(ReaderControlDecoder.encode(.trigger(ReaderTriggerSpec(trigger)))).first else {
            Issue.record("expected a trigger message")
            return
        }
        guard case .key(let key) = spec.trigger().input else {
            Issue.record("expected a key trigger")
            return
        }
        #expect(key.code == 67)
        #expect(spec.trigger().modifiers == [.option])
    }

    @Test func modifierTriggerRoundTrips() throws {
        let trigger = try #require(GestureTrigger(holding: [.control, .option]))
        guard case .trigger(let spec)? = Self.decode(ReaderControlDecoder.encode(.trigger(ReaderTriggerSpec(trigger)))).first else {
            Issue.record("expected a trigger message")
            return
        }
        #expect(spec.trigger() == trigger)
    }

    @Test func theProbeConnectionAndTheCancelRoundTrip() {
        let messages: [ReaderControlMessage] = [.shellProbe(7), .shellProbe(-1), .cancelKeyStroke, .shellProbe(1_000_000)]
        #expect(Self.decode(messages.flatMap { ReaderControlDecoder.encode($0) }) == messages)
    }

    @Test(arguments: [true, false])
    func theBlockRoundTrips(_ blocked: Bool) {
        let bytes = ReaderControlDecoder.encode(.gesturesBlocked(blocked))
        #expect(bytes.count == ReaderControlDecoder.messageSize)
        #expect(bytes[0] == 6)
        #expect(Self.decode(bytes) == [.gesturesBlocked(blocked)])
    }

    @Test func theBlockKeepsItsPlaceBetweenOtherMessages() {
        let bytes = ReaderControlDecoder.encode(.tolerance(40))
            + ReaderControlDecoder.encode(.gesturesBlocked(true))
            + ReaderControlDecoder.encode(.cancelKeyStroke)
        #expect(Self.decode(bytes) == [.tolerance(40), .gesturesBlocked(true), .cancelKeyStroke])
    }

    @Test func keyInputsRoundTrip() {
        let inputs: [TriggerKeyInput] = [
            .keyDown(code: 67, modifiers: [.shift], isRepeat: true),
            .keyUp(code: 67),
            .modifiersChanged([.control, .option]),
        ]
        let bytes = inputs.flatMap { ReaderControlDecoder.encode(.keyInput($0)) }
        #expect(Self.decode(bytes) == inputs.map { .keyInput($0) })
    }
}
