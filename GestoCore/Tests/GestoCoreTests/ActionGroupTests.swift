import Testing
import GestoCore

@Suite("ActionGroup")
struct ActionGroupTests {
    private static func key(_ month: Int, _ day: Int, year: Int = 2027, action: UsageAction) -> UsageKey {
        UsageKey(day: UsageDay(year: year, month: month, day: day)!, gesture: Gesture(.left), action: action,
                 bundleIdentifier: "com.apple.Safari", site: nil)
    }

    @Test("every GestureAction has a group, as listed in the plan")
    func table() {
        let expected: [GestureAction: ActionGroup] = [
            .back: .navigation, .forward: .navigation,
            .closeTab: .tabs, .reopenTab: .tabs, .newWindow: .tabs,
            .closeWindow: .closing, .hideApp: .closing, .quitApp: .closing,
            .undo: .timeTravel, .redo: .timeTravel,
            .openAppMenu: .launcher, .switchApp: .launcher, .spotlight: .launcher, .searchMenu: .launcher, .appFunctionMenu: .launcher,
            .openSettings: .other, .openGestoSettings: .other, .save: .other, .saveAs: .other,
            .newFolder: .other, .rename: .other, .selectAll: .other, .copy: .other, .paste: .other,
            .cut: .other, .italic: .other, .toggleSidebar: .other, .openHelp: .other,
            .find: .other, .screenshot: .other,
        ]
        #expect(expected.count == GestureAction.allCases.count)
        for action in GestureAction.allCases {
            #expect(ActionGroup.group(for: action) == expected[action], "\(action)")
        }
    }

    @Test("user shortcuts and profile shortcuts count as shortcuts")
    func shortcuts() {
        #expect(ActionGroup.group(for: UsageAction.userShortcut(id: "abc")) == .shortcuts)
        #expect(ActionGroup.group(for: UsageAction.custom(title: "Reload Window")) == .shortcuts)
    }

    @Test("app activation and ring launches count as launcher")
    func launcher() {
        #expect(ActionGroup.group(for: UsageAction.activateApp(bundleIdentifier: "com.apple.finder")) == .launcher)
        #expect(ActionGroup.group(for: UsageAction.ringLaunch(bundleIdentifier: "com.apple.Safari")) == .launcher)
    }

    @Test("system functions and unknown keys count as other")
    func other() throws {
        let function = try #require(SystemFunction.allCases.first)
        #expect(ActionGroup.group(for: UsageAction.system(function)) == .other)
        #expect(ActionGroup.group(for: UsageAction.unrecognized("future:thing")) == .other)
    }
}
