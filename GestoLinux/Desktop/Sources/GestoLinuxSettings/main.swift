#if os(Linux)
SettingsMain.run()
#else
import Foundation

FileHandle.standardError.write(Data("gesto-settings runs on Linux only.\n".utf8))
exit(1)
#endif
