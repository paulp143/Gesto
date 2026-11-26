#if DEBUG
import AppKit
import GestoCore
import Testing

@Suite("Debug menu bar icon")
@MainActor
struct DebugMenuBarIconTests {
    @Test("image exists and keeps its color", arguments: GestureInputStatus.allCases)
    func imageKeepsColor(_ status: GestureInputStatus) throws {
        let name = GestureStatusPresentation.symbolName(for: status)
        let image = try #require(DebugMenuBarIcon.image(symbolName: name))
        #expect(!image.isTemplate)
        #expect(image.size.width > 0)
        #expect(image.size.height > 0)
    }

    @Test("unknown symbol gives nil")
    func unknownSymbol() {
        #expect(DebugMenuBarIcon.image(symbolName: "no.such.symbol.gesto") == nil)
    }

    @Test("accessibility label names the Debug build")
    func accessibilityLabel() {
        #expect(DebugMenuBarIcon.accessibilityLabel(for: .running) == "Gesto Debug, Gesten aktiv")
    }
}
#endif
