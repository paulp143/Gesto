import GestoCore
import SwiftUI

/// Accent-colored SF Symbol and title as a `Section` header (issue #95).
struct SettingsSectionHeader: View {
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Title with optional symbol and ↺, a secondary subtitle below it, and the control on the right (issue #95).
struct SettingsRow<Control: View>: View {
    let title: String
    let subtitle: String?
    let systemImage: String?
    let systemImageColor: Color
    /// `nil` leaves the ↺ out of the view tree, so it cannot be focused or announced.
    let reset: (@MainActor () -> Void)?
    let control: Control

    init(
        _ title: String,
        subtitle: String? = nil,
        systemImage: String? = nil,
        systemImageColor: Color = .accentColor,
        reset: (@MainActor () -> Void)? = nil,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.systemImageColor = systemImageColor
        self.reset = reset
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .foregroundStyle(systemImageColor)
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .font(.body.weight(.medium))
                    if let reset {
                        SettingsResetButton(settingTitle: title, action: reset)
                    }
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
                .labelsHidden()
        }
        .accessibilityElement(children: .contain)
    }
}

/// Indented, tinted panel for options that depend on a parent switch. Callers show it only while
/// the parent is on, never just disabled (issue #95).
struct SettingsSubPanel<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(10)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            .padding(.leading, 20)
    }
}

/// "↺" next to the title of a modified setting (issue #95).
struct SettingsResetButton: View {
    let settingTitle: String
    let action: @MainActor () -> Void

    static let systemImage = "arrow.counterclockwise"
    static var helpText: String { Localization.text(de: "Auf Standard zurücksetzen", en: "Reset to Default") }

    /// "Liquid Glass verwenden auf Standard zurücksetzen"
    static func accessibilityLabel(settingTitle: String) -> String {
        Localization.text(de: "\(settingTitle) auf Standard zurücksetzen", en: "Reset \(settingTitle) to default")
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: Self.systemImage)
        }
        .buttonStyle(.borderless)
        .help(Self.helpText)
        .accessibilityLabel(Self.accessibilityLabel(settingTitle: settingTitle))
    }
}
