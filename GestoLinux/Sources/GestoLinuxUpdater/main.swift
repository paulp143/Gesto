#if os(Linux)
import GestoLinuxUpdate

// Top-level code is isolated to the main actor in Swift 6, which is what `UpdateHelperApp` needs.
UpdateHelperApp().run()
#else
import Foundation

FileHandle.standardError.write(Data("gesto-update runs on Linux only.\n".utf8))
exit(1)
#endif
