import SwiftUI

struct SetupNote: View {
    var text: String
    var symbol = "leaf"
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Daybook.cobalt)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Daybook.muted)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Daybook.sage, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Daybook.edge, lineWidth: 0.6))
    }
}

struct MembershipPlans: View {
    @Environment(BillingStore.self) private var billing
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Binding var selection: OnboardingPlan
    var identifierPrefix: String = "onboarding.plan"
    var showDebugExamples: Bool = false

    var body: some View {
        let vertical = dynamicType.isAccessibilitySize
        Group {
            if vertical {
                VStack(spacing: 12) {
                    annualCard
                    monthlyCard
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    annualCard
                    monthlyCard
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func displayPrice(for plan: OnboardingPlan) -> String? {
        if let live = billing.product(for: plan.billingPlan)?.displayPrice {
            return live
        }
        #if DEBUG
        if showDebugExamples && !billing.isConfigured {
            return plan == .annual ? "$29.99" : "$5.99"
        }
        #endif
        return nil
    }

    private var annualCard: some View {
        let price = displayPrice(for: .annual)
        return plan(
            .annual,
            title: "Yearly",
            price: price ?? "—",
            period: "/ year",
            monthlyEquivalent: Self.monthlyEquivalent(forAnnualDisplayPrice: price),
            detail: billing.product(for: .annual)?.trialDays.map { "\($0) days free, then billed yearly" } ?? "Billed once a year",
            badge: "BEST VALUE"
        )
    }

    private var monthlyCard: some View {
        plan(
            .monthly,
            title: "Monthly",
            price: displayPrice(for: .monthly) ?? "—",
            period: "/ month",
            monthlyEquivalent: nil,
            detail: "Billed each month",
            badge: nil
        )
    }

    private func plan(_ plan: OnboardingPlan, title: String, price: String, period: String, monthlyEquivalent: String?, detail: String, badge: String?) -> some View {
        let selected = selection == plan
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button {
            guard selection != plan else { return }
            if reduceMotion {
                selection = plan
            } else {
                withAnimation(DaybookMotion.out(0.18)) { selection = plan }
            }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 8) {
                    if let badge {
                        Text(badge)
                            .font(.caption2.weight(.bold))
                            .tracking(0.6)
                            .foregroundStyle(selected ? Daybook.onCobalt : Daybook.cobalt)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(selected ? Daybook.cobalt : Daybook.sage, in: Capsule())
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    } else {
                        Text("FLEXIBLE")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.6)
                            .foregroundStyle(Daybook.muted)
                            .padding(.vertical, 4)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    ZStack {
                        Circle()
                            .strokeBorder(selected ? Daybook.cobalt : Daybook.edge, lineWidth: 1.5)
                        if selected {
                            Circle().fill(Daybook.cobalt)
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Daybook.onCobalt)
                        }
                    }
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(.headline, weight: .semibold))
                        .foregroundStyle(Daybook.ink)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(price)
                            .font(.title2.bold().monospacedDigit())
                            .foregroundStyle(Daybook.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                        Text(period)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Daybook.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    if let monthlyEquivalent {
                        Text(monthlyEquivalent)
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Daybook.cobalt)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Daybook.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(selected ? Daybook.sage.opacity(0.6) : Daybook.surface, in: shape)
            .overlay(shape.strokeBorder(selected ? Daybook.cobalt : Daybook.edge, lineWidth: selected ? 2 : 1))
            .shadow(color: Daybook.shade.opacity(selected ? 0.08 : 0.025), radius: selected ? 8 : 4, y: selected ? 4 : 2)
            .contentShape(shape)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("\(identifierPrefix).\(plan.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Computes a normalized `/mo` equivalent from a StoreKit annual `displayPrice` string
    /// (preserving currency affixes and decimal separator). Returns `nil` when unparseable.
    static func monthlyEquivalent(forAnnualDisplayPrice displayPrice: String?) -> String? {
        guard let raw = displayPrice?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        guard let firstDigit = raw.firstIndex(where: \.isNumber),
              let lastDigit = raw.lastIndex(where: \.isNumber) else { return nil }
        let prefix = String(raw[..<firstDigit])
        let suffix = String(raw[raw.index(after: lastDigit)...])
        let numberSpan = String(raw[firstDigit...lastDigit])

        let compact = numberSpan
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: "\u{202F}", with: "")
        guard compact.allSatisfy({ $0.isNumber || $0 == "." || $0 == "," }) else { return nil }

        let dotCount = compact.filter { $0 == "." }.count
        let commaCount = compact.filter { $0 == "," }.count

        let decimalSep: Character?
        let groupingSep: Character?
        if dotCount > 0 && commaCount > 0 {
            let lastDot = compact.lastIndex(of: ".")!
            let lastComma = compact.lastIndex(of: ",")!
            if lastDot > lastComma {
                decimalSep = "."
                groupingSep = ","
            } else {
                decimalSep = ","
                groupingSep = "."
            }
        } else if dotCount == 1, let idx = compact.firstIndex(of: ".") {
            let decimals = compact.distance(from: compact.index(after: idx), to: compact.endIndex)
            if (1...2).contains(decimals) {
                decimalSep = "."
                groupingSep = nil
            } else {
                decimalSep = nil
                groupingSep = "."
            }
        } else if commaCount == 1, let idx = compact.firstIndex(of: ",") {
            let decimals = compact.distance(from: compact.index(after: idx), to: compact.endIndex)
            if (1...2).contains(decimals) {
                decimalSep = ","
                groupingSep = nil
            } else {
                decimalSep = nil
                groupingSep = ","
            }
        } else if dotCount > 1 {
            decimalSep = nil
            groupingSep = "."
        } else if commaCount > 1 {
            decimalSep = nil
            groupingSep = ","
        } else {
            decimalSep = nil
            groupingSep = nil
        }

        let fractionDigits: Int
        if let decimalSep, let idx = compact.lastIndex(of: decimalSep) {
            fractionDigits = compact.distance(from: compact.index(after: idx), to: compact.endIndex)
            guard (1...2).contains(fractionDigits) else { return nil }
        } else {
            fractionDigits = 0
        }

        var normalized = compact
        if let groupingSep {
            normalized = normalized.replacingOccurrences(of: String(groupingSep), with: "")
        }
        if let decimalSep, decimalSep != "." {
            normalized = normalized.replacingOccurrences(of: String(decimalSep), with: ".")
        }
        guard let annual = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")),
              annual > 0 else { return nil }

        var monthly = annual / Decimal(12)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &monthly, fractionDigits, .plain)

        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.decimalSeparator = decimalSep.map(String.init) ?? "."
        formatter.usesGroupingSeparator = groupingSep != nil
        if let groupingSep {
            formatter.groupingSeparator = String(groupingSep)
        }
        guard let formatted = formatter.string(from: NSDecimalNumber(decimal: rounded)) else { return nil }
        return "\(prefix)\(formatted)\(suffix)/mo"
    }
}

struct MembershipDisclosure: View {
    @Environment(BillingStore.self) private var billing
    var plan: OnboardingPlan
    var body: some View {
        Text(
            billing.product(for: plan.billingPlan).map { product in
                if let days = product.trialDays {
                    return "Free for \(days) days, then \(product.displayPrice) a \(product.plan.periodLabel), charged to your Apple Account when the trial ends. Renews every \(product.plan.periodLabel) unless cancelled at least 24 hours before the trial or current period ends. Manage or cancel anytime in your App Store subscription settings."
                }
                return "\(product.displayPrice) is charged to your Apple Account at confirmation of purchase and renews every \(product.plan.periodLabel) unless cancelled at least 24 hours before the end of the current period. Manage or cancel anytime in your App Store subscription settings."
            } ?? "App Store prices appear when plans are available. Payment is charged to your Apple Account at confirmation of purchase and renews automatically unless cancelled at least 24 hours before the end of the current period. Manage or cancel anytime in your App Store subscription settings."
        )
            .font(.footnote)
            .foregroundStyle(Daybook.muted)
            .monospacedDigit()
            .multilineTextAlignment(.center)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }
}
