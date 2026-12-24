import SwiftUI

// MARK: - A dose to practise on

/// Logging works here exactly as it does on Today, on an example that is never saved.
struct SetupTryCard: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var loggedAt: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            dose
            week
        }
        .sensoryFeedback(.success, trigger: loggedAt) { _, new in new != nil }
    }

    private var dose: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text.caps("Example dose").font(.caption.weight(.bold)).tracking(1).foregroundStyle(.white.opacity(0.8))
                    Text("BPC-157").font(.title.weight(.bold)).tracking(-0.4)
                    Text("250 mcg").font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.92))
                    Label(loggedAt.map { "Logged at \($0.formatted(date: .omitted, time: .shortened))" } ?? "Not logged yet",
                          systemImage: loggedAt == nil ? "clock.fill" : "checkmark.circle.fill")
                        .labelStyle(HeroLineStyle())
                        .contentTransition(.opacity)
                        .padding(.top, 6)
                }
                .foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize {
                    ZStack {
                        VialDrawing(fraction: 0.72, tint: PeptideColor.green.cap, monogram: "BP")
                            .frame(height: 132).rotationEffect(.degrees(7))
                            .shadow(color: .black.opacity(0.25), radius: 12, x: -4, y: 10)
                            .opacity(loggedAt == nil ? 1 : 0)
                        if let loggedAt {
                            DoseStamp(status: .taken, date: loggedAt, size: 120, ink: .white, rim: "Along · Example")
                                .stampLanding(fresh: true)
                        }
                    }
                    .frame(width: 124, height: 132)
                }
            }
            Button {
                withAnimation(reduceMotion ? nil : DaybookMotion.out(0.22)) { loggedAt = loggedAt == nil ? .now : nil }
            } label: {
                Label(loggedAt == nil ? "Log dose" : "Undo", systemImage: loggedAt == nil ? "checkmark" : "arrow.uturn.backward")
                    .labelStyle(TightLabelStyle())
                    .font(.body.weight(.bold))
                    .foregroundStyle(loggedAt == nil ? Color(red: 0.10, green: 0.23, blue: 0.70) : .white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(loggedAt == nil ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.18)), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("setup.example.try")
            .accessibilityHint("Practises logging. Nothing is saved.")
        }
        .padding(20)
        .background { SetupHeroBackground() }
    }

    /// The example fills today's ring the way a real log does.
    private var week: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("This week").font(.headline).foregroundStyle(Daybook.ink)
                Spacer()
                Text(loggedAt == nil ? "4 of 5 doses" : "5 of 5 doses").font(.footnote.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(loggedAt == nil ? Daybook.muted : Daybook.leaf).contentTransition(.numericText())
            }
            HStack(spacing: 0) {
                ForEach(Self.week, id: \.offset) { day in
                    let fraction: Double? = day.offset == 0 ? (loggedAt == nil ? 0 : 1) : day.logged ? 1 : nil
                    VStack(spacing: 7) {
                        Text(day.letter).font(.caption.weight(.bold)).foregroundStyle(day.offset == 0 ? Daybook.cobalt : Daybook.muted)
                        DoseRing(fraction: fraction, lineWidth: 3.5, tint: Daybook.leaf) {
                            if fraction == 1 { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Daybook.leaf) }
                        }
                        .frame(width: 32, height: 32)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .padding(18)
        .daybookCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(loggedAt == nil ? "Example week. 4 of 5 doses logged." : "Example week. 5 of 5 doses logged.")
    }

    private static var week: [(offset: Int, letter: String, logged: Bool)] {
        (-6...0).map { offset in
            let date = Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now
            return (offset, date.formatted(.dateTime.weekday(.narrow)), [-6, -4, -3, -1].contains(offset))
        }
    }
}

// MARK: - Confirmation pages

/// A postmark lands, then the words. Heading and details line up across every
/// page that uses it.
struct SetupSummaryPage<Rows: View>: View {
    let symbol: String
    let rim: String
    let title: Text
    let subtitle: String
    let identifier: String
    var showsUsageChoice = false
    @ViewBuilder var rows: () -> Rows

    var body: some View {
        SetupScrollPage {
            VStack(spacing: SetupSpacing.section) {
                SetupPostmark(symbol: symbol, rim: rim)
                SetupHeading(title: title, subtitle: subtitle, centered: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(identifier)
                VStack(alignment: .leading, spacing: 0) { rows() }
                    .padding(.horizontal, 16).padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .daybookCard()
                if showsUsageChoice { UsageAnalyticsToggle() }
            }
        }
    }
}

struct SetupSummaryRow: View {
    let symbol: String
    let title: String
    let detail: String
    var first: Bool

    init(_ symbol: String, _ title: String, _ detail: String, first: Bool = false) {
        self.symbol = symbol
        self.title = title
        self.detail = detail
        self.first = first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !first { Divider().overlay(Daybook.edge).padding(.leading, 54) }
            HStack(alignment: .top, spacing: 14) {
                SetupIconTile(symbol: symbol, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Text(detail).font(.subheadline).foregroundStyle(Daybook.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 14)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A cancelled stamp: the ring, its symbol and the wavy lines beside it.
struct SetupPostmark: View {
    let symbol: String
    let rim: String
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var landed = false

    var body: some View {
        let size: CGFloat = typeSize.isAccessibilitySize ? 116 : 160
        let settled = landed || reduceMotion
        HStack(spacing: size * 0.02) {
            EmblemStamp(symbol: symbol, rim: rim, size: size)
                .scaleEffect(settled ? 1 : 1.9)
                .opacity(settled ? 1 : 0)
            CancellationLines()
                .stroke(Daybook.cobalt.opacity(0.5), style: StrokeStyle(lineWidth: size * 0.02, lineCap: .round))
                .frame(width: size * 0.72, height: size * 0.44)
                .mask(alignment: .leading) { Rectangle().scaleEffect(x: settled ? 1 : 0, anchor: .leading) }
        }
        .rotationEffect(.degrees(-8))
        .frame(maxWidth: .infinity)
        .frame(height: size + 8)
        .animation(reduceMotion ? nil : .spring(duration: 0.42, bounce: 0.24), value: landed)
        .sensoryFeedback(.impact(weight: .medium), trigger: landed)
        .accessibilityHidden(true)
        .onAppear { landed = true }
    }
}

/// The bars that cancel a stamp, five waves deep.
private struct CancellationLines: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            let rows = 5, wave = rect.width / 3
            for row in 0..<rows {
                let y = rect.minY + rect.height * CGFloat(row) / CGFloat(rows - 1)
                path.move(to: CGPoint(x: rect.minX, y: y))
                for index in 0..<3 {
                    let x = rect.minX + wave * CGFloat(index)
                    path.addCurve(to: CGPoint(x: x + wave, y: y),
                                  control1: CGPoint(x: x + wave * 0.35, y: y - rect.height * 0.13),
                                  control2: CGPoint(x: x + wave * 0.65, y: y + rect.height * 0.13))
                }
            }
        }
    }
}

// MARK: - The shelf

/// The peptides chosen so far, each as a vial in the colour it will have in the app.
struct SetupShelf: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    var peptides: [TrackedPeptide]

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                let count = CGFloat(max(peptides.count, 3))
                let gap: CGFloat = peptides.count > 7 ? 4 : 14
                let width = min(50, (proxy.size.width - gap * (count - 1)) / count)
                HStack(alignment: .bottom, spacing: gap) {
                    if peptides.isEmpty {
                        ForEach(0..<3, id: \.self) { _ in ghost.frame(width: width, height: width / VialDrawing.ratio) }
                    } else {
                        ForEach(peptides, id: \.name) { peptide in
                            VialDrawing(fraction: 0.7, tint: peptide.displayColor.cap, monogram: PeptideBadge.monogram(for: peptide.name))
                                .frame(width: width, height: width / VialDrawing.ratio)
                                .shadow(color: .black.opacity(0.22), radius: 6, y: 4)
                                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(y: -34).combined(with: .opacity),
                                                                                  removal: .scale(scale: 0.6, anchor: .bottom).combined(with: .opacity)))
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: 96)
            Capsule().fill(.white.opacity(0.42)).frame(height: 4)
            Text(caption).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.94))
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1).multilineTextAlignment(.center).padding(.top, 11)
                .contentTransition(.opacity)
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 14)
        .background { SetupHeroBackground() }
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.28), value: peptides.map(\.name))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(peptides.isEmpty ? "Nothing chosen yet" : "\(peptides.count) chosen: \(peptides.map(\.name).joined(separator: ", "))")
        .accessibilityIdentifier("setup.compounds.count")
    }

    private var caption: String {
        switch peptides.count {
        case 0: "Pick one below and it lands here"
        case 1...3: peptides.map(\.name).joined(separator: ", ")
        default: "\(peptides.count) peptides"
        }
    }

    private var ghost: some View {
        Canvas { context, size in
            let scale = size.width / 100
            context.scaleBy(x: scale, y: scale)
            context.stroke(VaultArt.vialBody, with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [7, 7]))
            context.stroke(Path(roundedRect: CGRect(x: 21, y: 6, width: 58, height: 22), cornerRadius: 6), with: .color(.white.opacity(0.5)),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [7, 7]))
        }
    }
}

/// A small entrance for the page that responds to a choice. Never holds up Continue.
struct DaybookReveal<Content: View>: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var shown = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 8)
            .animation(reduceMotion ? nil : DaybookMotion.out(0.24), value: shown)
            .onAppear { shown = true }
    }
}
