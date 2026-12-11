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

    @Test("the security report URL opens the private vulnerability report")
    func securityReportURLOpensThePrivateReport() {
        #expect(ProjectLinks.securityReportURL.absoluteString == "https://github.com/paulp143/Gesto/security/advisories/new")
        #expect(ProjectLinks.securityReportAddress == ProjectLinks.securityReportURL.absoluteString)
    }

    @Test("all links use HTTPS on github.com and never the API host")
    func linksUseHTTPSOnGitHubAndNeverTheAPIHost() {
        for url in [ProjectLinks.repositoryURL, ProjectLinks.bugReportURL, ProjectLinks.securityReportURL] {
            #expect(url.scheme == "https")
            #expect(url.host == "github.com")
            #expect(url.host != GitHubUpdateEndpoints.apiHost)
        }
    }

    /// The text of a file in `.github/ISSUE_TEMPLATE/`. This file is `.../GestoCore/Tests/GestoCoreTests/ProjectLinksTests.swift`,
    /// so the repository root is four levels up. Throws (the test fails) if the file is missing.
    private func issueTemplate(_ fileName: String) throws -> String {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        let file = root.appendingPathComponent(".github/ISSUE_TEMPLATE").appendingPathComponent(fileName)
        return try String(contentsOf: file, encoding: .utf8)
    }

    @Test("the bug template exists with the required fields")
    func bugTemplateFileExistsWithTheRequiredFields() throws {
        let text = try issueTemplate(ProjectLinks.bugTemplateFileName)
        for needle in [
            "id: platform", "id: version", "id: steps", "id: expected", "id: actual",
            "macOS", "Linux", "labels: [bug]",
            "This repository is public", "screenshots and logs",
            // Security problems must not end up in a public issue: the form points to the private report.
            ProjectLinks.securityReportAddress,
        ] {
            #expect(text.contains(needle), "bug.yml is missing \(needle)")
        }
    }

    @Test("the bug form has a body and every field id exactly once")
    func bugFormHasABodyAndUniqueFieldIDs() throws {
        let text = try issueTemplate(ProjectLinks.bugTemplateFileName)
        #expect(text.contains("\nbody:\n"))
        let ids = text.split(separator: "\n").compactMap { line -> String? in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return trimmed.hasPrefix("id: ") ? String(trimmed.dropFirst("id: ".count)) : nil
        }
        // A duplicate id makes GitHub ignore the whole form without any message.
        #expect(ids == ["platform", "version", "system", "steps", "expected", "actual"])
        #expect(Set(ids).count == ids.count)
    }

    @Test("the issue chooser offers the private security report")
    func issueChooserOffersThePrivateSecurityReport() throws {
        let text = try issueTemplate("config.yml")
        #expect(text.contains("contact_links:"))
        #expect(text.contains("url: \(ProjectLinks.securityReportAddress)"))
        // Each contact link needs a name, a url and an about line; there is exactly one.
        #expect(text.components(separatedBy: "- name:").count == 2)
        #expect(text.contains("about:"))
        // Blank issues and the release template stay available.
        #expect(!text.contains("blank_issues_enabled"))
    }
}
