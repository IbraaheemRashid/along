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
                Text(notice).font(.subheadline).foregroundStyle(Daybook.muted)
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
    @State private var showSignIn = false
    @Environment(AnalyticsClient.self) private var analytics
    @Environment(JournalStore.self) private var store
    @Environment(BillingStore.self) private var billing
    @Environment(\.dynamicTypeSize) private var typeSize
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
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if billing.isEntitled {
                        activeCard
                    } else {
                        benefitsCard
                        MembershipPlans(selection: $plan)
                            .onAppear { analytics.track(.paywallViewed) }
                        MembershipDisclosure(plan: plan)
                    }
                    BillingAvailabilityView()
                    if !canClose && auth.isConfigured && !auth.isSignedIn {
                        SetupTextButton(title: "Sign in to an existing account", identifier: "membership.sign-in") {
                            showSignIn = true
                        }
                        .disabled(billing.isBusy)
                        .sheet(isPresented: $showSignIn) { SetupSignInSheet(restoreBackup: nil) }
                    }
                    VStack(spacing: 4) {
                        Button(billing.isBusy ? "Please wait…" : "Restore purchases") { Task { await billing.restore() } }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Daybook.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .disabled(billing.isBusy)
                            .accessibilityIdentifier("membership.restore")
                        if billing.isConfigured {
                            Button("Manage App Store subscription") {
                                guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return }
                                Task { await billing.manageSubscriptions(in: scene) }
                            }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Daybook.muted)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .disabled(billing.isBusy)
                        }
                        MembershipLegalLinks()
                    }
                    if !canClose {
                        localRecordsCard
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
                .frame(maxWidth: 560)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity)
            .appBackground()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !billing.isEntitled {
                    VStack(spacing: 8) {
                        Text("No free trial · Cancel anytime in App Store settings")
                            .font(.caption)
                            .foregroundStyle(Daybook.muted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        SetupPrimaryButton(
                            title: subscribeTitle,
                            symbol: "lock.open",
                            enabled: billing.canPurchase && !billing.isBusy,
                            identifier: "membership.subscribe"
                        ) {
                            Task { await billing.purchase(plan: plan.billingPlan) }
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 12)
                    .padding(.bottom, 10)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .background(alignment: .top) {
                        Daybook.paper.ignoresSafeArea(edges: .bottom)
                            .overlay(alignment: .top) {
                                LinearGradient(colors: [Daybook.paper.opacity(0), Daybook.paper], startPoint: .top, endPoint: .bottom)
                                    .frame(height: 20)
                                    .offset(y: -20)
                                    .allowsHitTesting(false)
                            }
                    }
                }
            }
            .navigationTitle("Along membership")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { if canClose { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } } }
            .sheet(isPresented: $backup) { JournalBackupView(journal: { store.journal }, replace: store.restoreJournal) }
            .sheet(isPresented: $localData) { LocalDataView() }
            .onAppear { plan = store.journal.setupProfile?.plan ?? store.journal.onboardingPreferences?.plan ?? .annual }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(billing.isEntitled ? "Your protocol stays organised." : "Keep your protocol organised.")
                    .setupTitleFont()
                    .foregroundStyle(Daybook.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !billing.isEntitled {
                    Text("One place for every peptide, dose, reminder and note.")
                        .font(.subheadline)
                        .foregroundStyle(Daybook.muted)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize {
                DaybookArt(motif: .stamp, size: 72)
            }
        }
    }

    private var activeCard: some View {
        AppCard(padding: 20) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Daybook.cobalt)
                    .frame(width: 42, height: 42)
                    .background(Daybook.sage, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(billing.isTestPurchase ? "Test membership active" : "Membership active")
                        .font(.headline)
                        .foregroundStyle(Daybook.ink)
                    Text("Dose logging, reminders and progress are included. Manage renewal or cancellation with the App Store.")
                        .font(.subheadline)
                        .foregroundStyle(Daybook.muted)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var benefitsCard: some View {
        AppCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                benefitRow(
                    symbol: "calendar.badge.clock",
                    title: "Protocol & reminders",
                    detail: "One-tap dose logs on your own schedule with per-peptide reminders."
                )
                Divider().overlay(Daybook.edge)
                benefitRow(
                    symbol: "mappin.and.ellipse",
                    title: "3D pin-site history & manual Vault",
                    detail: "Review recorded injection spots and keep your own vial and bac water log."
                )
                Divider().overlay(Daybook.edge)
                benefitRow(
                    symbol: "lock.shield",
                    title: "Private local export anytime",
                    detail: "Your records stay on this iPhone with plain-text export and backups whenever you want."
                )
            }
        }
    }

    private func benefitRow(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Daybook.cobalt)
                .frame(width: 36, height: 36)
                .background(Daybook.sage, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.ink)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Daybook.muted)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var localRecordsCard: some View {
        AppCard(padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Your records on this device")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.ink)
                Text("Your protocol remains on this device. You can export your records without an active membership.")
                    .font(.footnote)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Divider().overlay(Daybook.edge).padding(.vertical, 2)
                Button("Your data & reminders") { localData = true }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Daybook.ink)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                Button("Backup & restore") { backup = true }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Daybook.ink)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                ShareLink(item: store.exportText, preview: SharePreview("Along export")) {
                    Label("Export my records", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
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
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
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
