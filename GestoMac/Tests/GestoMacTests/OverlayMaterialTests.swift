import Foundation
import Testing

@Suite("Overlay material")
struct OverlayMaterialTests {
    @Test("resolve picks glass only when enabled and supported")
    func resolvePicksGlassOnlyWhenEnabledAndSupported() {
        #expect(OverlayMaterial.resolve(enabled: true, isSupported: true) == .liquidGlass)
        #expect(OverlayMaterial.resolve(enabled: false, isSupported: true) == .visualEffect)
        #expect(OverlayMaterial.resolve(enabled: true, isSupported: false) == .visualEffect)
        #expect(OverlayMaterial.resolve(enabled: false, isSupported: false) == .visualEffect)
    }

    @Test("support flag matches the running OS")
    func supportFlagMatchesTheRunningOS() {
        let atLeast26 = ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)
        )
        #expect(OverlayMaterial.isLiquidGlassSupported == atLeast26)
    }
}
