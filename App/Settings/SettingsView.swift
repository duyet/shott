import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    private let analytics = Analytics.shared

    var body: some View {
        NavigationStack {
            List {
                Group {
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
            .background { Theme.page.ignoresSafeArea() }
            .foregroundStyle(Theme.ink)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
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
