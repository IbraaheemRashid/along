import SwiftUI

/// The coloured card that opens a peptide, vial or bottle page: facts on the
/// left, the object itself on the right.
struct DetailHero<Facts: View, Art: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var rgb: (red: Double, green: Double, blue: Double)
    @ViewBuilder var facts: Facts
    @ViewBuilder var art: Art

    private func shade(_ amount: Double) -> Color {
        Color(red: rgb.red * amount, green: rgb.green * amount, blue: rgb.blue * amount)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DaybookChrome.hero, style: .continuous)
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) { facts }
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize {
                art.shadow(color: .black.opacity(0.28), radius: 12, x: -4, y: 10).padding(.trailing, 6)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            shape.fill(LinearGradient(colors: [shade(0.80), shade(0.52)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { PostmarkWaves().stroke(.white.opacity(0.10), lineWidth: 2).clipShape(shape) }
                .shadow(color: shade(0.5).opacity(0.25), radius: 16, y: 8)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Icon and text lines on a coloured hero.
struct HeroLineStyle: LabelStyle {
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth: CGFloat = 16
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            configuration.icon.font(.caption.weight(.semibold)).frame(width: iconWidth).opacity(0.85)
            configuration.title.font(.subheadline.weight(.medium)).monospacedDigit()
        }
        .foregroundStyle(.white.opacity(0.94))
    }
}

/// One of the two or three things you can do with the item on the page.
struct AppActionTile: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var symbol: String
    var primary = false
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            // Tiles become full-width rows at large text, with the symbol beside its title.
            let isLarge = typeSize.isAccessibilitySize
            let layout = isLarge ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 6))
            layout {
                Image(systemName: symbol).font(.body.weight(.bold)).foregroundStyle(primary ? Daybook.onCobalt : Daybook.cobalt)
                    .frame(height: isLarge ? nil : 22)
                Text(title).font(.footnote.weight(.semibold)).foregroundStyle(primary ? Daybook.onCobalt : Daybook.ink)
                    .lineLimit(isLarge ? nil : 1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, isLarge ? 16 : 6).padding(.vertical, isLarge ? 10 : 0)
            .frame(maxWidth: .infinity, minHeight: 64)
            .daybookCard(fill: primary ? Daybook.action : Daybook.surface, raised: false, radius: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// A row of action tiles; a column at accessibility text sizes.
struct AppActionRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var content: Content
    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout { content }
    }
}
