import GestoCore
import SwiftUI

/// "Gesperrt" tab (issues #106, #113): blocked apps and websites. Layout only; state lives in
/// `BlockedSettingsModel`. No animation, no timers, no Accessibility read while laying out.
struct BlockedSettingsPane: View {
    @State private var model: BlockedSettingsModel

    init(
        settings: SettingsModel,
        picker: any ApplicationPicker,
        currentHost: @escaping @MainActor () -> String?,
        ownBundleIdentifier: String?
    ) {
        _model = State(initialValue: BlockedSettingsModel(
            settings: settings,
            picker: picker,
            currentHost: currentHost,
            ownBundleIdentifier: ownBundleIdentifier
        ))
    }

    var body: some View {
        Form {
            Section {
                Text(BlockedSettingsModel.intro)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                if model.apps.isEmpty {
                    Text(BlockedSettingsModel.emptyAppsText)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.apps, id: \.bundleIdentifier) { app in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading) {
                                Text(app.name)
                                Text(app.bundleIdentifier)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(BlockedSettingsModel.removeTitle) {
                                model.removeApp(bundleIdentifier: app.bundleIdentifier)
                            }
                            .accessibilityLabel(BlockedSettingsModel.removeAccessibilityLabel(app.name))
                        }
                    }
                }
                Button(BlockedSettingsModel.addAppTitle) {
                    model.addApp()
                }
            } header: {
                SettingsSectionHeader(title: BlockedSettingsModel.appsHeader, systemImage: "app.badge")
            } footer: {
                footer(BlockedSettingsModel.appsFooter, message: model.appMessage)
            }
            Section {
                if model.sites.isEmpty {
                    Text(BlockedSettingsModel.emptySitesText)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.sites, id: \.self) { host in
                        HStack(spacing: 10) {
                            Text(host)
                            Spacer()
                            Button(BlockedSettingsModel.removeTitle) {
                                model.removeSite(host)
                            }
                            .accessibilityLabel(BlockedSettingsModel.removeAccessibilityLabel(host))
                        }
                    }
                }
                Button(BlockedSettingsModel.disableCurrentSiteTitle) {
                    model.disableCurrentSite()
                }
            } header: {
                SettingsSectionHeader(title: BlockedSettingsModel.sitesHeader, systemImage: "globe")
            } footer: {
                footer(BlockedSettingsModel.sitesFooter, message: model.siteMessage)
            }
        }
        .formStyle(.grouped)
    }

    private func footer(_ text: String, message: BlockedSettingsModel.Message?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text)
            if let message {
                Text(message.text)
                    .foregroundStyle(message.isError ? Color.red : Color.secondary)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}
