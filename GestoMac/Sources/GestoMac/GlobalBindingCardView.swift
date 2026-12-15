import GestoCore
import SwiftUI

/// One gesture card of the grid (issue #95). Layout only; data and actions come from `GlobalBindingsSettingsModel`.
/// Every card has the same fixed size. Shortcut, origin and errors are not drawn inside the card: the
/// shortcut and origin show as tooltip and in the VoiceOver label, errors show under the grid.
struct GlobalBindingCardView: View {
    let card: GlobalBindingsSettingsModel.Card
    let model: GlobalBindingsSettingsModel
    /// Computed once by the grid, not per card (issue #95 review).
    let choiceGroups: [GlobalBindingsSettingsModel.ChoiceGroup]
    @Bindable var settings: SettingsModel
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    @State private var isPresentingNewShortcut = false
    @State private var isConfirmingCorner = false

    static let minimumWidth: CGFloat = 150
    static let height: CGFloat = 72

    private var row: GlobalBindingsSettingsModel.Row { card.row }
    private var isRecordingThisCard: Bool { model.recordingTarget == .row(row.gesture) }

    /// Shortcut and origin, shown as tooltip.
    private var detailText: String? {
        let parts = [row.shortcutText.map { Localization.text(de: "Kürzel \($0)", en: "Shortcut \($0)") }, row.caption].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 6) {
                Text(card.gestureSymbols)
                    .font(.callout.weight(.semibold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    .accessibilityHidden(true)
                Spacer(minLength: 4)
                cornerButton
            }
            Text(card.gestureName)
                .font(.callout.weight(.medium))
                .foregroundStyle(row.state == .removed ? .secondary : .primary)
                .lineLimit(1)
                .truncationMode(.tail)
            if row.state == .removed {
                Text(GlobalBindingsSettingsModel.removedCardLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                activeContent
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))
        .help(detailText ?? card.accessibilityLabel)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(card.accessibilityLabel)
        .confirmationDialog(
            cornerConfirmTitle,
            isPresented: Binding(
                get: { isPaneActive && isConfirmingCorner },
                set: { isConfirmingCorner = $0 }
            ),
            titleVisibility: .visible
        ) {
            Button(cornerConfirmButton, role: .destructive) {
                model.performCornerAction(card.cornerAction, for: row.gesture)
            }
        } message: {
            Text(cornerConfirmMessage)
        }
        .onChange(of: isPaneActive) { _, active in
            if !active {
                isPresentingNewShortcut = false
                isConfirmingCorner = false
            }
        }
    }

    private var cornerConfirmTitle: String {
        card.cornerAction == .remove
            ? GlobalBindingsSettingsModel.cardRemoveConfirmTitle
            : GlobalBindingsSettingsModel.cardResetConfirmTitle
    }

    private var cornerConfirmButton: String {
        card.cornerAction == .remove
            ? GlobalBindingsSettingsModel.removeButton
            : GlobalBindingsSettingsModel.cardResetConfirmButton
    }

    private var cornerConfirmMessage: String {
        if card.cornerAction == .resetToDefault {
            return GlobalBindingsSettingsModel.cardResetConfirmMessage
        }
        return row.state == .added
            ? GlobalBindingsSettingsModel.cardAddedRemoveConfirmMessage
            : GlobalBindingsSettingsModel.cardStandardRemoveConfirmMessage
    }

    /// ↺ for a changed or removed default gesture, ✕ otherwise.
    private var cornerButton: some View {
        let isReset = card.cornerAction == .resetToDefault
        return Button {
            if GlobalBindingsSettingsModel.cornerActionNeedsConfirmation(card.cornerAction, for: row) {
                isConfirmingCorner = true
            } else {
                model.performCornerAction(card.cornerAction, for: row.gesture)
            }
        } label: {
            Image(systemName: isReset ? SettingsResetButton.systemImage : "xmark")
                .font(.caption)
        }
        .buttonStyle(.borderless)
        .help(isReset ? SettingsResetButton.helpText : GlobalBindingsSettingsModel.removeCardHelpText)
        .accessibilityLabel(
            isReset
                ? GlobalBindingsSettingsModel.resetCardAccessibilityLabel(gestureName: card.gestureName)
                : GlobalBindingsSettingsModel.removeCardAccessibilityLabel(gestureName: card.gestureName)
        )
        .disabled(model.isRecording)
    }

    @ViewBuilder
    private var activeContent: some View {
        if isRecordingThisCard {
            Button(GlobalBindingsSettingsModel.cancelButton) {
                model.toggleRecording(for: .row(row.gesture))
            }
            .controlSize(.small)
            .keyboardShortcut(.cancelAction)
        } else if let menuSelection = card.menuSelection {
            actionMenu(selection: menuSelection)
        }
    }

    private func actionMenu(selection: GlobalBindingsSettingsModel.ActionMenuItem) -> some View {
        var footer = [
            ActionPickerFooterAction(title: GlobalBindingsSettingsModel.activateAppMenuTitle) {
                model.pickAppToActivate(for: row.gesture)
            },
            ActionPickerFooterAction(title: GlobalBindingsSettingsModel.newUserShortcutTitle) {
                isPresentingNewShortcut = true
            },
        ]
        if row.isRecordable {
            footer.append(ActionPickerFooterAction(title: GlobalBindingsSettingsModel.reRecordMenuTitle) {
                model.toggleRecording(for: .row(row.gesture))
            })
        }
        return ActionPickerButton(
            title: card.menuTitle,
            sections: {
                ActionPickerLayout.sections(
                    groups: choiceGroups,
                    selection: selection,
                    current: ActionPickerLayout.current(for: row),
                    includesDisabled: row.switchableAction != nil
                )
            },
            footerActions: footer,
            onSelect: { model.selectMenuItem($0, for: row.gesture) }
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(model.isRecording)
        .sheet(isPresented: $isPresentingNewShortcut) {
            NewUserShortcutSheet(gesture: row.gesture, listModel: model, settings: settings)
        }
    }
}

/// Dashed "+ Neue Geste" card at the end of the grid, same size as the gesture cards (issue #95).
struct NewBindingCardView: View {
    @Bindable var model: GlobalBindingsSettingsModel
    let choiceGroups: [GlobalBindingsSettingsModel.ChoiceGroup]

    private var isRecordingNewBinding: Bool { model.recordingTarget == .newBinding }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(GlobalBindingsSettingsModel.newCardTitle, systemImage: GlobalBindingsSettingsModel.newCardSymbol)
                .font(.callout.weight(.medium))
                .lineLimit(1)
            HStack(spacing: 6) {
                ActionPickerButton(
                    title: model.newBindingTitle,
                    accessibilityLabel: GlobalBindingsSettingsModel.addLabel,
                    sections: {
                        var current: ActionPickerCurrent?
                        if case .activateApp = model.newBindingAction {
                            current = ActionPickerCurrent(reference: model.newBindingAction, title: model.newBindingTitle)
                        }
                        return ActionPickerLayout.sections(
                            groups: choiceGroups,
                            selection: .action(model.newBindingAction),
                            current: current
                        )
                    },
                    footerActions: [
                        ActionPickerFooterAction(title: GlobalBindingsSettingsModel.activateAppMenuTitle) {
                            model.pickAppForNewBinding()
                        },
                    ],
                    onSelect: { item in
                        if case .action(let reference) = item { model.newBindingAction = reference }
                    }
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .disabled(model.isRecording)

                if isRecordingNewBinding {
                    Button(GlobalBindingsSettingsModel.cancelButton) {
                        model.toggleRecording()
                    }
                    .controlSize(.small)
                    .keyboardShortcut(.cancelAction)
                } else {
                    Button(GlobalBindingsSettingsModel.recordButton) {
                        model.toggleRecording()
                    }
                    .controlSize(.small)
                    .disabled(model.isRecording)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: GlobalBindingCardView.height, maxHeight: GlobalBindingCardView.height, alignment: .topLeading)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
    }
}
