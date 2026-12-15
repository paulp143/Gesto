import GestoCore
import SwiftUI

/// One block of the action picker (issue #95): an action the gesture can trigger.
struct ActionPickerTile: Identifiable, Equatable {
    let item: GlobalBindingsSettingsModel.ActionMenuItem
    let title: String
    let isSelected: Bool
    var id: GlobalBindingsSettingsModel.ActionMenuItem { item }
}

/// A titled group of blocks, in the order of the model's choice groups.
struct ActionPickerSection: Identifiable, Equatable {
    let id: String
    let title: String
    let tiles: [ActionPickerTile]
}

/// The current choice when it is not one of the regular choices: a user shortcut that no longer
/// exists, or an app to activate.
struct ActionPickerCurrent {
    let reference: ActionReference
    let title: String
}

/// Secondary action below the blocks, e.g. "App aktivieren…".
struct ActionPickerFooterAction: Identifiable {
    let title: String
    let perform: @MainActor () -> Void
    var id: String { title }
}

/// Builds the sections of the action picker. Pure, so order and selection are testable.
@MainActor
enum ActionPickerLayout {
    static var currentSectionTitle: String { Localization.text(de: "Aktuell", en: "Current") }
    static let statusSectionTitle = "Status"

    /// One section per choice group, in the same order and with the same order of choices inside.
    /// `current` is added as its own section when it is selected. `includesDisabled` adds the
    /// "Deaktiviert" block as last section.
    static func sections(
        groups: [GlobalBindingsSettingsModel.ChoiceGroup],
        selection: GlobalBindingsSettingsModel.ActionMenuItem?,
        current: ActionPickerCurrent? = nil,
        includesDisabled: Bool = false
    ) -> [ActionPickerSection] {
        var sections = groups.map { group in
            ActionPickerSection(
                id: group.id,
                title: group.title,
                tiles: group.choices.map { choice in
                    ActionPickerTile(
                        item: .action(choice.reference),
                        title: choice.title,
                        isSelected: selection == .action(choice.reference)
                    )
                }
            )
        }
        if let current {
            sections.append(ActionPickerSection(
                id: "current",
                title: currentSectionTitle,
                tiles: [ActionPickerTile(
                    item: .action(current.reference),
                    title: current.title,
                    isSelected: selection == .action(current.reference)
                )]
            ))
        }
        if includesDisabled {
            sections.append(ActionPickerSection(
                id: "status",
                title: statusSectionTitle,
                tiles: [ActionPickerTile(
                    item: .disabled,
                    title: GlobalBindingsSettingsModel.disabledMenuTitle,
                    isSelected: selection == .disabled
                )]
            ))
        }
        return sections
    }

    /// The row's action when it is not part of the regular choices.
    static func current(for row: GlobalBindingsSettingsModel.Row) -> ActionPickerCurrent? {
        guard let reference = row.reference else { return nil }
        if row.state == .missingShortcut {
            return ActionPickerCurrent(reference: reference, title: ActionPresentation.missingShortcutTitle)
        }
        if case .activateApp = reference {
            return ActionPickerCurrent(reference: reference, title: row.actionTitle)
        }
        return nil
    }
}

/// Button that opens the action picker as a popover of small blocks instead of one long menu list.
/// The sections are built only when the popover opens.
struct ActionPickerButton: View {
    let title: String
    var accessibilityLabel: String?
    let sections: @MainActor () -> [ActionPickerSection]
    let footerActions: [ActionPickerFooterAction]
    let onSelect: @MainActor (GlobalBindingsSettingsModel.ActionMenuItem) -> Void

    @State private var isOpen = false
    @Environment(\.isSettingsPaneActive) private var isPaneActive

    var body: some View {
        Button {
            isOpen = true
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 2)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityLabel(accessibilityLabel ?? title)
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            ActionPickerContent(
                sections: sections(),
                footerActions: footerActions,
                onSelect: { item in
                    isOpen = false
                    onSelect(item)
                },
                onFooter: { action in
                    isOpen = false
                    action.perform()
                }
            )
        }
        .onChange(of: isPaneActive) { _, active in
            if !active { isOpen = false }
        }
    }
}

/// The popover content: titled groups of blocks, then the secondary actions.
struct ActionPickerContent: View {
    let sections: [ActionPickerSection]
    let footerActions: [ActionPickerFooterAction]
    let onSelect: @MainActor (GlobalBindingsSettingsModel.ActionMenuItem) -> Void
    let onFooter: @MainActor (ActionPickerFooterAction) -> Void

    static let width: CGFloat = 520
    static let height: CGFloat = 440
    static let tileMinimumWidth: CGFloat = 112

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(section.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.isHeader)
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: Self.tileMinimumWidth), spacing: 6)],
                            alignment: .leading,
                            spacing: 6
                        ) {
                            ForEach(section.tiles) { tile in
                                Button {
                                    onSelect(tile.item)
                                } label: {
                                    Text(tile.title)
                                        .font(.callout)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.center)
                                        .frame(maxWidth: .infinity, minHeight: 30)
                                }
                                .buttonStyle(ActionTileStyle(isSelected: tile.isSelected))
                                .accessibilityAddTraits(tile.isSelected ? .isSelected : [])
                            }
                        }
                    }
                }
                if !footerActions.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(footerActions) { action in
                            Button(action.title) { onFooter(action) }
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
            .padding(14)
        }
        .frame(width: Self.width, height: Self.height)
    }
}

/// Look of one block: tinted when selected, slightly darker while pressed.
private struct ActionTileStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.accentColor.opacity(0.25) : Color.primary.opacity(configuration.isPressed ? 0.16 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6))
    }
}
