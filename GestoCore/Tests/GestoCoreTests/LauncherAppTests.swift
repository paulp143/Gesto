import Foundation
import Testing
@testable import GestoCore

@Suite("LauncherApp")
struct LauncherAppTests {
    @Test func trimsIdentifierAndName() throws {
        let app = try #require(LauncherApp(bundleIdentifier: "  com.apple.Safari \n", name: "  Safari "))
        #expect(app.bundleIdentifier == "com.apple.Safari")
        #expect(app.name == "Safari")
    }

    @Test(arguments: ["", "   ", "\n", "com.apple Safari", "com.apple.\u{0007}x", "a\tb"])
    func invalidIdentifiersAreRejected(identifier: String) {
        #expect(LauncherApp(bundleIdentifier: identifier, name: "X") == nil)
    }

    @Test func identifierLengthLimit() {
        let atLimit = String(repeating: "a", count: LauncherApp.maximumLength)
        #expect(LauncherApp(bundleIdentifier: atLimit, name: "X") != nil)
        #expect(LauncherApp(bundleIdentifier: atLimit + "a", name: "X") == nil)
    }

    @Test func emptyNameFallsBackToTheIdentifier() throws {
        let app = try #require(LauncherApp(bundleIdentifier: "com.x.y", name: "  "))
        #expect(app.name == "com.x.y")
    }

    @Test func longNameIsTruncated() throws {
        let app = try #require(LauncherApp(bundleIdentifier: "com.x.y", name: String(repeating: "n", count: 1_000)))
        #expect(app.name.count == LauncherApp.maximumLength)
    }

    @Test func codableRoundTrip() throws {
        let app = try #require(LauncherApp(bundleIdentifier: "com.x.y", name: "X"))
        let data = try JSONEncoder().encode(app)
        #expect(try JSONDecoder().decode(LauncherApp.self, from: data) == app)
    }

    @Test(arguments: [#"{"bundleIdentifier":"com.x.y"}"#, #"{"bundleIdentifier":"com.x.y","name":3}"#])
    func aMissingOrWrongNameCountsAsEmpty(json: String) throws {
        let app = try JSONDecoder().decode(LauncherApp.self, from: Data(json.utf8))
        #expect(app.name == "com.x.y")
    }

    @Test(arguments: [#"{"bundleIdentifier":""}"#, #"{"bundleIdentifier":"a b"}"#, #"{"name":"X"}"#, #"{"bundleIdentifier":5}"#])
    func anInvalidIdentifierFailsToDecode(json: String) {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(LauncherApp.self, from: Data(json.utf8))
        }
    }

    @Test func finderConstant() {
        #expect(LauncherApp.finder.bundleIdentifier == "com.apple.finder")
        #expect(LauncherApp.finder.name == "Finder")
    }

    @Test(arguments: ["Bad\nName", "Bad\u{0007}Name", "Bad\rName"])
    func controlCharactersInNameFallBackToIdentifier(name: String) throws {
        let app = try #require(LauncherApp(bundleIdentifier: "com.x.y", name: name))
        #expect(app.name == "com.x.y")
    }
}
