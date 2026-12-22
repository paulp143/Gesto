#if os(Linux)
import Foundation
import GestoLinuxKit
import GestoLinuxSystem

// The real daemon with strokes from the pipe in GESTO_TESTBED_STROKES and shortcuts written to standard error. It
// takes the options of `gesto` and starts no agent.

let environment = ProcessInfo.processInfo.environment
let log: @Sendable (String) -> Void = { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }

guard DaemonIO.isTestRuntimeDirectory(environment["XDG_RUNTIME_DIR"]) else {
    log("gesto-testbed needs a test folder in XDG_RUNTIME_DIR, never the one of a login session (/run/user/)")
    exit(1)
}

LinuxLanguage.configure(environment: environment)

var options: DaemonOptions
do {
    options = try DaemonOptions(arguments: Array(CommandLine.arguments.dropFirst()))
} catch {
    log("\(error)\n\n\(DaemonOptions.usage)")
    exit(64)
}
options.startsAgent = false

let keyboard = RecordingKeyboard(log: log)
let io = DaemonIO.withoutDevices(
    makeSource: { ScriptedInputSource(path: environment["GESTO_TESTBED_STROKES"], arguments: $0) },
    makeKeyboard: { keyboard }
)
DaemonApp(options: options, io: io, environment: environment).run()
#else
import Foundation

FileHandle.standardError.write(Data("gesto-testbed runs on Linux only.\n".utf8))
exit(1)
#endif
