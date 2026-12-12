import Foundation
import GestoCore

// Command line front end of ReleaseNotesCheck (issue #245). All rules live in GestoCore.
let outcome = ReleaseNotesCheck.run(arguments: Array(CommandLine.arguments.dropFirst())) { path in
    try? String(contentsOfFile: path, encoding: .utf8)
}
for line in outcome.standardOutput {
    print(line)
}
for line in outcome.standardError {
    FileHandle.standardError.write(Data((line + "\n").utf8))
}
exit(outcome.exitCode)
