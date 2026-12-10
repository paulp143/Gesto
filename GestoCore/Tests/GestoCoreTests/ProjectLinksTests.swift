import Foundation
import Testing
@testable import GestoCore

/// The two GitHub pages the "Über Gesto" settings tab links to, and the bug form they point at (issue #235).
@Suite("Project links (issue #235)")
struct ProjectLinksTests {
    @Test("the repository URL is the GitHub repository")
    func repositoryURLIsTheGitHubRepository() {
        #expect(ProjectLinks.repositoryURL.absoluteString == "https://github.com/paulp143/Gesto")
    }

    @Test("the bug report URL opens the bug template by file name")
    func bugReportURLOpensTheBugTemplateByFileName() {
        let url = ProjectLinks.bugReportURL
        #expect(url.absoluteString == "https://github.com/paulp143/Gesto/issues/new?template=bug.yml")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.first { $0.name == "template" }?.value == ProjectLinks.bugTemplateFileName)
    }

    @Test("both links use HTTPS on github.com and never the API host")
    func linksUseHTTPSOnGitHubAndNeverTheAPIHost() {
        for url in [ProjectLinks.repositoryURL, ProjectLinks.bugReportURL] {
            #expect(url.scheme == "https")
            #expect(url.host == "github.com")
            #expect(url.host != GitHubUpdateEndpoints.apiHost)
        }
    }

    @Test("the bug template exists with the required fields")
    func bugTemplateFileExistsWithTheRequiredFields() throws {
        // .../GestoCore/Tests/GestoCoreTests/ProjectLinksTests.swift -> repository root is four levels up.
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        let template = root
            .appendingPathComponent(".github/ISSUE_TEMPLATE")
            .appendingPathComponent(ProjectLinks.bugTemplateFileName)
        let text = try String(contentsOf: template, encoding: .utf8)
        for needle in [
            "id: platform", "id: version", "id: steps", "id: expected", "id: actual",
            "macOS", "Linux", "public", "labels: [bug]",
        ] {
            #expect(text.contains(needle), "bug.yml is missing \(needle)")
        }
    }
}
