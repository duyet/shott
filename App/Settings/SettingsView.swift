import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    private let analytics = Analytics.shared
    @AppStorage(SettingKey.autoHide, store: SharedContainer.defaults) private var autoHides = true
    @AppStorage(SettingKey.copySaves, store: SharedContainer.defaults) private var copySaves = false
    @AppStorage(SettingKey.copyStays, store: SharedContainer.defaults) private var copyStays = false
    @State private var resetCount = 0
    @State private var isClearingRecents = false
    @State private var clearedCount = 0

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
                            .tint(Theme.switchOn)
                            .accessibilityIdentifier("settings.autoHide")
                    } footer: {
                        Text(
                            "When a screenshot opens, Shott hides common details it finds, such as emails, phone and "
                                + "card numbers, codes and keys. Check before you share. It all happens on your iPhone."
                        )
                        .foregroundStyle(Theme.ink.opacity(Theme.mutedOpacity))
                    }
                    Section {
                        Toggle("Save to Photos on Copy", isOn: $copySaves)
                            .tint(Theme.switchOn)
                            .accessibilityIdentifier("settings.copySaves")
                        Toggle("Keep editing after Copy", isOn: $copyStays)
                            .tint(Theme.switchOn)
                            .accessibilityIdentifier("settings.copyStays")
                    } header: {
                        header("Copy")
                    } footer: {
                        Text(
                            "Copy puts the image on the clipboard and goes back to Home. Shott can also save it to "
                                + "Photos each time, or stay in the editor so you can copy it again with another look."
                        )
                        .foregroundStyle(Theme.ink.opacity(Theme.mutedOpacity))
                    }
                    Section {
                        Toggle(
                            "Share anonymous usage",
                            isOn: Binding(get: { analytics.isEnabled }, set: { analytics.setEnabled($0) })
                        )
                        .tint(Theme.switchOn)
                        .accessibilityIdentifier("settings.analytics")
                    } footer: {
                        Text(
                            "Counts which tools you use, the hide style and the backdrop kind, with rough time bands, "
                                + "and crash reports. They go to Google Analytics and PostHog. Never your screenshots, "
                                + "text or files."
                        )
                        .foregroundStyle(Theme.ink.opacity(Theme.mutedOpacity))
                    }
                    Section {
                        Button(resetCount == 0 ? "Reset editor choices" : "Editor choices reset") {
                            EditorModel.resetChoices(in: SharedContainer.defaults)
                            resetCount += 1
                        }
                        .accessibilityIdentifier("settings.reset")
                    } footer: {
                        Text(
                            "Clears the backdrop and the hide style, color and strength Shott remembers, and "
                                + "puts the Hide and Copy switches back to how they started. Your recent edits stay."
                        )
                        .foregroundStyle(Theme.ink.opacity(Theme.mutedOpacity))
                    }
                    Section {
                        Button(clearedCount == 0 ? "Clear recent edits" : "Recent edits cleared") {
                            isClearingRecents = true
                        }
                        .accessibilityIdentifier("settings.clearRecents")
                    } footer: {
                        Text(
                            "Recent keeps each screenshot as it was before you hid anything, so you can change an "
                                + "edit later. They and the photos you pick as backdrops stay on this iPhone, out of "
                                + "backups, until you clear them."
                        )
                        .foregroundStyle(Theme.ink.opacity(Theme.mutedOpacity))
                    }
                    Section {
                        SettingsLink(title: "Support", destination: AppLinks.support)
                        SettingsLink(title: "Privacy Policy", destination: AppLinks.privacy)
                        SettingsLink(title: "Terms of Use", destination: AppLinks.terms)
                        SettingsLink(title: "Apple Standard EULA", destination: AppLinks.eula)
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
        .sensoryFeedback(.success, trigger: resetCount)
        .sensoryFeedback(.success, trigger: clearedCount)
        .alert("Clear Recent Edits?", isPresented: $isClearingRecents) {
            Button("Clear", role: .destructive) {
                Task {
                    // The row says cleared only when both removals worked.
                    guard (try? await RecentStore.shared.deleteAll()) != nil else { return }
                    let defaults = SharedContainer.defaults
                    if !EditorModel.defaultPhotoIDs(in: defaults).isEmpty {
                        defaults.removeObject(forKey: SettingKey.lastBackdrop)
                    }
                    let photosRemoved = await Task.detached {
                        (try? PhotoBackdropStore.shared.removeAll()) != nil
                    }.value
                    guard photosRemoved else { return }
                    clearedCount += 1
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This removes every recent edit, the screenshot it keeps and the photos you picked as backdrops. "
                    + "It can't be undone.")
        }
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .foregroundStyle(Theme.ink.opacity(Theme.mutedOpacity))
    }

    private static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

/// A link row with the arrow that says it leaves the app.
private struct SettingsLink: View {
    let title: String
    let destination: URL

    var body: some View {
        Link(destination: destination) {
            HStack {
                Text(title)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .opacity(Theme.mutedOpacity)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Theme.target - 24)
        }
    }
}

#Preview {
    SettingsView()
}
