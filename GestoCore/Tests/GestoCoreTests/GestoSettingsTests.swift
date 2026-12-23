import Foundation
import Testing
@testable import GestoCore

@Suite("GestoSettings")
struct GestoSettingsTests {
    private func decode(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    @Test("update check defaults to off (issue #133)")
    func checksForUpdatesDefaultsToFalse() {
        #expect(GestoSettings.default.checksForUpdates == false)
        #expect(decode("{}").checksForUpdates == false)
    }

    @Test("update check round-trips")
    func checksForUpdatesRoundTrips() throws {
        let settings = GestoSettings(checksForUpdates: true)
        #expect(GestoSettings.decoded(from: try settings.encodedData()).checksForUpdates == true)
    }

    @Test("statistics collection defaults to on (issue #214)")
    func collectsStatisticsDefaultsToTrue() {
        #expect(GestoSettings.default.collectsStatistics == true)
        #expect(decode("{}").collectsStatistics == true)
    }

    @Test("statistics collection round-trips")
    func collectsStatisticsRoundTrips() throws {
        let settings = GestoSettings(collectsStatistics: false)
        #expect(GestoSettings.decoded(from: try settings.encodedData()).collectsStatistics == false)
    }

    @Test("bad statistics values take the default and keep other fields", arguments: [
        #"{"gesturesEnabled":false}"#,
        #"{"gesturesEnabled":false,"collectsStatistics":null}"#,
        #"{"gesturesEnabled":false,"collectsStatistics":"no"}"#,
        #"{"gesturesEnabled":false,"collectsStatistics":0}"#,
    ])
    func collectsStatisticsToleratesBadValues(_ json: String) {
        let settings = decode(json)
        #expect(settings.collectsStatistics == true)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("Linux site blocking defaults to off and is not written (issue #336)")
    func linuxSiteBlockingDefaultsToOff() throws {
        #expect(GestoSettings.default.linuxSiteBlockingEnabled == false)
        #expect(decode("{}").linuxSiteBlockingEnabled == false)
        let written = String(decoding: try GestoSettings.default.encodedData(), as: UTF8.self)
        #expect(!written.contains("linuxSiteBlockingEnabled"))
    }

    @Test("Linux site blocking round-trips")
    func linuxSiteBlockingRoundTrips() throws {
        let settings = GestoSettings(linuxSiteBlockingEnabled: true)
        #expect(GestoSettings.decoded(from: try settings.encodedData()).linuxSiteBlockingEnabled == true)
    }

    @Test("bad Linux site blocking values take the default and keep other fields", arguments: [
        #"{"gesturesEnabled":false,"linuxSiteBlockingEnabled":null}"#,
        #"{"gesturesEnabled":false,"linuxSiteBlockingEnabled":"yes"}"#,
        #"{"gesturesEnabled":false,"linuxSiteBlockingEnabled":1}"#,
    ])
    func linuxSiteBlockingToleratesBadValues(_ json: String) {
        let settings = decode(json)
        #expect(settings.linuxSiteBlockingEnabled == false)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("bad update check values take the default and keep other fields", arguments: [
        #"{"gesturesEnabled":false}"#,
        #"{"gesturesEnabled":false,"checksForUpdates":null}"#,
        #"{"gesturesEnabled":false,"checksForUpdates":"yes"}"#,
        #"{"gesturesEnabled":false,"checksForUpdates":1}"#,
    ])
    func checksForUpdatesToleratesBadValues(_ json: String) {
        let settings = decode(json)
        #expect(settings.checksForUpdates == false)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("defaults are documented")
    func defaultsAreDocumented() {
        #expect(GestoSettings.default.gesturesEnabled == true)
        #expect(GestoSettings.default.disabledActions.isEmpty)
        #expect(GestoSettings.default.helpBarDurationSeconds == 4)
        #expect(GestoSettings.default.showsHelpBarOnActivation == true)
        #expect(GestoSettings.default.liquidGlassEnabled == true)
        #expect(GestoSettings() == .default)
    }

    @Test("nil data gives defaults")
    func nilDataGivesDefaults() {
        #expect(GestoSettings.decoded(from: nil) == .default)
    }

    @Test("encoded value round-trips")
    func roundTrip() throws {
        let settings = GestoSettings(gesturesEnabled: false, disabledActions: [.closeWindow, .undo])
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
    }

    @Test("encoded JSON is stable")
    func encodedJSONIsStable() throws {
        let json = String(decoding: try GestoSettings.default.encodedData(), as: UTF8.self)
        // Issue #177 added directionTolerance, helpBarPosition, hudPosition and trailStyle.
        #expect(json == #"{"appProfiles":[],"checksForUpdates":false,"closeTabSwitchMigrated":true,"collectsStatistics":true,"directionTolerance":20,"disabledActions":[],"disabledApps":[],"disabledSites":[],"gesturesEnabled":true,"globalBindingOverrides":[],"helpBarDurationSeconds":4,"helpBarPosition":{"mode":"screen","x":500,"y":1000},"hudPosition":{"mode":"screen","x":500,"y":1000},"launcherApps":{},"liquidGlassEnabled":true,"quitConfirmation":{"enabled":true,"gesture":["up","down","up","right"]},"showsHelpBarOnActivation":true,"trailStyle":{"color":"accent","width":4},"userShortcuts":[]}"#)
    }

    @Test("help bar on activation round-trips")
    func helpBarOnActivationRoundTrips() throws {
        let settings = GestoSettings(showsHelpBarOnActivation: false)
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
        #expect(settings.showsHelpBarOnActivation == false)
    }

    @Test("stored data without showsHelpBarOnActivation keeps it on and the other fields")
    func missingHelpBarOnActivationTakesDefault() {
        let settings = decode(#"{"gesturesEnabled":false}"#)
        #expect(settings.showsHelpBarOnActivation == true)
        #expect(settings.gesturesEnabled == false)
    }

    @Test(
        "non-boolean showsHelpBarOnActivation takes the default and keeps siblings",
        arguments: ["0", "1", #""false""#, "null", "[]", "{}"]
    )
    func nonBooleanHelpBarOnActivationTakesDefault(_ raw: String) {
        let settings = decode(#"{"helpBarDurationSeconds":9,"showsHelpBarOnActivation":\#(raw)}"#)
        #expect(settings.showsHelpBarOnActivation == true)
        #expect(settings.helpBarDurationSeconds == 9)
    }

    @Test("liquid glass round-trips")
    func liquidGlassRoundTrips() throws {
        let settings = GestoSettings(liquidGlassEnabled: false)
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
        #expect(settings.liquidGlassEnabled == false)
    }

    @Test("stored data without liquidGlassEnabled keeps it on and the other fields")
    func missingLiquidGlassTakesDefault() {
        let settings = decode(#"{"helpBarDurationSeconds":9}"#)
        #expect(settings.liquidGlassEnabled == true)
        #expect(settings.helpBarDurationSeconds == 9)
    }

    @Test(
        "non-boolean liquidGlassEnabled takes the default and keeps siblings",
        arguments: ["0", "1", #""false""#, "null", "[]", "{}"]
    )
    func nonBooleanLiquidGlassTakesDefault(_ raw: String) {
        let settings = decode(#"{"helpBarDurationSeconds":9,"liquidGlassEnabled":\#(raw)}"#)
        #expect(settings.liquidGlassEnabled == true)
        #expect(settings.helpBarDurationSeconds == 9)
    }

    @Test("invalid data gives defaults", arguments: ["", "not json", "[]", "null", "42", "{"])
    func invalidDataGivesDefaults(_ json: String) {
        #expect(decode(json) == .default)
    }

    @Test("missing field takes its default")
    func missingFieldTakesDefault() {
        #expect(decode("{}").gesturesEnabled == true)
    }

    @Test("mistyped field takes its default")
    func mistypedFieldTakesDefault() {
        #expect(decode(#"{"gesturesEnabled":"no"}"#).gesturesEnabled == true)
    }

    /// Numbers must not be read as Bool. Older Foundation decoders were lenient here (0 and 1),
    /// and that is where Darwin and Linux have historically diverged; `0` would flip to `false`.
    @Test("non-boolean values take the default", arguments: [
        #"{"gesturesEnabled":0}"#,
        #"{"gesturesEnabled":1}"#,
        #"{"gesturesEnabled":"false"}"#,
        #"{"gesturesEnabled":[]}"#,
        #"{"gesturesEnabled":{}}"#,
    ])
    func nonBooleanValuesTakeDefault(_ json: String) {
        #expect(decode(json).gesturesEnabled == true)
    }

    @Test("non-UTF-8 binary data gives defaults")
    func binaryDataGivesDefaults() {
        #expect(GestoSettings.decoded(from: Data([0xFF, 0xFE, 0x00, 0x80])) == .default)
    }

    @Test("null field takes its default")
    func nullFieldTakesDefault() {
        #expect(decode(#"{"gesturesEnabled":null}"#).gesturesEnabled == true)
    }

    @Test("unknown keys are ignored")
    func unknownKeysAreIgnored() {
        #expect(decode(#"{"gesturesEnabled":false,"futureOption":3}"#).gesturesEnabled == false)
    }

    @Test("stored value survives a nested unknown sibling")
    func storedValueSurvivesUnknownSibling() {
        #expect(decode(#"{"gesturesEnabled":false,"futureOption":{"nested":[1,2]}}"#).gesturesEnabled == false)
    }

    // MARK: - Disabled actions (issue #53)

    @Test("disabled actions encode sorted")
    func disabledActionsEncodeSorted() throws {
        let settings = GestoSettings(disabledActions: [.undo, .closeWindow, .back])
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json == #"{"appProfiles":[],"checksForUpdates":false,"closeTabSwitchMigrated":true,"collectsStatistics":true,"directionTolerance":20,"disabledActions":["back","closeWindow","undo"],"disabledApps":[],"disabledSites":[],"gesturesEnabled":true,"globalBindingOverrides":[],"helpBarDurationSeconds":4,"helpBarPosition":{"mode":"screen","x":500,"y":1000},"hudPosition":{"mode":"screen","x":500,"y":1000},"launcherApps":{},"liquidGlassEnabled":true,"quitConfirmation":{"enabled":true,"gesture":["up","down","up","right"]},"showsHelpBarOnActivation":true,"trailStyle":{"color":"accent","width":4},"userShortcuts":[]}"#)
    }

    @Test("stored data from before forward keeps forward on")
    func storedDataFromBeforeForwardKeepsForwardOn() {
        let settings = decode(#"{"appProfiles":[],"disabledActions":["back","undo"],"gesturesEnabled":true,"launcherApps":{},"systemFunctionGestures":{}}"#)
        #expect(settings.disabledActions == [.back, .undo])
        #expect(settings.isActionEnabled(.forward))
    }

    @Test("forward round-trips")
    func forwardRoundTrips() throws {
        let settings = GestoSettings(disabledActions: [.forward, .back])
        let data = try settings.encodedData()
        #expect(String(decoding: data, as: UTF8.self) == #"{"appProfiles":[],"checksForUpdates":false,"closeTabSwitchMigrated":true,"collectsStatistics":true,"directionTolerance":20,"disabledActions":["back","forward"],"disabledApps":[],"disabledSites":[],"gesturesEnabled":true,"globalBindingOverrides":[],"helpBarDurationSeconds":4,"helpBarPosition":{"mode":"screen","x":500,"y":1000},"hudPosition":{"mode":"screen","x":500,"y":1000},"launcherApps":{},"liquidGlassEnabled":true,"quitConfirmation":{"enabled":true,"gesture":["up","down","up","right"]},"showsHelpBarOnActivation":true,"trailStyle":{"color":"accent","width":4},"userShortcuts":[]}"#)
        #expect(GestoSettings.decoded(from: data) == settings)
    }

    @Test("stored data without disabledActions keeps every action on")
    func missingDisabledActionsKeepsEveryActionOn() {
        let settings = decode(#"{"gesturesEnabled":false}"#)
        #expect(settings.disabledActions.isEmpty)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("unknown action names are dropped, known names kept")
    func unknownActionNamesAreDropped() {
        #expect(decode(#"{"appProfiles":[],"closeTabSwitchMigrated":true,"collectsStatistics":true,"directionTolerance":20,"disabledActions":["undo","teleport","closeWindow"]}"#).disabledActions == [.undo, .closeWindow])
    }

    @Test("non-string entries are dropped")
    func nonStringEntriesAreDropped() {
        #expect(decode(#"{"appProfiles":[],"disabledActions":["undo",3,null,{},["redo"],true]}"#).disabledActions == [.undo])
    }

    @Test("action names are case-sensitive")
    func actionNamesAreCaseSensitive() {
        #expect(decode(#"{"appProfiles":[],"disabledActions":["Undo"]}"#).disabledActions.isEmpty)
    }

    @Test("duplicates collapse")
    func duplicatesCollapse() throws {
        let settings = decode(#"{"appProfiles":[],"disabledActions":["undo","undo"]}"#)
        #expect(settings.disabledActions == [.undo])
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json == #"{"appProfiles":[],"checksForUpdates":false,"closeTabSwitchMigrated":true,"collectsStatistics":true,"directionTolerance":20,"disabledActions":["undo"],"disabledApps":[],"disabledSites":[],"gesturesEnabled":true,"globalBindingOverrides":[],"helpBarDurationSeconds":4,"helpBarPosition":{"mode":"screen","x":500,"y":1000},"hudPosition":{"mode":"screen","x":500,"y":1000},"launcherApps":{},"liquidGlassEnabled":true,"quitConfirmation":{"enabled":true,"gesture":["up","down","up","right"]},"showsHelpBarOnActivation":true,"trailStyle":{"color":"accent","width":4},"userShortcuts":[]}"#)
    }

    @Test("mistyped disabledActions takes the default and keeps siblings", arguments: [#""undo""#, "3", "{}", "null", "true"])
    func mistypedDisabledActionsTakesDefault(_ value: String) {
        let settings = decode(#"{"gesturesEnabled":false,"disabledActions":"# + value + "}")
        #expect(settings.disabledActions.isEmpty)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("unknown names disappear on the next save")
    func unknownNamesDisappearOnNextSave() throws {
        var settings = decode(#"{"appProfiles":[],"disabledActions":["teleport"]}"#)
        settings.setAction(.redo, enabled: false)
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json == #"{"appProfiles":[],"checksForUpdates":false,"closeTabSwitchMigrated":true,"collectsStatistics":true,"directionTolerance":20,"disabledActions":["redo"],"disabledApps":[],"disabledSites":[],"gesturesEnabled":true,"globalBindingOverrides":[],"helpBarDurationSeconds":4,"helpBarPosition":{"mode":"screen","x":500,"y":1000},"hudPosition":{"mode":"screen","x":500,"y":1000},"launcherApps":{},"liquidGlassEnabled":true,"quitConfirmation":{"enabled":true,"gesture":["up","down","up","right"]},"showsHelpBarOnActivation":true,"trailStyle":{"color":"accent","width":4},"userShortcuts":[]}"#)
    }

    @Test("every action is enabled by default", arguments: GestureAction.allCases)
    func everyActionIsEnabledByDefault(_ action: GestureAction) {
        #expect(GestoSettings.default.isActionEnabled(action))
    }

    @Test("setAction switches and is idempotent")
    func setActionSwitchesAndIsIdempotent() {
        var settings = GestoSettings()
        settings.setAction(.undo, enabled: false)
        settings.setAction(.undo, enabled: false)
        #expect(!settings.isActionEnabled(.undo))
        #expect(settings.disabledActions.count == 1)
        settings.setAction(.undo, enabled: true)
        #expect(settings.isActionEnabled(.undo))
        #expect(settings.disabledActions.isEmpty)
    }

    // MARK: - launcherApps

    private func app(_ id: String, _ name: String = "App") throws -> LauncherApp {
        try #require(LauncherApp(bundleIdentifier: id, name: name))
    }

    @Test("launcher apps are empty by default")
    func launcherAppsDefaultToEmpty() {
        #expect(GestoSettings.default.launcherApps.isEmpty)
    }

    @Test("stored data without launcherApps keeps the other fields")
    func missingLauncherAppsKeepsSiblings() {
        let settings = GestoSettings.decoded(from: Data(#"{"gesturesEnabled":false,"disabledActions":["undo"]}"#.utf8))
        #expect(settings.launcherApps.isEmpty)
        #expect(!settings.gesturesEnabled)
        #expect(settings.disabledActions == [.undo])
    }

    @Test("all eight launcher slots round-trip")
    func launcherAppsRoundTrip() throws {
        var settings = GestoSettings()
        for direction in MenuDirection.allCases {
            settings.setLauncherApp(try app("com.test.\(direction.rawValue)", direction.rawValue), for: direction)
        }
        let decoded = GestoSettings.decoded(from: try settings.encodedData())
        #expect(decoded == settings)
        #expect(decoded.launcherApps.occupiedCount == 8)
    }

    @Test("launcher JSON is keyed by direction and sorted")
    func launcherAppsStableJSON() throws {
        var settings = GestoSettings()
        settings.setLauncherApp(try app("com.b", "B"), for: .right)
        settings.setLauncherApp(try app("com.a", "A"), for: .up)
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json == #"{"appProfiles":[],"checksForUpdates":false,"closeTabSwitchMigrated":true,"collectsStatistics":true,"directionTolerance":20,"disabledActions":[],"disabledApps":[],"disabledSites":[],"gesturesEnabled":true,"globalBindingOverrides":[],"helpBarDurationSeconds":4,"helpBarPosition":{"mode":"screen","x":500,"y":1000},"hudPosition":{"mode":"screen","x":500,"y":1000},"launcherApps":{"right":{"bundleIdentifier":"com.b","name":"B"},"up":{"bundleIdentifier":"com.a","name":"A"}},"liquidGlassEnabled":true,"quitConfirmation":{"enabled":true,"gesture":["up","down","up","right"]},"showsHelpBarOnActivation":true,"trailStyle":{"color":"accent","width":4},"userShortcuts":[]}"#)
    }

    @Test("mistyped launcherApps takes the default and keeps siblings", arguments: ["[]", #""x""#, "3", "null", "true"])
    func mistypedLauncherApps(value: String) {
        let settings = GestoSettings.decoded(from: Data(#"{"gesturesEnabled":false,"launcherApps":\#(value)}"#.utf8))
        #expect(settings.launcherApps.isEmpty)
        #expect(!settings.gesturesEnabled)
    }

    @Test("unknown launcher directions are dropped")
    func unknownLauncherDirections() {
        let json = #"{"launcherApps":{"sideways":{"bundleIdentifier":"com.x"},"up":{"bundleIdentifier":"com.y"}}}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        #expect(settings.launcherApps.occupiedCount == 1)
        #expect(settings.launcherApps[.up]?.bundleIdentifier == "com.y")
    }

    @Test("an invalid launcher entry is dropped and the others stay")
    func invalidLauncherEntry() {
        let json = #"{"launcherApps":{"up":{"bundleIdentifier":""},"down":{"bundleIdentifier":"com.y","name":"Y"},"left":5}}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        #expect(settings.launcherApps.occupiedCount == 1)
        #expect(settings.launcherApps[.down]?.name == "Y")
    }

    @Test("setLauncherApp sets and clears a slot")
    func setLauncherApp() throws {
        var settings = GestoSettings()
        settings.setLauncherApp(try app("com.x"), for: .left)
        #expect(settings.launcherApps[.left]?.bundleIdentifier == "com.x")
        settings.setLauncherApp(nil, for: .left)
        #expect(settings.launcherApps.isEmpty)
    }

    // MARK: - Legacy systemFunctionGestures migration (issue #72)

    @Test("legacy system function gestures fold into global binding overrides")
    func legacySystemFunctionGesturesFoldIntoOverrides() {
        let json = #"{"systemFunctionGestures":{"volumeUp":["up"]}}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        let gesture = Gesture(.up)
        #expect(settings.globalBindingOverrides[gesture] == .bound(.system(.volumeUp)))
    }

    @Test("legacy system function gesture matching default action is ignored")
    func legacySystemFunctionMatchingDefaultIsIgnored() {
        // .left is default gesture for .back; .down .left is default gesture for .newFolder
        let json = #"{"systemFunctionGestures":{"volumeUp":["left"],"volumeDown":["down","left"]}}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        #expect(settings.globalBindingOverrides[Gesture(.left)] == nil)
        #expect(settings.globalBindingOverrides[Gesture(.down, .left)] == nil)
    }

    @Test("legacy system function gesture matching its own default is not duplicated as override")
    func legacySystemFunctionMatchingOwnDefaultIsIgnored() {
        // up, right, down, left is default for volumeUp
        let json = #"{"systemFunctionGestures":{"volumeUp":["up","right","down","left"]}}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        #expect(settings.globalBindingOverrides.isEmpty)
    }

    @Test("legacy system function gesture on another system function default is ignored")
    func legacySystemFunctionOnOtherSystemDefaultIsIgnored() {
        // left, down, up is default for playPause; legacy system entries never replace defaults
        let json = #"{"systemFunctionGestures":{"volumeUp":["left","down","up"]}}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        #expect(settings.globalBindingOverrides[Gesture(.left, .down, .up)] == nil)
    }

    @Test("legacy conflict on same gesture: first in allCases wins")
    func legacyConflictFirstInAllCasesWins() {
        // volumeUp comes before volumeDown in SystemFunction.allCases
        let json = #"{"systemFunctionGestures":{"volumeDown":["up"],"volumeUp":["up"]}}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        let gesture = Gesture(.up)
        #expect(settings.globalBindingOverrides[gesture] == .bound(.system(.volumeUp)))
    }

    @Test("existing override wins over legacy system function gesture")
    func existingOverrideWinsOverLegacy() {
        let json = #"{"globalBindingOverrides":[{"gesture":["down","left"],"action":"redo"}],"systemFunctionGestures":{"volumeUp":["down","left"]}}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        let gesture = Gesture(.down, .left)
        #expect(settings.globalBindingOverrides[gesture] == .bound(.builtIn(.redo)))
    }

    @Test("existing removed override wins over legacy system function gesture")
    func existingRemovedOverrideWinsOverLegacy() {
        let json = #"{"globalBindingOverrides":[{"gesture":["down","left"],"removed":true}],"systemFunctionGestures":{"volumeUp":["down","left"]}}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        let gesture = Gesture(.down, .left)
        #expect(settings.globalBindingOverrides[gesture] == .removed)
    }

    @Test("legacy systemFunctionGestures key is not re-encoded")
    func legacyKeyIsNotReEncoded() throws {
        let json = #"{"systemFunctionGestures":{"volumeUp":["down","left"]}}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        let encoded = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(!encoded.contains("systemFunctionGestures"))
    }

    @Test("invalid legacy system function gestures are ignored", arguments: [
        #"{"volumeUp":"up"}"#,
        #"{"volumeUp":[]}"#,
        #"{"volumeUp":["up","up"]}"#,
        #"{"volumeUp":["sideways"]}"#,
        #"{"volumeUp":[1,2]}"#,
        #"{"volumeUp":["up","down","up","down","up","down","up","down","up"]}"#,
        #"{"volumeUp":null}"#,
        #"{"mediaNext":["up"]}"#,
    ])
    func invalidLegacySystemFunctionGesturesAreIgnored(entries: String) {
        let json = #"{"systemFunctionGestures":\#(entries)}"#
        let settings = GestoSettings.decoded(from: Data(json.utf8))
        #expect(settings.globalBindingOverrides.isEmpty)
    }

    @Test("mistyped legacy system function gestures take default and keep siblings", arguments: ["[]", #""x""#, "3", "null", "true"])
    func mistypedLegacySystemFunctionGestures(value: String) {
        let settings = GestoSettings.decoded(from: Data(#"{"gesturesEnabled":false,"systemFunctionGestures":\#(value)}"#.utf8))
        #expect(settings.globalBindingOverrides.isEmpty)
        #expect(!settings.gesturesEnabled)
    }

    // MARK: - Help bar duration (issue #28)

    @Test("help bar duration round-trips")
    func helpBarDurationRoundTrips() throws {
        let settings = GestoSettings(helpBarDurationSeconds: 9)
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
    }

    @Test("out-of-range help bar duration is clamped on decode", arguments: [(0, 1), (-3, 1), (16, 15), (1000, 15)])
    func outOfRangeHelpBarDurationIsClampedOnDecode(_ stored: Int, _ expected: Int) {
        let settings = decode(#"{"helpBarDurationSeconds":\#(stored)}"#)
        #expect(settings.helpBarDurationSeconds == expected)
    }

    @Test("mistyped help bar duration takes the default and keeps siblings", arguments: [#""4""#, "4.5", "null", "true", "[]"])
    func mistypedHelpBarDurationTakesDefault(_ value: String) {
        let settings = decode(#"{"gesturesEnabled":false,"helpBarDurationSeconds":\#(value)}"#)
        #expect(settings.helpBarDurationSeconds == 4)
        #expect(!settings.gesturesEnabled)
    }

    @Test("stored data without help bar duration keeps the other fields")
    func storedDataWithoutHelpBarDurationKeepsOtherFields() {
        let settings = decode(#"{"gesturesEnabled":false}"#)
        #expect(settings.helpBarDurationSeconds == 4)
        #expect(!settings.gesturesEnabled)
    }

    @Test("setHelpBarDuration clamps", arguments: [(0, 1), (20, 15), (7, 7)])
    func setHelpBarDurationClamps(_ seconds: Int, _ expected: Int) {
        var settings = GestoSettings()
        settings.setHelpBarDuration(seconds: seconds)
        #expect(settings.helpBarDurationSeconds == expected)
    }

    @Test("init clamps help bar duration")
    func initClampsHelpBarDuration() {
        let settings = GestoSettings(helpBarDurationSeconds: 99)
        #expect(settings.helpBarDurationSeconds == 15)
    }

    // MARK: - globalBindingOverrides & userShortcuts (issue #72)

    @Test("overrides and user shortcuts default to empty")
    func overridesAndUserShortcutsDefaultToEmpty() {
        #expect(GestoSettings.default.globalBindingOverrides.isEmpty)
        #expect(GestoSettings.default.userShortcuts.isEmpty)
    }

    @Test("overrides and user shortcuts round-trip")
    func overridesAndUserShortcutsRoundTrip() throws {
        let keys = KeyCombination(key: "r", modifiers: [.command])!
        let shortcut = UserShortcut(id: "custom-1", title: "Reload", keys: keys)!
        let overrides: [Gesture: BindingOverride] = [
            Gesture([.up]): .bound(.builtIn(.undo)),
            Gesture([.down]): .bound(.system(.volumeDown)),
            Gesture([.left]): .bound(.userShortcut(id: "custom-1")),
            Gesture([.right]): .removed
        ]
        let settings = GestoSettings(globalBindingOverrides: overrides, userShortcuts: [shortcut])
        let roundTripped = GestoSettings.decoded(from: try settings.encodedData())
        #expect(roundTripped == settings)
        #expect(roundTripped.globalBindingOverrides == overrides)
        #expect(roundTripped.userShortcuts == [shortcut])
    }

    @Test("missing, null, or wrong type takes default and keeps siblings", arguments: ["null", #""x""#, "3", "{}"])
    func missingNullOrWrongTypeOverridesAndShortcuts(_ value: String) {
        let json = #"{"gesturesEnabled":false,"globalBindingOverrides":\#(value),"userShortcuts":\#(value)}"#
        let settings = decode(json)
        #expect(settings.gesturesEnabled == false)
        #expect(settings.globalBindingOverrides.isEmpty)
        #expect(settings.userShortcuts.isEmpty)
    }

    @Test("duplicate shortcut ids: first entry wins in decode and init")
    func duplicateShortcutIDsFirstWins() {
        let keys1 = KeyCombination(key: "r", modifiers: [.command])!
        let keys2 = KeyCombination(key: "t", modifiers: [.command])!
        let s1 = UserShortcut(id: "dup", title: "First", keys: keys1)!
        let s2 = UserShortcut(id: "dup", title: "Second", keys: keys2)!

        let settingsFromInit = GestoSettings(userShortcuts: [s1, s2])
        #expect(settingsFromInit.userShortcuts.count == 1)
        #expect(settingsFromInit.userShortcuts.first?.title == "First")

        let json = """
        {
          "userShortcuts": [
            {"id": "dup", "title": "First", "shortcut": {"key": "r", "modifiers": ["command"]}},
            {"id": "dup", "title": "Second", "shortcut": {"key": "t", "modifiers": ["command"]}}
          ]
        }
        """
        let settingsFromDecode = decode(json)
        #expect(settingsFromDecode.userShortcuts.count == 1)
        #expect(settingsFromDecode.userShortcuts.first?.title == "First")
    }

    @Test("init discards empty gesture in globalBindingOverrides")
    func initDiscardsEmptyGestureInOverrides() {
        let overrides: [Gesture: BindingOverride] = [
            .empty: .removed,
            Gesture([.up]): .bound(.builtIn(.redo))
        ]
        let settings = GestoSettings(globalBindingOverrides: overrides)
        #expect(settings.globalBindingOverrides == [Gesture([.up]): .bound(.builtIn(.redo))])
    }

    @Test("stored settings without a quit override use the new quit default")
    func storedSettingsWithoutQuitGetTheNewDefault() {
        let settings = decode(#"{"userShortcuts":[]}"#)
        let bindings = settings.globalBindings(defaults: .globalDefaults)
        #expect(bindings.action(for: Gesture(.up, .down, .up, .left)) == .builtIn(.quitApp))
    }

    @Test("a stored override on the quit gesture wins over the default")
    func storedOverrideOnQuitGestureWins() {
        let quitGesture = Gesture(.up, .down, .up, .left)
        let undo = decode(#"{"globalBindingOverrides":[{"gesture":["up","down","up","left"],"action":"undo"}]}"#)
        #expect(undo.globalBindings(defaults: .globalDefaults).action(for: quitGesture) == .builtIn(.undo))

        let removed = decode(#"{"globalBindingOverrides":[{"gesture":["up","down","up","left"],"removed":true}]}"#)
        #expect(removed.globalBindings(defaults: .globalDefaults).action(for: quitGesture) == nil)
    }

    // MARK: - Disabled sites (issue #108)

    @Test("disabled sites default to empty")
    func disabledSitesDefaultToEmpty() {
        #expect(GestoSettings.default.disabledSites.isEmpty)
    }

    @Test("stored data without disabledSites loads unchanged")
    func storedDataWithoutDisabledSitesLoadsUnchanged() {
        let oldDefault = #"{"appProfiles":[],"disabledActions":[],"gesturesEnabled":true,"globalBindingOverrides":[],"helpBarDurationSeconds":4,"helpBarPosition":{"mode":"screen","x":500,"y":1000},"hudPosition":{"mode":"screen","x":500,"y":1000},"launcherApps":{},"quitConfirmation":{"enabled":true,"gesture":["up","down","up","right"]},"showsHelpBarOnActivation":true,"trailStyle":{"color":"accent","width":4},"userShortcuts":[]}"#
        #expect(decode(oldDefault) == .default)

        let settings = decode(#"{"gesturesEnabled":false,"disabledActions":["undo"]}"#)
        #expect(settings.gesturesEnabled == false)
        #expect(settings.disabledActions == [.undo])
        #expect(settings.disabledSites.isEmpty)
    }

    @Test("disabled sites round-trip")
    func disabledSitesRoundTrip() throws {
        let settings = GestoSettings(disabledSites: ["example.com", "docs.test.org"])
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
    }

    @Test("disabled sites encode sorted and byte-stable")
    func disabledSitesEncodeSorted() throws {
        let settings = GestoSettings(disabledSites: ["b.com", "a.com"])
        let first = try settings.encodedData()
        let second = try settings.encodedData()
        #expect(first == second)
        let json = String(decoding: first, as: UTF8.self)
        #expect(json == #"{"appProfiles":[],"checksForUpdates":false,"closeTabSwitchMigrated":true,"collectsStatistics":true,"directionTolerance":20,"disabledActions":[],"disabledApps":[],"disabledSites":["a.com","b.com"],"gesturesEnabled":true,"globalBindingOverrides":[],"helpBarDurationSeconds":4,"helpBarPosition":{"mode":"screen","x":500,"y":1000},"hudPosition":{"mode":"screen","x":500,"y":1000},"launcherApps":{},"liquidGlassEnabled":true,"quitConfirmation":{"enabled":true,"gesture":["up","down","up","right"]},"showsHelpBarOnActivation":true,"trailStyle":{"color":"accent","width":4},"userShortcuts":[]}"#)
    }

    @Test("disabled sites are normalized on decode")
    func disabledSitesAreNormalizedOnDecode() {
        let settings = decode(#"{"disabledSites":["Example.COM.","www.Docs.example.com"]}"#)
        #expect(settings.disabledSites == ["example.com", "docs.example.com"])
    }

    @Test("invalid disabled site entries are dropped individually")
    func invalidSiteEntriesAreDroppedIndividually() {
        let settings = decode(#"{"disabledSites":["example.com","",3,null,"https://x.com","a..b",{},["c.com"],true]}"#)
        #expect(settings.disabledSites == ["example.com"])
    }

    @Test("disabled site duplicates collapse after normalization")
    func siteDuplicatesCollapseAfterNormalization() throws {
        let settings = decode(#"{"disabledSites":["Example.com","www.example.com","example.com"]}"#)
        #expect(settings.disabledSites == ["example.com"])
        let json = String(decoding: try settings.encodedData(), as: UTF8.self)
        #expect(json.components(separatedBy: #""disabledSites":["example.com"]"#).count == 2)
    }

    @Test(
        "mistyped disabledSites takes the default and keeps siblings",
        arguments: [#""example.com""#, "3", "{}", "null", "true"]
    )
    func mistypedDisabledSitesTakesDefaultAndKeepsSiblings(_ value: String) {
        let settings = decode(#"{"gesturesEnabled":false,"disabledSites":"# + value + "}")
        #expect(settings.disabledSites.isEmpty)
        #expect(settings.gesturesEnabled == false)
    }

    @Test("init normalizes disabled sites and drops invalid ones")
    func initNormalizesSitesAndDropsInvalid() {
        let settings = GestoSettings(disabledSites: ["WWW.Example.com", "bad host"])
        #expect(settings.disabledSites == ["example.com"])
    }

    @Test("disableSite normalizes and is idempotent")
    func disableSiteNormalizesAndIsIdempotent() {
        var settings = GestoSettings()
        #expect(settings.disableSite("WWW.Example.com.") == "example.com")
        #expect(settings.disableSite("www.example.com") == "example.com")
        #expect(settings.disabledSites.count == 1)
        #expect(settings.disableSite("https://x") == nil)
        #expect(settings.disabledSites == ["example.com"])
    }

    @Test("IP literals are stored in their normalized form")
    func disableSiteNormalizesIPLiterals() {
        var settings = GestoSettings()
        #expect(settings.disableSite("[::1]") == "::1")
        #expect(settings.disableSite("1.2.3.4") == "1.2.3.4")
        #expect(settings.disabledSites == ["::1", "1.2.3.4"])
    }

    @Test("enableSite with an invalid host changes nothing")
    func enableSiteWithInvalidHostIsNoOp() {
        var settings = GestoSettings(disabledSites: ["example.com"])
        settings.enableSite("https://example.com")
        settings.enableSite("")
        #expect(settings.disabledSites == ["example.com"])
    }

    @Test("enableSite removes only the normalized entry")
    func enableSiteRemovesTheNormalizedEntryOnly() {
        var settings = GestoSettings(disabledSites: ["example.com", "docs.example.com"])
        settings.enableSite("www.EXAMPLE.com")
        #expect(settings.disabledSites == ["docs.example.com"])
        settings.enableSite("other.com")
        #expect(settings.disabledSites == ["docs.example.com"])
    }

    // MARK: Overlay settings (issue #177)

    @Test("overlay settings default to bottom center, an accent line of 4 and tolerance 20")
    func overlayDefaults() {
        let defaults = GestoSettings.default
        #expect(defaults.hudPosition == .bottomCenter)
        #expect(defaults.helpBarPosition == .bottomCenter)
        #expect(defaults.trailStyle == .default)
        #expect(defaults.directionTolerance == 20)
    }

    @Test("overlay settings round-trip")
    func overlayRoundTrip() throws {
        let settings = GestoSettings(
            hudPosition: .pointer,
            helpBarPosition: .screen(RelativePoint(x: 250, y: 100)),
            trailStyle: TrailStyle(width: 7, color: .rgb(0xFF8800)),
            directionTolerance: 33
        )
        #expect(GestoSettings.decoded(from: try settings.encodedData()) == settings)
    }

    @Test("stored data without the overlay keys takes their defaults and keeps other fields")
    func missingOverlayKeysTakeDefaults() {
        let settings = decode(#"{"gesturesEnabled":false,"helpBarDurationSeconds":9}"#)
        #expect(settings.gesturesEnabled == false)
        #expect(settings.helpBarDurationSeconds == 9)
        #expect(settings.hudPosition == .bottomCenter)
        #expect(settings.helpBarPosition == .bottomCenter)
        #expect(settings.trailStyle == .default)
        #expect(settings.directionTolerance == 20)
    }

    @Test("directionTolerance is clamped, and a bad value takes the default", arguments: [
        ("3", 5), ("200", 80), ("33", 33), (#""x""#, 20), ("null", 20), ("20.5", 20), ("true", 20),
    ])
    func directionToleranceDecoding(raw: String, expected: Int) {
        #expect(decode(#"{"directionTolerance":\#(raw)}"#).directionTolerance == expected)
    }

    @Test("broken overlay fields take their defaults and keep the other fields")
    func brokenOverlayFieldsKeepOthers() {
        let settings = decode(#"{"hudPosition":5,"helpBarPosition":"x","trailStyle":[],"directionTolerance":"x","gesturesEnabled":false,"helpBarDurationSeconds":9}"#)
        #expect(settings.gesturesEnabled == false)
        #expect(settings.helpBarDurationSeconds == 9)
        #expect(settings.hudPosition == .bottomCenter)
        #expect(settings.helpBarPosition == .bottomCenter)
        #expect(settings.trailStyle == .default)
        #expect(settings.directionTolerance == 20)
    }

    @Test("overlay positions and the trail style decode their stored form")
    func overlayStoredFormDecodes() {
        let settings = decode(##"{"hudPosition":{"mode":"pointer"},"helpBarPosition":{"mode":"screen","x":1500,"y":"a"},"trailStyle":{"width":99,"color":"#ff8800"}}"##)
        #expect(settings.hudPosition == .pointer)
        #expect(settings.helpBarPosition == .screen(RelativePoint(x: 1000, y: 1000)))
        #expect(settings.trailStyle == TrailStyle(width: 12, color: .rgb(0xFF8800)))
    }

    @Test("the encoded overlay settings use their documented keys")
    func overlayEncodedKeys() throws {
        let json = String(decoding: try GestoSettings.default.encodedData(), as: UTF8.self)
        for key in ["\"hudPosition\"", "\"helpBarPosition\"", "\"trailStyle\"", "\"directionTolerance\""] {
            #expect(json.contains(key), "\(key)")
        }
    }

    @Test("the initializer and the setters clamp")
    func overlaySettersClamp() {
        var settings = GestoSettings(directionTolerance: 500)
        #expect(settings.directionTolerance == 80)
        settings.setDirectionTolerance(1)
        #expect(settings.directionTolerance == 5)
        settings.setTrailWidth(99)
        #expect(settings.trailStyle.width == 12)
        settings.setTrailColor(.rgb(0x112233))
        #expect(settings.trailStyle == TrailStyle(width: 12, color: .rgb(0x112233)))
        settings.setTrailWidth(0)
        #expect(settings.trailStyle == TrailStyle(width: 1, color: .rgb(0x112233)))
    }

    @Test("the recognizer configuration follows the tolerance")
    func recognizerConfigurationUsesTolerance() {
        #expect(GestoSettings(directionTolerance: 33).recognizerConfiguration.minimumSegmentLength == 33)
        #expect(GestoSettings.default.recognizerConfiguration == .default)
    }

    @Test("huge numbers in a hand-edited file are clamped and never trap (issue #177)")
    func hugeOverlayNumbersAreClamped() {
        let settings = decode(#"{"hudPosition":{"mode":"screen","x":1e300,"y":1e300},"trailStyle":{"width":1e300},"directionTolerance":1e300,"gesturesEnabled":false}"#)
        #expect(settings.hudPosition == .screen(RelativePoint(x: 1000, y: 1000)))
        #expect(settings.trailStyle.width == 12)
        // Not an integer that fits: the default.
        #expect(settings.directionTolerance == 20)
        #expect(settings.gesturesEnabled == false)
    }
}

@Suite("GestoSettings language preference (issue #262)")
struct GestoSettingsLanguageTests {
    private func decode(_ json: String) -> GestoSettings {
        GestoSettings.decoded(from: Data(json.utf8))
    }

    @Test("defaults to the system language and is not written then")
    func defaultsToSystem() throws {
        #expect(GestoSettings.default.languagePreference == .system)
        #expect(decode("{}").languagePreference == .system)
        let json = String(decoding: try GestoSettings.default.encodedData(), as: UTF8.self)
        #expect(!json.contains("\"language\""))
    }

    @Test("round-trips every value", arguments: LanguagePreference.allCases)
    func roundTrips(preference: LanguagePreference) throws {
        let settings = GestoSettings(languagePreference: preference)
        #expect(GestoSettings.decoded(from: try settings.encodedData()).languagePreference == preference)
    }

    @Test("a chosen language is written under \"language\"")
    func writesTheKey() throws {
        let json = String(decoding: try GestoSettings(languagePreference: .german).encodedData(), as: UTF8.self)
        #expect(json.contains(#""language":"de""#))
    }

    @Test("null, unknown and mistyped values take the default and keep other fields")
    func invalidValuesTakeTheDefault() {
        for value in ["null", #""xx""#, "5", "[]"] {
            let settings = decode(#"{"language":\#(value),"gesturesEnabled":false}"#)
            #expect(settings.languagePreference == .system)
            #expect(settings.gesturesEnabled == false)
        }
    }
}
