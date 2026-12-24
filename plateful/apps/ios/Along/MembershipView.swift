import SwiftUI

extension OnboardingPlan {
    var billingPlan: BillingPlan { self == .annual ? .annual : .monthly }
}

struct BillingAvailabilityView: View {
    @Environment(BillingStore.self) private var billing
    var body: some View {
        VStack(spacing: 10) {
            if !billing.isConfigured {
                note("Membership purchases aren’t available in this build. Your saved entries are safe and no payment will be taken.", symbol: "info.circle.fill")
            } else if billing.catalogState == .loading {
                ProgressView("Loading App Store plans…").font(.subheadline)
            } else if case .failed = billing.catalogState {
                note("We couldn’t load your App Store plans. Check your connection and try again.", symbol: "wifi.exclamationmark")
                AppCapsuleButton(title: "Reload plans", symbol: "arrow.clockwise", identifier: "membership.reload") { Task { await billing.loadProducts() } }
            }
            if let notice = billing.notice {
                Text(notice).font(.subheadline).foregroundStyle(Daybook.muted)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("membership.notice")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func note(_ text: String, symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Daybook.cobalt).accessibilityHidden(true)
            Text(text).foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.subheadline)
        .padding(16)
        .background(Daybook.tint, in: RoundedRectangle(cornerRadius: DaybookChrome.soft, style: .continuous))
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
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                Link(compact ? "Privacy" : "Privacy Policy", destination: links.privacyURL)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                Link("EULA", destination: links.eulaURL)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            } else {
                Button("Terms") { terms = true }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                Button("Privacy") { privacy = true }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .font(compact ? .caption : .footnote)
        .foregroundStyle(Daybook.muted)
        .frame(maxWidth: compact ? nil : .infinity, minHeight: 44)
        .sheet(isPresented: $privacy) { PrivacyView() }
        .sheet(isPresented: $terms) { MembershipTermsView() }
    }
}

struct MembershipView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(JournalStore.self) private var store
    @Environment(BillingStore.self) private var billing
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var plan: OnboardingPlan = .annual
    @State private var showSignIn = false
    @State private var backup = false
    @State private var localData = false
    /// False when membership has ended and this screen stands in for the app.
    var canClose = true

    private var subscribeTitle: String {
        if billing.isBusy { return "Please wait…" }
        if let product = billing.product(for: plan.billingPlan) { return "Subscribe for \(product.priceWithPeriod)" }
        return "Purchases unavailable"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    PlanHero(eyebrow: eyebrow, peptides: store.journal.activePeptides, lines: heroLines)
                        .accessibilityElement(children: .combine)
                    if !billing.isEntitled {
                        MembershipPlans(selection: $plan).onAppear { analytics.track(.paywallViewed) }
                    }
                    BillingAvailabilityView()
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: "What’s included")
                        MembershipBenefits(hasGoal: store.journal.showWeight)
                    }
                    if !canClose { records }
                    links
                }
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24)
                .frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .retriesPlansIfNeeded()
            .safeAreaInset(edge: .bottom, spacing: 0) { if !billing.isEntitled { subscribeBar } }
            .navigationTitle("Along membership")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { if canClose { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } } }
            .sheet(isPresented: $backup) { JournalBackupView(journal: { store.journal }, replace: store.restoreJournal) }
            .sheet(isPresented: $localData) { LocalDataView() }
            .sheet(isPresented: $showSignIn) { SetupSignInSheet(restoreBackup: nil) }
            .onAppear { plan = store.journal.setupProfile?.plan ?? store.journal.onboardingPreferences?.plan ?? .annual }
        }
    }

    // MARK: Pieces

    private var eyebrow: String {
        guard billing.isEntitled else { return canClose ? "Your plan" : "Membership ended" }
        return billing.isTestPurchase ? "Test membership active" : "Membership active"
    }

    /// Only what the person has actually recorded.
    private var heroLines: [(symbol: String, text: String)] {
        var lines: [(symbol: String, text: String)] = []
        let doses = store.journal.protocolLogs.filter { $0.status == .taken }.count
        lines.append(("checkmark.circle.fill", doses == 1 ? "1 dose logged" : "\(doses.formatted()) doses logged"))
        let vials = store.journal.vault.filter { $0.state != .finished }.count
        if vials > 0 { lines.append(("cross.vial.fill", vials == 1 ? "1 vial in Vault" : "\(vials) vials in Vault")) }
        if let entitlement = billing.entitlement, billing.isEntitled {
            lines.append(("calendar", "Current period ends \(entitlement.expirationDate.formatted(date: .abbreviated, time: .omitted))"))
        } else if !canClose {
            lines.append(("lock.open.fill", "Your records are still here"))
        }
        return lines
    }

    private var subscribeBar: some View {
        VStack(spacing: 8) {
            // The full terms on the page say this too, so the largest sizes keep the room.
            if !typeSize.isAccessibilitySize {
                MembershipChargeLine(plan: plan)
            }
            SetupPrimaryButton(title: subscribeTitle, enabled: billing.canPurchase && !billing.isBusy, identifier: "membership.subscribe") {
                Task { await billing.purchase(plan: plan.billingPlan) }
            }
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 10)
        .frame(maxWidth: 560).frame(maxWidth: .infinity)
        .paperFooter()
    }

    /// Reading and exporting never depend on paying.
    private var records: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Your records on this device")
            FormCard {
                action("Your data & reminders", symbol: "internaldrive.fill", first: true) { localData = true }
                action("Backup & restore", symbol: "arrow.up.doc.fill") { backup = true }
                Divider().overlay(Daybook.edge).padding(.leading, 50)
                ShareLink(item: store.exportText, preview: SharePreview("Along export", image: SharedFile.picture)) { label("Export my records", symbol: "square.and.arrow.up") }
            }
            Text("You can export your records without a membership.").font(.footnote).foregroundStyle(Daybook.muted).padding(.horizontal, 4)
        }
    }

    private func action(_ title: String, symbol: String, first: Bool = false, perform: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            if !first { Divider().overlay(Daybook.edge).padding(.leading, 50) }
            Button(action: perform) { label(title, symbol: symbol) }
        }
    }

    private func label(_ title: String, symbol: String) -> some View {
        HStack(spacing: 14) {
            SetupIconTile(symbol: symbol, size: 36)
            Text(title).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7)).accessibilityHidden(true)
        }
        .frame(minHeight: 58).contentShape(Rectangle())
    }

    private var links: some View {
        VStack(spacing: 2) {
            if !billing.isEntitled { MembershipDisclosure(plan: plan).padding(.bottom, 8) }
            if !canClose && auth.isConfigured && !auth.isSignedIn {
                SetupTextButton(title: "Sign in to an existing account", identifier: "membership.sign-in") { showSignIn = true }
                    .disabled(billing.isBusy)
            }
            SetupTextButton(title: billing.isBusy ? "Please wait…" : "Restore purchases", identifier: "membership.restore") { Task { await billing.restore() } }
                .disabled(billing.isBusy)
            if billing.isConfigured {
                SetupTextButton(title: "Manage App Store subscription", identifier: "membership.manage") {
                    guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return }
                    Task { await billing.manageSubscriptions(in: scene) }
                }
                .disabled(billing.isBusy)
            }
            MembershipLegalLinks()
        }
    }
}

typealias PaywallPreview = MembershipView

struct MembershipTermsView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    termsSection(
                        title: "Membership information",
                        paragraphs: [
                            "Purchases are unavailable until the App Store plans and final legal documents have been configured. No subscription is created by previewing these screens."
                        ]
                    )
                    termsSection(
                        title: "Proposed membership",
                        paragraphs: [
                            "Along offers monthly and yearly membership. The App Store price is shown before you subscribe. Billing starts immediately after a confirmed purchase. There is no free trial.",
                            "A production membership will renew automatically unless cancelled at least 24 hours before the end of the current period in your App Store subscription settings. Store pricing and final terms must be configured before purchases are enabled."
                        ]
                    )
                    termsSection(
                        title: "Your protocol",
                        paragraphs: [
                            "Your saved peptides and dose logs remain on this device. Along is a tracker, not medical advice, and never recommends a dose or schedule."
                        ]
                    )
                }
                .padding(22)
                .frame(maxWidth: 650)
            }
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle("Membership terms")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func termsSection(title: String, paragraphs: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Daybook.ink)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(paragraphs, id: \.self) { text in
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(Daybook.muted)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .daybookCard(radius: 20)
        }
    }
}
