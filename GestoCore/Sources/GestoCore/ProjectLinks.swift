import Foundation

/// Public project pages the settings link to (issue #235). Pure: Gesto never requests them itself; the
/// platform layer hands them to the default browser.
public enum ProjectLinks {
    /// "https://github.com/paulp143/Gesto", built from `ReleaseFeed.repositorySlug`.
    public static let repositoryAddress = "https://github.com/\(ReleaseFeed.repositorySlug)"
    /// File name of the bug issue form in `.github/ISSUE_TEMPLATE/`.
    public static let bugTemplateFileName = "bug.yml"
    /// ".../issues/new?template=bug.yml": opens the bug form directly.
    public static let bugReportAddress = "\(repositoryAddress)/issues/new?template=\(bugTemplateFileName)"
    /// ".../security/advisories/new": GitHub's private vulnerability report, which only the maintainer can read.
    /// Security problems go here and never into a public issue (see `SECURITY.md`).
    public static let securityReportAddress = "\(repositoryAddress)/security/advisories/new"
    /// Force unwraps cannot fail for these constant strings (same reasoning as `GitHubUpdateEndpoints.latestReleaseURL`).
    public static let repositoryURL = URL(string: repositoryAddress)!
    public static let bugReportURL = URL(string: bugReportAddress)!
    public static let securityReportURL = URL(string: securityReportAddress)!
}
