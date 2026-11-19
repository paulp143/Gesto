import AppKit
import GestoCore
import Observation
import SwiftUI

/// Logic of the "App-Menü" tab: choosing and clearing the app of a slot. No views, so it is
/// unit-tested with a fake picker.
@MainActor
@Observable
final class AppMenuSettingsModel {
    /// Shown when the chosen item is not an app with a bundle identifier. `nil` otherwise.
    private(set) var errorMessage: String?
    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let picker: any ApplicationPicker

    static let invalidAppMessage = "Diese App hat keine Bundle-ID und kann nicht verwendet werden."

    init(settings: SettingsModel, picker: any ApplicationPicker) {
        self.settings = settings
        self.picker = picker
    }

    /// Opens the picker and stores the chosen app in the slot of `direction`. Cancelling changes
    /// nothing; an invalid item sets `errorMessage` and stores nothing.
    func chooseApp(for direction: MenuDirection) {
        // Strong capture on purpose: the pick must not get lost if the pane re-renders while the
        // dialog is open. The picker drops the closure when it is done, so no cycle remains.
        picker.pickApplication { result in
            switch result {
            case .cancelled:
                break
            case .picked(let app):
                self.errorMessage = nil
                self.settings.setLauncherApp(app, for: direction)
            case .invalid:
                self.errorMessage = Self.invalidAppMessage
            }
        }
    }

    /// Empties the slot of `direction`.
    func clearApp(for direction: MenuDirection) {
        errorMessage = nil
        settings.setLauncherApp(nil, for: direction)
    }
}

/// "App-Menü" tab (issue #24): one row per direction with the app, a button to choose it and a
/// button to clear it. Layout only. No animation, no timers.
struct AppMenuSettingsPane: View {
    let settings: SettingsModel
    let icons: LauncherIconCache
    let defaults: ActionMap
    /// Kept in `@State`: the model must survive re-evaluations of the parent while a dialog is open.
    @State private var model: AppMenuSettingsModel

    static let intro = "Das App-Menü öffnet sich mit der Geste ↓ am Mauszeiger. Klicke eine App an, um sie zu starten."
    static let unboundIntro = "Dem App-Menü ist keine Geste zugeordnet. Lege sie unter „Gesten“ fest."
    static let disabledHint = "„App-Menü öffnen“ ist unter „Gesten“ deaktiviert. Das Menü öffnet sich erst wieder, wenn die Aktion dort wieder gewählt ist."
    static let emptySlot = "Leer"
    static let notFound = "nicht gefunden"
    static let chooseButton = "Auswählen…"
    static let clearButton = "Entfernen"

    /// VoiceOver label of the choose button, e.g. "Oben: App auswählen".
    static func chooseAccessibilityLabel(_ direction: MenuDirection) -> String {
        "\(directionTitle(direction)): App auswählen"
    }

    /// VoiceOver label of the clear button, e.g. "Unten links: App entfernen".
    static func clearAccessibilityLabel(_ direction: MenuDirection) -> String {
        "\(directionTitle(direction)): App entfernen"
    }

    /// "↓", "↓ oder ←↓", or the unbound text. Gestures in hint order.
    static func intro(gestures: [GestoGesture]) -> String {
        guard !gestures.isEmpty else { return unboundIntro }
        let list = gestures.map(\.description).joined(separator: " oder ")
        return "Das App-Menü öffnet sich mit der Geste \(list) am Mauszeiger. Klicke eine App an, um sie zu starten."
    }

    init(settings: SettingsModel, icons: LauncherIconCache, picker: any ApplicationPicker, defaults: ActionMap) {
        self.settings = settings
        self.icons = icons
        self.defaults = defaults
        _model = State(initialValue: AppMenuSettingsModel(settings: settings, picker: picker))
    }

    /// The hint shows while the "App-Menü öffnen" switch is off.
    var showsDisabledHint: Bool {
        !settings.isActionEnabled(.openAppMenu)
    }

    /// German name of a direction for the row title and VoiceOver.
    static func directionTitle(_ direction: MenuDirection) -> String {
        switch direction {
        case .up: "Oben"
        case .upRight: "Oben rechts"
        case .right: "Rechts"
        case .downRight: "Unten rechts"
        case .down: "Unten"
        case .downLeft: "Unten links"
        case .left: "Links"
        case .upLeft: "Oben links"
        }
    }

    var body: some View {
        Form {
            Section {
                Text(Self.intro(gestures: settings.settings.globalGestures(for: .builtIn(.openAppMenu), defaults: defaults)))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if showsDisabledHint {
                    Text(Self.disabledHint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } header: {
                SettingsSectionHeader(title: SettingsTab.appMenu.title, systemImage: SettingsTab.appMenu.systemImage)
            }
            Section {
                ForEach(MenuDirection.allCases, id: \.self) { direction in
                    AppMenuSlotRow(
                        direction: direction,
                        app: settings.launcherApps[direction],
                        icons: icons,
                        model: model
                    )
                }
            } footer: {
                if let message = model.errorMessage {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// One slot: arrow badge, direction, app icon and name, and the buttons.
private struct AppMenuSlotRow: View {
    let direction: MenuDirection
    let app: LauncherApp?
    let icons: LauncherIconCache
    let model: AppMenuSettingsModel

    var body: some View {
        HStack(spacing: 10) {
            Text(String(direction.symbol))
                .font(.body.weight(.semibold))
                .frame(minWidth: 28)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                .accessibilityHidden(true)
            Text(AppMenuSettingsPane.directionTitle(direction))
                .frame(minWidth: 90, alignment: .leading)
            if let app {
                let icon = icons.icon(for: app)
                Image(nsImage: icon.image)
                    .resizable()
                    .frame(width: 22, height: 22)
                    .opacity(icon.isAvailable ? 1 : 0.45)
                    .accessibilityHidden(true)
                Text(app.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if !icon.isAvailable {
                    Text(AppMenuSettingsPane.notFound)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(AppMenuSettingsPane.emptySlot)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(AppMenuSettingsPane.chooseButton) { model.chooseApp(for: direction) }
                .accessibilityLabel(AppMenuSettingsPane.chooseAccessibilityLabel(direction))
            if app != nil {
                Button(AppMenuSettingsPane.clearButton) { model.clearApp(for: direction) }
                    .accessibilityLabel(AppMenuSettingsPane.clearAccessibilityLabel(direction))
            }
        }
    }
}
