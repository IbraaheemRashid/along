import SwiftUI

/// Rows that belong together, on one card. Each `FormLine` after the first
/// draws its own hairline.
struct FormCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .daybookCard()
    }
}

/// Label on the left, control on the right. Stacks at accessibility text sizes
/// so nothing truncates.
struct FormLine<Control: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var first = false
    @ViewBuilder var control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !first { Divider().overlay(Daybook.edge) }
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) { label; control }
                    .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) { label; Spacer(minLength: 8); control }.frame(minHeight: 56)
            }
        }
    }

    private var label: some View {
        Text(title).font(.body.weight(.medium)).foregroundStyle(Daybook.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Numbers here are short, so a tap offers to replace the whole value instead of
/// dropping the cursor in front of it.
private struct SelectOnFocus: ViewModifier {
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        content.focused($focused).onChange(of: focused) { _, now in
            guard now else { return }
            DispatchQueue.main.async {
                UIApplication.shared.sendAction(#selector(UIResponderStandardEditActions.selectAll(_:)), to: nil, from: nil, for: nil)
            }
        }
    }
}

extension View {
    func selectsValueOnFocus() -> some View { modifier(SelectOnFocus()) }
}

/// A short line of free text on a form card.
struct FormTextLine: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var placeholder = "Optional"
    @Binding var text: String
    var first = false
    var capitals: TextInputAutocapitalization = .sentences
    var identifier: String

    var body: some View {
        FormLine(title: title, first: first) {
            TextField(title, text: $text, prompt: Text(placeholder))
                .textInputAutocapitalization(capitals).autocorrectionDisabled()
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                .foregroundStyle(Daybook.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityLabel(title)
                .accessibilityIdentifier(identifier)
        }
    }
}

/// A decimal amount that keeps what the person typed, comma or point.
struct FormNumberField: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var placeholder = "0"
    @Binding var text: String
    var suffix: String?
    var identifier: String

    var body: some View {
        HStack(spacing: 5) {
            TextField(title, text: $text, prompt: Text(placeholder))
                .keyboardType(.decimalPad).selectsValueOnFocus()
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                .font(.title3.weight(.bold)).monospacedDigit()
                .foregroundStyle(Daybook.ink)
                .frame(minWidth: 56, maxWidth: 92, minHeight: 44)
                .accessibilityLabel(title)
                .accessibilityIdentifier(identifier)
            if let suffix { Text(suffix).font(.body.weight(.semibold)).foregroundStyle(Daybook.muted) }
        }
    }
}

/// Unit choice with a checkmark on the current one.
struct FormUnitMenu: View {
    @Binding var unit: DoseUnit
    var identifier: String
    var body: some View {
        Menu {
            Picker("Unit", selection: $unit) { ForEach(DoseUnit.allCases) { Text($0.title).tag($0) } }
        } label: {
            HStack(spacing: 4) {
                Text(unit.title).font(.body.weight(.semibold))
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Daybook.muted)
            }
            .foregroundStyle(Daybook.ink)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 11).frame(minHeight: 34).background(Daybook.well, in: Capsule())
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Unit, \(unit.title)")
        .accessibilityIdentifier(identifier)
    }
}

extension View {
    /// Date and time wheels are 320pt wide at least. On a small iPhone they use the
    /// card's own padding rather than pushing the page wider than its margins.
    func wheelInCard() -> some View {
        datePickerStyle(.wheel).labelsHidden().padding(.horizontal, -16).frame(maxWidth: .infinity)
    }
}

/// A whole count with the system stepper beside it.
struct FormCountStepper: View {
    @Binding var value: Int
    var range: ClosedRange<Int>
    var noun: String
    var identifier: String

    var body: some View {
        HStack(spacing: 14) {
            Text("\(value)").font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(Daybook.ink)
                .contentTransition(.numericText(value: Double(value)))
                .accessibilityHidden(true)
            // The system stepper keeps up with quick taps (a SwiftUI button inside a scroll
            // view drops one) and speeds up while it's held.
            Stepper("Number of \(noun)", value: $value, in: range).labelsHidden()
                .accessibilityValue("\(value)")
                .accessibilityIdentifier(identifier)
        }
        .frame(minHeight: 44)
        .animation(DaybookMotion.out(0.18), value: value)
        .sensoryFeedback(.selection, trigger: value)
    }
}

/// A fact on a details card: what it is on the left, the saved value on the right.
struct FactLine: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var value: String
    var first = false
    /// Kept on one line: wrapping puts a hyphen into an email address that isn't part of it.
    var isAddress = false
    var identifier: String?

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        VStack(alignment: .leading, spacing: 0) {
            if !first { Divider().overlay(Daybook.edge) }
            layout {
                Text(title).font(.subheadline).foregroundStyle(Daybook.muted)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.ink)
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                    .lineLimit(isAddress ? 1 : nil).truncationMode(.middle).minimumScaleFactor(isAddress ? 0.7 : 1)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier ?? "fact.\(title)")
    }
}
