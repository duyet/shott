import StoreKit
import SwiftUI

struct SettingsView: View {
    @Environment(PurchaseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isPaywallPresented = false
    @State private var isRestoring = false

    var body: some View {
        NavigationStack {
            List {
                proSection
                if let transactionID = store.latestTransactionID {
                    refundSection(transactionID: transactionID)
                }
                Section("About") {
                    Link("Support", destination: AppLinks.support)
                    Link("Privacy Policy", destination: AppLinks.privacy)
                    Link("Terms of Use", destination: AppLinks.terms)
                    Link("Apple Standard EULA", destination: AppLinks.eula)
                    LabeledContent("Version", value: Self.versionString)
                }
            }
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
    }

    private var proSection: some View {
        Section {
            if store.isPro {
                Label("Shott Pro is unlocked", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Color.accentColor)
                    .accessibilityIdentifier("settings.proStatus")
            } else {
                Button {
                    isPaywallPresented = true
                } label: {
                    Label("Unlock Shott Pro", systemImage: "sparkles")
                }
                .accessibilityIdentifier("settings.unlock")
            }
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
        } header: {
            Text("Shott Pro")
        } footer: {
            if !store.isPro {
                Text("One-time purchase. No subscription.")
            }
        }
    }

    private func refundSection(transactionID: UInt64) -> some View {
        Section {
            RefundRow(transactionID: transactionID)
        } footer: {
            Text(
                "Changed your mind? Request a refund from Apple. Apple reviews each request; customers in the EU and UK can withdraw within 14 days."
            )
        }
    }

    private static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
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
