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
    /// The trigger section: preset picker and recorder for a custom trigger (issue #281).
    let gestureTrigger: GestureTriggerSettingsModel
    /// The language section: the choice and the restart it needs (issue #262).
    let language: LanguageSettingsModel
    /// Opens the onboarding tutorial at step 1 (issue #103). Changes no setting.
    let startTutorial: @MainActor () -> Void

    static let languageSectionSymbol = "globe"
    static let gesturesSectionTitle = "Gesten"
    static let recordTitle = "Aufnehmen"
    static let cancelRecordingTitle = "Abbrechen"
    static let gesturesSectionSymbol = "hand.draw"
    static let gesturesToggleTitle = "Gesten erkennen"
    static let gesturesHint = "Ausgeschaltet erkennt Gesto keine Gesten, und die Maustasten verhalten sich wie ohne Gesto."
    static let gestureTriggerTitle = "Auslöser"
    static let loginSectionTitle = "Anmeldung"
    static let loginSectionSymbol = "power"
    static let launchAtLoginTitle = "Bei Anmeldung starten"
    static let approvalHint = "Der Anmeldestart muss in den Systemeinstellungen unter Allgemein → Anmeldeobjekte erlaubt werden."
    static let tutorialSectionTitle = "Einführung"
    static let tutorialSectionSymbol = "graduationcap"
    static let restartTutorialTitle = "Tutorial erneut starten"
    static let restartTutorialHint = "Zeigt die Einführung mit Grundgesten, App-Menü und Einstellungen noch einmal. Das Starten ändert nichts. Änderungen im Schritt App-Menü gelten wirklich."
    static let restartTutorialButton = "Starten"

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
                SettingsRow(
                    Self.gestureTriggerTitle,
                    subtitle: settings.gestureTrigger.detail,
                    reset: settings.isModified(.gestureTrigger) ? resetGestureTrigger : nil
                ) {
                    Picker(Self.gestureTriggerTitle, selection: triggerChoice) {
                        ForEach(GestureTrigger.presets, id: \.self) { trigger in
                            Text(trigger.displayName).tag(GestureTriggerSettingsModel.Choice.preset(trigger))
                        }
                        Text(GestureTrigger.customChoiceTitle).tag(GestureTriggerSettingsModel.Choice.custom)
                    }
                    .labelsHidden()
                }
                if gestureTrigger.choice == .custom {
                    SettingsRow(gestureTrigger.trigger.displayName) {
                        Button(gestureTrigger.isRecording ? Self.cancelRecordingTitle : Self.recordTitle) {
                            if gestureTrigger.isRecording {
                                gestureTrigger.cancelRecording()
                            } else {
                                gestureTrigger.startRecording()
                            }
                        }
                    }
                    .onDisappear { gestureTrigger.cancelRecording() }
                    if let hint = gestureTrigger.hint {
                        Text(hint)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(gestureTrigger.warnings, id: \.self) { warning in
                        Text(warning)
                            .font(.callout)
                            .foregroundStyle(.orange)
                    }
                }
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
                    Button("Anmeldeobjekte öffnen …") { launchAtLogin.openSystemSettings() }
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
        { settings.reset(.gestureTrigger) }
    }

    /// The language picker's selection, read from and written to the language model (issue #262).
    private var languageChoice: Binding<LanguagePreference> {
        Binding(get: { language.preference }, set: { language.select($0) })
    }

    /// The picker's selection, read from and written to the trigger model (issue #281).
    private var triggerChoice: Binding<GestureTriggerSettingsModel.Choice> {
        Binding(get: { gestureTrigger.choice }, set: { gestureTrigger.choice = $0 })
    }
}
