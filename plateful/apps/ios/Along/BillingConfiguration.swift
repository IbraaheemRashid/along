import Foundation

enum BillingPlan: String, CaseIterable, Identifiable, Sendable {
    case annual, monthly
    var id: String { rawValue }
    var title: String { self == .annual ? "Yearly" : "Monthly" }
    var periodLabel: String { self == .annual ? "year" : "month" }
}

/// Public identifiers only. App Store / Superwall secret keys never belong in the app.
struct BillingConfiguration: Equatable, Sendable {
    /// Sentinel public key for simulator StoreKit testing without a Superwall project.
    static let localStoreKitKey = "pk_local_storekit"
    static let onboardingPlacement = "onboarding_end"

    let annualProductID: String
    let monthlyProductID: String
    let superwallPublicKey: String
    let entitlementID: String
    let termsURL: URL
    let privacyURL: URL
    let eulaURL: URL

    var productIDs: Set<String> { [annualProductID, monthlyProductID] }
    /// Local StoreKit files can exercise purchases without configuring Superwall.
    var usesSuperwallDashboard: Bool { superwallPublicKey != Self.localStoreKitKey }
    func productID(for plan: BillingPlan) -> String {
        plan == .annual ? annualProductID : monthlyProductID
    }
    func plan(for productID: String) -> BillingPlan? {
        BillingPlan.allCases.first { self.productID(for: $0) == productID }
    }

    enum State: Equatable, Sendable {
        case unconfigured([String])
        case ready(BillingConfiguration)

        var value: BillingConfiguration? {
            if case .ready(let configuration) = self { return configuration }
            return nil
        }
        var issues: [String] {
            if case .unconfigured(let issues) = self { return issues }
            return []
        }
    }

    static func load(bundle: Bundle = .main) -> State {
        load(values: bundle.infoDictionary ?? [:])
    }
    static func forCurrentLaunch(arguments: [String] = ProcessInfo.processInfo.arguments, bundle: Bundle = .main) -> State {
        #if DEBUG
        #if targetEnvironment(simulator)
        if arguments.contains("--ui-testing") && arguments.contains("--local-storekit-test"),
           let config = load(bundle: bundle).value, config.superwallPublicKey == localStoreKitKey {
            return .ready(config)
        }
        #endif
        let reviewFlags = ["--ui-testing", "--onboarding-step", "--review-onboarding", "--setup-step", "--sample-journey", "--reset-demo"]
        if arguments.contains(where: reviewFlags.contains) { return .unconfigured(["Isolated development review"]) }
        #endif
        return load(bundle: bundle)
    }

    static func load(values: [String: Any]) -> State {
        var issues: [String] = []
        let rawKey = ((values["ALONG_SUPERWALL_PUBLIC_KEY"] as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        #if DEBUG
        let localStoreKit = rawKey == localStoreKitKey
        #else
        let localStoreKit = false
        if rawKey == localStoreKitKey {
            issues.append("Configure ALONG_SUPERWALL_PUBLIC_KEY with a real Superwall public key for Release")
        }
        #endif
        func required(_ key: String, allowLocalPlaceholders: Bool = false) -> String {
            guard let raw = values[key] as? String else {
                issues.append("Missing \(key)")
                return ""
            }
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let lowered = value.lowercased()
            let looksPlaceholder = value.contains("$(") || value.contains("${")
                || lowered.contains("replace_me") || lowered.contains("your_")
                || lowered.contains("placeholder")
                || (!allowLocalPlaceholders && lowered.contains("example."))
            guard !value.isEmpty, !looksPlaceholder else {
                issues.append("Configure \(key) with a real value")
                return ""
            }
            return value
        }
        let annual = required("ALONG_BILLING_ANNUAL_PRODUCT_ID")
        let monthly = required("ALONG_BILLING_MONTHLY_PRODUCT_ID")
        let key = required("ALONG_SUPERWALL_PUBLIC_KEY")
        let entitlement = required("ALONG_BILLING_ENTITLEMENT_ID")
        // Local StoreKit Debug builds may use example.com legal URLs until real pages exist.
        let terms = required("ALONG_TERMS_URL", allowLocalPlaceholders: localStoreKit)
        let privacy = required("ALONG_PRIVACY_URL", allowLocalPlaceholders: localStoreKit)
        let eula = required("ALONG_EULA_URL", allowLocalPlaceholders: localStoreKit)
        if !annual.isEmpty && annual == monthly { issues.append("Annual and monthly product IDs must differ") }
        for identifier in [annual, monthly, entitlement, key] where !identifier.isEmpty {
            if identifier.contains(where: { $0.isWhitespace }) {
                issues.append("Billing identifiers must not contain whitespace")
            }
        }
        func legalURL(_ value: String, key: String) -> URL? {
            guard let url = URL(string: value), url.scheme == "https",
                  let host = url.host, host.contains("."), host != "localhost",
                  url.user == nil, url.password == nil else {
                if !value.isEmpty { issues.append("\(key) must be a public HTTPS URL") }
                return nil
            }
            return url
        }
        let termsURL = legalURL(terms, key: "ALONG_TERMS_URL")
        let privacyURL = legalURL(privacy, key: "ALONG_PRIVACY_URL")
        let eulaURL = legalURL(eula, key: "ALONG_EULA_URL")
        guard issues.isEmpty, let termsURL, let privacyURL, let eulaURL else { return .unconfigured(issues) }
        return .ready(.init(annualProductID: annual, monthlyProductID: monthly,
                            superwallPublicKey: key, entitlementID: entitlement,
                            termsURL: termsURL, privacyURL: privacyURL, eulaURL: eulaURL))
    }
}

/// Published legal pages. Loaded on their own so Settings can link to them
/// even when App Store purchases are not configured yet.
struct AppLegalLinks: Equatable, Sendable {
    let termsURL: URL
    let privacyURL: URL
    let eulaURL: URL

    static func load(bundle: Bundle = .main) -> AppLegalLinks? {
        load(values: bundle.infoDictionary ?? [:])
    }

    static func load(values: [String: Any]) -> AppLegalLinks? {
        func url(for key: String) -> URL? {
            guard let raw = values[key] as? String else { return nil }
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let lowered = value.lowercased()
            let unfinished = value.isEmpty || value.contains("$(") || value.contains("${")
                || lowered.contains("replace_me") || lowered.contains("your_")
                || lowered.contains("placeholder") || lowered.contains("example.")
            guard !unfinished, let url = URL(string: value), url.scheme == "https",
                  let host = url.host, host.contains("."), host != "localhost",
                  url.user == nil, url.password == nil else { return nil }
            return url
        }
        guard let termsURL = url(for: "ALONG_TERMS_URL"),
              let privacyURL = url(for: "ALONG_PRIVACY_URL"),
              let eulaURL = url(for: "ALONG_EULA_URL") else { return nil }
        return AppLegalLinks(termsURL: termsURL, privacyURL: privacyURL, eulaURL: eulaURL)
    }
}
