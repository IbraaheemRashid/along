import SwiftUI

/// First-run coach marks after onboarding: log a dose, keep the vial it came
/// from, then see the days fill in.
enum AppTutorialStep: Int, CaseIterable, Identifiable {
    case entry, shelf, week
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .entry: "Log a dose in one tap"
        case .shelf: "Keep your vials here"
        case .week: "Watch the days fill in"
        }
    }

    var message: String {
        switch self {
        case .entry: "Your next dose is always on this card. Tap Log dose to stamp the time, or tap the card to add an amount, a site or a note."
        case .shelf: "Every vial keeps its own lot, label amount and dates, so you can say exactly which one a dose came from."
        case .week: "History shows each day at a glance. Search it by peptide, site or lot to find a single dose."
        }
    }

    var tab: Int {
        switch self {
        case .entry: 0
        case .shelf: 3
        case .week: 2
        }
    }
}

extension TutorialChrome {
    static let hero = TutorialChrome.continuous(DaybookChrome.hero)
    static let card = TutorialChrome.continuous(DaybookChrome.card)
    static let doseRow = TutorialChrome.continuous(DaybookChrome.doseRow)
    static let search = TutorialChrome.continuous(DaybookChrome.search)
    static let addControl = TutorialChrome.capsule

    func path(in rect: CGRect) -> Path {
        switch self {
        case .continuous(let radius):
            return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
        case .capsule:
            return Capsule().path(in: rect)
        }
    }

    @ViewBuilder
    func stroke(in size: CGSize) -> some View {
        switch self {
        case .continuous(let radius):
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.92), lineWidth: 2)
                .frame(width: size.width, height: size.height)
        case .capsule:
            Capsule()
                .strokeBorder(Color.white.opacity(0.92), lineWidth: 2)
                .frame(width: size.width, height: size.height)
        }
    }
}

/// Active first-run step, set by the root shell so targets know when to publish.
private struct AppTutorialStepKey: EnvironmentKey {
    static let defaultValue: AppTutorialStep? = nil
}

extension EnvironmentValues {
    var appTutorialStep: AppTutorialStep? {
        get { self[AppTutorialStepKey.self] }
        set { self[AppTutorialStepKey.self] = newValue }
    }
}

extension View {
    /// Publishes this view’s live global frame and chrome while the matching
    /// tutorial step is active. PreferenceKeys do not reliably cross `TabView`,
    /// so frames go through `JournalStore` and convert via the overlay’s global frame.
    func tutorialSpot(_ step: AppTutorialStep, chrome: TutorialChrome, active: Bool = true) -> some View {
        modifier(TutorialSpotModifier(step: step, chrome: chrome, active: active))
    }
}

private struct TutorialSpotModifier: ViewModifier {
    var step: AppTutorialStep
    var chrome: TutorialChrome
    var active: Bool
    @Environment(JournalStore.self) private var store

    private var isTracking: Bool {
        // Publish whenever this tab is selected and the tutorial isn't finished
        // so the frame is ready as soon as the overlay appears.
        active
            && store.journal.hasCompletedAppTutorial != true
            && store.selectedTab == step.tab
    }

    func body(content: Content) -> some View {
        // Anchor the measure to the painted chrome bounds (not a background
        // GeometryReader, which can report a different rect than daybookCard).
        content
            .overlay {
                GeometryReader { geo in
                    Color.clear
                        .allowsHitTesting(false)
                        .onAppear { publish(geo) }
                        .onChange(of: geo.frame(in: .global)) { _, _ in publish(geo) }
                        .onChange(of: isTracking) { _, tracking in
                            if tracking {
                                publish(geo)
                            } else {
                                store.tutorialSpots.removeValue(forKey: step.rawValue)
                            }
                        }
                }
            }
            .onDisappear {
                store.tutorialSpots.removeValue(forKey: step.rawValue)
            }
    }

    private func publish(_ geo: GeometryProxy) {
        guard isTracking else { return }
        let frame = geo.frame(in: .global)
        guard frame.width > 1, frame.height > 1,
              frame.origin.x.isFinite, frame.origin.y.isFinite else { return }
        let spot = TutorialSpot(frame: frame, chrome: chrome)
        if store.tutorialSpots[step.rawValue] != spot {
            store.tutorialSpots[step.rawValue] = spot
        }
    }
}

struct AppTutorialOverlay: View {
    var step: AppTutorialStep
    var onNext: () -> Void
    var onSkip: () -> Void
    @Environment(JournalStore.self) private var store
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var calloutHeight: CGFloat = 220

    private var emptyProtocol: Bool { store.journal.protocolPeptides.isEmpty }
    private var emptyVault: Bool { store.journal.vault.isEmpty }
    private var displayTitle: String {
        if step == .shelf && emptyVault { return "Add your first vial" }
        if step == .entry && emptyProtocol { return "Add your first peptide" }
        return step.title
    }
    private var displayMessage: String {
        if step == .shelf && emptyVault {
            return "Enter its label amount and lot, then link each dose to the vial it came from."
        }
        if step == .entry && emptyProtocol {
            return "Enter its name and the schedule you’ve chosen. Each dose then shows up here, ready to log in one tap."
        }
        return step.message
    }

    var body: some View {
        GeometryReader { geo in
            let spot = resolvedSpot(in: geo)
            let calloutTop = calloutTopY(hole: spot?.frame, in: geo)

            ZStack(alignment: .topLeading) {
                SpotlightMask(frame: spot?.frame, chrome: spot?.chrome)
                    .allowsHitTesting(true)

                if let spot {
                    spot.chrome.stroke(in: spot.frame.size)
                        .position(x: spot.frame.midX, y: spot.frame.midY)
                        .allowsHitTesting(false)
                }

                // Same 20pt content inset as Daybook scroll columns so the
                // callout lines up with dose / lot cards instead of floating off-axis.
                callout
                    .fixedSize(horizontal: false, vertical: true)
                    .background {
                        GeometryReader { calloutGeo in
                            Color.clear
                                .onAppear { calloutHeight = calloutGeo.size.height }
                                .onChange(of: calloutGeo.size) { _, size in
                                    calloutHeight = size.height
                                }
                        }
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .offset(y: calloutTop)
                    .allowsHitTesting(true)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tutorial.overlay")
        .animation(reduceMotion ? nil : DaybookMotion.inOut(0.24), value: step)
        .animation(reduceMotion ? nil : DaybookMotion.inOut(0.18), value: store.tutorialSpots[step.rawValue])
    }

    /// Convert a global spot into this overlay’s local coordinates using the
    /// overlay’s own global origin (works with or without ignoresSafeArea).
    /// Exact bounds — no outset — so the cutout matches `daybookCard` chrome.
    private func resolvedSpot(in geo: GeometryProxy) -> TutorialSpot? {
        guard let spot = store.tutorialSpots[step.rawValue],
              spot.frame.width > 1, spot.frame.height > 1,
              spot.frame.origin.x.isFinite, spot.frame.origin.y.isFinite else {
            return nil
        }
        let container = geo.frame(in: .global)
        // Prefer a pure origin delta — do not rescale; size stays the measured chrome.
        var local = spot.frame.offsetBy(dx: -container.minX, dy: -container.minY)
        // Guard against sub-pixel drift from display scale.
        local.origin.x = local.origin.x.rounded(.toNearestOrAwayFromZero)
        local.origin.y = local.origin.y.rounded(.toNearestOrAwayFromZero)
        local.size.width = local.size.width.rounded(.toNearestOrAwayFromZero)
        local.size.height = local.size.height.rounded(.toNearestOrAwayFromZero)
        let bounds = CGRect(origin: .zero, size: geo.size)
        let clipped = local.intersection(bounds)
        guard !clipped.isNull, clipped.width > 10, clipped.height > 10 else { return nil }
        // Reject badly clipped frames (e.g. mid tab-switch) instead of drawing a sliver.
        guard clipped.width >= spot.frame.width * 0.85,
              clipped.height >= spot.frame.height * 0.85 else { return nil }
        return TutorialSpot(frame: clipped, chrome: spot.chrome)
    }

    /// Keep the callout fully on-screen and clear of the highlighted chrome.
    private func calloutTopY(hole: CGRect?, in geo: GeometryProxy) -> CGFloat {
        let safeTop = max(geo.safeAreaInsets.top, 0) + 16
        let safeBottom = max(geo.safeAreaInsets.bottom, 0) + 16
        let height = max(calloutHeight, 1)
        let maxTop = max(safeTop, geo.size.height - safeBottom - height)

        guard let hole else {
            let centered = (geo.size.height - height) / 2
            return min(max(centered, safeTop), maxTop)
        }

        let gap: CGFloat = 24
        let belowTop = hole.maxY + gap
        let aboveTop = hole.minY - gap - height
        let fitsBelow = belowTop + height <= geo.size.height - safeBottom
        let fitsAbove = aboveTop >= safeTop

        if fitsBelow {
            return min(belowTop, maxTop)
        }
        if fitsAbove {
            return max(aboveTop, safeTop)
        }
        let spaceBelow = geo.size.height - safeBottom - hole.maxY
        let spaceAbove = hole.minY - safeTop
        if spaceBelow >= spaceAbove {
            return min(max(belowTop, safeTop), maxTop)
        }
        return min(max(aboveTop, safeTop), maxTop)
    }

    private var callout: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(step.rawValue + 1) of \(AppTutorialStep.allCases.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Daybook.muted)
            Text(displayTitle)
                .font(.title3.weight(.bold))
                .foregroundStyle(Daybook.ink)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            Text(displayMessage)
                .font(.subheadline)
                .foregroundStyle(Daybook.muted)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            HStack(spacing: 12) {
                Button("Skip") {
                    store.selectedTab = 0
                    onSkip()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Daybook.muted)
                .frame(minHeight: 44)
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("tutorial.skip")
                Spacer(minLength: 8)
                Button(step == .week ? "Done" : "Next") {
                    if step == .week {
                        store.selectedTab = 0
                    }
                    onNext()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Daybook.onCobalt)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(Daybook.action, in: Capsule())
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("tutorial.next")
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Daybook.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Daybook.shade.opacity(0.22), radius: 16, y: 8)
    }
}

/// Dims the screen with a soft cut-out that follows the target’s real chrome.
private struct SpotlightMask: View {
    var frame: CGRect?
    var chrome: TutorialChrome?

    var body: some View {
        Canvas { context, size in
            var path = Path(CGRect(origin: .zero, size: size))
            if let frame, let chrome {
                path.addPath(chrome.path(in: frame))
            }
            context.fill(path, with: .color(.black.opacity(0.58)), style: FillStyle(eoFill: true))
        }
    }
}
