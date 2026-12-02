import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Group {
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
