import Foundation
import StoreKit
import OSLog

private let log = Logger(subsystem: "com.christianokeke.LeaseAPR", category: "Subscription")

/// StoreKit 2 subscription state. Loads the monthly product, tracks whether
/// the user currently has an active subscription, exposes purchase + restore.
/// No introductory offer — first calculate triggers immediate billing.
@Observable
@MainActor
final class SubscriptionStore {
    static let productID = "com.christianokeke.LeaseAPR.monthly"

    private(set) var product: Product?
    private(set) var isSubscribed: Bool = false
    private(set) var isLoading: Bool = false
    private(set) var purchaseInFlight: Bool = false
    private(set) var lastError: String?

    nonisolated(unsafe) private var updateTask: Task<Void, Never>?

    init() {
        updateTask = Task { [weak self] in
            for await update in Transaction.updates {
                await self?.handle(update: update)
            }
        }
    }

    deinit { updateTask?.cancel() }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let products = try await Product.products(for: [Self.productID])
            self.product = products.first
            log.info("loaded product \(self.product?.id ?? "nil", privacy: .public) price=\(self.product?.displayPrice ?? "n/a", privacy: .public)")
            if products.isEmpty {
                log.error("Product.products returned empty for \(Self.productID, privacy: .public) — check storekit config or ASC product approval")
            }
            await refreshEntitlements()
        } catch {
            lastError = error.localizedDescription
            log.error("product load failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func purchase() async {
        guard let product, !purchaseInFlight else {
            log.warning("purchase blocked product=\(self.product?.id ?? "nil", privacy: .public) inFlight=\(self.purchaseInFlight, privacy: .public)")
            return
        }
        purchaseInFlight = true
        defer { purchaseInFlight = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let tx) = verification {
                    await tx.finish()
                    await refreshEntitlements()
                    log.info("purchase ✓ \(tx.productID, privacy: .public) txnId=\(tx.id, privacy: .public)")
                } else {
                    lastError = "Purchase could not be verified."
                    log.error("purchase ✗ verification failed")
                }
            case .userCancelled:
                log.info("purchase cancelled by user")
            case .pending:
                lastError = "Purchase pending approval."
                log.info("purchase pending (Ask to Buy / SCA)")
            @unknown default:
                log.error("purchase ✗ unknown result")
            }
        } catch {
            lastError = error.localizedDescription
            log.error("purchase ✗ \(error.localizedDescription, privacy: .public)")
        }
    }

    func restore() async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            log.info("restore ✓ isSubscribed=\(self.isSubscribed, privacy: .public)")
        } catch {
            lastError = error.localizedDescription
            log.error("restore ✗ \(error.localizedDescription, privacy: .public)")
        }
    }

    func refreshEntitlements() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result,
               tx.productID == Self.productID,
               tx.revocationDate == nil {
                active = true
                break
            }
        }
        self.isSubscribed = active
        log.debug("entitlements refreshed isSubscribed=\(active, privacy: .public)")
    }

    private func handle(update: VerificationResult<Transaction>) async {
        if case .verified(let tx) = update {
            await tx.finish()
            await refreshEntitlements()
            log.info("transaction update received \(tx.productID, privacy: .public)")
        }
    }
}
