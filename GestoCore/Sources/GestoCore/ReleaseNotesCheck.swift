/// Pure logic of the `ReleaseNotesCheck` command (issue #245). The executable only does the file I/O.
public enum ReleaseNotesCheck {
    public struct Outcome: Equatable, Sendable {
        public let exitCode: Int32
        public let standardOutput: [String]
        public let standardError: [String]

        public init(exitCode: Int32, standardOutput: [String], standardError: [String]) {
            self.exitCode = exitCode
            self.standardOutput = standardOutput
            self.standardError = standardError
        }
    }

    public static let usage = "usage: ReleaseNotesCheck <file> [--version X.Y.Z]"

    /// 0 ok; 1 unreadable file or problems ("<file>:<line>: <reason>" per problem); 2 usage error or invalid version.
    public static func run(arguments: [String], read: (String) -> String?) -> Outcome {
        func usageError(_ extra: [String] = []) -> Outcome {
            Outcome(exitCode: 2, standardOutput: [], standardError: extra + [usage])
        }

        let file: String
        var release: ReleaseVersion?
        switch arguments.count {
        case 1:
            file = arguments[0]
        case 3 where arguments[1] == "--version":
            file = arguments[0]
            let text = arguments[2]
            guard !text.hasPrefix("v"), let version = ReleaseVersion(text) else {
                return usageError(["invalid version \"\(text)\", expected X.Y.Z"])
            }
            release = version
        default:
            return usageError()
        }
        guard !file.hasPrefix("-") else { return usageError() }

        guard let text = read(file) else {
            return Outcome(exitCode: 1, standardOutput: [], standardError: ["\(file): cannot read the file"])
        }
        let issues = ReleaseNotesValidation.issues(in: text, release: release)
        if !issues.isEmpty {
            let lines = issues.map { issue in
                issue.line.map { "\(file):\($0): \(issue.reason)" } ?? "\(file): \(issue.reason)"
            }
            return Outcome(exitCode: 1, standardOutput: [], standardError: lines)
        }
        let sections = ReleaseNotesParser.parse(text).notes.sections
        let newest = sections.first?.version.description ?? "none"
        return Outcome(exitCode: 0, standardOutput: ["ok: \(file) holds \(sections.count) sections; newest \(newest)"], standardError: [])
    }
}
