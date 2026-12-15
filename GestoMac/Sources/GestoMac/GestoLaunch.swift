import GestoCore

/// Entry point (issue #264): fixes the UI language before SwiftUI creates the app delegate and its models, which
/// read their texts when they are created.
@main
enum GestoLaunch {
    @MainActor
    static func main() {
        Localization.configure(MacLanguage.launchLanguage())
        GestoApp.main()
    }
}
