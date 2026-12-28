import GestoCore
import SwiftUI

/// Gesture grid of the "Gesten" tab (issue #95) and the quit confirmation below it (issue #77).
struct GlobalBindingsSection: View {
    let model: GlobalBindingsSettingsModel
    @Bindable var settings: SettingsModel
    /// Search of the gesture list (issue #177). Empty shows every card and the "new gesture" card.
    var query = GestureSearchQuery("")
    /// The "new gesture" card was pressed.
    let onNewGesture: @MainActor () -> Void
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    @State private var showingResetAllConfirmation = false

    var body: some View {
        let cards = model.cards(matching: query)
        // Built once per render and shared by every card (issue #95 review).
        let choiceGroups = model.choiceGroups
        Group {
            Section {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: GlobalBindingCardView.minimumWidth), spacing: 12, alignment: .top)],
                    alignment: .leading,
                    spacing: 12
                ) {
                    ForEach(cards) { card in
                        GlobalBindingCardView(card: card, model: model, choiceGroups: choiceGroups, settings: settings)
                    }
                    // While searching, the card for a new gesture would only be in the way.
                    if query.isEmpty {
                        NewBindingCardView(isDisabled: model.isRecording, action: onNewGesture)
                    }
                }
                if !query.isEmpty, cards.isEmpty {
                    Text(GesturesSettingsPane.noResultsText)
                        .foregroundStyle(.secondary)
                }
            } header: {
                SettingsSectionHeader(
                    title: GlobalBindingsSettingsModel.title,
                    systemImage: GlobalBindingsSettingsModel.gridSectionSymbol
                )
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(GlobalBindingsSettingsModel.footer)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    if model.isRecording, model.hint == nil {
                        Text(GlobalBindingsSettingsModel.recordingHint(for: settings.gestureTrigger, second: settings.secondGestureTrigger))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    if let hint = model.hint {
                        Text(hint.text)
                            .font(.callout)
                            .foregroundStyle(hint.isError ? .red : .secondary)
                    }
                    Button(GlobalBindingsSettingsModel.resetAllButton) {
                        showingResetAllConfirmation = true
                    }
                    .disabled(!model.hasChanges || model.isRecording)
                    .confirmationDialog(
                        GlobalBindingsSettingsModel.resetAllConfirmTitle,
                        isPresented: Binding(
                            get: { isPaneActive && showingResetAllConfirmation },
                            set: { showingResetAllConfirmation = $0 }
                        )
                    ) {
                        Button(GlobalBindingsSettingsModel.resetAllConfirmButton, role: .destructive) {
                            model.resetAll()
                        }
                    } message: {
                        Text(GlobalBindingsSettingsModel.resetAllConfirmMessage)
                    }
                }
            }

            Section {
                QuitConfirmationRowView(model: model)
            } header: {
                SettingsSectionHeader(
                    title: GlobalBindingsSettingsModel.quitConfirmationTitle,
                    systemImage: GlobalBindingsSettingsModel.quitConfirmationSectionSymbol
                )
            }
        }
        .bindingDuplicateConfirmation(model: model, userShortcuts: settings.userShortcuts, isActive: isPaneActive)
        .onChange(of: isPaneActive) { _, active in
            if !active {
                showingResetAllConfirmation = false
            }
        }
    }
}

/// "Bestätigungsgeste" (issue #77): switch, gesture badge and "Neu aufnehmen". Layout only; the
/// state lives in `GlobalBindingsSettingsModel`.
private struct QuitConfirmationRowView: View {
    let model: GlobalBindingsSettingsModel

    var body: some View {
        let row = model.quitConfirmationRow
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Toggle(isOn: Binding(
                    get: { model.quitConfirmationRow.isEnabled },
                    set: { model.setQuitConfirmationEnabled($0) }
                )) {
                    Text(GlobalBindingsSettingsModel.quitConfirmationTitle)
                }
                .disabled(model.isRecording)
                Text(row.gestureText)
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 36)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    .accessibilityLabel(row.accessibilityLabel)
                Spacer()
                if model.isRecordingQuitConfirmation {
                    Button(GlobalBindingsSettingsModel.cancelButton) {
                        model.toggleQuitConfirmationRecording()
                    }
                    .keyboardShortcut(.cancelAction)
                } else {
                    Button(GlobalBindingsSettingsModel.quitConfirmationRecordButton) {
                        model.toggleQuitConfirmationRecording()
                    }
                    .disabled(!row.isEnabled || model.isRecording)
                }
            }
            if model.isRecordingQuitConfirmation {
                Text(model.recordingPrompt)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if let hint = model.quitConfirmationHint {
                Text(hint.text)
                    .font(.callout)
                    .foregroundStyle(hint.isError ? .red : .secondary)
            } else {
                Text(GlobalBindingsSettingsModel.quitConfirmationCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
