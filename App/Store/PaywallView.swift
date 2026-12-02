import SwiftUI

struct PaywallView: View {
    @Environment(PurchaseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isRestoring = false

    private let benefits: [Benefit] = [
        Benefit(symbol: "circle.hexagongrid", title: "Mesh gradients", detail: "Soft, multi-color backdrops."),
        Benefit(
            symbol: "photo.on.rectangle", title: "Wallpaper backdrops",
            detail: "Eight bundled wallpapers."),
        Benefit(symbol: "star", title: "Your default look", detail: "New screenshots open with your backdrop."),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                header
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(benefits) { BenefitRow(benefit: $0) }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
                purchaseSection
                footer
            }
            .padding(.horizontal, Theme.Space.page)
            .padding(.top, 20)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .background { Theme.page.ignoresSafeArea() }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .padding(.top, 30)
            .padding(.trailing, 30)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("paywall.close")
        }
        .presentationDetents([.large])
        .task { await store.loadProduct() }
        .onChange(of: store.isPro) { _, isPro in
            if isPro { dismiss() }
        }
        .alert(
            "Shott Pro",
            isPresented: Binding(
                get: { store.statusMessage != nil },
                set: { if !$0 { store.statusMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.statusMessage ?? "")
        }
    }

    /// The same illustration as Home, on the same lavender card.
    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            Color.clear
                .frame(height: 232)
                .overlay(alignment: .bottom) {
                    Doodle(.shot, size: 196)
                        .rotationEffect(.degrees(6))
                        .offset(x: 46, y: -14)
                }
                .overlay(alignment: .bottomLeading) {
                    Doodle(.camera, size: 100)
                        .rotationEffect(.degrees(-9))
                        .offset(x: 32, y: -28)
                }
                .overlay(alignment: .topLeading) {
                    Doodle(.sparkle, size: 30)
                        .offset(x: 84, y: 38)
                }
                .card(Theme.Pastel.lavender.color)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Theme.headline("Unlock ", bold: "Shott Pro")
                    .font(.system(.largeTitle, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                Text("Unlock mesh gradients and wallpapers, once.")
                    .font(.callout)
                    .opacity(0.6)
            }
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder private var purchaseSection: some View {
        if PurchaseStore.canPurchase {
            purchaseButtons
        } else {
            Text("Open the Shott app to unlock Pro. Every free backdrop, Crop, Redact and Text work here as they are.")
                .font(.callout.weight(.medium))
                .multilineTextAlignment(.center)
                .opacity(0.7)
                .padding(.horizontal, 8)
                .accessibilityIdentifier("paywall.openApp")
        }
    }

    private var purchaseButtons: some View {
        VStack(spacing: 12) {
            if let product = store.product {
                Button {
                    Task { await store.purchase() }
                } label: {
                    Group {
                        if store.isPurchasing {
                            ProgressView().tint(Theme.page)
                        } else {
                            Text("Unlock for \(product.displayPrice)")
                        }
                    }
                    .font(.headline)
                    .foregroundStyle(Theme.page)
                    .frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .disabled(store.isPurchasing)
                .accessibilityIdentifier("paywall.purchase")
            } else {
                Button {
                    Task { await store.loadProduct() }
                } label: {
                    Text("Try Again")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .accessibilityIdentifier("paywall.retry")
            }

            Text("One-time purchase. No subscription.")
                .font(.footnote.weight(.medium))
                .opacity(0.6)

            Button {
                isRestoring = true
                Task {
                    await store.restore()
                    isRestoring = false
                }
            } label: {
                if isRestoring { ProgressView() } else { Text("Restore Purchases") }
            }
            .font(.subheadline.weight(.semibold))
            .disabled(isRestoring)
            .accessibilityIdentifier("paywall.restore")
        }
    }

    private var footer: some View {
        HStack(spacing: 16) {
            Link("Terms of Use", destination: AppLinks.terms)
            Link("EULA", destination: AppLinks.eula)
            Link("Privacy Policy", destination: AppLinks.privacy)
        }
        .font(.footnote)
        .opacity(0.7)
    }
}

private struct Benefit: Identifiable {
    let symbol: String
    let title: String
    let detail: String
    var id: String { title }
}

private struct BenefitRow: View {
    let benefit: Benefit

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: benefit.symbol)
                .font(.title3.weight(.medium))
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(benefit.title)
                    .font(.subheadline.weight(.semibold))
                Text(benefit.detail)
                    .font(.footnote)
                    .opacity(0.7)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    PaywallView()
        .environment(PurchaseStore())
}
