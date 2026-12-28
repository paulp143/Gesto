import Foundation
import GestoCore
import Observation

/// `GestoCore.Gesture`, under a name SwiftUI files can use: SwiftUI has its own `Gesture`, which makes
/// the plain name ambiguous there.
typealias GestoGesture = Gesture

/// Main-actor UI mirror of `SettingsStore`, bindable from the menu and the settings window.
/// The only subscriber of `store.onChange`; forwards changes through `onChange`.
@MainActor
@Observable
final class SettingsModel {
    private(set) var settings: GestoSettings
    /// Fires after the mirror updated. Used by `AppDelegate` to apply settings to the input controller.
    @ObservationIgnored var onChange: (@MainActor (GestoSettings) -> Void)?
    @ObservationIgnored private let store: SettingsStore

    init(store: SettingsStore) {
        self.store = store
        self.settings = store.settings
        store.onChange = { [weak self] settings in
            self?.storeDidChange(settings)
        }
    }

    /// Binding target for "Gesten erkennen". Writing persists and applies immediately.
    var gesturesEnabled: Bool {
        get { settings.gesturesEnabled }
        set { store.update { $0.gesturesEnabled = newValue } }
    }

    /// Binding target for the help bar duration in seconds (issue #28). Writing clamps and persists.
    var helpBarDurationSeconds: Int {
        get { settings.helpBarDurationSeconds }
        set { store.update { $0.setHelpBarDuration(seconds: newValue) } }
    }

    /// Binding target for "Hilfeleiste beim App-Wechsel zeigen" (issue #29). Writing persists; the
    /// app delegate reads the value on every app activation.
    var showsHelpBarOnActivation: Bool {
        get { settings.showsHelpBarOnActivation }
        set { store.update { $0.showsHelpBarOnActivation = newValue } }
    }

    /// Binding target for "Liquid Glass verwenden" (issue #38). Writing persists; the help bar and the
    /// app menu read the value on their next show.
    var liquidGlassEnabled: Bool {
        get { settings.liquidGlassEnabled }
        set { store.update { $0.liquidGlassEnabled = newValue } }
    }

    /// Binding target for "Nach Updates suchen" (issue #133). Writing persists. Switching it on does not
    /// check by itself; the check runs at the next launch or on "Jetzt prüfen".
    var checksForUpdates: Bool {
        get { settings.checksForUpdates }
        set { store.update { $0.checksForUpdates = newValue } }
    }

    /// Counts performed gestures on this Mac for Gesto Wrapped (issue #214). Default on.
    var collectsStatistics: Bool {
        get { settings.collectsStatistics }
        set { store.update { $0.collectsStatistics = newValue } }
    }

    /// Binding target for the HUD position (issue #177). Writing persists; the app delegate hands it to the
    /// overlay on the settings change, never per event.
    var hudPosition: OverlayPosition {
        get { settings.hudPosition }
        set { store.update { $0.hudPosition = newValue } }
    }

    /// Binding target for the help bar position (issue #177). Writing persists.
    var helpBarPosition: OverlayPosition {
        get { settings.helpBarPosition }
        set { store.update { $0.helpBarPosition = newValue } }
    }

    /// Binding target for the trail line width (issue #177). Writing clamps to `TrailStyle.widthRange` and persists.
    var trailWidth: Int {
        get { settings.trailStyle.width }
        set { store.update { $0.setTrailWidth(newValue) } }
    }

    /// Binding target for the trail line colour (issue #177). Writing persists.
    var trailColor: TrailColor {
        get { settings.trailStyle.color }
        set { store.update { $0.setTrailColor(newValue) } }
    }

    /// Binding target for the trail glow (issue #304). Writing persists; the overlay follows without a restart.
    var trailShowsGlow: Bool {
        get { settings.trailEffects.showsGlow }
        set { store.update { $0.trailEffects.showsGlow = newValue } }
    }

    /// Binding target for the arrow at the tip of the trail (issue #303). Writing persists.
    var trailShowsArrow: Bool {
        get { settings.trailEffects.showsArrow }
        set { store.update { $0.trailEffects.showsArrow = newValue } }
    }

    /// Binding target for the arrow size in percent (issue #306). Writing clamps to `TrailEffects.arrowScaleRange`
    /// and persists; the slider writes only once it rests.
    var trailArrowScalePercent: Int {
        get { settings.trailEffects.arrowScalePercent }
        set { store.update { $0.trailEffects.setArrowScalePercent(newValue) } }
    }

    /// Binding target for the minimum stroke segment in points (issue #177). Writing clamps to
    /// `DirectionTolerance.range` and persists; the app delegate hands it to the event tap.
    var directionTolerance: Int {
        get { settings.directionTolerance }
        set { store.update { $0.setDirectionTolerance(newValue) } }
    }

    /// Button and modifiers that start gesture mode (issue #260). Writing persists; the app delegate
    /// hands it to the event tap.
    var gestureTrigger: GestureTrigger {
        get { settings.gestureTrigger }
        set { store.update { $0.setGestureTrigger(newValue) } }
    }

    /// Both gesture triggers (issue #376). Read-only; the rows of the General tab write through the two accessors.
    var gestureTriggers: GestureTriggers { settings.gestureTriggers }

    /// Optional second trigger (issue #377); `nil` turns it off. Writing persists; the app delegate hands it to
    /// the event tap.
    var secondGestureTrigger: GestureTrigger? {
        get { settings.secondGestureTrigger }
        set { store.update { $0.setSecondGestureTrigger(newValue) } }
    }

    /// UI language chosen in the General tab (issue #262). Writing persists; it takes effect at the next start.
    var languagePreference: LanguagePreference {
        get { settings.languagePreference }
        set { store.update { $0.languagePreference = newValue } }
    }

    /// Entries of the search menu in list order (issue #229). Reads the mirror, so SwiftUI tracks it.
    var searchMenuEntries: [SearchMenuEntry] { settings.searchMenuEntries }

    func setSearchMenuEntry(id: String, enabled: Bool) {
        store.update { $0.setSearchMenuEntry(id: id, enabled: enabled) }
    }

    func moveSearchMenuEntries(fromOffsets: IndexSet, toOffset: Int) {
        store.update { $0.moveSearchMenuEntries(fromOffsets: fromOffsets, toOffset: toOffset) }
    }

    func moveSearchMenuEntry(id: String, by offset: Int) {
        store.update { $0.moveSearchMenuEntry(id: id, by: offset) }
    }

    @discardableResult
    func addSearchWebEntry(name: String, urlTemplate: String, id: String) -> SearchEntryChange {
        var result = SearchEntryChange.notFound
        store.update { result = $0.addSearchWebEntry(name: name, urlTemplate: urlTemplate, id: id) }
        return result
    }

    @discardableResult
    func updateSearchWebEntry(id: String, name: String, urlTemplate: String) -> SearchEntryChange {
        var result = SearchEntryChange.notFound
        store.update { result = $0.updateSearchWebEntry(id: id, name: name, urlTemplate: urlTemplate) }
        return result
    }

    @discardableResult
    func removeSearchMenuEntry(id: String) -> Bool {
        var removed = false
        store.update { removed = $0.removeSearchMenuEntry(id: id) }
        return removed
    }

    /// `true` if the setting differs from its default (issue #95). Reads the observed mirror.
    func isModified(_ setting: ResettableSetting) -> Bool {
        setting.isModified(in: settings)
    }

    /// Resets one setting to its default through the store (issue #95).
    func reset(_ setting: ResettableSetting) {
        store.update { setting.reset(in: &$0) }
    }

    /// Whether `action` may fire (issue #53). Reads the mirror, so SwiftUI tracks it.
    func isActionEnabled(_ action: GestureAction) -> Bool {
        settings.isActionEnabled(action)
    }

    /// Switches `action` on or off. Writing persists and reaches the hot path through `onChange`.
    func setAction(_ action: GestureAction, enabled: Bool) {
        store.update { $0.setAction(action, enabled: enabled) }
    }

    /// Binding target per action: `$settings[isActionEnabled: .undo]` with `@Bindable`.
    subscript(isActionEnabled action: GestureAction) -> Bool {
        get { isActionEnabled(action) }
        set { setAction(action, enabled: newValue) }
    }

    /// The apps of the app menu, one per direction. Reads the mirror, so SwiftUI tracks it.
    var launcherApps: MenuSlots<LauncherApp> { settings.launcherApps }

    /// Puts `app` into the slot of `direction`, or clears the slot for `nil`. Writing persists and
    /// reaches the event tap through `onChange`.
    func setLauncherApp(_ app: LauncherApp?, for direction: MenuDirection) {
        store.update { $0.setLauncherApp(app, for: direction) }
    }

    /// Global binding overrides (issue #72). Reads the mirror, so SwiftUI tracks it.
    var globalBindingOverrides: [GestoGesture: BindingOverride] { settings.globalBindingOverrides }

    /// User-defined shortcuts (issue #72/#75). Reads the mirror, so SwiftUI tracks it.
    var userShortcuts: [UserShortcut] { settings.userShortcuts }

    /// Effective global bindings computed from defaults and overrides (issue #72).
    func globalBindings(defaults: ActionMap) -> ActionBindings { settings.globalBindings(defaults: defaults) }

    /// Binds `gesture` to `reference` globally, or removes it for `nil` (issue #72).
    /// Writing persists and reaches the profile switcher through `onChange`.
    func setGlobalBinding(_ reference: ActionReference?, for gesture: GestoGesture, defaults: ActionMap) {
        store.update { $0.setGlobalBinding(reference, for: gesture, defaults: defaults) }
    }

    /// Saves the gesture dialog: checks and changes happen in one write, and a refusal changes nothing.
    func apply(_ request: NewGestureRequest, defaults: ActionMap, makeID: () -> String) -> NewGestureOutcome {
        var outcome = NewGestureOutcome.refused(.incomplete)
        store.update { outcome = request.apply(to: &$0, defaults: defaults, makeID: makeID) }
        return outcome
    }

    /// Drops the override of `gesture` (issue #72). Writing persists and reaches the profile switcher through `onChange`.
    func resetGlobalBinding(for gesture: GestoGesture) {
        store.update { $0.resetGlobalBinding(for: gesture) }
    }

    /// Drops all global overrides (issue #72). Writing persists and reaches the profile switcher through `onChange`.
    func resetAllGlobalBindings() {
        store.update { $0.resetAllGlobalBindings() }
    }

    /// Quit confirmation (issue #77). Reads the mirror, so SwiftUI tracks it.
    var quitConfirmation: QuitConfirmation { settings.quitConfirmation }

    func setQuitConfirmationEnabled(_ enabled: Bool) {
        store.update { $0.setQuitConfirmationEnabled(enabled) }
    }

    @discardableResult
    func setQuitConfirmationGesture(_ gesture: GestoGesture, defaults: ActionMap) -> QuitConfirmationRejection? {
        var rejection: QuitConfirmationRejection?
        store.update { rejection = $0.setQuitConfirmationGesture(gesture, defaults: defaults) }
        return rejection
    }

    /// Moves the binding of `source` to `target` (issue #71) in one write. Writing persists and
    /// reaches the profile switcher through `onChange`; nothing changes if the core refuses the move.
    @discardableResult
    func moveGlobalBinding(from source: GestoGesture, to target: GestoGesture, defaults: ActionMap) -> Bool {
        var success = false
        store.update { success = $0.moveGlobalBinding(from: source, to: target, defaults: defaults) }
        return success
    }

    /// Adds a user shortcut (issue #75). Writing persists and reaches the profile switcher through `onChange`;
    /// `nil` and no change if the core refuses the title or the id.
    @discardableResult
    func addUserShortcut(title: String, keys: KeyCombination, id: String) -> UserShortcut? {
        var added: UserShortcut?
        store.update { added = $0.addUserShortcut(title: title, keys: keys, id: id) }
        return added
    }

    /// Renames a user shortcut (issue #75). Bindings keep the id and show the new name.
    @discardableResult
    func renameUserShortcut(id: String, to title: String) -> Bool {
        var success = false
        store.update { success = $0.renameUserShortcut(id: id, to: title) }
        return success
    }

    /// Replaces the keys of a user shortcut (issue #75). Bindings keep the id and use the new keys.
    @discardableResult
    func setUserShortcutKeys(_ keys: KeyCombination, forID id: String) -> Bool {
        var success = false
        store.update { success = $0.setUserShortcutKeys(keys, forID: id) }
        return success
    }

    /// Number of bindings that use a user shortcut (issue #75). Reads the mirror.
    func userShortcutUsageCount(id: String) -> Int { settings.userShortcutUsageCount(id: id) }

    /// Removes a user shortcut and every binding that uses it (issue #75).
    @discardableResult
    func removeUserShortcut(id: String, bundledBundleIdentifiers: [String]) -> Bool {
        var success = false
        store.update { success = $0.removeUserShortcut(id: id, bundledBundleIdentifiers: bundledBundleIdentifiers) }
        return success
    }

    /// App profiles created in the settings (issue #73). Reads the mirror, so SwiftUI tracks it.
    var appProfiles: [StoredAppProfile] { settings.appProfiles }

    /// Adds an empty profile for `app` (issue #73). Writing persists and reaches the profile switcher
    /// through `onChange`; nothing changes if the core refuses the app.
    @discardableResult
    func addAppProfile(_ app: LauncherApp, reservedBundleIdentifiers: [String]) -> Bool {
        var success = false
        store.update { success = $0.addAppProfile(app, reservedBundleIdentifiers: reservedBundleIdentifiers) }
        return success
    }

    /// Renames the profile of `bundleIdentifier` (issue #73).
    @discardableResult
    func renameAppProfile(bundleIdentifier: String, to name: String) -> Bool {
        var success = false
        store.update { success = $0.renameAppProfile(bundleIdentifier: bundleIdentifier, to: name) }
        return success
    }

    /// Deletes the profile of `bundleIdentifier` (issue #73).
    @discardableResult
    func removeAppProfile(bundleIdentifier: String) -> Bool {
        var success = false
        store.update { success = $0.removeAppProfile(bundleIdentifier: bundleIdentifier) }
        return success
    }

    /// Binds `gesture` in the profile of `bundleIdentifier`, or removes it for `nil` (issue #73).
    @discardableResult
    func setAppProfileBinding(_ reference: ActionReference?, for gesture: GestoGesture, bundleIdentifier: String) -> Bool {
        var success = false
        store.update { success = $0.setAppProfileBinding(reference, for: gesture, bundleIdentifier: bundleIdentifier) }
        return success
    }

    /// Moves the profile binding of `source` to `target` (issue #73) in one write.
    @discardableResult
    func moveAppProfileBinding(from source: GestoGesture, to target: GestoGesture, bundleIdentifier: String) -> Bool {
        var success = false
        store.update { success = $0.moveAppProfileBinding(from: source, to: target, bundleIdentifier: bundleIdentifier) }
        return success
    }

    func isBundledProfileEnabled(_ base: BundledProfileBase) -> Bool { settings.isBundledProfileEnabled(base) }
    func bundledProfileHasChanges(_ base: BundledProfileBase) -> Bool { settings.bundledProfileHasChanges(base) }

    @discardableResult
    func setBundledProfileBinding(_ reference: ActionReference?, for gesture: GestoGesture, base: BundledProfileBase) -> Bool {
        var success = false
        store.update { success = $0.setBundledProfileBinding(reference, for: gesture, base: base) }
        return success
    }

    func resetBundledProfileBinding(for gesture: GestoGesture, base: BundledProfileBase) {
        store.update { $0.resetBundledProfileBinding(for: gesture, base: base) }
    }

    /// Marks or unmarks the own profile of `bundleIdentifier` as a browser (1.7.0). `false` for an unknown or deleted profile.
    @discardableResult
    func setAppProfileIsBrowser(_ isBrowser: Bool, bundleIdentifier: String) -> Bool {
        var success = false
        store.update { success = $0.setAppProfileIsBrowser(isBrowser, bundleIdentifier: bundleIdentifier) }
        return success
    }

    @discardableResult
    func moveBundledProfileBinding(from source: GestoGesture, to target: GestoGesture, base: BundledProfileBase) -> Bool {
        var success = false
        store.update { success = $0.moveBundledProfileBinding(from: source, to: target, base: base) }
        return success
    }

    func setBundledProfileEnabled(_ enabled: Bool, base: BundledProfileBase) {
        store.update { $0.setBundledProfileEnabled(enabled, base: base) }
    }

    @discardableResult
    func activateBundledTemplate(for gesture: GestoGesture, base: BundledProfileBase) -> Bool {
        var success = false
        store.update { success = $0.activateBundledTemplate(for: gesture, base: base) }
        return success
    }

    func resetBundledProfile(_ base: BundledProfileBase) {
        store.update { $0.resetBundledProfile(base) }
    }

    /// Blocks `host` (normalized). Returns the stored host, `nil` if it does not normalize.
    @discardableResult
    func disableSite(_ host: String) -> String? {
        var stored: String?
        store.update { stored = $0.disableSite(host) }
        return stored
    }

    /// Unblocks the entry equal to the normalized `host`.
    func enableSite(_ host: String) {
        store.update { $0.enableSite(host) }
    }

    /// Blocked website entries (domains and links) with their pause state, sorted. Reads the mirror,
    /// so SwiftUI tracks it.
    var blockedSites: [BlockedSiteEntry] { settings.blockedSites }

    /// Adds a domain or link; see `GestoSettings.addSite(_:)`.
    @discardableResult
    func addSite(_ site: BlockedSite) -> SiteAddOutcome {
        var outcome = SiteAddOutcome.alreadyCovered(site)
        store.update { outcome = $0.addSite(site) }
        return outcome
    }

    /// Pauses or resumes the listed `site`. No change for an unknown site.
    func setSitePaused(_ site: BlockedSite, paused: Bool) {
        store.update { $0.setSitePaused(site, paused) }
    }

    /// Removes the listed `site`, paused or not. No change for an unknown site.
    func removeSite(_ site: BlockedSite) {
        store.update { $0.removeSite(site) }
    }

    /// Blocks the host read from the browser; see `GestoSettings.disableCurrentSite(host:)`.
    @discardableResult
    func disableCurrentSite(host: String?) -> SiteDisableOutcome {
        var outcome = SiteDisableOutcome.unreadable
        store.update { outcome = $0.disableCurrentSite(host: host) }
        return outcome
    }

    /// Blocked app entries with their pause state, in insertion order. Reads the mirror, so SwiftUI
    /// tracks it.
    var blockedApps: [BlockedAppEntry] { settings.blockedApps }

    /// Pauses or resumes the listed app (case-insensitive). No change for an unknown app.
    func setAppPaused(bundleIdentifier: String, paused: Bool) {
        store.update { $0.setAppPaused(bundleIdentifier: bundleIdentifier, paused) }
    }

    /// Blocks `app` unless it is reserved or already blocked; a paused app is blocked again.
    @discardableResult
    func disableApp(_ app: LauncherApp, reservedBundleIdentifiers: [String]) -> AppDisableOutcome {
        var outcome = AppDisableOutcome.reserved
        store.update { outcome = $0.disableApp(app, reservedBundleIdentifiers: reservedBundleIdentifiers) }
        return outcome
    }

    /// Unblocks the app with `bundleIdentifier` (case-insensitive).
    @discardableResult
    func enableApp(bundleIdentifier: String) -> Bool {
        var success = false
        store.update { success = $0.enableApp(bundleIdentifier: bundleIdentifier) }
        return success
    }

    private func storeDidChange(_ settings: GestoSettings) {
        self.settings = settings
        onChange?(settings)
    }
}
