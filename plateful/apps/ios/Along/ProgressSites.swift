import SwiftUI

/// Where doses were logged, on the same 3D body as the dose sheet. It opens on
/// the latest sites because that is the question before the next dose; how
/// often each area was used sits one tap away. History only, never a suggestion.
struct ProgressSitesView: View {
    private enum Mode: Hashable { case recent, frequency }

    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var peptideID: UUID?
    var edit: (DoseLog) -> Void
    @State private var mode = Mode.recent
    @State private var expanded = false

    private static let pinned = 3

    private var records: [DoseLog] {
        store.journal.protocolLogs
            .filter { $0.status == .taken && ($0.spot != nil || $0.site != nil) && (peptideID == nil || $0.peptideID == peptideID) }
            .sorted { $0.takenAt > $1.takenAt }
    }

    var body: some View {
        let records = records
        let heat = ProtocolSchedule.spotHeat(logs: store.journal.protocolLogs, peptideID: peptideID, lastDays: 30, today: store.todayKey)
        VStack(alignment: .leading, spacing: 16) {
            controls
            InjectionSitePicker(
                peptideName: peptideID.flatMap(store.peptide)?.name ?? "All peptides",
                heat: heat, lastSpot: nil, initial: nil, isReview: true,
                pins: mode == .recent ? pins(records) : nil,
                onFinish: { _ in }, onCancel: {}
            )
            .frame(height: typeSize.isAccessibilitySize ? 600 : 500)
            .clipShape(RoundedRectangle(cornerRadius: DaybookChrome.card, style: .continuous))
            .daybookCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("progress.sites")
            if mode == .recent { recentList(records) } else { frequencyList(heat.areas) }
        }
    }

    private var controls: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            if store.journal.protocolPeptides.count > 1 {
                ProgressPeptideFilter(peptides: store.journal.protocolPeptides, selection: $peptideID, prefix: "progress.sites.filter", alwaysMenu: true)
                    .layoutPriority(1)
            }
            AppSegmentedPicker(options: [(Mode.recent, "Recent", "progress.sites.recent"), (.frequency, "Frequency", "progress.sites.frequency")],
                               selection: $mode)
        }
    }

    /// The newest few entries with an exact spot. A repeated spot keeps its newest number.
    private func pins(_ records: [DoseLog]) -> [SitePin] {
        var seen = Set<InjectionSpot>()
        return records.prefix(Self.pinned).enumerated().compactMap { index, log in
            guard let spot = log.spot, seen.insert(spot).inserted, let peptide = store.peptide(log.peptideID) else { return nil }
            return SitePin(id: log.id, rank: index + 1, spot: spot, color: peptide.displayColor)
        }
    }

    // MARK: Lists

    @ViewBuilder private func recentList(_ records: [DoseLog]) -> some View {
        if records.isEmpty {
            ProgressEmptyCard(title: "No sites logged yet", text: "Choose a site when you log a dose and it is marked on the body.", symbol: "figure.stand")
        } else {
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "Latest sites")
                VStack(spacing: 0) {
                    ForEach(Array(records.prefix(expanded ? 12 : Self.pinned).enumerated()), id: \.element.id) { index, log in
                        if index > 0 { Divider().overlay(Daybook.edge) }
                        row(log, rank: index + 1)
                    }
                    if records.count > Self.pinned {
                        Divider().overlay(Daybook.edge)
                        Button { withAnimation(DaybookMotion.out(0.25)) { expanded.toggle() } } label: {
                            Text(expanded ? "Show fewer" : "Show earlier sites")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                                .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityIdentifier("progress.sites.earlier")
                    }
                }
                .padding(.horizontal, 16).daybookCard()
            }
        }
    }

    private func row(_ log: DoseLog, rank: Int) -> some View {
        let peptide = store.peptide(log.peptideID)
        let site = log.spot.map { "\($0.region.title), \(($0.quadrantTitle ?? $0.side.title).lowercased())" } ?? log.site?.title ?? ""
        let day = log.dayKey == store.todayKey ? "Today" : DayIdentity.short(key: log.dayKey, rawDate: log.takenAt, style: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
        let time = log.takenAt.formatted(date: .omitted, time: .shortened)
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        return Button { edit(log) } label: {
            layout {
                if rank <= Self.pinned, let peptide, log.spot != nil {
                    SitePinMark(rank: rank, color: peptide.displayColor, size: 32)
                } else if !isLarge {
                    PeptideDot(color: peptide?.displayColor ?? .graphite, size: 10).frame(width: 32)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(site).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Text((log.spot.map { "Spot \($0.index), " } ?? "") + (peptide?.name ?? "Peptide")).font(.footnote).foregroundStyle(Daybook.muted)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if isLarge {
                    Text("\(day), \(time)").font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                } else {
                    Spacer(minLength: 6)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(day).font(.footnote.weight(.semibold)).foregroundStyle(Daybook.ink)
                        Text(time).font(.footnote).foregroundStyle(Daybook.muted)
                    }
                    .monospacedDigit()
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7))
                }
            }
            .padding(.vertical, 11).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Edit this dose record")
        .accessibilityIdentifier("progress.sites.entry.\(log.id.uuidString)")
    }

    @ViewBuilder private func frequencyList(_ areas: [AreaUse]) -> some View {
        if areas.isEmpty {
            ProgressEmptyCard(title: "No sites in the last 30 days", text: "Doses you log with an exact spot are counted here.", symbol: "figure.stand")
        } else {
            let most = areas.map(\.count).max() ?? 1
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "Last 30 days", trailing: "Times logged")
                VStack(spacing: 0) {
                    ForEach(Array(areas.prefix(expanded ? areas.count : 5).enumerated()), id: \.element.id) { index, use in
                        if index > 0 { Divider().overlay(Daybook.edge) }
                        VStack(alignment: .leading, spacing: 8) {
                            let isLarge = typeSize.isAccessibilitySize
                            let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                            layout {
                                Text(use.title).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                                if !isLarge { Spacer(minLength: 8) }
                                Text("Last \(DayIdentity.short(key: nil, rawDate: use.lastUsed))")
                                    .font(.footnote).foregroundStyle(Daybook.muted)
                                Text("\(use.count)").font(.subheadline.weight(.bold)).foregroundStyle(Daybook.ink)
                                    .frame(minWidth: 22, alignment: .trailing)
                            }
                            .monospacedDigit()
                            MeterBar(fraction: Double(use.count) / Double(most), color: Daybook.action, height: 7)
                        }
                        .padding(.vertical, 13)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(use.title), \(use.count) \(use.count == 1 ? "log" : "logs"), last used \(DayIdentity.short(key: nil, rawDate: use.lastUsed, style: .dateTime.month(.wide).day()))")
                        .accessibilityIdentifier("progress.sites.area.\(use.areaID)")
                    }
                    if areas.count > 5 {
                        Divider().overlay(Daybook.edge)
                        Button { withAnimation(DaybookMotion.out(0.25)) { expanded.toggle() } } label: {
                            Text(expanded ? "Show fewer" : "Show all \(areas.count)")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                                .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("progress.sites.show-all")
                    }
                }
                .padding(.horizontal, 16).daybookCard()
            }
        }
    }
}
