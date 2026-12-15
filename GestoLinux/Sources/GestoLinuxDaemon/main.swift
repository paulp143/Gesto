#if os(Linux)
import Foundation
import Glibc
import GestoLinuxKit
import GestoLinuxSystem

LinuxLanguage.configure(environment: ProcessInfo.processInfo.environment)

let options: DaemonOptions
do {
    options = try DaemonOptions(arguments: Array(CommandLine.arguments.dropFirst()))
} catch DaemonOptionsError.helpRequested {
    print(DaemonOptions.usage)
    exit(0)
} catch {
    FileHandle.standardError.write(Data("\(error)\n\n\(DaemonOptions.usage)\n".utf8))
    exit(64)
}
DaemonApp(options: options).run()
#else
import Foundation

FileHandle.standardError.write(Data("gesto runs on Linux only.\n".utf8))
exit(1)
#endif
