#if os(Linux)
AgentMain.run(arguments: CommandLine.arguments)
#else
import Foundation

FileHandle.standardError.write(Data("gesto-agent runs on Linux only.\n".utf8))
exit(1)
#endif
