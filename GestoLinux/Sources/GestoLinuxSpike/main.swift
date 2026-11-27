#if os(Linux)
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
    print("\(error)\n\n\(SpikeOptions.usage)")
    exit(64)
}
SpikeApp(options: options).run()
#else
print("gesto-linux-spike runs on Linux only.")
#endif
