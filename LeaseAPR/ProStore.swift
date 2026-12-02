import StoreKit
import SwiftUI

/// Money Factor Pro: one non-consumable in-app purchase, bought once.
///
/// Free keeps the whole calculator, Lease and Loan, sharing, and up to
/// `freeSavedLimit` saved offers. Pro removes the limit on saved offers.
/// Offers saved before Pro existed are never deleted or hidden.
@MainActor
final class ProStore: ObservableObject {
    /// Must match the product id created in App Store Connect.
    static let productID = "com.christianokeke.LeaseAPR.pro"

    /// How many offers a free user can keep. Matches the three shown on
    /// the calculator screen.
    static let freeSavedLimit = 3

    /// The last build (CFBundleVersion) that shipped before Pro existed.
    /// Anyone whose first download was this build or earlier keeps
    /// everything for free, so earlier users lose nothing.
    static let lastBuildBeforePro = 7

    private static let cacheKey = "pro.unlocked"

    @Published private(set) var isPro: Bool = UserDefaults.standard.bool(forKey: cacheKey)
    @Published private(set) var product: Product?
    @Published private(set) var isBusy = false
    @Published var message: String?

    /// Lives for the whole app session, so it is never cancelled.
    private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlement()
            }
        }
        Task { await self.load() }
    }

    /// True when a free user has used up their saved offers.
    func isAtSavedLimit(savedCount: Int) -> Bool {
        !isPro && savedCount >= Self.freeSavedLimit
    }

    func load() async {
        if product == nil {
            product = try? await Product.products(for: [Self.productID]).first
        }
        await refreshEntitlement()
    }

    func refreshEntitlement() async {
        var owned = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        if !owned {
            owned = await Self.firstDownloadedBeforePro()
        }
        setPro(owned)
    }

    func purchase() async {
        if product == nil { await load() }
        guard let product else {
            message = "The App Store isn't available right now. Try again in a moment."
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    setPro(true)
                } else {
                    message = "Apple couldn't verify this purchase."
                }
            case .pending:
                message = "Your purchase is waiting for approval."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        isBusy = true
        defer { isBusy = false }
        try? await AppStore.sync()
        await refreshEntitlement()
        if !isPro {
            message = "No Pro purchase was found for this Apple Account."
        }
    }

    private func setPro(_ value: Bool) {
        isPro = value
        UserDefaults.standard.set(value, forKey: Self.cacheKey)
    }

    /// Reads the app's original download from the App Store. In the
    /// sandbox Apple reports "1.0" here, which isn't a build number, so
    /// testers always see the paywall.
    private static func firstDownloadedBeforePro() async -> Bool {
        guard let result = try? await AppTransaction.shared,
              case .verified(let app) = result,
              let build = Int(app.originalAppVersion)
        else { return false }
        return build <= lastBuildBeforePro
    }
}

/// The Pro sheet, shown when a free user tries to save one offer too many
/// or taps Unlock Pro on the Saved page.
struct ProPaywallView: View {
    @ObservedObject var store: ProStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 22) {
            HStack {
                Spacer()
                Button("Not now") { dismiss() }
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 12)

            Image(systemName: "bookmark.circle.fill")
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(.tint)

            VStack(spacing: 8) {
                Text("Money Factor Pro")
                    .font(.title.bold())
                Text("Save every dealer's offer and compare them all.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 12) {
                benefit("infinity", "Save unlimited offers. Free keeps \(ProStore.freeSavedLimit).")
                benefit("arrow.left.arrow.right", "Compare leases and loans from every dealer")
                benefit("checkmark.seal", "One-time purchase. No subscription, no ads")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)

            Spacer(minLength: 0)

            if store.isPro {
                Label("Pro is unlocked", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.green)
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            } else {
                Button {
                    Task {
                        await store.purchase()
                        if store.isPro { dismiss() }
                    }
                } label: {
                    Group {
                        if store.isBusy {
                            ProgressView().tint(.white)
                        } else if let product = store.product {
                            Text("Unlock Pro for \(product.displayPrice)")
                        } else {
                            Text("Unlock Pro")
                        }
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isBusy)

                Button("Restore Purchases") {
                    Task { await store.restore() }
                }
                .font(.subheadline)
                .disabled(store.isBusy)
            }

            if let message = store.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 16) {
                Link("Terms of Use", destination: URL(string: "https://sundai.us/leaseapr/terms/")!)
                Link("Privacy Policy", destination: URL(string: "https://sundai.us/leaseapr/privacy/")!)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.bottom, 8)
        }
        .padding(.horizontal, 24)
        .task {
            store.message = nil
            await store.load()
        }
    }

    private func benefit(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 28)
            Text(text)
                .font(.body)
        }
    }
}

#Preview {
    ProPaywallView(store: ProStore())
}
