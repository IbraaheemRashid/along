import SwiftUI

struct SetupWelcomePage<Actions: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The quieter ways in. They scroll with the page at the largest text sizes
    /// and sit under the main button otherwise.
    @ViewBuilder var actions: Actions

    var body: some View {
        if typeSize.isAccessibilitySize {
            ScrollView {
                VStack(spacing: 20) {
                    SetupWelcomeArt()
                    words
                    actions
                }
                .padding(.horizontal, SetupSpacing.margin).padding(.vertical, 12)
            }
        } else {
            VStack(spacing: 22) {
                SetupWelcomeHero().frame(maxHeight: 460).padding(.horizontal, 4)
                words
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 20)
            .frame(maxWidth: SetupSpacing.maxWidth)
        }
    }

    private var words: some View {
        VStack(spacing: 8) {
            Text("Never wonder\nif you took it").setupTitleFont().foregroundStyle(Daybook.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Log each peptide dose in one tap, with the site and the vial it came from.")
                .font(.body).foregroundStyle(Daybook.muted)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 8)
    }
}

/// The first thing anyone sees: example doses being logged, each with the site
/// on the body and the vial it came from. Built from the app's own pieces, so
/// what it shows is what the app does.
struct SetupWelcomeHero: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var model: BodySceneModel?
    @State private var current = 0
    @State private var stamped = false
    @State private var pinned = 0

    private struct Example {
        let name: String, amount: String, lot: String
        let hour: Int, minute: Int
        let color: PeptideColor
        let fill: Double
        let spot: InjectionSpot?
        let site: String
    }

    private static let examples = [
        Example(name: "BPC-157", amount: "250 mcg", lot: "A2219", hour: 8, minute: 2, color: .green, fill: 0.72,
                spot: InjectionSpot(id: "abdomen.left.lower.2"), site: "Left abdomen"),
        Example(name: "Tirzepatide", amount: "2.5 mg", lot: "TZ-104", hour: 8, minute: 5, color: .blue, fill: 0.55,
                spot: InjectionSpot(id: "flank.right.2"), site: "Right love handle"),
        Example(name: "GHK-Cu", amount: "1 mg", lot: "GH-88", hour: 21, minute: 10, color: .pink, fill: 0.84,
                spot: InjectionSpot(id: "dorsoglute.left.2"), site: "Left glute"),
    ]
    private var example: Example { Self.examples[current] }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let roomy = size.height > 300
            VStack(alignment: .leading, spacing: 0) {
                brand
                Spacer(minLength: 0)
                if roomy { vial.padding(.leading, 14).padding(.bottom, 20) }
                doseCard
            }
            .padding(16)
            .frame(width: size.width, height: size.height)
            // The figure is taller than the card, so it sits behind without stretching it.
            .background(alignment: .top) { figure(in: size) }
            .background {
                // Light from behind the figure.
                RadialGradient(colors: [.white.opacity(0.34), .clear], center: UnitPoint(x: 0.68, y: 0.42), startRadius: 4, endRadius: size.height * 0.62)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .background { SetupHeroBackground(radius: 34) }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("An example of Along: BPC-157 logged at 8:02, 250 mcg, left abdomen, from vial lot A2219.")
        .task { await play() }
    }

    private var brand: some View {
        HStack(spacing: 9) {
            AlongMark(size: 34).overlay { RoundedRectangle(cornerRadius: 34 * 0.225, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 1) }
            Text("Along").font(.title3.weight(.bold)).tracking(-0.3)
            Spacer()
            Text("Example").font(.caption.weight(.bold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.white.opacity(0.18), in: Capsule())
        }
        .foregroundStyle(.white)
    }

    // MARK: The body

    /// Taller than the card, so the figure fills it from head to knee.
    @ViewBuilder private func figure(in size: CGSize) -> some View {
        let height = size.height * 1.42
        ZStack {
            if let model, model.isAvailable {
                BodySceneView(model: model, background: .clear) { _ in }
                    .allowsHitTesting(false)
                pins(on: model)
                    .opacity(model.isAnimating ? 0 : 1)
                    .animation(.easeOut(duration: 0.18), value: model.isAnimating)
            }
        }
        .frame(width: size.width * 0.86, height: height)
        .offset(x: size.width * 0.18, y: size.height * 0.02)
        .transition(.opacity)
    }

    private func pins(on model: BodySceneModel) -> some View {
        ZStack {
            ForEach(0..<pinned, id: \.self) { index in
                let item = Self.examples[index]
                if let spot = item.spot, let point = model.spotPoint(spot) {
                    PinDrop(color: item.color, latest: index == pinned - 1).position(point)
                }
            }
        }
    }

    // MARK: The vial and the dose

    private var vial: some View {
        ZStack(alignment: .bottomLeading) {
            VialDrawing(fraction: example.fill, tint: example.color.cap, monogram: PeptideBadge.monogram(for: example.name))
                .frame(height: 128)
                .rotationEffect(.degrees(-7))
                .shadow(color: .black.opacity(0.28), radius: 12, x: 4, y: 10)
            Text("Lot \(example.lot)").font(.caption.weight(.bold)).monospacedDigit()
                .foregroundStyle(Color(red: 0.08, green: 0.13, blue: 0.13))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.white, in: Capsule())
                .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                .offset(x: 34, y: 8)
        }
        .id(current)
        .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(x: -36, y: 0).combined(with: .opacity), removal: .opacity))
    }

    private var doseCard: some View {
        HStack(spacing: 12) {
            PeptideBadge(name: example.name, color: example.color, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(example.name).font(.headline).foregroundStyle(Color(red: 0.08, green: 0.13, blue: 0.13))
                Text("\(example.amount) · \(example.site)").font(.footnote.weight(.medium)).monospacedDigit()
                    .foregroundStyle(Color(red: 0.35, green: 0.40, blue: 0.39))
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            ZStack {
                Circle().strokeBorder(Color(white: 0.80), lineWidth: 2).frame(width: 34, height: 34).opacity(stamped ? 0 : 1)
                if stamped {
                    DoseStamp(status: .taken, date: Calendar.current.date(bySettingHour: example.hour, minute: example.minute, second: 0, of: .now) ?? .now,
                              ink: Color(red: 0.106, green: 0.463, blue: 0.282))
                        .transition(reduceMotion ? .opacity : .asymmetric(insertion: .scale(scale: 2).combined(with: .opacity), removal: .opacity))
                }
            }
            .frame(width: 54, height: 54)
        }
        .padding(.leading, 13).padding(.trailing, 11).padding(.vertical, 9)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
        .id(current)
        .transition(.opacity)
    }

    // MARK: Playing it

    private func play() async {
        if model == nil {
            // Let the page draw before the figure is built.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            let built = BodySceneModel()
            built.reduceMotion = reduceMotion
            withAnimation(.easeOut(duration: 0.45)) { model = built }
        }
        guard !reduceMotion else {
            stamped = true
            pinned = 1
            return
        }
        try? await Task.sleep(for: .milliseconds(500))
        while !Task.isCancelled {
            for index in Self.examples.indices {
                withAnimation(DaybookMotion.out(0.42)) {
                    current = index
                    stamped = false
                    if index == 0 { pinned = 0 }
                }
                if let spot = Self.examples[index].spot { model?.face([spot], animated: true) }
                try? await Task.sleep(for: .seconds(1.05))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(duration: 0.38, bounce: 0.3)) { stamped = true }
                pinned = index + 1
                try? await Task.sleep(for: .seconds(2.2))
                guard !Task.isCancelled else { return }
            }
        }
    }
}

/// A site marker that drops onto the body once.
private struct PinDrop: View {
    var color: PeptideColor
    var latest: Bool
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        Circle().fill(color.cap)
            .overlay(Circle().strokeBorder(.white, lineWidth: 3))
            .frame(width: latest ? 26 : 18, height: latest ? 26 : 18)
            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
            .background {
                Circle().stroke(color.cap.opacity(landed ? 0 : 0.7), lineWidth: 3)
                    .scaleEffect(landed ? 2.6 : 0.8)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.9), value: landed)
            }
            .scaleEffect(landed || reduceMotion ? 1 : 0.2)
            .animation(reduceMotion ? nil : .spring(duration: 0.42, bounce: 0.45), value: landed)
            .onAppear { landed = true }
    }
}

/// The cobalt behind every illustrated setup card.
struct SetupHeroBackground: View {
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = DaybookChrome.hero
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(Daybook.hero(scheme))
            .overlay { PostmarkWaves().stroke(.white.opacity(0.10), lineWidth: 2).clipShape(shape) }
            .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 1) }
            .shadow(color: Color(red: 0.09, green: 0.21, blue: 0.67).opacity(scheme == .dark ? 0 : 0.28), radius: 18, y: 10)
    }
}

/// A still version for the largest text sizes, where words need the room.
struct SetupWelcomeArt: View {
    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            VialDrawing(fraction: 0.72, tint: PeptideColor.green.cap, monogram: "BP").frame(height: 104).rotationEffect(.degrees(-7))
            VialDrawing(fraction: 0.55, tint: PeptideColor.blue.cap, monogram: "TI").frame(height: 126)
            VialDrawing(fraction: 0.84, tint: PeptideColor.pink.cap, monogram: "GH").frame(height: 104).rotationEffect(.degrees(7))
        }
        .shadow(color: .black.opacity(0.22), radius: 10, y: 8)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .background { SetupHeroBackground() }
        .accessibilityHidden(true)
    }
}
