import SwiftUI

private struct AlongForcedReducedMotion: EnvironmentKey {
    static let defaultValue = false
}
extension EnvironmentValues {
    var alongForcedReducedMotion: Bool {
        get { self[AlongForcedReducedMotion.self] }
        set { self[AlongForcedReducedMotion.self] = newValue }
    }
    var alongReducedMotion: Bool { accessibilityReduceMotion || alongForcedReducedMotion }
}

enum Theme {
    static let paper = Daybook.paper
    static let card = Daybook.surface
    static let softAccent = Daybook.sage
    static let softApricot = Daybook.sage
    static let plum = Daybook.cobalt
    static let accent = Daybook.cobalt
    static let sage = Daybook.sage
    static let gold = Daybook.cobalt
    static let peach = Daybook.cobalt
    static let lilac = Daybook.sage
    static let ink = Daybook.ink
    static let secondaryInk = Daybook.muted
    static let line = Daybook.edge
}
private struct AlongTitle: ViewModifier {
    @ScaledMetric private var size: CGFloat
    init(_ size: CGFloat) { _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle) }
    func body(content: Content) -> some View { content.font(.system(size: size, weight: .medium, design: .serif)) }
}
extension View {
    func alongTitle(_ size: CGFloat = 34) -> some View { modifier(AlongTitle(size)) }
}
struct PrimaryButton: View {
    var title: String
    var symbol = "arrow.right"
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) { Text(title).font(.system(.headline, design: .rounded)).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 8); Image(systemName: symbol).font(.headline) }
                .padding(.horizontal, 22).padding(.vertical, 16).frame(minHeight: 56).foregroundStyle(Daybook.onCobalt)
                .background(Theme.plum, in: RoundedRectangle(cornerRadius: 19))
        }.buttonStyle(SetupPressStyle())
    }
}
struct Pill: View {
    var text: String
    var symbol: String?
    var body: some View {
        HStack(spacing: 5) { if let symbol { Image(systemName: symbol) }; Text(text) }
            .font(.caption.weight(.medium)).padding(.horizontal, 11).padding(.vertical, 7)
            .foregroundStyle(Theme.accent).background(Theme.softAccent, in: Capsule())
    }
}
struct DemoBadge: View {
    @Environment(JournalStore.self) private var store
    var body: some View {
        Text(store.journal.hasSampleData ? "SAMPLE JOURNEY" : store.journal.isDesignPreview == true ? "DESIGN PREVIEW" : "ON THIS DEVICE")
            .font(.system(size: 9, weight: .bold, design: .rounded)).tracking(1.1)
            .padding(.horizontal, 9).padding(.vertical, 6).foregroundStyle(Theme.accent)
            .background(Theme.lilac.opacity(0.35), in: Capsule())
    }
}
struct SectionLabel: View {
    var title: String
    var subtitle: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(.title3, design: .rounded, weight: .semibold))
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(Theme.secondaryInk) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
struct CardModifier: ViewModifier {
    var padding: CGFloat
    func body(content: Content) -> some View {
        content.padding(padding).background(Theme.card, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Theme.line, lineWidth: 1))
    }
}
extension View {
    func card(padding: CGFloat = 20) -> some View { modifier(CardModifier(padding: padding)) }
    func pageBackground() -> some View { background(Theme.paper) }
}
struct QuietEmpty: View {
    var symbol: String
    var title: String
    var detail: String
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 28)).foregroundStyle(Theme.accent).frame(width: 68, height: 68).background(Theme.lilac.opacity(0.4), in: Circle())
            Text(title).font(.system(.title3, design: .rounded, weight: .semibold))
            Text(detail).font(.subheadline).foregroundStyle(Theme.secondaryInk).multilineTextAlignment(.center)
        }.padding(10).frame(maxWidth: .infinity).card()
    }
}

struct AlongIcon: View {
    var symbol: String
    var apricot = false
    var body: some View {
        Image(systemName: symbol).font(.system(.title3, design: .rounded))
            .foregroundStyle(Theme.accent).frame(width: 44, height: 44)
            .background(apricot ? Theme.softApricot : Theme.softAccent, in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

struct AlongField: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(18).background(Theme.card, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.line))
    }
}
extension View {
    func alongField() -> some View { modifier(AlongField()) }
    func alongList() -> some View { scrollContentBackground(.hidden).background(Theme.paper) }
}

struct AlongSection<Content: View>: View {
    var title: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(.headline, design: .rounded)).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 14, content: content)
                .frame(maxWidth: .infinity, alignment: .leading).card(padding: 18)
        }
    }
}

struct SettingsAction: View {
    var title: String
    var symbol: String
    var destructive = false
    var action: () -> Void
    var body: some View {
        Button(role: destructive ? .destructive : nil, action: action) {
            HStack(spacing: 12) {
                AlongIcon(symbol: symbol, apricot: true)
                Text(title).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption)
            }.frame(minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(SetupPressStyle()).accessibilityLabel(title)
    }
}
