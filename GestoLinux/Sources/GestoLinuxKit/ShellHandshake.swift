import GestoAgentProtocol

/// Judges the first line of a connection from the GNOME Shell extension. Pure.
public enum ShellHandshake {
    /// The GNOME Shell releases the extension is written for; `metadata.json` of the extension lists the same ones.
    public static let supportedShellMajors: Set<Int> = [46]

    public enum Verdict: Equatable, Sendable {
        case accept(ShellRole)
        /// A hello this daemon cannot serve: answered with `shell-reject`.
        case reject(Rejection)
        /// Not a hello at all: disconnected without an answer.
        case invalid
    }

    public enum Rejection: Equatable, Sendable {
        case protocolVersion(Int)
        case shellVersion(String)
    }

    public static func evaluate(_ message: ShellToDaemon?) -> Verdict {
        guard case .hello(let protocolVersion, let role, _, let shellVersion) = message else { return .invalid }
        guard protocolVersion == ShellWireFormat.protocolVersion else {
            return .reject(.protocolVersion(protocolVersion))
        }
        guard let major = shellMajor(shellVersion), supportedShellMajors.contains(major) else {
            return .reject(.shellVersion(shellVersion))
        }
        return .accept(role)
    }

    /// "46.0", "46.rc" and "46" give 46; `nil` without a leading number that ends at a dot or the end.
    public static func shellMajor(_ version: String) -> Int? {
        let digits = version.prefix { $0.isASCII && $0.isNumber }
        let rest = version.dropFirst(digits.count)
        guard rest.isEmpty || rest.first == "." else { return nil }
        return Int(digits)
    }
}
