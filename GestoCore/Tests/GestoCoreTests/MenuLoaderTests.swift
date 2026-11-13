import Foundation
import Testing
@testable import GestoCore

@Suite("MenuLoader")
struct MenuLoaderTests {
    private func file(_ name: String, _ fixture: String) throws -> ProfileFile {
        ProfileFile(name: name, data: try MenuFixtureFiles.data(fixture))
    }

    private func bundled() throws -> ProfileFile { try file("default.json", "valid_full.json") }

    @Test func noUserFileUsesTheBundledLayout() throws {
        let result = MenuLoader.load(bundled: try bundled(), user: nil)
        #expect(result.source == .bundled)
        #expect(result.errors.isEmpty)
        #expect(result.layout.root.occupiedCount == 4)
    }

    @Test func validUserFileReplacesTheDefaultEntirely() throws {
        // The bundled file is invalid: proves it is not even decoded when the user file is usable.
        let brokenBundled = try file("default.json", "invalid_json.json")
        let result = MenuLoader.load(bundled: brokenBundled, user: try file("menu.json", "valid_gaps.json"))
        #expect(result.source == .user)
        #expect(result.errors.isEmpty)
        #expect(result.layout.root.occupiedCount == 3)
        #expect(result.layout.root[.down] == nil)
    }

    @Test func userFileWithEntryErrorsStillReplacesTheDefault() throws {
        let result = MenuLoader.load(bundled: try bundled(), user: try file("menu.json", "invalid_entries.json"))
        #expect(result.source == .user)
        #expect(result.layout.root.occupiedCount == 1)
        #expect(result.errors.count == 12)
        #expect(result.errors.allSatisfy { $0.source == "menu.json" && !$0.isFatal })
    }

    @Test func userFileWithInvalidJSONFallsBackAndReportsIt() throws {
        let result = MenuLoader.load(bundled: try bundled(), user: try file("menu.json", "invalid_json.json"))
        #expect(result.source == .bundled)
        #expect(result.layout.root.occupiedCount == 4)
        #expect(result.errors == [MenuLoadError(source: "menu.json", reason: .invalidJSON)])
    }

    @Test func unreadableUserFileFallsBackAndReportsIt() throws {
        let result = MenuLoader.load(bundled: try bundled(), user: ProfileFile(name: "menu.json", data: nil))
        #expect(result.source == .bundled)
        #expect(result.errors == [MenuLoadError(source: "menu.json", reason: .unreadableFile)])
    }

    @Test func userFileWithoutValidSlotsFallsBack() throws {
        let result = MenuLoader.load(bundled: try bundled(), user: try file("menu.json", "invalid_all_entries.json"))
        #expect(result.source == .bundled)
        #expect(result.errors.last == MenuLoadError(source: "menu.json", reason: .noValidSlots))
        #expect(result.layout.root.occupiedCount == 4)
    }

    @Test func invalidBundledFileWithoutUserFileGivesAnEmptyLayout() throws {
        let result = MenuLoader.load(bundled: try file("default.json", "invalid_json.json"), user: nil)
        #expect(result.source == .none)
        #expect(result.layout == .empty)
        #expect(result.errors == [MenuLoadError(source: "default.json", reason: .invalidJSON)])
    }

    @Test func bothFilesInvalidReportsUserErrorsBeforeBundledErrors() throws {
        let result = MenuLoader.load(
            bundled: try file("default.json", "invalid_format_version.json"),
            user: try file("menu.json", "invalid_missing_slots.json")
        )
        #expect(result.source == .none)
        #expect(result.layout == .empty)
        #expect(result.errors == [
            MenuLoadError(source: "menu.json", reason: .missingSlots),
            MenuLoadError(source: "default.json", reason: .unsupportedFormatVersion),
        ])
    }

    @Test func unreadableBundledFileIsReported() {
        let result = MenuLoader.load(bundled: ProfileFile(name: "default.json", data: nil), user: nil)
        #expect(result.source == .none)
        #expect(result.errors == [MenuLoadError(source: "default.json", reason: .unreadableFile)])
    }

    @Test func bundledEntryErrorsAreReportedButTheLayoutIsUsed() throws {
        let result = MenuLoader.load(bundled: try file("default.json", "invalid_entries.json"), user: nil)
        #expect(result.source == .bundled)
        #expect(result.layout.root.occupiedCount == 1)
        #expect(result.errors.count == 12)
    }
}
