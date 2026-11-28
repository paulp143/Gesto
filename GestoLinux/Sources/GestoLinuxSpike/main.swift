#if os(Linux)
import Foundation
import Glibc
import GestoLinuxKit
import GestoLinuxSystem

let options: SpikeOptions
do {
    options = try SpikeOptions(arguments: Array(CommandLine.arguments.dropFirst()))
} catch SpikeOptionsError.helpRequested {
    print(SpikeOptions.usage)
    exit(0)
} catch {
    FileHandle.standardError.write(Data("\(error)\n\n\(SpikeOptions.usage)\n".utf8))
    exit(64)
}
SpikeApp(options: options).run()
#else
print("gesto-linux-spike runs on Linux only.")
#endif
