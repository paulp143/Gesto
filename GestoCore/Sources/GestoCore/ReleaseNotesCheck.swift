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

    public static let usage = "usage: ReleaseNotesCheck <german-file> <english-file> [--version X.Y.Z]"

    /// 0 ok; 1 unreadable file or problems; 2 usage error or invalid version. Problems are printed as
    /// "<file>:<line>: <reason>" per file (German first, then English), then the differences in structure as
    /// "<german-file> / <english-file>: <reason>".
    public static func run(arguments: [String], read: (String) -> String?) -> Outcome {
        func usageError(_ extra: [String] = []) -> Outcome {
            Outcome(exitCode: 2, standardOutput: [], standardError: extra + [usage])
        }

        let germanFile: String
        let englishFile: String
        var release: ReleaseVersion?
        switch arguments.count {
        case 2:
            germanFile = arguments[0]
            englishFile = arguments[1]
        case 4 where arguments[2] == "--version":
            germanFile = arguments[0]
            englishFile = arguments[1]
            let text = arguments[3]
            guard !text.hasPrefix("v"), let version = ReleaseVersion(text) else {
                return usageError(["invalid version \"\(text)\", expected X.Y.Z"])
            }
            release = version
        default:
            return usageError()
        }
        guard !germanFile.hasPrefix("-"), !englishFile.hasPrefix("-") else { return usageError() }
        guard germanFile != englishFile else {
            return usageError(["the German and the English file must be two different files"])
        }

        let germanText = read(germanFile)
        let englishText = read(englishFile)
        let unreadable = [(germanFile, germanText), (englishFile, englishText)]
            .filter { $0.1 == nil }
            .map { "\($0.0): cannot read the file" }
        guard unreadable.isEmpty, let germanText, let englishText else {
            return Outcome(exitCode: 1, standardOutput: [], standardError: unreadable)
        }

        let result = ReleaseNotesValidation.issues(german: germanText, english: englishText, release: release)
        if !result.isEmpty {
            func lines(_ issues: [ReleaseNotesIssue], file: String) -> [String] {
                issues.map { issue in
                    issue.line.map { "\(file):\($0): \(issue.reason)" } ?? "\(file): \(issue.reason)"
                }
            }
            let parity = result.parity.map { "\(germanFile) / \(englishFile): \($0.reason)" }
            return Outcome(
                exitCode: 1,
                standardOutput: [],
                standardError: lines(result.german, file: germanFile) + lines(result.english, file: englishFile) + parity
            )
        }
        let sections = ReleaseNotesParser.parse(germanText).notes.sections
        let newest = sections.first?.version.description ?? "none"
        return Outcome(
            exitCode: 0,
            standardOutput: ["ok: \(germanFile) and \(englishFile) hold \(sections.count) sections; newest \(newest)"],
            standardError: []
        )
    }
}
