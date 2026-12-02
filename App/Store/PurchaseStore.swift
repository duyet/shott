import Foundation
import Observation
import StoreKit

enum PurchaseOutcome: Equatable {
    case purchased
    case pending
    case cancelled
    case unverified
    case failed(String)
}

/// Owns the one non-consumable, "Shott Pro". Pro is derived from verified, unrevoked entitlements only,
/// so a refund relocks the app the next time `refresh()` runs.
@Observable @MainActor
final class PurchaseStore {
    nonisolated static let proProductID = "oneni.shott.app.pro"
    /// Purchases run in the app only. The share extension shows Pro as locked and points to the app.
    nonisolated static let canPurchase = Bundle.main.bundleURL.pathExtension != "appex"

    private(set) var product: Product?
    private(set) var isPro = false
    /// The verified, unrevoked Pro transaction. Feeds the refund sheet; nil when Pro is not owned.
    private(set) var latestTransactionID: UInt64?
    private(set) var isPurchasing = false
    var isPaywallPresented = false
    var statusMessage: String?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    init() {
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.handle(result)
            }
        }
        Task { [weak self] in
            await self?.refresh()
            await self?.loadProduct()
        }
    }

    func loadProduct() async {
        guard product == nil else { return }
        product = try? await Product.products(for: [Self.proProductID]).first
    }

    /// Refreshes run one after another, so a slow earlier pass can never overwrite a newer result.
    func refresh() async {
        let previous = refreshTask
        let task = Task { [weak self] in
            await previous?.value
            await self?.readEntitlements()
        }
        refreshTask = task
        await task.value
    }

    private func readEntitlements() async {
        var owned: UInt64?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                transaction.productID == Self.proProductID,
                transaction.revocationDate == nil
            else { continue }
            owned = transaction.id
        }
        latestTransactionID = owned
        isPro = owned != nil
    }

    @discardableResult
    func purchase() async -> PurchaseOutcome {
        guard let product, !isPurchasing else { return .cancelled }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
                return .purchased
            case .success(.unverified):
                statusMessage = "Apple couldn't verify this purchase, so Pro stays locked. Try Restore Purchases."
                return .unverified
            case .pending:
                statusMessage = "Your purchase is waiting for approval. Pro unlocks as soon as it's approved."
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch {
            statusMessage = error.localizedDescription
            return .failed(error.localizedDescription)
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
            await refresh()
            statusMessage = isPro ? "Shott Pro is restored." : "No previous purchase found for this Apple Account."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    /// True when the document can be exported. Otherwise shows the paywall and returns false.
    @discardableResult
    func authorize(_ doc: ShotDocument) -> Bool {
        authorize(requiresPro(doc))
    }

    @discardableResult
    func authorize(_ features: Set<ProFeature>) -> Bool {
        guard !features.isEmpty, !isPro else { return true }
        isPaywallPresented = true
        return false
    }

    private func handle(_ result: VerificationResult<Transaction>) async {
        if case .verified(let transaction) = result {
            await transaction.finish()
        }
        await refresh()
    }
}
