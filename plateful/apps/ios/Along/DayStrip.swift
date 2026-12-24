import SwiftUI

/// Four weeks of days, seven at a time. Each ring fills with that day's logged
/// doses and turns green when every scheduled dose is in.
struct DayStrip: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var minimumCellWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 40
    var selected: String
    var today: String
    var fraction: (String) -> Double?
    var select: (String) -> Void

    private var days: [String] {
        let nearby = (-27...3).compactMap { ProtocolSchedule.key(today, adding: $0) }
        return nearby.contains(selected) ? nearby : (nearby + [selected]).sorted()
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(days, id: \.self) { key in
                        cell(key)
                            .containerRelativeFrame(.horizontal) { width, _ in
                                max(44, minimumCellWidth, (width - 24) / 7)
                            }
                            .id(key)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.trailing)
            .onChange(of: selected, initial: true) { _, day in
                withAnimation(reduceMotion ? nil : DaybookMotion.out(0.24)) { proxy.scrollTo(day, anchor: .center) }
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func cell(_ key: String) -> some View {
        let isSelected = key == selected
        let isTodayCell = key == today
        let isFuture = key > today
        let completion = fraction(key)
        let complete = (completion ?? 0) >= 1
        let weekday = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.narrow))
        let number = DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.day())

        return Button { select(key) } label: {
            VStack(spacing: 6) {
                Text(weekday)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isSelected ? Daybook.cobalt : Daybook.muted)
                    .fixedSize()
                ZStack {
                    if completion != nil {
                        Circle().stroke(Daybook.well, lineWidth: 3)
                        Circle().trim(from: 0, to: min(1, completion ?? 0))
                            .stroke(complete ? Daybook.leaf : Daybook.cobalt, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .opacity((completion ?? 0) > 0 ? 1 : 0)
                    }
                    Text(number)
                        .font(.callout.weight(isTodayCell || isSelected ? .heavy : .semibold)).monospacedDigit()
                        .foregroundStyle(isSelected ? Daybook.onCobalt : (isFuture ? Daybook.muted : Daybook.ink))
                        .fixedSize()
                        .frame(width: ringSize - 9, height: ringSize - 9)
                        .background { if isSelected { Circle().fill(Daybook.action) } }
                }
                .frame(width: ringSize, height: ringSize)
                Capsule().fill(Daybook.cobalt).frame(width: 14, height: 3)
                    .opacity(isTodayCell ? 1 : 0)
            }
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .animation(reduceMotion ? nil : DaybookMotion.out(0.2), value: isSelected)
        .animation(reduceMotion ? nil : DaybookMotion.out(0.4), value: completion)
        .accessibilityLabel(DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(completion.map { "\(Int(($0 * 100).rounded())) percent taken" } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("today.day.\(key)")
    }
}
