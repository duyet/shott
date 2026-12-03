import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    private let analytics = Analytics.shared
    @AppStorage(EditorModel.autoHideKey, store: SharedContainer.defaults) private var autoHides = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Theme.headline("", bold: "Settings")
                    .font(.system(.title2, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings.title")
                Spacer(minLength: 0)
                PanelDoneButton { dismiss() }
            }
            .padding(.horizontal, Theme.Space.page)
            .padding(.top, 20)
            .padding(.bottom, 4)
            List {
                Group {
                    Section {
                        Toggle("Hide private details", isOn: $autoHides)
                            .accessibilityIdentifier("settings.autoHide")
                    } footer: {
                        Text(
                            "When a screenshot opens, Shott hides common details it finds, such as emails, phone and "
                                + "card numbers, codes and keys. Check before you share. It all happens on your iPhone."
                        )
                        .foregroundStyle(Theme.ink.opacity(0.6))
                    }
                    Section {
                        Toggle(
                            "Share anonymous usage",
                            isOn: Binding(get: { analytics.isEnabled }, set: { analytics.setEnabled($0) })
                        )
                        .accessibilityIdentifier("settings.analytics")
                    } footer: {
                        Text("Counts which tools you use and crash reports. Never your screenshots, text or files.")
                            .foregroundStyle(Theme.ink.opacity(0.6))
                    }
                    Section {
                        Link("Support", destination: AppLinks.support)
                        Link("Privacy Policy", destination: AppLinks.privacy)
                        Link("Terms of Use", destination: AppLinks.terms)
                        Link("Apple Standard EULA", destination: AppLinks.eula)
                        LabeledContent("Version", value: Self.versionString)
                    } header: {
                        header("About")
                    }
                }
                .listRowBackground(Theme.surface)
            }
            .scrollContentBackground(.hidden)
        }
        .foregroundStyle(Theme.ink)
        .background { Theme.page.ignoresSafeArea() }
        .presentationBackground(Theme.page)
        .tint(Theme.ink)
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .foregroundStyle(Theme.ink.opacity(0.6))
    }

    private static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

#Preview {
    SettingsView()
}
