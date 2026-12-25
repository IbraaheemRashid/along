import SwiftUI

/// One motion family for the whole app. Curves are the strong custom beziers
/// (built-in ease-in-out starts too late). Press is faster than release.
enum DaybookMotion {
    static func out(_ duration: Double) -> Animation {
        .timingCurve(0.23, 1, 0.32, 1, duration: duration)
    }

    static func inOut(_ duration: Double) -> Animation {
        .timingCurve(0.77, 0, 0.175, 1, duration: duration)
    }

    static let pressDown = out(0.1)
    static let pressUp = out(0.16)
    /// Toast travel matches a 400ms standard ease, from the same edge it leaves.
    static let toast = Animation.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.4)
}

/// Corner radii shared by `daybookCard` surfaces and the first-run spotlight so
/// the cutout outline matches the chrome it highlights — no guessed padding.
enum DaybookChrome {
    /// Today's focal card.
    static let hero: CGFloat = 28
    /// Default journal card (`AppCard`, vault list cards).
    static let card: CGFloat = 22
    /// Dose rows and other compact action cards.
    static let doseRow: CGFloat = 20
    /// Soft secondary cards (used-up rows, filter chips).
    static let soft: CGFloat = 18
    /// Search fields and inline controls.
    static let search: CGFloat = 16
    /// The raised thumb of a segmented control.
    static let thumb = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.18) : .white
    })
}

extension View {
    /// A card surface. The shadow belongs to the card's own shape, so nothing
    /// drawn on top of it picks up a blurred copy.
    func daybookCard(fill: Color = Daybook.surface, raised: Bool = true, radius: CGFloat = DaybookChrome.card) -> some View {
        modifier(DaybookCardSurface(fill: fill, raised: raised, radius: radius))
    }

    /// Floating actions (extra dose, add peptide). Warm ink shade, not a gray drop shadow.
    func daybookLift() -> some View {
        shadow(color: Daybook.shade.opacity(0.18), radius: 14, y: 6)
    }
}

private struct DaybookCardSurface: ViewModifier {
    var fill: Color
    var raised: Bool
    var radius: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                shape.fill(fill)
                    .shadow(color: Daybook.shade.opacity(raised ? 0.07 : 0), radius: 14, y: 6)
                    .shadow(color: Daybook.shade.opacity(raised ? 0.05 : 0.03), radius: 1.5, y: 1)
            }
            .overlay { shape.strokeBorder(Daybook.edge, lineWidth: 0.7).allowsHitTesting(false) }
    }
}

enum DaybookMotif {
    case book, chart, file, stamp
    var right: Bool { self == .chart || self == .stamp }
    var bottom: Bool { self == .file || self == .stamp }
}

struct DaybookArt: View {
    @Environment(\.colorScheme) private var scheme
    var motif: DaybookMotif
    var size: CGFloat = 76
    var body: some View {
        let page = Image("DaybookStationery").resizable()
            .frame(width: size * 2, height: size * 2)
            .offset(x: motif.right ? -size : 0, y: motif.bottom ? -size : 0)
            .frame(width: size, height: size, alignment: .topLeading).clipped()
            .contrast(1.18).brightness(0.06)
            .mask(RadialGradient(colors: [.black, .black, .clear], center: .center,
                                 startRadius: size * 0.28, endRadius: size * 0.6))
        Group {
            if scheme == .dark { page.colorInvert().blendMode(.screen) }
            else { page.blendMode(.multiply) }
        }
        .accessibilityHidden(true)
    }
}

struct DaybookTitle: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var motif: DaybookMotif
    var subtitle: String?
    var titleID: String
    var showMotif = true
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 34
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: size, weight: .bold))
                    .tracking(-0.5).foregroundStyle(Daybook.ink)
                    // One word beside its buttons: shrink it before breaking it.
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier(titleID)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(Daybook.muted)
                        .accessibilityIdentifier("today.date")
                }
            }
            Spacer(minLength: 0)
            if showMotif && !typeSize.isAccessibilitySize { DaybookArt(motif: motif) }
        }
        .padding(.top, 4)
    }
}

struct AppSectionTitle: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var trailing: String?
    var body: some View {
        // Large text would squeeze the two into columns and hyphenate the title.
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text.caps(title)
                .font(.caption.weight(.bold))
                .tracking(0.9)
                .foregroundStyle(Daybook.muted)
                .accessibilityAddTraits(.isHeader)
            if !isLarge { Spacer(minLength: 8) }
            if let trailing {
                Text(trailing)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Daybook.muted)
                    .contentTransition(.numericText())
            }
        }
        .padding(.horizontal, 4)
    }
}

/// A vial cap seen from above, in the colour the person chose for the peptide.
/// The monogram stays so colour is never the only cue.
struct PeptideBadge: View {
    var name: String
    var color: PeptideColor
    var size: CGFloat = 44
    var dimmed = false

    var monogram: String { Self.monogram(for: name) }

    static func monogram(for name: String) -> String { VaultArt.monogram(for: name) }

    var body: some View {
        let tint = dimmed ? Color(white: 0.58) : color.cap
        ZStack {
            Circle().fill(tint.gradient)
            Circle().inset(by: size * 0.085)
                .strokeBorder(.white.opacity(0.32), lineWidth: max(1, size * 0.028))
            Text(monogram)
                .font(.system(size: size * 0.33, weight: .heavy))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A small dot in a peptide's colour, for chips, calendars and legends.
struct PeptideDot: View {
    var color: PeptideColor
    var size: CGFloat = 8
    var body: some View {
        Circle().fill(color.color).frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// Progress ring. A nil fraction draws a quiet dashed outline: nothing due.
struct DoseRing<Center: View>: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    var fraction: Double?
    var lineWidth: CGFloat = 8
    var tint: Color = SetupTheme.ink
    @ViewBuilder var center: Center
    var body: some View {
        ZStack {
            if let fraction {
                Circle().stroke(Daybook.well, lineWidth: lineWidth)
                Circle().trim(from: 0, to: min(1, fraction))
                    .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(fraction > 0 ? 1 : 0)
            } else {
                Circle().stroke(SetupTheme.border, style: StrokeStyle(lineWidth: max(1, lineWidth / 4), dash: [3, 3]))
            }
            center
        }
        .animation(reduceMotion ? nil : DaybookMotion.out(0.2), value: fraction)
    }
}

/// The one segmented control in Along: a quiet track with a raised thumb that
/// slides from the previous choice. Stacks vertically at accessibility sizes.
struct AppSegmentedPicker<Value: Hashable>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Namespace private var selectionSpace
    var options: [(value: Value, title: String, identifier: String)]
    @Binding var selection: Value

    var body: some View {
        let vertical = typeSize.isAccessibilitySize
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 0))
        let track = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let thumb = RoundedRectangle(cornerRadius: 13, style: .continuous)
        layout {
            ForEach(options, id: \.value) { option in
                let active = option.value == selection
                Button {
                    guard option.value != selection else { return }
                    if reduceMotion {
                        selection = option.value
                    } else {
                        withAnimation(DaybookMotion.out(0.22)) { selection = option.value }
                    }
                } label: {
                    Text(option.title).font(.subheadline.weight(.semibold))
                        .foregroundStyle(active ? Daybook.ink : Daybook.muted)
                        .lineLimit(vertical ? nil : 1).minimumScaleFactor(0.8)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            if active {
                                thumb.fill(DaybookChrome.thumb)
                                    .shadow(color: Daybook.shade.opacity(0.14), radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "segment", in: selectionSpace)
                            }
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier(option.identifier)
            }
        }
        .padding(.horizontal, 3).padding(.vertical, 1)
        .background(Daybook.well, in: track)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Choice between a few states of one record (Taken or Skipped, schedule kind).
typealias AlongChoice = AppSegmentedPicker

/// One chip for filters and quick picks. Selected chips fill with cobalt.
struct AlongChip: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    /// A few quiet words after the title, such as the brand name that matched a search.
    var detail: String?
    var selected: Bool
    var dot: PeptideColor?
    var symbol: String?
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let dot {
                    Circle().fill(dot.color).frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(.white.opacity(selected ? 0.9 : 0), lineWidth: 1.5))
                }
                if let symbol { Image(systemName: symbol).font(.caption.weight(.bold)) }
                Text(title).font(.subheadline.weight(.semibold))
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(selected ? Daybook.onCobalt.opacity(0.8) : Daybook.muted)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                }
            }
            .foregroundStyle(selected ? Daybook.onCobalt : Daybook.ink)
            .padding(.horizontal, 14).frame(minHeight: 38)
            .background(selected ? Daybook.action : Daybook.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? .clear : Daybook.edge, lineWidth: 0.8))
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// A large number with its unit, for entering a dose amount.
struct AmountRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title) private var numberSize: CGFloat = 36
    var placeholder: String
    @Binding var text: String
    @Binding var unit: DoseUnit
    var isValid = true
    var fieldID: String
    var unitID: String

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        layout {
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad).selectsValueOnFocus()
                .font(.system(size: min(numberSize, 56), weight: .bold)).monospacedDigit()
                .minimumScaleFactor(0.5)
                .foregroundStyle(isValid ? Daybook.ink : Color.red)
                .frame(minHeight: 52)
                .accessibilityIdentifier(fieldID)
            Menu {
                Picker("Unit", selection: $unit) { ForEach(DoseUnit.allCases) { Text($0.title).tag($0) } }
            } label: {
                HStack(spacing: 6) {
                    Text(unit.title).font(.headline)
                    Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.bold)).foregroundStyle(Daybook.muted)
                }
                .foregroundStyle(Daybook.ink)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(Daybook.well, in: Capsule())
                .contentShape(Capsule())
            }
            .accessibilityLabel("Unit, \(unit.title)")
            .accessibilityIdentifier(unitID)
        }
    }
}

/// A small count tile: muted caption above a large number.
struct AppCountTile: View {
    var title: String
    var count: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(SetupTheme.muted).lineLimit(2).minimumScaleFactor(0.8)
            Text("\(count)").font(.system(.title2, weight: .bold)).foregroundStyle(SetupTheme.ink)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(raised: false, radius: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(count)")
    }
}

/// Capsule action used on cards. Primary fills with cobalt; the rest use the quiet wash.
struct AppCapsuleButton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var symbol: String?
    var primary = false
    var expands = true
    var identifier: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.footnote.weight(.bold)) }
                Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(primary ? Daybook.onCobalt : Daybook.cobalt)
            .padding(.horizontal, 16).padding(.vertical, 4)
            .frame(maxWidth: expands ? .infinity : nil, minHeight: 44)
            // Reads as a capsule on one line, and still holds two at large text.
            .background(primary ? Daybook.action : Daybook.tint, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// A round 44pt icon control for headers.
struct AppIconButton: View {
    var title: String
    var symbol: String
    var filled = false
    var identifier: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol).labelStyle(.iconOnly)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(filled ? Daybook.onCobalt : Daybook.ink)
                .frame(width: 44, height: 44)
                .background(filled ? Daybook.action : Daybook.surface, in: Circle())
                .overlay(Circle().strokeBorder(filled ? .clear : Daybook.edge, lineWidth: 0.7))
                .contentShape(Circle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// Shared sheet header: the way out on the left, a centred title, room for one
/// trailing control. Every create and edit sheet uses it.
struct AlongSheetHeader<Trailing: View>: View {
    var title: String
    var closeTitle = "Cancel"
    var closeID: String
    var close: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            Text(title).font(.headline).foregroundStyle(Daybook.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 88)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button(closeTitle, action: close)
                    .font(.body.weight(.medium)).foregroundStyle(Daybook.cobalt)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityShowsLargeContentViewer()
                    .accessibilityIdentifier(closeID)
                Spacer(minLength: 0)
                trailing
            }
        }
        // Stops growing where a system navigation bar does, so the title never meets the button.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 6)
    }
}

extension AlongSheetHeader where Trailing == EmptyView {
    init(title: String, closeTitle: String = "Cancel", closeID: String, close: @escaping () -> Void) {
        self.init(title: title, closeTitle: closeTitle, closeID: closeID, close: close) { EmptyView() }
    }
}

/// A list row that becomes a column at accessibility text sizes, where a name and its
/// trailing value would otherwise squeeze each other into slivers.
struct AdaptiveRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var spacing: CGFloat = 12
    @ViewBuilder var content: Content
    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: spacing))
        layout { content }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Reserved for internal sandboxes only — shipping screens no longer show preview chrome.
struct PreviewBadge: View {
    var body: some View { EmptyView() }
}

extension View {
    /// A symbol in a fixed circle or square. It stops growing where it would spill out.
    func iconFrame(_ size: CGFloat) -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxLarge).frame(width: size, height: size)
    }

    func appBackground() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity).background(Daybook.paper.ignoresSafeArea())
    }

    /// Pinned bottom action for create and edit sheets. Content fades out beneath
    /// it. While the keyboard is up a dismiss button joins it, because number
    /// pads have no return key and a floating Done would cover the action.
    func alongActionBar() -> some View { modifier(AlongActionBar()) }

    /// For a scrolling page inside a layout that ignores the keyboard.
    func keyboardRoom() -> some View { modifier(KeyboardRoom()) }

    /// Solid paper behind a pinned footer that has words above its button, with a
    /// short fade so scrolled content never shows through them.
    func paperFooter() -> some View {
        background(alignment: .top) {
            Daybook.paper.ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    LinearGradient(colors: [Daybook.paper.opacity(0), Daybook.paper], startPoint: .top, endPoint: .bottom)
                        .frame(height: 24).offset(y: -24).allowsHitTesting(false)
                }
        }
    }

    /// Standard Daybook sheet chrome: warm paper backdrop, visible grabber, 28pt corner radius, and explicit detents.
    func alongSheet(detents: Set<PresentationDetent> = [.large]) -> some View {
        self
            .appBackground()
            .presentationDetents(detents)
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
    }
}

/// Keeps the field being typed in clear of the pinned button and its fade. SwiftUI alone
/// brings only the first line into view, and stops following once the text grows.
@MainActor private final class EditingField {
    private weak var view: (UIView & UITextInput)?
    /// What stays clear around the field. Setup's floating Done button needs more.
    private let margin: CGFloat

    init(margin: CGFloat = 32) { self.margin = margin }

    func began(_ object: Any?) {
        view = object as? (UIView & UITextInput)
        // Moving between fields while the keyboard is up: let SwiftUI scroll first.
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            reveal()
        }
    }

    func reveal() {
        guard let view, view.isFirstResponder else { return }
        var parent = view.superview
        while let next = parent, !(next is UIScrollView) { parent = next.superview }
        guard let page = parent as? UIScrollView else { return }
        // A long note follows its cursor. Anything shorter shows whole.
        let line = view.selectedTextRange.map { view.caretRect(for: $0.end) } ?? view.bounds
        let target = view.bounds.height > 160 ? line : view.bounds
        page.scrollRectToVisible(view.convert(target, to: page).insetBy(dx: 0, dy: -margin), animated: true)
    }
}

/// Setup keeps its header and button still while the keyboard is up, so a page with
/// fields makes its own room and shows the one being typed in.
private struct KeyboardRoom: ViewModifier {
    @State private var keyboard: CGFloat = 0
    @State private var covered: CGFloat = 0
    @State private var field = EditingField(margin: 96)

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, keyboard > 0 ? max(0, keyboard + 16 - covered) : 0)
            // The pinned button is under the keyboard too, so its height isn't added twice.
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { covered = $0 }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
                keyboard = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.height ?? 0
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboard = 0 }
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { field.began($0.object) }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in field.reveal() }
    }
}

private struct AlongActionBar: ViewModifier {
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var typing = false
    @State private var field = EditingField()

    func body(content: Content) -> some View {
        HStack(spacing: 10) {
            content
            if typing {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                } label: {
                    Image(systemName: "keyboard.chevron.compact.down").font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Daybook.ink)
                        .frame(width: 56, height: 56).background(Daybook.surface, in: Circle())
                        .overlay(Circle().strokeBorder(Daybook.edge, lineWidth: 0.8))
                        .contentShape(Circle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("Done")
                .accessibilityHint("Hides the keyboard")
                .accessibilityIdentifier("keyboard.done")
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 10)
        .frame(maxWidth: 640).frame(maxWidth: .infinity)
        .paperFooter()
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in show(true) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in show(false) }
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { field.began($0.object) }
        .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidBeginEditingNotification)) { field.began($0.object) }
        .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidChangeNotification)) { _ in field.reveal() }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in field.reveal() }
    }

    private func show(_ visible: Bool) {
        withAnimation(reduceMotion ? nil : DaybookMotion.out(0.2)) { typing = visible }
    }
}
