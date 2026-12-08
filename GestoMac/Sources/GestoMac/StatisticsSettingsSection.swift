import SwiftUI

/// The statistics section of the general pane (issues #214, #215). Pure SwiftUI: the logic is in
/// `SettingsModel` and `StatisticsSettingsModel`, which are tested.
struct StatisticsSettingsSection: View {
    @Bindable var settings: SettingsModel
    @Bindable var statistics: StatisticsSettingsModel
    @State private var showingDeleteConfirmation = false

    var body: some View {
        Section {
            SettingsRow(
                StatisticsSettingsModel.toggleTitle,
                subtitle: StatisticsSettingsModel.toggleHint,
                reset: settings.isModified(.statistics) ? resetStatistics : nil
            ) {
                Toggle(StatisticsSettingsModel.toggleTitle, isOn: $settings.collectsStatistics)
                    .toggleStyle(.switch)
            }
            SettingsRow(
                StatisticsSettingsModel.deleteTitle,
                subtitle: StatisticsSettingsModel.statusText(for: statistics.deleteState)
            ) {
                Button(StatisticsSettingsModel.deleteTitle) {
                    showingDeleteConfirmation = true
                }
                .disabled(statistics.deleteState == .deleting)
            }
        } header: {
            SettingsSectionHeader(
                title: StatisticsSettingsModel.sectionTitle,
                systemImage: StatisticsSettingsModel.sectionSymbol
            )
        }
        .confirmationDialog(
            StatisticsSettingsModel.deleteConfirmTitle,
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button(StatisticsSettingsModel.deleteConfirmButton, role: .destructive) {
                Task { await statistics.confirmDelete() }
            }
        } message: {
            Text(StatisticsSettingsModel.deleteConfirmMessage)
        }
    }

    private var resetStatistics: @MainActor () -> Void {
        { settings.reset(.statistics) }
    }
}
