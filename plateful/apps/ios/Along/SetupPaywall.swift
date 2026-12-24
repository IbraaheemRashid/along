import SwiftUI

/// The offer: what someone asked for help with, the plan they built, what they get,
/// then the prices. All of it should fit above the button on a standard iPhone. Where
/// it can't, both prices come before the benefits so neither plan is hidden.
struct SetupPaywallPage<FinePrint: View>: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var height: CGFloat = 0
    var notice: String?
    @ViewBuilder var finePrint: FinePrint

    var body: some View {
        let draft = store.setup
        SetupScrollPage {
            SetupHeading(title: draft.paywallTitle)
            PlanHero(peptides: draft.initialPeptides(startKey: store.todayKey), lines: draft.planLines(today: store.todayKey), compact: true)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("setup.paywall.preview")
                .padding(.top, 16)
            if !pricesFirst { highlights }
            MembershipPlans(selection: Binding(get: { store.setup.plan }, set: { store.setup.plan = $0 }),
                            identifierPrefix: "setup.plan", showDebugExamples: true)
                .padding(.top, 16)
            if pricesFirst { highlights }
            if let notice {
                Text(notice).font(.footnote).foregroundStyle(Daybook.muted).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.top, 12)
                    .accessibilityIdentifier("setup.billing-notice")
            }
            finePrint.padding(.top, 20)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .retriesPlansIfNeeded()
    }

    private var pricesFirst: Bool { typeSize > .large || (height > 0 && height < 560) }
    private var highlights: some View {
        MembershipHighlights(hasGoal: store.setup.showsGoalCalendar).padding(.top, 16)
    }
}
