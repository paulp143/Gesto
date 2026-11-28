/// Result of appending one event to an `InputFrameAssembler`.
public enum FrameStatus: Equatable, Sendable {
    /// More events of the current frame are expected.
    case incomplete
    /// The event was a SYN_REPORT; `frame` is complete.
    case complete
    /// The kernel dropped events (SYN_DROPPED). Everything up to the next SYN_REPORT is discarded.
    case dropped
}

/// Groups one device's events into frames that end with SYN_REPORT. One instance per device.
public struct InputFrameAssembler: Sendable {
    /// Events of the current frame; complete (ending with SYN_REPORT) right after `.complete`.
    public private(set) var frame: [InputEvent]
    /// `true` between SYN_DROPPED and the next SYN_REPORT: the kernel buffer overflowed, so the
    /// events in between belong to a state the recognizer cannot trust.
    private var isDiscarding = false

    public init(capacity: Int = 64) {
        frame = []
        frame.reserveCapacity(capacity)
    }

    public mutating func append(_ event: InputEvent) -> FrameStatus {
        let isSynchronization = event.type == EventType.syn
        if isDiscarding {
            if isSynchronization, event.code == EventCode.synReport {
                isDiscarding = false
            }
            return .incomplete
        }
        if isSynchronization, event.code == EventCode.synDropped {
            frame.removeAll(keepingCapacity: true)
            isDiscarding = true
            return .dropped
        }
        // The caller normally clears after `.complete`; a forgotten `clear()` must not glue frames together.
        if frame.last.map({ $0.type == EventType.syn && $0.code == EventCode.synReport }) == true {
            frame.removeAll(keepingCapacity: true)
        }
        frame.append(event)
        return isSynchronization && event.code == EventCode.synReport ? .complete : .incomplete
    }

    /// Empties `frame` and keeps its capacity.
    public mutating func clear() {
        frame.removeAll(keepingCapacity: true)
    }
}
