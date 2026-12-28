import GestoCore
import SwiftUI

/// "Allgemein" tab: pause gestures (issue #95 layout), launch at login (issue #50), the opt-in update
/// check (issue #133) and restarting the tutorial (issue #103). Help bar and Liquid Glass moved to
/// `AppearanceSettingsPane` (issue #95).
struct GeneralSettingsPane: View {
    @Bindable var settings: SettingsModel
    @Bindable var launchAtLogin: LaunchAtLoginModel
    /// State and actions of the opt-in update check (issue #133).
    @Bindable var updateCheck: UpdateCheckModel
    /// Delete action and status of the statistics section (issues #214, #215).
    @Bindable var statistics: StatisticsSettingsModel
    /// The two trigger rows (issues #281, #377).
    let gestureTrigger: GestureTriggerRows
    /// The language section: the choice and the restart it needs (issue #262).
    let language: LanguageSettingsModel
    /// Opens the onboarding tutorial at step 1 (issue #103). Changes no setting.
    let startTutorial: @MainActor () -> Void

    @Environment(\.isSettingsPaneActive) private var isPaneActive

    static let languageSectionSymbol = "globe"
    static var gesturesSectionTitle: String { Localization.text(de: "Gesten", en: "Gestures") }
    static var recordTitle: String { Localization.text(de: "Aufnehmen", en: "Record") }
    static var cancelRecordingTitle: String { Localization.text(de: "Abbrechen", en: "Cancel") }
    static let gesturesSectionSymbol = "hand.draw"
    static var gesturesToggleTitle: String { Localization.text(de: "Gesten erkennen", en: "Recognize gestures") }
    static var gesturesHint: String {
        Localization.text(
            de: "Ausgeschaltet erkennt Gesto keine Gesten, und die Maustasten verhalten sich wie ohne Gesto.",
            en: "When off, Gesto recognizes no gestures and the mouse buttons behave as they do without Gesto."
        )
    }
    static var gestureTriggerTitle: String { Localization.text(de: "Auslöser", en: "Trigger") }
    static var secondTriggerTitle: String { Localization.text(de: "Zweiter Auslöser", en: "Second trigger") }
    static var secondTriggerSubtitle: String {
        Localization.text(de: "Zusätzlich aktiv, zum Beispiel fürs Trackpad", en: "Also active, for example for the trackpad")
    }
    static var loginSectionTitle: String { Localization.text(de: "Anmeldung", en: "Login") }
    static let loginSectionSymbol = "power"
    static var launchAtLoginTitle: String { Localization.text(de: "Bei Anmeldung starten", en: "Launch at login") }
    static var approvalHint: String {
        Localization.text(
            de: "Der Anmeldestart muss in den Systemeinstellungen unter Allgemein → Anmeldeobjekte erlaubt werden.",
            en: "Launching at login must be allowed in System Settings under General → Login Items."
        )
    }
    static var openLoginItemsTitle: String { Localization.text(de: "Anmeldeobjekte öffnen …", en: "Open Login Items …") }
    static var tutorialSectionTitle: String { Localization.text(de: "Einführung", en: "Introduction") }
    static let tutorialSectionSymbol = "graduationcap"
    static var restartTutorialTitle: String { Localization.text(de: "Tutorial erneut starten", en: "Restart Tutorial") }
    static var restartTutorialHint: String {
        Localization.text(
            de: "Zeigt die Einführung mit Grundgesten, App-Menü und Einstellungen noch einmal. Das Starten ändert nichts. Änderungen im Schritt App-Menü gelten wirklich.",
            en: "Shows the introduction to basic gestures, the app menu and Settings again. Starting it changes nothing. Changes you make in the app menu step do apply."
        )
    }
    static var restartTutorialButton: String { Localization.text(de: "Starten", en: "Start") }

    var body: some View {
        Form {
            Section {
                SettingsRow(
                    LanguageSettingsTexts.sectionTitle,
                    subtitle: language.needsRestart ? LanguageSettingsTexts.restartHint : nil
                ) {
                    Picker(LanguageSettingsTexts.sectionTitle, selection: languageChoice) {
                        ForEach(LanguageSettingsModel.options, id: \.self) { option in
                            Text(verbatim: LanguageSettingsTexts.optionTitle(option)).tag(option)
                        }
                    }
                    .labelsHidden()
                }
                if language.needsRestart {
                    Button(LanguageSettingsTexts.restartButton) { language.restartNow() }
                }
                if language.restartFailed {
                    Text(LanguageSettingsTexts.restartFailed)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            } header: {
                SettingsSectionHeader(title: LanguageSettingsTexts.sectionTitle, systemImage: Self.languageSectionSymbol)
            }

            Section {
                SettingsRow(
                    Self.gesturesToggleTitle,
                    subtitle: Self.gesturesHint,
                    reset: settings.isModified(.gesturesEnabled) ? resetGestures : nil
                ) {
                    Toggle(Self.gesturesToggleTitle, isOn: $settings.gesturesEnabled)
                        .toggleStyle(.switch)
                }
                triggerRows(
                    Self.gestureTriggerTitle,
                    subtitle: settings.gestureTrigger.detail,
                    model: gestureTrigger.first,
                    reset: settings.isModified(.gestureTrigger) ? resetGestureTrigger : nil
                )
                triggerRows(
                    Self.secondTriggerTitle,
                    subtitle: Self.secondTriggerSubtitle,
                    model: gestureTrigger.second,
                    reset: settings.isModified(.secondGestureTrigger) ? resetSecondTrigger : nil
                )
            } header: {
                SettingsSectionHeader(title: Self.gesturesSectionTitle, systemImage: Self.gesturesSectionSymbol)
            }

            Section {
                SettingsRow(Self.launchAtLoginTitle) {
                    Toggle(Self.launchAtLoginTitle, isOn: $launchAtLogin.isEnabled)
                        .toggleStyle(.switch)
                }
                if launchAtLogin.needsApproval {
                    Text(Self.approvalHint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button(Self.openLoginItemsTitle) { launchAtLogin.openSystemSettings() }
                }
                if let message = launchAtLogin.errorMessage {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            } header: {
                SettingsSectionHeader(title: Self.loginSectionTitle, systemImage: Self.loginSectionSymbol)
            }

            Section {
                SettingsRow(
                    UpdateCheckModel.toggleTitle,
                    subtitle: UpdateCheckModel.toggleHint,
                    reset: settings.isModified(.updateCheck) ? resetUpdateCheck : nil
                ) {
                    Toggle(UpdateCheckModel.toggleTitle, isOn: $settings.checksForUpdates)
                        .toggleStyle(.switch)
                }
                SettingsRow(
                    UpdateCheckModel.checkNowTitle,
                    subtitle: UpdateCheckModel.statusText(for: updateCheck.state)
                ) {
                    Button(UpdateCheckModel.checkNowTitle) {
                        Task { await updateCheck.checkNow() }
                    }
                    .disabled(UpdateCheckModel.checkNowDisabled(
                        settingEnabled: settings.checksForUpdates,
                        state: updateCheck.state,
                        installBusy: updateCheck.install.isBusy
                    ))
                }
                if let release = updateCheck.availableUpdate {
                    installRows(for: release)
                }
            } header: {
                SettingsSectionHeader(title: UpdateCheckModel.sectionTitle, systemImage: UpdateCheckModel.sectionSymbol)
            }

            StatisticsSettingsSection(settings: settings, statistics: statistics)

            Section {
                SettingsRow(Self.restartTutorialTitle, subtitle: Self.restartTutorialHint) {
                    Button(Self.restartTutorialButton) { startTutorial() }
                        .accessibilityLabel(Self.restartTutorialTitle)
                }
            } header: {
                SettingsSectionHeader(title: Self.tutorialSectionTitle, systemImage: Self.tutorialSectionSymbol)
            }
        }
        .formStyle(.grouped)
        // The pane stays mounted behind other tabs, so leaving the tab ends a recording and removes old hints.
        .onChange(of: isPaneActive) { _, active in
            if !active { endTriggerInteraction() }
        }
        .onDisappear { endTriggerInteraction() }
    }

    /// One trigger: its menu, the recorder of a custom trigger, and hints and warnings (issues #281, #377).
    @ViewBuilder
    private func triggerRows(
        _ title: String,
        subtitle: String,
        model: GestureTriggerSettingsModel,
        reset: (@MainActor () -> Void)?
    ) -> some View {
        SettingsRow(title, subtitle: subtitle, reset: reset) {
            triggerPicker(title, model: model)
        }
        if model.choice == .custom {
            SettingsRow(model.trigger?.displayName ?? GestureTrigger.customChoiceTitle) {
                Button(model.isRecording ? Self.cancelRecordingTitle : Self.recordTitle) {
                    if model.isRecording {
                        model.cancelRecording()
                    } else {
                        model.startRecording()
                    }
                }
            }
            .onDisappear { model.cancelRecording() }
        }
        // Outside the custom block: a refused recording falls back to the preset or "off" and must still explain itself.
        if let hint = model.hint {
            Text(hint)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        if model.choice == .custom {
            ForEach(model.warnings, id: \.self) { warning in
                Text(warning)
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
        }
        if let warning = model.overlapWarning {
            Text(warning)
                .font(.callout)
                .foregroundStyle(.orange)
        }
    }

    /// The trigger menu. The entry the other trigger uses cannot be selected.
    private func triggerPicker(_ title: String, model: GestureTriggerSettingsModel) -> some View {
        Picker(title, selection: Binding(get: { model.choice }, set: { model.choice = $0 })) {
            ForEach(model.options, id: \.self) { option in
                Text(GestureTriggerSettingsModel.title(for: option))
                    .tag(option)
                    .selectionDisabled(model.isUnavailable(option))
            }
        }
        .labelsHidden()
    }

    /// Ends a recording and removes old hints of both rows.
    private func endTriggerInteraction() {
        gestureTrigger.first.endInteraction()
        gestureTrigger.second.endInteraction()
    }

    /// The install part of the Updates section (issue #196): the buttons, or the progress of a running install.
    /// What is shown is decided by `UpdateInstallModel.presentation(for:)`.
    @ViewBuilder
    private func installRows(for release: ReleaseInfo) -> some View {
        let install = updateCheck.install
        switch install.presentation(for: release) {
        case .progress(let text, let fraction, let canCancel):
            SettingsRow(UpdateInstallModel.progressRowTitle, subtitle: text) {
                HStack {
                    if let fraction {
                        ProgressView(value: fraction).frame(width: 120)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Button(UpdateInstallModel.cancelTitle) { install.cancel() }
                        .disabled(!canCancel)
                }
            }
        case .offer(let canInstall, let failure):
            HStack {
                if canInstall {
                    Button(UpdateInstallModel.installTitle) { Task { await install.install(release) } }
                }
                Button(UpdateCheckModel.openPageTitle) { updateCheck.openReleasePage() }
            }
            if let failure {
                Text(failure)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }

    /// Resets "Nach Updates suchen" to its default, off (issue #133).
    private var resetUpdateCheck: @MainActor () -> Void {
        { settings.reset(.updateCheck) }
    }

    /// Resets "Gesten erkennen" to its default (issue #95).
    private var resetGestures: @MainActor () -> Void {
        { settings.reset(.gesturesEnabled) }
    }

    /// Resets "Auslöser" to the right-button drag (issue #260).
    private var resetGestureTrigger: @MainActor () -> Void {
        {
            endTriggerInteraction()
            settings.reset(.gestureTrigger)
        }
    }

    /// Turns the second trigger off, its default (issue #377).
    private var resetSecondTrigger: @MainActor () -> Void {
        {
            endTriggerInteraction()
            settings.reset(.secondGestureTrigger)
        }
    }

    /// The language picker's selection, read from and written to the language model (issue #262).
    private var languageChoice: Binding<LanguagePreference> {
        Binding(get: { language.preference }, set: { language.select($0) })
    }
}
