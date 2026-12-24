import SwiftUI

/// The current calendar week, one row per peptide. Filled means logged, an
/// outline means planned, and an empty past day is simply left without a mark.
struct ProtocolWeekGrid: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var mark: CGFloat = 24
    var peptides: [TrackedPeptide]
    var open: (UUID) -> Void

    private static let visible = 8

    var body: some View {
        let today = store.todayKey
        let days = DayIdentity.weekKeys(containing: today)
        let logs = Dictionary(grouping: store.journal.protocolLogs.filter { days.contains($0.dayKey) }, by: \.dayKey)
        let stacked = typeSize.isAccessibilitySize
        // Seven days share one line, so marks stop growing where they would no longer fit.
        let mark = min(mark, 38)
        let slots = days.flatMap { day in ProtocolSchedule.slots(on: day, peptides: peptides, logs: logs[day] ?? []).filter { !$0.isExtra } }

        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "This week", trailing: slots.isEmpty ? nil : "\(slots.filter(\.isTaken).count) of \(slots.count) logged")
            VStack(alignment: .leading, spacing: stacked ? 14 : 4) {
                line(name: nil, stacked: stacked) { index in
                    let key = days[index]
                    VStack(spacing: 1) {
                        Text(DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.weekday(.narrow)))
                            .font(.caption2.weight(.bold)).foregroundStyle(key == today ? Daybook.cobalt : Daybook.muted)
                        Text(DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.day()))
                            .font(.footnote.weight(.bold)).monospacedDigit()
                            .foregroundStyle(key == today ? Daybook.cobalt : Daybook.ink)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6).dynamicTypeSize(...DynamicTypeSize.accessibility2)
                }
                .accessibilityHidden(true)
                ForEach(peptides.prefix(Self.visible)) { peptide in
                    let states = days.map { day in
                        PeptideDayState(peptide, on: day, logs: (logs[day] ?? []).filter { $0.peptideID == peptide.id }, today: today)
                    }
                    Button { open(peptide.id) } label: {
                        line(name: peptide.name, stacked: stacked) { index in
                            DayMark(state: states[index], color: peptide.displayColor.color, size: mark)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(peptide.name) this week")
                    .accessibilityValue(zip(days, states).filter { $0.1 != .none }.map { day, state in
                        "\(DayIdentity.formatted(key: day, rawDate: .now, style: .dateTime.weekday(.wide))) \(state.spoken)"
                    }.joined(separator: ", "))
                    .accessibilityAddTraits(.isButton)
                }
                if peptides.count > Self.visible {
                    Text("and \(peptides.count - Self.visible) more below").font(.footnote).foregroundStyle(Daybook.muted)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(alignment: .trailing) {
                if !stacked, let index = days.firstIndex(of: today) {
                    GeometryReader { proxy in
                        // The day columns take the trailing part of the card, after the name.
                        let column = (proxy.size.width - 28 - nameWidth) / 7
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Daybook.tint.opacity(0.8))
                            .frame(width: column - 1)
                            .offset(x: 14 + nameWidth + column * CGFloat(index) + 0.5)
                    }
                    .padding(.vertical, 7)
                    .accessibilityHidden(true)
                }
            }
            .daybookCard()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("protocol.week")
    }

    @ScaledMetric(relativeTo: .subheadline) private var nameWidth: CGFloat = 92

    private func line<Mark: View>(name: String?, stacked: Bool, @ViewBuilder mark: @escaping (Int) -> Mark) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            if name != nil || !stacked {
                Text(name ?? "").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: stacked ? nil : nameWidth, alignment: .leading)
            }
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { mark($0).frame(maxWidth: .infinity) }
            }
        }
        .frame(minHeight: name == nil ? nil : 38)
    }
}

/// One day's mark, shared by the week grid and the peptide history grid.
struct DayMark: View {
    var state: PeptideDayState
    var color: Color
    var size: CGFloat

    var body: some View {
        ZStack {
            switch state {
            case .none:
                Circle().fill(Daybook.muted.opacity(0.28)).frame(width: size * 0.18, height: size * 0.18)
            case .planned:
                Circle().strokeBorder(color.opacity(0.75), lineWidth: 1.8)
            case .logged:
                Circle().fill(color)
                Image(systemName: "checkmark").font(.system(size: size * 0.42, weight: .heavy)).foregroundStyle(.white)
            case .partial(let fraction):
                Circle().fill(color.opacity(0.18))
                Circle().inset(by: 1.4).trim(from: 0, to: fraction).stroke(color, style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            case .skipped:
                Circle().fill(Daybook.well)
                Capsule().fill(Daybook.muted).frame(width: size * 0.4, height: 2)
            case .noRecord:
                Circle().fill(Daybook.well)
            case .onBreak:
                Image(systemName: "pause.fill").font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(Daybook.muted.opacity(0.7))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
