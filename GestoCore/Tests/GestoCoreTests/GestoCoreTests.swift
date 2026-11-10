import Testing
@testable import GestoCore

@Suite("GestoCore")
struct GestoCoreTests {
    @Test func versionIsSet() {
        #expect(!GestoCore.version.isEmpty)
    }
}
