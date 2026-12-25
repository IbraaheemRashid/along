import SwiftUI

/// First-run setup uses the same Daybook paper, ink and cobalt as the rest of Along.
enum SetupTheme {
    static let surface = Daybook.surface
    static let ink = Daybook.ink
    static let inverseInk = Daybook.onCobalt
    static let muted = Daybook.muted
    static let tile = Daybook.well
    static let iconTile = Daybook.well
    static let border = Daybook.edge
    static let disabled = Daybook.well
    static let highlight = Daybook.cobalt
    static let success = Daybook.leaf
}

private struct SetupTitleFont: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 32
    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: .bold)).tracking(-0.5)
    }
}

extension View {
    func setupTitleFont() -> some View { modifier(SetupTitleFont()) }
}

enum SetupSpacing {
    static let margin: CGFloat = 24
    static let maxWidth: CGFloat = 560
    static let top: CGFloat = 20
    static let section: CGFloat = 24
    static let row: CGFloat = 12
}

struct SetupHeading: View {
    let title: Text
    let subtitle: String?
    let centered: Bool

    init(title: String, subtitle: String? = nil, centered: Bool = false) {
        self.init(title: Text(title), subtitle: subtitle, centered: centered)
    }

    init(title: Text, subtitle: String?, centered: Bool) {
        self.title = title
        self.subtitle = subtitle
        self.centered = centered
    }

    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 10) {
            title.setupTitleFont().foregroundStyle(SetupTheme.ink)
                .multilineTextAlignment(centered ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle).font(.body).foregroundStyle(SetupTheme.muted)
                    .multilineTextAlignment(centered ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }
}

struct SetupIconTile: View {
    var symbol: String
    var size: CGFloat = 44
    var selected = false
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(selected ? Daybook.onCobalt : Daybook.cobalt)
            .frame(width: size, height: size)
            .background(selected ? Daybook.action : Daybook.tint, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Radio for one answer, check for several, so the difference shows before tapping.
private struct SetupIndicator: View {
    var selected: Bool
    var multiple: Bool
    var body: some View {
        ZStack {
            if selected {
                Circle().fill(Daybook.action)
                if multiple { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Daybook.onCobalt) }
                else { Circle().fill(Daybook.onCobalt).frame(width: 9, height: 9) }
            } else {
                Circle().strokeBorder(Daybook.muted.opacity(0.38), lineWidth: 1.6)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

private struct SetupAnswerSurface: ViewModifier {
    @Environment(\.alongReducedMotion) private var reduceMotion
    var selected: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: DaybookChrome.doseRow, style: .continuous)
        content
            .daybookCard(fill: selected ? Daybook.tint : Daybook.surface, raised: !selected, radius: DaybookChrome.doseRow)
            .overlay { shape.strokeBorder(Daybook.cobalt, lineWidth: 2).opacity(selected ? 1 : 0) }
            .contentShape(shape)
            .animation(reduceMotion ? nil : DaybookMotion.out(0.16), value: selected)
    }
}

/// A full-width answer.
struct SetupOptionRow: View {
    var title: String
    var detail: String?
    var symbol: String?
    var selected: Bool
    var multiple = false
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let symbol { SetupIconTile(symbol: symbol, selected: selected) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                    if let detail { Text(detail).font(.subheadline).foregroundStyle(Daybook.muted) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                SetupIndicator(selected: selected, multiple: multiple)
            }
            .padding(.horizontal, 14).padding(.vertical, detail == nil ? 10 : 13)
            .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
            .modifier(SetupAnswerSurface(selected: selected))
        }
        .buttonStyle(SetupPressStyle())
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A square answer for short lists that read well side by side. Rows at accessibility sizes.
struct SetupOptionTile: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var symbol: String
    var selected: Bool
    var identifier: String
    var action: () -> Void

    var body: some View {
        if typeSize.isAccessibilitySize {
            SetupOptionRow(title: title, symbol: symbol, selected: selected, multiple: true, identifier: identifier, action: action)
        } else {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top) {
                        SetupIconTile(symbol: symbol, selected: selected)
                        Spacer(minLength: 4)
                        SetupIndicator(selected: selected, multiple: true)
                    }
                    // Non-breaking hyphens keep words such as "anti-ageing" whole.
                    Text(title.replacingOccurrences(of: "-", with: "\u{2011}")).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                        .multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, minHeight: 42, alignment: .bottomLeading)
                }
                .padding(14)
                .modifier(SetupAnswerSurface(selected: selected))
            }
            .buttonStyle(SetupPressStyle())
            .sensoryFeedback(.selection, trigger: selected)
            .accessibilityIdentifier(identifier)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

struct SetupPressStyle: ButtonStyle {
    @Environment(\.alongReducedMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1)
            .opacity(reduceMotion && configuration.isPressed ? 0.72 : 1)
            .animation(configuration.isPressed ? DaybookMotion.pressDown : DaybookMotion.pressUp, value: configuration.isPressed)
    }
}

struct SetupPrimaryButton: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    var title: String
    var symbol: String?
    var enabled = true
    var identifier = "setup.continue"
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol).font(.body.weight(.semibold)) }
                Text(title).font(.system(.body, weight: .semibold))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .foregroundStyle(enabled ? Daybook.onCobalt : Daybook.muted.opacity(0.8))
            .frame(maxWidth: .infinity, minHeight: 56)
            // A capsule on one line, a rounded card once large text needs several.
            .background(enabled ? Daybook.action : Daybook.well, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(SetupPressStyle())
        .disabled(!enabled)
        .animation(reduceMotion ? nil : DaybookMotion.out(0.15), value: enabled)
        .accessibilityIdentifier(identifier)
    }
}

struct SetupTextButton: View {
    var title: String
    var identifier: String
    var action: () -> Void
    var body: some View {
        Button(title, action: action)
            .font(.body.weight(.semibold)).foregroundStyle(Daybook.cobalt)
            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            .accessibilityIdentifier(identifier)
    }
}

struct SetupBackButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label("Back", systemImage: "arrow.left")
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(Daybook.ink)
                .frame(width: 44, height: 44)
                .daybookCard(radius: 22)
                .contentShape(Circle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("setup.back")
    }
}

/// Sheet dismiss control. The title stays available to VoiceOver while the control stays icon-only.
struct SheetCloseButton: View {
    var identifier: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label("Close", systemImage: "xmark")
                .labelStyle(.iconOnly)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(SetupTheme.ink)
                .frame(width: 44, height: 44)
                .background(SetupTheme.tile, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

struct SetupProgressBar: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    var progress: Double
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Daybook.well)
                Capsule().fill(Daybook.action).frame(width: max(8, proxy.size.width * progress))
            }
        }
        .frame(height: 6)
        .animation(reduceMotion ? nil : DaybookMotion.out(0.22), value: progress)
        .accessibilityElement().accessibilityLabel("Setup progress").accessibilityValue("\(Int(progress * 100)) percent")
    }
}

/// Two-way unit switch (kg or lb). Same control as every other segmented choice.
struct SetupUnitToggle: View {
    var left: String
    var right: String
    @Binding var isRight: Bool
    var body: some View {
        AppSegmentedPicker(options: [(false, left, left), (true, right, right)], selection: $isRight)
    }
}

/// Password entry with a reveal toggle. UIKit-backed for the same reason as
/// `AlongTextField`, and keeps the typed text when it is hidden again.
struct SetupPasswordField: UIViewRepresentable {
    @Binding var text: String
    var revealed: Bool
    var placeholder: String
    var onSubmit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.smartDashesType = .no
        field.smartQuotesType = .no
        field.smartInsertDeleteType = .no
        field.returnKeyType = .go
        field.isSecureTextEntry = !revealed
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        field.placeholder = placeholder
        if field.text != text { field.text = text }
        guard field.isSecureTextEntry == revealed else { return }
        field.isSecureTextEntry = !revealed
        // A field made secure mid-edit would clear itself on the next key.
        guard !revealed, field.isFirstResponder else { return }
        // Deferred: `insertText` writes the binding, which can't happen mid-update.
        DispatchQueue.main.async {
            guard let current = field.text, !current.isEmpty else { return }
            field.text = ""
            field.insertText(current)
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: SetupPasswordField
        init(_ parent: SetupPasswordField) { self.parent = parent }

        @objc func editingChanged(_ field: UITextField) {
            parent.text = field.text ?? ""
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            parent.onSubmit()
            return false
        }
    }
}

/// Horizontal ruler. `value` is in display units; `anchor` shades the span
/// between a starting value and the current selection.
struct SetupRuler: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var anchor: Double?
    var accessibilityLabel: String
    var unit: String
    @State private var position: Int?
    private let spacing: CGFloat = 9

    private var count: Int { Int(((range.upperBound - range.lowerBound) / step).rounded()) }
    private func index(for value: Double) -> Int { min(count, max(0, Int(((value - range.lowerBound) / step).rounded()))) }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0...count, id: \.self) { tick($0).id($0) }
                }.scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, proxy.size.width / 2 - spacing / 2, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $position, anchor: .center)
            .overlay {
                Capsule().fill(Daybook.cobalt).frame(width: 3, height: 76).allowsHitTesting(false)
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18), .init(color: .black, location: 0.82), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
        }
        .frame(height: 80)
        .onAppear { position = index(for: value) }
        .onChange(of: position) { _, new in
            // Only a scroll writes back, so a typed value between ticks is kept.
            guard let new, new != index(for: value) else { return }
            value = ((range.lowerBound + Double(new) * step) * 10).rounded() / 10
        }
        .sensoryFeedback(.selection, trigger: position)
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue("\(value.formatted(.number.precision(.fractionLength(1)))) \(unit)")
        .accessibilityAdjustableAction { direction in
            let current = index(for: value)
            position = direction == .increment ? min(count, current + 1) : max(0, current - 1)
        }
    }

    private func tick(_ index: Int) -> some View {
        let major = index % 10 == 0, mid = index % 5 == 0
        let shaded: Bool = {
            guard let anchor, let position else { return false }
            let start = self.index(for: anchor)
            return (min(start, position)...max(start, position)).contains(index)
        }()
        return ZStack(alignment: .center) {
            if shaded { Rectangle().fill(Daybook.tint) }
            Rectangle().fill(major ? Daybook.ink : Daybook.muted.opacity(mid ? 0.8 : 0.45))
                .frame(width: major ? 1.5 : 1, height: major ? 56 : mid ? 40 : 30)
        }
        .frame(width: spacing, height: 76)
    }
}

/// Wraps chips onto as many lines as needed.
struct SetupFlowLayout: Layout {
    var spacing: CGFloat = 8
    private func measure(_ view: LayoutSubview, width: CGFloat) -> CGSize {
        let ideal = view.sizeThatFits(.unspecified)
        guard ideal.width > width, width.isFinite else { return ideal }
        let fitted = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: min(fitted.width, width), height: fitted.height)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = measure(view, width: width)
            if x > 0 && x + size.width > width { y += row + spacing; x = 0; row = 0 }
            x += size.width + spacing; row = max(row, size.height); widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + row)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = measure(view, width: bounds.width)
            if x > bounds.minX && x + size.width > bounds.maxX { y += row + spacing; x = bounds.minX; row = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing; row = max(row, size.height)
        }
    }
}
