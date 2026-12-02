import StoreKit
import SwiftUI

struct SettingsView: View {
    @Environment(PurchaseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isPaywallPresented = false
    @State private var isRestoring = false
    private let analytics = Analytics.shared

    var body: some View {
        NavigationStack {
            List {
                Group {
                    proSection
                    if let transactionID = store.latestTransactionID {
                        refundSection(transactionID: transactionID)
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
            .background { Theme.page.ignoresSafeArea() }
            .foregroundStyle(Theme.ink)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $isPaywallPresented) { PaywallView() }
            .alert(
                "Shott Pro",
                isPresented: Binding(
                    get: { store.statusMessage != nil && !isPaywallPresented },
                    set: { if !$0 { store.statusMessage = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.statusMessage ?? "")
            }
        }
        .tint(Theme.ink)
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .foregroundStyle(Theme.ink.opacity(0.6))
    }

    @ViewBuilder private var proSection: some View {
        if store.isPro {
            Section {
                Label("Shott Pro is unlocked", systemImage: "checkmark.seal.fill")
                    .accessibilityIdentifier("settings.proStatus")
                restoreButton
            } header: {
                header("Shott Pro")
            }
        } else {
            Section {
                Button {
                    isPaywallPresented = true
                } label: {
                    ProCard()
                }
                .buttonStyle(PressScaleButtonStyle())
                .listRowBackground(Theme.Pastel.lavender.color)
                .accessibilityIdentifier("settings.unlock")
            }
            Section {
                restoreButton
            } footer: {
                Text("One-time purchase. No subscription.")
                    .foregroundStyle(Theme.ink.opacity(0.6))
            }
        }
    }

    private var restoreButton: some View {
        Button {
            isRestoring = true
            Task {
                await store.restore()
                isRestoring = false
            }
        } label: {
            HStack {
                Text("Restore Purchases")
                if isRestoring {
                    Spacer()
                    ProgressView()
                }
            }
        }
        .disabled(isRestoring)
        .accessibilityIdentifier("settings.restore")
    }

    private func refundSection(transactionID: UInt64) -> some View {
        Section {
            RefundRow(transactionID: transactionID)
        } footer: {
            Text(
                "Changed your mind? Request a refund from Apple. Apple reviews each request; customers in the EU and UK can withdraw within 14 days."
            )
            .foregroundStyle(Theme.ink.opacity(0.6))
        }
    }

    private static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

/// The Settings entry to the paywall: the lavender card, the headline and the round arrow.
private struct ProCard: View {
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Theme.headline("Unlock ", bold: "Shott Pro")
                    .font(.system(.title2, design: .rounded))
                Text("Mesh gradients and wallpapers.")
                    .font(.subheadline)
                    .opacity(0.7)
            }
            Spacer(minLength: 0)
            ArrowChip()
        }
        .padding(.vertical, 14)
        .contentShape(.rect)
    }
}

private struct RefundRow: View {
    let transactionID: UInt64
    @Environment(PurchaseStore.self) private var store
    @State private var isPresented = false

    var body: some View {
        Button("Request a refund") { isPresented = true }
            .accessibilityIdentifier("settings.refund")
            .refundRequestSheet(for: transactionID, isPresented: $isPresented) { _ in
                Task { await store.refresh() }
            }
    }
}

#Preview {
    SettingsView()
        .environment(PurchaseStore())
}
