#if os(Linux)
import Dispatch
import Foundation
import Glibc
import GestoAgentProtocol
import GestoLinuxSystem

/// The process `gesto-update` (issue #207). The agent starts it with one end of a socket pair as its standard
/// input and output: commands come in as lines, statuses go out as lines. It runs only while there is work:
/// when the service rests, when the connection ends or on SIGTERM, it exits.
@MainActor
public final class UpdateHelperApp {
    private var splitter = LineSplitter()
    private var readBuffer = [UInt8](repeating: 0, count: 4096)
    private var service: UpdateService?
    private var source: MainQueueReadSource?
    private var terminationSource: (any DispatchSourceSignal)?

    public init() {}

    public func run() -> Never {
        // A closed socket must give an error, not a signal.
        signal(SIGPIPE, SIG_IGN)
        let service = UpdateService.live(
            executablePath: Self.executablePath(),
            environment: ProcessInfo.processInfo.environment,
            requestRestart: { [unowned self] in
                send(UpdateWireFormat.encode(.restartRequested))
                exit(0)
            }
        )
        service.onStatus = { [unowned self] status in send(UpdateWireFormat.encode(.status(status))) }
        service.onRest = { exit(0) }
        self.service = service

        // SIGTERM ends the helper like a closed connection: whatever runs is cancelled first.
        signal(SIGTERM, SIG_IGN)
        let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        termination.setEventHandler { MainActor.assumeIsolated { service.inputEnded() } }
        termination.resume()
        terminationSource = termination

        // The agent's end is shared with nobody else; reading must never block the main queue.
        _ = fcntl(0, F_SETFL, fcntl(0, F_GETFL) | O_NONBLOCK)
        source = MainQueueReadSource(
            fileDescriptor: 0,
            onReadable: { [unowned self] in readAvailable() },
            onCancelled: {}
        )
        dispatchMain()
    }

    private func readAvailable() {
        while true {
            let count = readBuffer.withUnsafeMutableBytes { Glibc.read(0, $0.baseAddress, $0.count) }
            if count > 0 {
                let lines = readBuffer.withUnsafeBytes { splitter.append(UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }
                for line in lines {
                    // A damaged line is dropped; the next one is a whole command again.
                    if let command = UpdateWireFormat.decodeCommand(line) { service?.handle(command) }
                }
            } else if count == 0 {
                service?.inputEnded()
                return
            } else if errno == EINTR {
                continue
            } else {
                if errno != EAGAIN && errno != EWOULDBLOCK { service?.inputEnded() }
                return
            }
        }
    }

    /// Written to the same socket; a failure is ignored (the agent is gone, and the helper ends with it).
    private func send(_ line: String) {
        let bytes = Array(line.utf8)
        _ = bytes.withUnsafeBytes { Glibc.send(0, $0.baseAddress, $0.count, Int32(MSG_NOSIGNAL)) }
    }

    private static func executablePath() -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX) + 1)
        let length = readlink("/proc/self/exe", &buffer, buffer.count - 1)
        guard length > 0 else { return CommandLine.arguments[0] }
        return String(decoding: buffer[0..<length].map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
#endif
