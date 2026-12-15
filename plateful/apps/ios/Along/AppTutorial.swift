import SwiftUI

/// First-run coach marks after onboarding. Starts on the shelf — the lot wedge —
/// then shows where an entry is written and how the week fills in.
enum AppTutorialStep: Int, CaseIterable, Identifiable {
    case shelf, entry, week
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .shelf: "Your vials live here"
        case .entry: "Log which lot you used"
        case .week: "Find a lot in Progress"
        }
    }

    var message: String {
        switch self {
        case .shelf: "This is the shelf. Each lot stays distinct, even when the peptide name is the same."
        case .entry: "When you log a dose, pick the vial it came from. One lot links in one tap; more than one opens the sheet."
        case .week: "Search History by lot or peptide to answer which vial and which day in one place."
        }
    }

    var tab: Int {
        switch self {
        case .shelf: 3
        case .entry: 0
        case .week: 2
        }
    }

    func spotlightCornerRadius(emptyProtocol: Bool) -> CGFloat {
        switch self {
        case .shelf: 22
        case .entry: emptyProtocol ? 22 : 28
        case .week: 24
        }
    }

    func spotlightOutset(emptyProtocol: Bool) -> CGFloat {
        switch self {
        case .entry where !emptyProtocol: 6
        case .week: 6
        default: 8
        }
    }
}

extension View {
    /// Reports a view's live global frame while the first-run tutorial is active so
    /// the spotlight cutout locks pixel-accurately onto the real control.
    func tutorialTarget(_ step: AppTutorialStep) -> some View {
        modifier(TutorialTargetModifier(step: step))
    }
}

private struct TutorialTargetModifier: ViewModifier {
    var step: AppTutorialStep
    @Environment(JournalStore.self) private var store

    private var isTracking: Bool {
        store.journal.hasCompletedAppTutorial != true
    }

    func body(content: Content) -> some View {
        content.background {
            if isTracking {
                GeometryReader { geo in
                    let frame = geo.frame(in: .global)
                    Color.clear
                        .onAppear { record(frame) }
                        .onChange(of: frame) { _, updated in record(updated) }
                }
            }
        }
    }

    private func record(_ frame: CGRect) {
        guard frame.width > 1, frame.height > 1 else { return }
        if store.tutorialFrames[step.rawValue] != frame {
            store.tutorialFrames[step.rawValue] = frame
        }
    }
}

struct AppTutorialOverlay: View {
    var step: AppTutorialStep
    var onNext: () -> Void
    var onSkip: () -> Void
    @Environment(JournalStore.self) private var store
    @Environment(\.alongReducedMotion) private var reduceMotion

    private var emptyProtocol: Bool { store.journal.protocolPeptides.isEmpty }
    private var emptyVault: Bool { store.journal.vault.isEmpty }
    private var displayTitle: String {
        if step == .shelf && emptyVault { return "Add your first vial" }
        if step == .entry && emptyProtocol { return "Add your first peptide" }
        return step.title
    }
    private var displayMessage: String {
        if step == .shelf && emptyVault {
            return "Tap Add to put a vial on the shelf with its label amount and lot. Everything else hangs off that record."
        }
        if step == .entry && emptyProtocol {
            return "Tap Add a peptide to enter what you’re tracking. Once added, use Log dose and choose which vial it came from."
        }
        return step.message
    }
    private var spotlightCornerRadius: CGFloat {
        step.spotlightCornerRadius(emptyProtocol: emptyProtocol)
    }

    var body: some View {
        GeometryReader { geo in
            let container = geo.frame(in: .global)
            let rawHole: CGRect? = store.tutorialFrames[step.rawValue].map { globalRect in
                let outset = step.spotlightOutset(emptyProtocol: emptyProtocol)
                return globalRect
                    .offsetBy(dx: -container.minX, dy: -container.minY)
                    .insetBy(dx: -outset, dy: -outset)
                    .intersection(CGRect(origin: .zero, size: geo.size).insetBy(dx: 4, dy: 4))
            }
            let hole = (rawHole?.isNull == false && (rawHole?.width ?? 0) > 10 && (rawHole?.height ?? 0) > 10) ? rawHole : nil
            let placeCalloutBelow = hole.map { $0.midY <= geo.size.height * 0.52 } ?? true

            ZStack(alignment: .topLeading) {
                SpotlightMask(hole: hole, cornerRadius: spotlightCornerRadius)
                    .allowsHitTesting(true)

                if let hole {
                    RoundedRectangle(cornerRadius: spotlightCornerRadius, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.92), lineWidth: 2)
                        .frame(width: hole.width, height: hole.height)
                        .position(x: hole.midX, y: hole.midY)
                        .allowsHitTesting(false)
                }

                VStack(spacing: 0) {
                    if let hole, placeCalloutBelow {
                        Spacer()
                            .frame(height: min(max(hole.maxY + 20, geo.safeAreaInsets.top + 24), geo.size.height - 260))
                        callout
                        Spacer(minLength: 24)
                    } else if let hole {
                        Spacer(minLength: geo.safeAreaInsets.top + 24)
                        callout
                        Spacer()
                            .frame(height: max(geo.size.height - hole.minY + 20, geo.safeAreaInsets.bottom + 24))
                    } else {
                        Spacer()
                        callout
                        Spacer()
                    }
                }
                .padding(.horizontal, 20)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tutorial.overlay")
        .animation(reduceMotion ? nil : DaybookMotion.inOut(0.24), value: step)
    }

    private var callout: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(step.rawValue + 1) of \(AppTutorialStep.allCases.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Daybook.muted)
            Text(displayTitle)
                .font(.title3.weight(.bold))
                .foregroundStyle(Daybook.ink)
            Text(displayMessage)
                .font(.subheadline)
                .foregroundStyle(Daybook.muted)
                .fixedSize(horizontal: false, vertical: true)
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
                Spacer()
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
                .background(Daybook.cobalt, in: Capsule())
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("tutorial.next")
            }
        }
        .padding(22)
        .frame(maxWidth: 420)
        .background(Daybook.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Daybook.shade.opacity(0.22), radius: 16, y: 8)
    }
}

/// Dims the screen with a soft cut-out around the highlighted region.
private struct SpotlightMask: View {
    var hole: CGRect?
    var cornerRadius: CGFloat = 22

    var body: some View {
        Canvas { context, size in
            var path = Path(CGRect(origin: .zero, size: size))
            if let hole {
                path.addPath(Path(roundedRect: hole, cornerRadius: cornerRadius))
            }
            context.fill(path, with: .color(.black.opacity(0.58)), style: FillStyle(eoFill: true))
        }
    }
}
