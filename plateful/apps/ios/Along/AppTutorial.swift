import SwiftUI

/// First-run coach marks after onboarding. Snappy, not a feature dump.
enum AppTutorialStep: Int, CaseIterable, Identifiable {
    case today, logDose, progress, settings
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .today: "Your day lives here"
        case .logDose: "Log each dose in one tap"
        case .progress: "See the pattern over time"
        case .settings: "Protocol & account"
        }
    }

    var message: String {
        switch self {
        case .today: "Today shows what’s due. Open a dose to record amount, time and an optional pin site."
        case .logDose: "Use + for an extra dose, or tap a row to mark it taken. Sites help you review rotation later."
        case .progress: "Marks, the calendar and pin-site history build from what you log — nothing is guessed."
        case .settings: "Edit peptides, reminders and account sync from Settings whenever you need."
        }
    }

    var tab: Int {
        switch self {
        case .today, .logDose: 0
        case .progress: 1
        case .settings: 3
        }
    }

    /// Approximate highlight in the root coordinate space (tab bar at bottom).
    func spotlight(in size: CGSize) -> CGRect {
        let pad: CGFloat = 12
        let tabW = size.width / 4
        switch self {
        case .today:
            return CGRect(x: pad, y: 100, width: size.width - pad * 2, height: 168)
        case .logDose:
            let side: CGFloat = 72
            return CGRect(x: size.width - side - 16, y: size.height - 168, width: side, height: side)
        case .progress:
            return CGRect(x: tabW + 6, y: size.height - 78, width: tabW - 12, height: 54)
        case .settings:
            return CGRect(x: tabW * 3 + 6, y: size.height - 78, width: tabW - 12, height: 54)
        }
    }

    var cardAlignedBottom: Bool {
        switch self {
        case .today: true
        case .logDose, .progress, .settings: false
        }
    }
}

struct AppTutorialOverlay: View {
    var step: AppTutorialStep
    var onNext: () -> Void
    var onSkip: () -> Void
    @Environment(\.alongReducedMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let hole = step.spotlight(in: geo.size)
            ZStack {
                SpotlightMask(hole: hole)
                    .ignoresSafeArea()
                    .allowsHitTesting(true)

                RoundedRectangle(cornerRadius: step == .logDose ? 36 : 22, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
                    .frame(width: hole.width, height: hole.height)
                    .position(x: hole.midX, y: hole.midY)
                    .allowsHitTesting(false)

                VStack {
                    if !step.cardAlignedBottom { Spacer(minLength: 48) }
                    callout
                    if step.cardAlignedBottom { Spacer(minLength: 120) }
                }
                .padding(.horizontal, 20)
                .padding(.top, step.cardAlignedBottom ? 0 : 56)
                .padding(.bottom, step.cardAlignedBottom ? 28 : 0)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tutorial.overlay")
        .animation(reduceMotion ? nil : DaybookMotion.inOut(0.26), value: step)
    }

    private var callout: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(step.rawValue + 1) of \(AppTutorialStep.allCases.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(SetupTheme.muted)
            Text(step.title)
                .font(.title3.weight(.bold))
                .foregroundStyle(SetupTheme.ink)
            Text(step.message)
                .font(.subheadline)
                .foregroundStyle(SetupTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button("Skip") { onSkip() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SetupTheme.muted)
                    .frame(minHeight: 44)
                    .buttonStyle(SetupPressStyle())
                    .accessibilityIdentifier("tutorial.skip")
                Spacer()
                Button(step == .settings ? "Done" : "Next") { onNext() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SetupTheme.inverseInk)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(SetupTheme.ink, in: Capsule())
                    .buttonStyle(SetupPressStyle())
                    .accessibilityIdentifier("tutorial.next")
            }
        }
        .padding(22)
        .frame(maxWidth: 420)
        .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Daybook.shade.opacity(0.22), radius: 16, y: 8)
    }
}

/// Dims the screen with a soft cut-out around the highlighted region.
private struct SpotlightMask: View {
    var hole: CGRect

    var body: some View {
        Canvas { context, size in
            var path = Path(CGRect(origin: .zero, size: size))
            path.addPath(Path(roundedRect: hole, cornerRadius: hole.width == hole.height ? hole.width / 2 : 22))
            context.fill(path, with: .color(.black.opacity(0.58)), style: FillStyle(eoFill: true))
        }
    }
}
