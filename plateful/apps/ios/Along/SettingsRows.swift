import SwiftUI

/// A titled card of settings rows, with an optional line of help under it.
struct SettingsGroup<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { AppSectionTitle(title: title) }
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .daybookCard()
            if let footer {
                Text(footer).font(.footnote).foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
            }
        }
    }
}

/// The look shared by every row: icon tile, title, and whatever sits at the end.
/// Rows draw their own top rule, so the first one in a card passes `first`.
struct SettingsLine<Accessory: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var tile: CGFloat = 32
    var title: String
    /// A second line, only when the row has something worth explaining.
    var detail: String? = nil
    var symbol: String
    var first = false
    var destructive = false
    /// Stays at the end of the row even when large text moves the rest below.
    var endSymbol: String? = nil
    /// Kept on one line: wrapping puts a hyphen into an email address that isn't part of it.
    var isAddress = false
    @ViewBuilder var accessory: Accessory

    var body: some View {
        let side = min(tile, 48)
        let stacked = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: 0) {
            if !first { SettingsRule() }
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
            HStack(spacing: 7) {
                layout {
                    HStack(spacing: 12) {
                        Image(systemName: symbol).font(.system(size: side * 0.46, weight: .semibold))
                            .foregroundStyle(destructive ? Color.red : Daybook.cobalt)
                            .frame(width: side, height: side)
                            .background(destructive ? Color.red.opacity(0.10) : Daybook.tint, in: RoundedRectangle(cornerRadius: side * 0.3, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).font(.body.weight(.medium)).foregroundStyle(destructive ? Color.red : Daybook.ink)
                                .lineLimit(isAddress ? 1 : nil).truncationMode(.middle).minimumScaleFactor(isAddress ? 0.7 : 1)
                            if let detail {
                                Text(detail).font(.footnote).foregroundStyle(Daybook.muted)
                            }
                        }
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    if !stacked { Spacer(minLength: 0) }
                    accessory
                }
                if let endSymbol {
                    if stacked { Spacer(minLength: 0) }
                    Image(systemName: endSymbol).font(.footnote.weight(.semibold)).foregroundStyle(Daybook.muted.opacity(0.7))
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // The width is worth more to the title.
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        }
        .contentShape(Rectangle())
    }
}

/// The hairline between rows, starting where the titles do.
struct SettingsRule: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var tile: CGFloat = 32
    var body: some View {
        Divider().overlay(Daybook.edge).padding(.leading, typeSize.isAccessibilitySize ? 0 : min(tile, 48) + 12)
    }
}

/// A short state such as "On".
struct SettingsValue: View {
    var text: String?
    var body: some View {
        if let text {
            Text(text).font(.subheadline).foregroundStyle(Daybook.muted).multilineTextAlignment(.trailing).lineLimit(2)
        }
    }
}

struct SettingsButton: View {
    var title: String
    var detail: String? = nil
    var value: String? = nil
    var symbol: String
    var first = false
    var destructive = false
    var chevron = true
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button(role: destructive ? .destructive : nil, action: action) {
            SettingsLine(title: title, detail: detail, symbol: symbol, first: first, destructive: destructive, endSymbol: chevron ? "chevron.right" : nil) {
                SettingsValue(text: value)
            }
        }
        .buttonStyle(SettingsPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

struct SettingsLink<Destination: View>: View {
    var title: String
    var detail: String? = nil
    var value: String? = nil
    var symbol: String
    var first = false
    var identifier: String
    @ViewBuilder var destination: Destination

    var body: some View {
        NavigationLink { destination } label: {
            SettingsLine(title: title, detail: detail, symbol: symbol, first: first, endSymbol: "chevron.right") { SettingsValue(text: value) }
        }
        .buttonStyle(SettingsPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

struct SettingsToggle: View {
    var title: String
    var detail: String? = nil
    var symbol: String
    var first = false
    var identifier: String
    @Binding var isOn: Bool

    var body: some View {
        VStack(spacing: 0) {
            // The rule runs under the switch too, so it sits outside the label.
            if !first { SettingsRule() }
            Toggle(isOn: $isOn) {
                SettingsLine(title: title, detail: detail, symbol: symbol, first: true) { EmptyView() }
            }
            .tint(Daybook.action)
            .accessibilityIdentifier(identifier)
        }
    }
}

/// Rows dim when pressed. Scaling a full-width row inside a card looks broken.
struct SettingsPressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(!isEnabled ? 0.5 : configuration.isPressed ? 0.55 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
