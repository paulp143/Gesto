import GestoCore

/// `ActiveSiteSource` with a fixed host that counts its reads (issues #111, #112).
@MainActor
final class FakeActiveSiteSource: ActiveSiteSource {
    var host: String?
    private(set) var readCount = 0

    init(host: String? = nil) {
        self.host = host
    }

    func currentHost() -> String? {
        readCount += 1
        return host
    }
}
