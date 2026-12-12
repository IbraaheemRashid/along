import AuthenticationServices
import SwiftUI

/// First-run setup uses the same Daybook paper, ink and cobalt as the rest of Along.
enum SetupTheme {
    static let surface = Daybook.surface
    static let ink = Daybook.ink
    static let inverseInk = Daybook.onCobalt
    static let muted = Daybook.muted
    static let tile = Daybook.sage
    static let iconTile = Daybook.sage
    static let border = Daybook.edge
    static let disabled = Daybook.muted.opacity(0.45)
    static let highlight = Daybook.cobalt
    static let success = Color(red: 0.16, green: 0.66, blue: 0.40)
}

private struct SetupTitleFont: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 34
    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: .regular, design: .serif)).tracking(-0.8)
    }
}

extension View {
    func setupTitleFont() -> some View { modifier(SetupTitleFont()) }
}

struct SetupHeading: View {
    var title: String
    var subtitle: String?
    var centered = false
    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 10) {
            Text(title).setupTitleFont().foregroundStyle(SetupTheme.ink)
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

enum SetupIcon {
    case symbol(String)
    case glyph(String)
}

struct SetupIconTile: View {
    var icon: SetupIcon
    var size: CGFloat = 44
    var body: some View {
        Group {
            switch icon {
            case .symbol(let name): Image(systemName: name).font(.system(size: size * 0.4, weight: .medium))
            case .glyph(let text): Text(text).font(.system(size: size * 0.5, weight: .regular))
            }
        }
        .foregroundStyle(SetupTheme.ink)
        .frame(width: size, height: size)
        .background(SetupTheme.iconTile, in: Circle())
        .accessibilityHidden(true)
    }
}

/// A full-width answer row. Single-choice rows show a radio; multi-choice rows
/// show a check so the difference is visible before tapping.
struct SetupOptionRow: View {
    var title: String
    var detail: String?
    var icon: SetupIcon?
    var selected: Bool
    var multiple = false
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let icon { SetupIconTile(icon: icon) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(.body, weight: .medium)).foregroundStyle(SetupTheme.ink)
                    if let detail { Text(detail).font(.footnote).foregroundStyle(SetupTheme.muted) }
                }.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                indicator
            }
            .padding(.horizontal, 16).padding(.vertical, detail == nil ? 10 : 16)
            .frame(maxWidth: .infinity, minHeight: detail == nil ? 62 : 68, alignment: .leading)
            .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? Daybook.cobalt : SetupTheme.border, lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(SetupPressStyle())
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var indicator: some View {
        if multiple {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 23, weight: .regular))
                .foregroundStyle(selected ? Daybook.cobalt : SetupTheme.border)
        } else {
            ZStack {
                Circle().strokeBorder(selected ? Daybook.cobalt : SetupTheme.border, lineWidth: 1.5)
                if selected { Circle().fill(Daybook.cobalt); Circle().fill(Daybook.onCobalt).frame(width: 8, height: 8) }
            }.frame(width: 23, height: 23)
        }
    }
}

/// Compact tile for long, low-stakes lists so they fit without scrolling.
struct SetupGridOption: View {
    var title: String
    var symbol: String
    var selected: Bool
    var identifier: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                SetupIconTile(icon: .symbol(symbol), size: 36)
                Text(title).font(.system(.subheadline, weight: .medium)).foregroundStyle(SetupTheme.ink)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .background(SetupTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(selected ? Daybook.cobalt : SetupTheme.border, lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(SetupPressStyle())
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
                if let symbol { Image(systemName: symbol).font(.system(size: 16, weight: .semibold)) }
                Text(title).font(.system(.body, weight: .semibold))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .foregroundStyle(enabled ? Daybook.onCobalt : Daybook.muted)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(enabled ? Daybook.cobalt : SetupTheme.disabled, in: Capsule())
            .contentShape(Capsule())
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
            .font(.system(.body, weight: .medium)).foregroundStyle(SetupTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier(identifier)
    }
}

struct SetupBackButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label("Back", systemImage: "arrow.left")
                .labelStyle(.iconOnly)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(SetupTheme.ink)
                .frame(width: 44, height: 44)
                .background(SetupTheme.tile, in: Circle())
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
                Capsule().fill(SetupTheme.tile)
                Capsule().fill(Daybook.cobalt).frame(width: max(6, proxy.size.width * progress))
            }
        }
        .frame(height: 4)
        .animation(reduceMotion ? nil : DaybookMotion.out(0.22), value: progress)
        .accessibilityElement().accessibilityLabel("Setup progress").accessibilityValue("\(Int(progress * 100)) percent")
    }
}

struct SetupUnitToggle: View {
    var left: String
    var right: String
    @Binding var isRight: Bool
    @Namespace private var selectionSpace
    @Environment(\.alongReducedMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 0) {
            segment(left, active: !isRight) { choose(false) }
            segment(right, active: isRight) { choose(true) }
        }
        .padding(3).background(SetupTheme.tile, in: Capsule())
        .sensoryFeedback(.selection, trigger: isRight)
    }
    private func choose(_ right: Bool) {
        guard isRight != right else { return }
        if reduceMotion { isRight = right }
        else { withAnimation(DaybookMotion.out(0.16)) { isRight = right } }
    }
    private func segment(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.subheadline, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundStyle(active ? Daybook.cobalt : SetupTheme.muted)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if active {
                        Capsule().fill(SetupTheme.surface)
                            .overlay(Capsule().strokeBorder(SetupTheme.border))
                            .matchedGeometryEffect(id: "unit", in: selectionSpace)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityAddTraits(active ? .isSelected : [])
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
            if shaded { Rectangle().fill(SetupTheme.tile) }
            Rectangle().fill(major ? SetupTheme.ink : SetupTheme.muted.opacity(mid ? 0.8 : 0.45))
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

struct MissingPeptideActions: View {
    @Environment(JournalStore.self) private var store
    let query: String
    let customIdentifier: String
    let addCustom: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Can’t find your peptide?").font(.subheadline.weight(.semibold))
            if SetupDraft.validCompound(query) {
                SetupFlowLayout {
                    Button("Add as custom", action: addCustom)
                        .accessibilityIdentifier(customIdentifier)
                    Button("Request this peptide") { store.requestPeptide(query) }
                        .disabled(store.hasRequestedPeptide(query))
                        .accessibilityIdentifier("peptide.request")
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                Text(store.hasRequestedPeptide(query) ? "Request saved on this device." : "“Request this peptide” saves a note on this iPhone.")
                    .font(.caption).foregroundStyle(SetupTheme.muted)
                    .accessibilityIdentifier("peptide.request.status")
            } else {
                Text("Enter a name of up to \(SetupDraft.compoundNameLimit) characters.")
                    .font(.caption).foregroundStyle(SetupTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }
}

struct SetupChip: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var detail: String?
    var selected: Bool
    var leading: String?
    /// A colour dot shown in place of the leading symbol, e.g. a peptide's colour.
    var dot: Color? = nil
    var identifier: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let dot {
                    Circle().fill(dot).frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(selected ? Daybook.onCobalt.opacity(0.9) : .clear, lineWidth: 1.5))
                        .accessibilityHidden(true)
                    if selected { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                } else {
                    Image(systemName: selected ? "checkmark" : (leading ?? "plus")).font(.system(size: 12, weight: .bold))
                }
                Text(title).font(.system(.subheadline, weight: .medium)).lineLimit(typeSize.isAccessibilitySize ? nil : 1).layoutPriority(1)
                if let detail { Text(detail).font(.caption).foregroundStyle(selected ? Daybook.onCobalt.opacity(0.75) : SetupTheme.muted).lineLimit(typeSize.isAccessibilitySize ? nil : 1) }
            }
            .foregroundStyle(selected ? Daybook.onCobalt : SetupTheme.ink)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(selected ? Daybook.cobalt : SetupTheme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Daybook.cobalt : SetupTheme.border))
            .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SetupCard<Content: View>: View {
    var padding: CGFloat = 20
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .daybookCard()
    }
}

/// Account sign-in sheet. Provider button chrome is unchanged; taps run real auth.
struct SetupSignInSheet: View {
    var restoreBackup: (() -> Void)?
    var onSignedIn: (() -> Void)? = nil
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var email = ""
    @State private var password = ""
    @State private var showEmailForm = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Sign in").font(.headline).foregroundStyle(SetupTheme.ink)
                HStack {
                    Spacer()
                    SheetCloseButton(identifier: "setup.sign-in.close") { dismiss() }
                }
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
            Divider()
            ScrollView {
                VStack(spacing: 12) {
                    if !auth.isConfigured {
                        Text(restoreBackup == nil ? "Account sign-in is unavailable in this build." : "This build keeps journals on this iPhone. You can restore an exported Along backup here.")
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("setup.sign-in.unavailable")
                    } else {
                        Button {
                            Task {
                                if let id = await auth.signInWithApple(), auth.user?.id == id { onSignedIn?(); dismiss() }
                            }
                        } label: {
                            SignInWithAppleButton(.signIn, onRequest: { _ in }, onCompletion: { _ in })
                                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                                .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
                                .clipShape(Capsule())
                                .allowsHitTesting(false)
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityLabel("Sign in with Apple")
                        .accessibilityIdentifier("setup.sign-in.apple")
                        provider("Sign in with Google", identifier: "google", filled: false) {
                            Text("G").font(.system(size: 19, weight: .bold, design: .rounded))
                                .foregroundStyle(LinearGradient(colors: [Color(red: 0.26, green: 0.52, blue: 0.96), Color(red: 0.92, green: 0.26, blue: 0.21), Color(red: 0.98, green: 0.74, blue: 0.02), Color(red: 0.2, green: 0.66, blue: 0.33)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        } action: {
                            Task {
                                if let id = await auth.signInWithGoogle(), auth.user?.id == id { onSignedIn?(); dismiss() }
                            }
                        }
                        provider("Continue with email", identifier: "email", filled: false) {
                            Image(systemName: "envelope").font(.system(size: 17, weight: .medium))
                        } action: {
                            showEmailForm = true
                            auth.beginEmailSignIn()
                        }
                        if showEmailForm {
                            AlongFormField(text: $email, kind: .email, placeholder: "Email", identifier: "setup.sign-in.email.field")
                            AlongFormField(text: $password, kind: .password, placeholder: "Password", identifier: "setup.sign-in.password.field", onSubmit: submitEmail)
                            Button(action: submitEmail) {
                                Text(auth.isBusy ? "Please wait…" : "Continue")
                                    .font(.system(.body, weight: .semibold))
                                    .foregroundStyle(Daybook.onCobalt)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(Daybook.cobalt, in: Capsule())
                            }
                            .disabled(auth.isBusy)
                            .accessibilityIdentifier("setup.sign-in.email.submit")
                            Button("Forgot password?") {
                                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                                let address = email
                                Task { await auth.requestPasswordReset(email: address) }
                            }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("setup.sign-in.reset-password")
                        }
                    }
                    if let notice = auth.message {
                        Text(notice).font(.footnote).foregroundStyle(SetupTheme.muted).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("setup.sign-in.notice")
                    }
                }
                .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 8)
                .disabled(auth.isBusy)
            }
            if let restoreBackup {
                Button(action: restoreBackup) {
                    Text("\(Text("Have a backup file? ").foregroundStyle(SetupTheme.muted))\(Text("Restore it").fontWeight(.semibold).foregroundStyle(SetupTheme.ink))")
                        .font(.footnote).frame(maxWidth: .infinity, minHeight: 44)
                }.accessibilityIdentifier("setup.restore-backup")
                .padding(.bottom, 6)
            }
        }
        .background(Daybook.paper)
        .ignoresSafeArea(.keyboard)
        .alongKeyboardDismiss()
        .presentationDetents([.large])
        .presentationCornerRadius(32)
        .presentationDragIndicator(.visible)
        .onAppear {
            email = auth.emailDraft
            showEmailForm = auth.showsEmailForm
        }
    }

    private func submitEmail() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        auth.stageOnboardingCredentials(email: email, password: password)
        Task {
            if let id = await auth.submitEmailSignIn(), auth.user?.id == id { onSignedIn?(); dismiss() }
        }
    }

    private func provider<Icon: View>(_ title: String, identifier: String, filled: Bool, @ViewBuilder icon: () -> Icon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon().frame(width: 22)
                Text(title).font(.system(.body, weight: .semibold))
            }
            .foregroundStyle(filled ? SetupTheme.inverseInk : SetupTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(filled ? SetupTheme.ink : SetupTheme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(filled ? Color.clear : SetupTheme.border, lineWidth: 1.5))
            .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("setup.sign-in.\(identifier)")
    }
}

struct WeekdayPicker: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var dayWidth: CGFloat = 44
    @Binding var selection: Set<Int>
    var single = false
    var identifier: String

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 4) { dayButtons }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                dayButtons
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var dayButtons: some View {
        let calendar = Calendar.current
        return ForEach(DayIdentity.weekdays(in: calendar), id: \.self) { day in
            let selected = selection.contains(day)
            let title = typeSize.isAccessibilitySize ? calendar.weekdaySymbols[day - 1] : calendar.shortWeekdaySymbols[day - 1]
            Button {
                if selected { selection.remove(day) }
                else if single { selection = [day] }
                else { selection.insert(day) }
            } label: {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(selected ? Daybook.onCobalt : SetupTheme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(selected ? Daybook.cobalt : SetupTheme.tile, in: Capsule())
                    .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel(calendar.weekdaySymbols[day - 1])
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("\(identifier).\(day)")
        }
    }
}
