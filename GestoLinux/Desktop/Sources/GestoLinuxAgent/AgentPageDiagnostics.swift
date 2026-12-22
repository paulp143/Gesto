#if os(Linux)
import Foundation
import GestoLinuxKit

/// The diagnostic line of the page watch, for the tests of a whole desktop (`GESTO_PAGE_DIAGNOSTICS` set in the
/// environment of the agent). Without the switch nothing is written, ever. What a line can say is fixed by its
/// parameters: a reason of a fixed set, counts and a bit mask. There is no parameter that could carry an address, a
/// host, a title or any text of a page.
enum AgentPageDiagnostics {
    static let isOn = ProcessInfo.processInfo.environment["GESTO_PAGE_DIAGNOSTICS"] != nil

    /// The connection to the accessibility bus: `isOpen`, and the events whose registration is missing (bit mask).
    static func connection(isOpen: Bool, missingEvents: Int) {
        write("connection \(isOpen ? "open" : "failed") events-missing-mask=\(missingEvents)")
    }

    /// How a read ended. `pauseMilliseconds`: the pause that led to the read (100 up to 1000 while events keep coming).
    /// `mayKeep`: the read was given the page read before, to keep it for a window without a document.
    static func read(_ outcome: AtspiPageQuery.Outcome, foundPage: Bool, mayKeep: Bool, pauseMilliseconds: Int) {
        write("read reason=\(outcome.reason) active-windows=\(outcome.activeWindows) nodes=\(outcome.nodesRead) "
            + "web-pages=\(outcome.webPages) may-keep=\(mayKeep ? "yes" : "no") page=\(foundPage ? "found" : "none") "
            + "pause=\(pauseMilliseconds)")
    }

    /// A quick check after a changed name of the page: confirmed (nothing read in full) or not.
    static func quickCheck(confirmed: Bool) {
        write("quick-check confirmed=\(confirmed ? "yes" : "no")")
    }

    private static func write(_ text: String) {
        guard isOn else { return }
        FileHandle.standardError.write(Data("page-diagnostic \(text)\n".utf8))
    }
}
#endif
