import SwiftUI

/// Small lock for Pro-only swatches and controls. Hidden once Pro is owned.
struct ProBadge: View {
    @Environment(PurchaseStore.self) private var store

    var body: some View {
        if !store.isPro {
            Image(systemName: "lock.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(.black.opacity(0.55), in: .circle)
                .overlay { Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1) }
                .accessibilityLabel("Shott Pro")
        }
    }
}

extension View {
    /// Presents the paywall whenever `PurchaseStore.authorize` refuses. Attach it once, to the topmost screen.
    func paywallSheet() -> some View {
        modifier(PaywallSheet())
    }
}

private struct PaywallSheet: ViewModifier {
    @Environment(PurchaseStore.self) private var store

    func body(content: Content) -> some View {
        @Bindable var store = store
        content.sheet(isPresented: $store.isPaywallPresented) {
            PaywallView()
        }
    }
}
