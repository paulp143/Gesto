import Foundation
import GestoCore
import Testing

/// Ties the MANUAL sections of the shipped profiles ("VS Code", "Finder") and the project spec to
/// the shipped profiles, so the documentation cannot drift from the data and a profile cannot
/// silently drop out of the app.
@Suite("Shipped profile consistency")
struct ShippedProfileConsistencyTests {
    private static var repositoryRoot: URL {
        ShippedProfilesTests.profilesDirectory.deletingLastPathComponent()
    }

    /// Text of MANUAL.md between "### <name>" and the next heading ("## " or "### "), so a
    /// following profile subsection is never read as part of this one.
    private static func readmeSection(named name: String) throws -> String {
        let readme = try String(contentsOf: repositoryRoot.appendingPathComponent("MANUAL.md"), encoding: .utf8)
        let start = try #require(readme.range(of: "### \(name)\n"))
        let rest = readme[start.upperBound...]
        let end = ["\n## ", "\n### "].compactMap { rest.range(of: $0)?.lowerBound }.min() ?? rest.endIndex
        return String(rest[..<end])
    }

    private static func gesture(fromArrows arrows: String) -> Gesture? {
        var directions: [Direction] = []
        for character in arrows {
            switch character {
            case "↑": directions.append(.up)
            case "↓": directions.append(.down)
            case "←": directions.append(.left)
            case "→": directions.append(.right)
            default: return nil
            }
        }
        return directions.isEmpty ? nil : Gesture(directions)
    }

    private static func shippedBindings(for bundleIdentifier: String) throws -> ActionBindings {
        try #require(ShippedProfilesTests.loadCatalog().profile(forBundleIdentifier: bundleIdentifier)).bindings
    }

    /// Checks every MANUAL table row that starts with arrows against `bindings` (title and
    /// shortcut) and returns the number of checked rows.
    private static func checkReadmeTable(_ section: String, against bindings: ActionBindings) throws -> Int {
        var rows = 0
        for line in section.split(separator: "\n") where line.hasPrefix("|") {
            let cells = line.split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard cells.count >= 3, let gesture = gesture(fromArrows: cells[0]) else { continue }
            rows += 1
            let action = try #require(bindings.action(for: gesture), "MANUAL row \(cells[0]) has no binding")
            guard case .custom(let custom) = action else {
                Issue.record("MANUAL row \(cells[0]) is not a custom action")
                continue
            }
            #expect(custom.title == cells[1], "title of \(cells[0])")
            let shortcut = try #require(ActionShortcut.shortcut(for: action))
            #expect(shortcut.displayText == cells[2], "shortcut of \(cells[0])")
        }
        return rows
    }

    @Test func readmeTableMatchesTheShippedProfile() throws {
        let section = try Self.readmeSection(named: "VS Code")
        let bindings = try Self.shippedBindings(for: VSCodeProfileTests.bundleIdentifier)
        let rows = try Self.checkReadmeTable(section, against: bindings)
        #expect(rows == bindings.actions.count, "MANUAL lists \(rows) rows for \(bindings.actions.count) bindings")
        #expect(rows == 6)
    }

    @Test func readmeChromeTableMatchesTheShippedProfile() throws {
        let section = try Self.readmeSection(named: "Chrome")
        let bindings = try Self.shippedBindings(for: "com.google.Chrome")
        let rows = try Self.checkReadmeTable(section, against: bindings)
        #expect(rows == bindings.actions.count, "MANUAL lists \(rows) rows for \(bindings.actions.count) bindings")
        #expect(rows == 4)
    }

    @Test func readmeFirefoxTableMatchesTheShippedProfile() throws {
        let section = try Self.readmeSection(named: "Firefox")
        let bindings = try Self.shippedBindings(for: "org.mozilla.firefox")
        let rows = try Self.checkReadmeTable(section, against: bindings)
        #expect(rows == bindings.actions.count, "MANUAL lists \(rows) rows for \(bindings.actions.count) bindings")
        #expect(rows == 4)
    }

    @Test func readmeKeybindingsSnippetCoversTheCustomChords() throws {
        let section = try Self.readmeSection(named: "VS Code")
        let fenceStart = try #require(section.range(of: "```json\n"))
        let afterFence = section[fenceStart.upperBound...]
        let fenceEnd = try #require(afterFence.range(of: "```"))
        let snippet = Data(afterFence[..<fenceEnd.lowerBound].utf8)
        let entries = try #require(try JSONSerialization.jsonObject(with: snippet) as? [[String: Any]])

        let glyphs: [String: String] = ["ctrl": "⌃", "alt": "⌥", "shift": "⇧", "cmd": "⌘"]
        let order = ["⌃", "⌥", "⇧", "⌘"]
        let snippetChords: Set<String> = Set(entries.compactMap { entry in
            guard let key = entry["key"] as? String else { return nil }
            let parts = key.split(separator: "+").map(String.init)
            guard let last = parts.last else { return nil }
            let modifiers = parts.dropLast().compactMap { glyphs[$0] }.sorted { order.firstIndex(of: $0)! < order.firstIndex(of: $1)! }
            return modifiers.joined() + last.uppercased()
        })

        // Every profile shortcut that uses all of ⌃⌥⌘ needs a keybindings entry in VS Code.
        let bindings = try Self.shippedBindings(for: VSCodeProfileTests.bundleIdentifier)
        let hyperChords: Set<String> = Set(bindings.actions.values.compactMap { action in
            guard let text = ActionShortcut.shortcut(for: action)?.displayText, text.hasPrefix("⌃⌥⌘") else { return nil }
            return text
        })
        #expect(entries.count == 4)
        #expect(snippetChords == hyperChords)

        let terminal = try #require(entries.first { ($0["command"] as? String) == "workbench.action.terminal.runSelectedText" })
        #expect(terminal["when"] as? String == "editorTextFocus && editorHasSelection")
    }

    @Test func finderReadmeTableMatchesTheShippedProfile() throws {
        let section = try Self.readmeSection(named: "Finder")
        let bindings = try Self.shippedBindings(for: FinderProfileTests.bundleIdentifier)
        let rows = try Self.checkReadmeTable(section, against: bindings)
        #expect(rows == bindings.actions.count, "MANUAL lists \(rows) rows for \(bindings.actions.count) bindings")
        #expect(rows == 3)
    }

    /// Finder uses only its default shortcuts, so its MANUAL section needs no setup snippet.
    @Test func finderReadmeSectionNeedsNoSetupSnippet() throws {
        let section = try Self.readmeSection(named: "Finder")
        #expect(!section.contains("```"))
    }

    @Test func braveReadmeTableMatchesTheShippedProfile() throws {
        let section = try Self.readmeSection(named: "Brave")
        let profile = try #require(ShippedProfilesTests.loadCatalog().profile(forBundleIdentifier: BraveProfileTests.bundleIdentifier))
        let rows = try Self.checkReadmeTable(section, against: profile.bindings)
        #expect(rows == profile.bindings.actions.count, "MANUAL lists \(rows) rows for \(profile.bindings.actions.count) bindings")
        #expect(rows == 5)
        #expect(profile.templates.actions.count == 3)
        for action in profile.templates.actions.values {
            if case .custom(let custom) = action {
                #expect(section.contains(custom.title), "MANUAL Brave section missing template \(custom.title)")
            }
        }
    }

    /// Apple Mail (issue #260): eight active gestures, no templates, every MANUAL row matches the profile.
    @Test func mailReadmeTableMatchesTheShippedProfile() throws {
        let section = try Self.readmeSection(named: "Mail")
        let profile = try #require(ShippedProfilesTests.loadCatalog().profile(forBundleIdentifier: MailProfileTests.bundleIdentifier))
        let rows = try Self.checkReadmeTable(section, against: profile.bindings)
        #expect(rows == profile.bindings.actions.count, "MANUAL lists \(rows) rows for \(profile.bindings.actions.count) bindings")
        #expect(rows == 8)
        #expect(profile.templates.actions.isEmpty)
        #expect(!section.contains("```"))
    }

    /// Safari (issue #364): four active gestures, no templates, every MANUAL row matches the profile.
    @Test func safariReadmeTableMatchesTheShippedProfile() throws {
        let section = try Self.readmeSection(named: "Safari")
        let profile = try #require(ShippedProfilesTests.loadCatalog().profile(forBundleIdentifier: SafariProfileTests.bundleIdentifier))
        let rows = try Self.checkReadmeTable(section, against: profile.bindings)
        #expect(rows == profile.bindings.actions.count, "MANUAL lists \(rows) rows for \(profile.bindings.actions.count) bindings")
        #expect(rows == 4)
        #expect(profile.templates.actions.isEmpty)
        #expect(!section.contains("```"))
    }

    /// Regression guard: a profile subsection must end at the next one.
    @Test func readmeProfileSectionsDoNotOverlap() throws {
        let vsCode = try Self.readmeSection(named: "VS Code")
        let finder = try Self.readmeSection(named: "Finder")
        let brave = try Self.readmeSection(named: "Brave")
        #expect(!vsCode.contains("Get Info"))
        #expect(!vsCode.contains("Previous Tab"))
        #expect(!finder.contains("Reload Window"))
        #expect(!finder.contains("Previous Tab"))
        #expect(!brave.contains("Reload Window"))
        #expect(!brave.contains("Get Info"))
    }

    @Test func projectSpecCopiesTheProfilesFolderIntoTheApp() throws {
        let spec = try String(contentsOf: Self.repositoryRoot.appendingPathComponent("GestoMac/project.yml"), encoding: .utf8)
        #expect(spec.contains("- path: ../Profiles\n        type: folder\n        buildPhase: resources"))
    }
}
