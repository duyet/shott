import StoreKit
import StoreKitTest
import Testing
@testable import Shott

private final class BundleToken {}

/// SKTestSession fails with SKInternalErrorDomain Code=3 (no products load) on the iOS 26.3 to 26.5 simulator
/// runtimes, including GitHub's macos-26 image (Apple FB22237318). It works on 26.2 and earlier.
/// Pin the CI simulator to the iOS 26.2 runtime, or run these in Xcode, to exercise them.
private let storeKitTestSessionWorks: Bool = {
    let version = ProcessInfo.processInfo.operatingSystemVersion
    return !(version.majorVersion == 26 && version.minorVersion >= 3)
}()

/// Runs against Config/Shott.storekit through StoreKitTest, so no App Store connection is needed.
@MainActor
@Suite(
    .serialized, .enabled(if: storeKitTestSessionWorks, "SKTestSession is broken on the iOS 26.3 to 26.5 simulators"))
struct PurchaseStoreTests {
    private func makeSession() throws -> SKTestSession {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: "Shott", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.disableDialogs = true
        session.clearTransactions()
        return session
    }

    /// Entitlements can trail a StoreKitTest purchase or refund by a moment, so poll instead of asserting once.
    private func waitForPro(_ expected: Bool, in store: PurchaseStore) async -> Bool {
        for _ in 0..<50 {
            await store.refresh()
            if store.isPro == expected { return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return false
    }

    @Test func productMatchesTheStoreKitConfiguration() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }
        let store = PurchaseStore()
        await store.loadProduct()

        let product = try #require(store.product)
        #expect(product.id == PurchaseStore.proProductID)
        #expect(product.type == .nonConsumable)
        #expect(product.displayPrice == "$9.99")
        #expect(!product.isFamilyShareable)
    }

    @Test func buyingProUnlocksIt() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }
        let store = PurchaseStore()
        await store.refresh()
        #expect(!store.isPro)
        #expect(store.latestTransactionID == nil)

        _ = try await session.buyProduct(productIdentifier: PurchaseStore.proProductID)

        #expect(await waitForPro(true, in: store))
        #expect(store.latestTransactionID != nil)
    }

    @Test func purchaseFlowUnlocksPro() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }
        let store = PurchaseStore()
        await store.loadProduct()

        let outcome = await store.purchase()

        #expect(outcome == .purchased)
        #expect(store.isPro)
    }

    @Test func refundRelocksPro() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }
        let store = PurchaseStore()
        _ = try await session.buyProduct(productIdentifier: PurchaseStore.proProductID)
        #expect(await waitForPro(true, in: store))

        let transaction = try #require(session.allTransactions().first)
        try await session.refundTransaction(identifier: transaction.identifier)

        #expect(await waitForPro(false, in: store))
        #expect(store.latestTransactionID == nil)
    }

    @Test func restoreRecoversAPriorPurchase() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }
        _ = try await session.buyProduct(productIdentifier: PurchaseStore.proProductID)

        let freshInstall = PurchaseStore()
        await freshInstall.restore()

        #expect(await waitForPro(true, in: freshInstall))
    }

    @Test func authorizeShowsThePaywallOnlyForLockedDocuments() async throws {
        let session = try makeSession()
        defer { session.clearTransactions() }
        let store = PurchaseStore()
        await store.refresh()

        #expect(store.authorize([]))
        #expect(!store.isPaywallPresented)

        #expect(!store.authorize([.meshGradient]))
        #expect(store.isPaywallPresented)

        store.isPaywallPresented = false
        _ = try await session.buyProduct(productIdentifier: PurchaseStore.proProductID)
        #expect(await waitForPro(true, in: store))
        #expect(store.authorize([.meshGradient, .imageBackdrop]))
        #expect(!store.isPaywallPresented)
    }
}
