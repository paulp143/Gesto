#if os(Linux)
import Foundation
import Glibc
import GestoLinuxKit
import GestoLinuxSystem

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
SpikeApp(options: options).run()
#else
print("gesto-linux-spike runs on Linux only.")
#endif
