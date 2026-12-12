import Foundation
import StoreKit

#if canImport(SuperwallKit)
import SuperwallKit

/// Superwall coordinates purchases; the custom controller verifies and delivers access.
/// Nothing reads Superwall's subscriptionStatus to decide whether the journal is unlocked.
@MainActor
final class SuperwallBillingBridge: PurchaseController {
    static let isAvailable = true
    private weak var store: BillingStore?
    private let configuration: BillingConfiguration
    private var identifiedUserID: String?

    init(store: BillingStore, configuration: BillingConfiguration) {
        self.store = store
        self.configuration = configuration
        if configuration.usesSuperwallDashboard {
            let options = SuperwallOptions()
            options.storeKitVersion = .storeKit2
            options.testModeBehavior = .never
            // Dashboard paywalls and price experiments need Superwall's own events.
            // Advertising/ATT integrations stay off until attribution is approved.
            options.eventTrackingBehavior = .superwallOnly
            options.logging.level = .error
            Superwall.configure(apiKey: configuration.superwallPublicKey, purchaseController: self, options: options)
            synchronizeStatus()
        }
    }

    func syncIdentity(userID: String?) {
        guard configuration.usesSuperwallDashboard else { return }
        let trimmed = userID?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (trimmed?.isEmpty == false) ? trimmed : nil
        guard normalized != identifiedUserID else { return }
        identifiedUserID = normalized
        if let normalized {
            Superwall.shared.identify(userId: normalized)
        } else {
            Superwall.shared.reset()
        }
        synchronizeStatus()
    }

    func syncAttributes(_ attributes: [String: String]) {
        guard configuration.usesSuperwallDashboard, !attributes.isEmpty else { return }
        Superwall.shared.setUserAttributes(attributes)
    }

    /// Presents the Superwall dashboard paywall for A/B price tests. Waits for
    /// presentation/dismissal and refreshes StoreKit entitlements before returning
    /// so verified purchases can unlock onboarding immediately.
    @discardableResult
    func presentOnboardingPaywall() async -> Bool {
        guard configuration.usesSuperwallDashboard else { return false }
        if Superwall.shared.configurationStatus == .failed {
            await Superwall.shared.refreshConfiguration()
        }
        guard Superwall.shared.configurationStatus == .configured else { return false }
        let handler = PaywallPresentationHandler()
        return await withCheckedContinuation { continuation in
            var resumed = false
            var presented = false
            func finish(_ value: Bool) {
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: value)
            }
            handler.onPresent { _ in
                presented = true
            }
            handler.onDismiss { [weak self] _, _ in
                Task { @MainActor in
                    await self?.store?.refresh()
                    finish(presented)
                }
            }
            handler.onSkip { _ in
                finish(false)
            }
            handler.onError { _ in
                finish(false)
            }
            Superwall.shared.register(placement: BillingConfiguration.onboardingPlacement, handler: handler)
            // Safety fallback if Superwall never emits present/skip/error (e.g. stalled network).
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                if !presented { finish(false) }
            }
        }
    }

    /// Direct StoreKit purchase when the local StoreKit configuration is in use.
    func purchaseLocally(_ product: StoreKit.Product) async -> BillingOutcome {
        await store?.purchaseFromController(productID: product.id) ?? .failed(BillingFailure.unavailable.localizedDescription)
    }

    func synchronizeStatus() {
        guard configuration.usesSuperwallDashboard, let store else { return }
        if !store.hasCheckedEntitlements {
            Superwall.shared.subscriptionStatus = .unknown
        } else if store.isEntitled {
            Superwall.shared.subscriptionStatus = .active([Entitlement(id: configuration.entitlementID)])
        } else {
            Superwall.shared.subscriptionStatus = .inactive
        }
    }

    func purchase(_ product: StoreKit.Product) async -> BillingOutcome {
        guard configuration.usesSuperwallDashboard else {
            return await purchaseLocally(product)
        }
        if Superwall.shared.configurationStatus == .failed {
            await Superwall.shared.refreshConfiguration()
        }
        guard Superwall.shared.configurationStatus == .configured else {
            return .failed("The membership service couldn’t connect yet. Check your connection and try again.")
        }
        let result = await Superwall.shared.purchase(product)
        switch result {
        case .purchased:
            // Dashboard grants, a skipped paywall, and test-mode purchase results are never authority.
            await store?.refresh()
            return store?.isEntitled == true ? .purchased : .failed(BillingFailure.noActivePurchase.localizedDescription)
        case .cancelled: return .cancelled
        case .pending: return .pending
        case .failed(let error): return .failed(error.localizedDescription)
        }
    }

    func purchase(product: StoreProduct) async -> PurchaseResult {
        guard let store else { return .failed(BillingFailure.unavailable) }
        let outcome = await store.purchaseFromController(productID: product.productIdentifier)
        synchronizeStatus()
        switch outcome {
        case .purchased: return .purchased
        case .cancelled: return .cancelled
        case .pending: return .pending
        case .failed(let message): return .failed(ControllerError(message: message))
        default: return .failed(BillingFailure.noActivePurchase)
        }
    }

    func restorePurchases() async -> RestorationResult {
        guard let store else { return .failed(BillingFailure.unavailable) }
        let outcome = await store.restore()
        synchronizeStatus()
        switch outcome {
        case .restored, .nothingToRestore: return .restored
        case .failed(let message): return .failed(ControllerError(message: message))
        case .cancelled: return .failed(StoreKitError.userCancelled)
        default: return .failed(BillingFailure.noActivePurchase)
        }
    }

    private struct ControllerError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}
#else
/// Buildable before the package is installed, but deliberately unable to sell or grant membership.
@MainActor
final class SuperwallBillingBridge {
    static let isAvailable = false
    init(store: BillingStore, configuration: BillingConfiguration) {}
    func synchronizeStatus() {}
    func syncIdentity(userID: String?) {}
    func syncAttributes(_ attributes: [String: String]) {}
    @discardableResult func presentOnboardingPaywall() async -> Bool { false }
    func purchase(_ product: Product) async -> BillingOutcome {
        .failed(BillingFailure.unavailable.localizedDescription)
    }
}
#endif
