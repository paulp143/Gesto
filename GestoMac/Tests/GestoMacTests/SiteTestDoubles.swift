import GestoCore

/// `ActiveSiteSource` with a fixed host (and path) that counts its host reads and its page reads
/// separately (issues #111, #112).
@MainActor
final class FakeActiveSiteSource: ActiveSiteSource {
    var host: String?
    var path: String?
    private(set) var readCount = 0
    private(set) var pageReadCount = 0

    init(host: String? = nil, path: String? = nil) {
        self.host = host
        self.path = path
    }

    func currentHost() -> String? {
        readCount += 1
        return host
    }

    func currentPage() -> ActivePage? {
        pageReadCount += 1
        return host.map { ActivePage(host: $0, path: path) }
    }
}
