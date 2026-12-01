import SwiftUI

struct PaywallView: View {
    @Environment(PurchaseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isRestoring = false

    private let benefits: [Benefit] = [
        Benefit(symbol: "circle.hexagongrid.fill", title: "Mesh gradients", detail: "Soft, multi-color backdrops."),
        Benefit(
            symbol: "photo.fill.on.rectangle.fill", title: "Image backdrops",
            detail: "Bundled wallpapers or your own photo."),
        Benefit(
            symbol: "star.square.fill", title: "Your default look", detail: "New screenshots open with your backdrop."),
        Benefit(
            symbol: "wand.and.stars", title: "Every future tool", detail: "Combine, resize, overlays and annotations."),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                header
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(benefits) { BenefitRow(benefit: $0) }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous))
                purchaseSection
                footer
            }
            .padding(.horizontal, 24)
            .padding(.top, 40)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(alignment: .top) {
            LinearGradient(colors: [Color.accentColor.opacity(0.28), .clear], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .padding(16)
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

    private var header: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 38, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 84, height: 84)
                .background(
                    LinearGradient(
                        colors: [Color.accentColor, Color.accentColor.mix(with: .purple, by: 0.4)],
                        startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 24, style: .continuous)
                )
                .shadow(color: Color.accentColor.opacity(0.35), radius: 18, y: 8)
            Text("Shott Pro")
                .font(.largeTitle.bold())
            Text("Unlock every backdrop and tool, once.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var purchaseSection: some View {
        VStack(spacing: 12) {
            if let product = store.product {
                Button {
                    Task { await store.purchase() }
                } label: {
                    Group {
                        if store.isPurchasing {
                            ProgressView().tint(.white)
                        } else {
                            Text("Unlock for \(product.displayPrice)")
                        }
                    }
                    .font(.headline)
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
                .foregroundStyle(.secondary)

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
            Link("Privacy Policy", destination: AppLinks.privacy)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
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
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(benefit.title)
                    .font(.subheadline.weight(.semibold))
                Text(benefit.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
