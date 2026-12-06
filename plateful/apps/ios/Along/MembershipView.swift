import SwiftUI

extension OnboardingPlan {
    var billingPlan: BillingPlan { self == .annual ? .annual : .monthly }
}

struct BillingAvailabilityView: View {
    @Environment(BillingStore.self) private var billing
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !billing.isConfigured {
                SetupNote(text: "Membership purchases aren’t available in this build. Your saved entries are safe and no payment will be taken.", symbol: "info.circle")
            } else if billing.catalogState == .loading {
                ProgressView("Loading App Store plans…").font(.subheadline)
            } else if case .failed = billing.catalogState {
                SetupNote(text: "We couldn’t load your App Store plans. Check your connection and try again.", symbol: "wifi.exclamationmark")
                Button("Reload plans") { Task { await billing.loadProducts() } }.frame(minHeight: 44)
            }
            if let notice = billing.notice {
                Text(notice).font(.subheadline).foregroundStyle(Theme.secondaryInk)
                    .accessibilityIdentifier("membership.notice")
            }
        }
    }
}

struct MembershipLegalLinks: View {
    @Environment(BillingStore.self) private var billing
    @State private var privacy = false
    @State private var terms = false
    var compact = false

    private var links: AppLegalLinks? {
        if let published = AppLegalLinks.load() { return published }
        if let config = billing.configuration.value {
            return AppLegalLinks(termsURL: config.termsURL, privacyURL: config.privacyURL, eulaURL: config.eulaURL)
        }
        return nil
    }

    var body: some View {
        HStack(spacing: compact ? 18 : 24) {
            if let links {
                Link(compact ? "Terms" : "Terms of Service", destination: links.termsURL)
                Link(compact ? "Privacy" : "Privacy Policy", destination: links.privacyURL)
                Link("EULA", destination: links.eulaURL)
            } else {
                Button("Terms") { terms = true }
                Button("Privacy") { privacy = true }
            }
        }.font(compact ? .caption : .subheadline).frame(maxWidth: compact ? nil : .infinity, minHeight: 44)
            .sheet(isPresented: $privacy) { PrivacyView() }
            .sheet(isPresented: $terms) { MembershipTermsView() }
    }
}

struct MembershipView: View {
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(JournalStore.self) private var store
    @Environment(BillingStore.self) private var billing
    @Environment(\.dismiss) private var dismiss
    @State private var plan: OnboardingPlan = .annual
    @State private var backup = false
    @State private var localData = false
    var canClose = true

    private var subscribeTitle: String {
        if billing.isBusy { return "Please wait…" }
        if let product = billing.product(for: plan.billingPlan) { return "Subscribe for \(product.priceWithPeriod)" }
        return "Purchases unavailable"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(billing.isEntitled ? "Your protocol stays organised." : "Keep your protocol organised.")
                        .setupTitleFont()
                        .foregroundStyle(Daybook.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if billing.isEntitled {
                        Label(billing.isTestPurchase ? "Test membership active" : "Membership active", systemImage: "checkmark.seal.fill")
                            .font(.headline).foregroundStyle(Daybook.ink)
                        Text("Dose logging, reminders and progress are included. Manage renewal or cancellation with the App Store.")
                            .font(.body).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("One place for every peptide, dose, reminder and note. No free trial.")
                            .font(.body).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
                        MembershipPlans(selection: $plan)
                            .onAppear { analytics.track(.paywallViewed) }
                        MembershipDisclosure(plan: plan)
                        SetupPrimaryButton(title: subscribeTitle, symbol: "lock.open", enabled: billing.canPurchase && !billing.isBusy, identifier: "membership.subscribe") {
                            Task { await billing.purchase(plan: plan.billingPlan) }
                        }
                    }
                    BillingAvailabilityView()
                    Button(billing.isBusy ? "Please wait…" : "Restore purchases") { Task { await billing.restore() } }
                        .font(.body).foregroundStyle(Daybook.ink)
                        .frame(maxWidth: .infinity, minHeight: 44).disabled(billing.isBusy)
                        .accessibilityIdentifier("membership.restore")
                    if billing.isConfigured {
                        Button("Manage App Store subscription") {
                            guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return }
                            Task { await billing.manageSubscriptions(in: scene) }
                        }
                        .font(.body).foregroundStyle(Daybook.ink)
                        .frame(maxWidth: .infinity, minHeight: 44).disabled(billing.isBusy)
                    }
                    MembershipLegalLinks()
                    if !canClose {
                        Divider()
                        Button("Your data & reminders") { localData = true }
                            .font(.body).foregroundStyle(Daybook.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                        Text("Your protocol remains on this device. You can export your records without an active membership.")
                            .font(.subheadline).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
                        Button("Backup & restore") { backup = true }
                            .font(.body).foregroundStyle(Daybook.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                        ShareLink(item: store.exportText, preview: SharePreview("Along export")) {
                            Label("Export my records", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 44)
                        }
                    }
                }.padding(24).frame(maxWidth: 560)
            }.frame(maxWidth: .infinity).appBackground().navigationTitle("Along membership").navigationBarTitleDisplayMode(.inline)
                .toolbar { if canClose { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } } }
                .sheet(isPresented: $backup) { JournalBackupView(journal: { store.journal }, replace: store.restoreJournal) }
                .sheet(isPresented: $localData) { LocalDataView() }
                .onAppear { plan = store.journal.setupProfile?.plan ?? store.journal.onboardingPreferences?.plan ?? .annual }
        }
    }
}

typealias PaywallPreview = MembershipView

struct MembershipTermsView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                AlongSection(title: "Membership information") { Text("Purchases are unavailable until the App Store plans and final legal documents have been configured. No subscription is created by previewing these screens.") }
                AlongSection(title: "Proposed membership") {
                    Text("Along offers monthly and yearly membership. The App Store price is shown before you subscribe. Billing starts immediately after a confirmed purchase. There is no free trial.")
                    Text("A production membership will renew automatically unless cancelled through the App Store subscription settings. Store pricing and final terms must be configured before purchases are enabled.")
                }
                AlongSection(title: "Your protocol") { Text("Your saved peptides and dose logs remain on this device. Along is a tracker, not medical advice, and never recommends a dose or schedule.") }
                }.padding(22).frame(maxWidth: 650)
            }.frame(maxWidth: .infinity).pageBackground().navigationTitle("Membership terms").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}
