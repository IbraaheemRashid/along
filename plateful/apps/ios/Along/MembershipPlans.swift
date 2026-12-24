import SwiftUI

/// The plan someone built, on one cobalt card. The plan page and the paywall share
/// it, so what they are asked to keep is what they just made.
struct PlanHero: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var eyebrow = "Your plan"
    var peptides: [TrackedPeptide]
    var lines: [(symbol: String, text: String)]
    var week: [(key: String, scheduled: Bool)] = []
    /// A shorter card for the paywall, where the plans need the room.
    var compact = false

    private var title: String {
        switch peptides.count {
        case 0: "Ready for your first peptide"
        case 1: peptides[0].name
        case 2: "\(peptides[0].name) and \(peptides[1].name)"
        default: "\(peptides.count) peptides"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text.caps(eyebrow).font(.caption.weight(.bold)).tracking(1).foregroundStyle(.white.opacity(0.8))
                    Text(title).font(.title2.weight(.bold)).tracking(-0.3).padding(.bottom, 3)
                    ForEach(lines.indices.prefix(compact ? 1 : lines.count), id: \.self) { index in
                        Label(lines[index].text, systemImage: lines[index].symbol).labelStyle(HeroLineStyle())
                    }
                }
                .foregroundStyle(.white).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize {
                    if compact { vials.scaleEffect(0.74, anchor: .trailing).frame(height: 84) } else { vials }
                }
            }
            if !week.isEmpty { days }
        }
        .padding(.horizontal, 20).padding(.vertical, compact ? 14 : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { SetupHeroBackground() }
    }

    private var vials: some View {
        let shown = Array(peptides.prefix(3))
        return HStack(alignment: .bottom, spacing: shown.count > 1 ? -16 : 0) {
            if shown.isEmpty {
                VialDrawing(fraction: 0.7, tint: PeptideColor.blue.cap).frame(height: 112).rotationEffect(.degrees(6))
            }
            ForEach(Array(shown.enumerated()), id: \.offset) { index, peptide in
                let middle = shown.count == 3 ? index == 1 : index == 0
                VialDrawing(fraction: [0.72, 0.55, 0.82][index], tint: peptide.displayColor.cap, monogram: PeptideBadge.monogram(for: peptide.name))
                    .frame(height: shown.count == 1 ? 118 : middle ? 108 : 92)
                    .rotationEffect(.degrees(shown.count == 1 ? 6 : Double(index * 2 - shown.count + 1) * 5))
                    .zIndex(middle ? 1 : 0)
            }
        }
        .shadow(color: .black.opacity(0.26), radius: 10, x: -3, y: 8)
        .padding(.trailing, 4)
        .accessibilityHidden(true)
    }

    private var days: some View {
        HStack(spacing: 0) {
            ForEach(week, id: \.key) { day in
                VStack(spacing: 6) {
                    Text(DayIdentity.formatted(key: day.key, rawDate: .now, style: .dateTime.weekday(.narrow)))
                        .font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.8))
                    Text(String(Int(day.key.suffix(2)) ?? 0)).font(.footnote.weight(.bold)).monospacedDigit()
                        .foregroundStyle(day.scheduled ? Color(red: 0.10, green: 0.23, blue: 0.70) : .white.opacity(0.85))
                        .iconFrame(32)
                        .background(day.scheduled ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.12)), in: Circle())
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(DayIdentity.formatted(key: day.key, rawDate: .now, style: .dateTime.weekday(.wide).month().day())), \(day.scheduled ? "scheduled" : "nothing scheduled")")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// What membership covers, in the app's own terms.
struct MembershipBenefits: View {
    var hasGoal = false
    var body: some View {
        FormCard {
            row("checkmark.circle.fill", "Every dose in one tap", "The time, amount and site, saved together", first: true)
            row("figure.stand", "Your sites on a 3D body", "See recent spots at a glance")
            row("cross.vial.fill", "A Vault for vials and BAC water", "Know which lot each dose came from")
            row(hasGoal ? "chart.xyaxis.line" : "bell.fill", hasGoal ? "Weight beside your doses" : "Reminders on your schedule",
                hasGoal ? "Your trend, your goal and your history" : "Log or snooze from the notification")
        }
    }

    private func row(_ symbol: String, _ title: String, _ detail: String, first: Bool = false) -> some View {
        VStack(spacing: 0) {
            if !first { Divider().overlay(Daybook.edge).padding(.leading, 50) }
            HStack(spacing: 14) {
                SetupIconTile(symbol: symbol, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Text(detail).font(.footnote).foregroundStyle(Daybook.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 11)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The same benefits in one line each, short enough to sit above the prices.
struct MembershipHighlights: View {
    var hasGoal = false
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            line("Log every dose in one tap")
            line("See recent sites on a 3D body")
            line("Know which vial each dose came from")
            line(hasGoal ? "Follow your weight beside your doses" : "Get reminders on your schedule")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "checkmark").font(.footnote.weight(.heavy)).foregroundStyle(Daybook.cobalt).accessibilityHidden(true)
            Text(text).font(.subheadline.weight(.medium)).foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The amount and timing of the charge, directly above the subscribe button.
struct MembershipChargeLine: View {
    @Environment(BillingStore.self) private var billing
    var plan: OnboardingPlan
    var body: some View {
        Text(billing.product(for: plan.billingPlan)?.chargeSummary ?? "No free trial · Cancel anytime in App Store settings")
            .font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Daybook.ink)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("membership.charge")
    }
}

/// Tries the App Store again when a paywall opens or Along returns to the front.
private struct RetriesPlans: ViewModifier {
    @Environment(BillingStore.self) private var billing
    @Environment(\.scenePhase) private var scenePhase
    func body(content: Content) -> some View {
        content.task(id: scenePhase) {
            if scenePhase == .active { await billing.retryProductsIfFailed() }
        }
    }
}

extension View {
    func retriesPlansIfNeeded() -> some View { modifier(RetriesPlans()) }
}

struct MembershipPlans: View {
    @Environment(BillingStore.self) private var billing
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var selection: OnboardingPlan
    var identifierPrefix: String = "onboarding.plan"
    var showDebugExamples: Bool = false

    var body: some View {
        VStack(spacing: 10) {
            row(.annual, title: "Yearly", detail: product(.annual)?.monthlyPrice.map { "\($0) a month" } ?? "Billed once a year")
            row(.monthly, title: "Monthly", detail: "Billed every month")
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func product(_ plan: OnboardingPlan) -> BillingProduct? {
        if let live = billing.product(for: plan.billingPlan) { return live }
        #if DEBUG
        if showDebugExamples && !billing.isConfigured {
            return plan == .annual
                ? BillingProduct(plan: .annual, productID: "example.annual", displayName: "Yearly", displayPrice: "$29.99", price: 29.99, monthlyPrice: "$2.50")
                : BillingProduct(plan: .monthly, productID: "example.monthly", displayName: "Monthly", displayPrice: "$5.99", price: 5.99)
        }
        #endif
        return nil
    }

    @ViewBuilder private func heading(_ title: String, for plan: OnboardingPlan) -> some View {
        Text(title).font(.headline).foregroundStyle(Daybook.ink).lineLimit(1).fixedSize()
        if plan == .annual, let saving = BillingProduct.saving(yearly: product(.annual), monthly: product(.monthly)) {
            Text("Save \(saving)%").font(.caption.weight(.bold)).foregroundStyle(Daybook.onCobalt)
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Daybook.action, in: Capsule())
        }
    }

    private func row(_ plan: OnboardingPlan, title: String, detail: String) -> some View {
        let selected = selection == plan
        let shape = RoundedRectangle(cornerRadius: DaybookChrome.card, style: .continuous)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return Button {
            withAnimation(reduceMotion ? nil : DaybookMotion.out(0.18)) { selection = plan }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().strokeBorder(Daybook.muted.opacity(0.38), lineWidth: 1.6).opacity(selected ? 0 : 1)
                    if selected {
                        Circle().fill(Daybook.action)
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Daybook.onCobalt)
                    }
                }
                .frame(width: 24, height: 24)
                layout {
                    VStack(alignment: .leading, spacing: 2) {
                        // Side by side where there is room, stacked on a small iPhone.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { heading(title, for: plan) }
                            VStack(alignment: .leading, spacing: 4) { heading(title, for: plan) }
                        }
                        Text(detail).font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 4) }
                    if let price = product(plan)?.displayPrice {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(price).font(.title3.weight(.bold)).foregroundStyle(Daybook.ink)
                            Text(plan == .annual ? "/ year" : "/ month").font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted)
                        }
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                    } else if billing.catalogState == .loading {
                        ProgressView().controlSize(.small)
                    }
                }
                .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .daybookCard(fill: selected ? Daybook.tint : Daybook.surface, raised: !selected)
            .overlay { shape.strokeBorder(Daybook.cobalt, lineWidth: 2).opacity(selected ? 1 : 0) }
            .contentShape(shape)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("\(identifierPrefix).\(plan.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct MembershipDisclosure: View {
    @Environment(BillingStore.self) private var billing
    var plan: OnboardingPlan
    var body: some View {
        Text(
            billing.product(for: plan.billingPlan).map {
                "\($0.displayPrice) is charged to your Apple Account at confirmation of purchase and renews every \($0.plan.periodLabel) unless cancelled at least 24 hours before the end of the current period. No free trial. Manage or cancel anytime in your App Store subscription settings."
            } ?? "App Store prices appear when plans are available. Payment is charged to your Apple Account at confirmation of purchase and renews automatically unless cancelled at least 24 hours before the end of the current period. No free trial. Manage or cancel anytime in your App Store subscription settings."
        )
        .font(.footnote).monospacedDigit()
        .foregroundStyle(Daybook.muted)
        .multilineTextAlignment(.center).lineSpacing(2)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }
}
