import SwiftUI

/// Everything Along knows about one peptide, all of it entered by the person:
/// the plan, the record, the sites used and the vials on hand.
struct PeptideDetailView: View {
    let peptideID: UUID
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editor: PeptideEditor.Mode?
    @State private var dose: DoseSheet.Mode?
    @State private var plannedBreak: BreakEdit?
    @State private var note: NoteEditorSheet.Mode?
    @State private var showHistory = false

    var body: some View {
        Group {
            if let peptide = store.peptide(peptideID) {
                page(peptide)
            } else {
                // Removed from the editor: there is nothing left to show.
                Color.clear.onAppear { dismiss() }
            }
        }
        .appBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $editor) { PeptideEditor(mode: $0) }
        .sheet(item: $dose) { DoseSheet(mode: $0) }
        .sheet(item: $note) { NoteEditorSheet(mode: $0) }
        .sheet(item: $plannedBreak) { item in BreakEditor(item: item) { _, _ in }.alongSheet() }
    }

    private func page(_ peptide: TrackedPeptide) -> some View {
        let logs = store.journal.protocolLogs.filter { $0.peptideID == peptideID }.sorted { $0.takenAt > $1.takenAt }
        let taken = logs.filter { $0.status == .taken }
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                hero(peptide)
                actions(peptide)
                record(peptide, taken: taken.count)
                if !logs.isEmpty { latest(logs) }
                sites(taken)
                vials(peptide)
                notes(peptide)
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 36)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .navigationTitle(peptide.name)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Edit") { editor = .edit(peptide) }.accessibilityIdentifier("peptide.detail.edit")
            }
        }
        .navigationDestination(isPresented: $showHistory) {
            DoseHistoryView(initialPeptide: peptideID, initialQuery: "") { log in open(log) }
        }
    }

    private func open(_ log: DoseLog) {
        guard let peptide = store.peptide(log.peptideID) else { return }
        dose = .slot(DoseSlot(peptide: peptide, dayKey: log.dayKey, time: log.scheduledTime, log: log))
    }

    // MARK: Plan

    private func hero(_ peptide: TrackedPeptide) -> some View {
        DetailHero(rgb: peptide.displayColor.rgb) {
            Text.caps(Peptide.category(for: peptide.name)).font(.caption.weight(.bold)).tracking(0.9).opacity(0.8)
            Text(peptide.name).font(.title.weight(.bold)).tracking(-0.4).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            if let amount = peptide.amountText { Text(amount).font(.title3.weight(.semibold)).monospacedDigit() }
            VStack(alignment: .leading, spacing: 4) {
                Label(peptide.schedule.sentence, systemImage: "repeat")
                if peptide.isPaused {
                    Label("Paused", systemImage: "pause.fill")
                } else if let period = peptide.plannedBreak(on: store.todayKey) {
                    Label("On a break, \(period.dateLabel)", systemImage: "pause.fill")
                } else if let line = store.nextLine(for: peptide) {
                    Label(line, systemImage: "clock.fill")
                }
                if let expiry = peptide.batchExpirySummary { Label(expiry, systemImage: "calendar") }
            }
            .labelStyle(HeroLineStyle())
            .padding(.top, 6)
        } art: {
            VialDrawing(fraction: store.journal.pictureVial(for: peptide)?.fillFraction,
                        tint: peptide.displayColor.cap, monogram: PeptideBadge.monogram(for: peptide.name))
                .frame(height: 150)
                .rotationEffect(.degrees(7))
        }
        .accessibilityIdentifier("peptide.detail.summary")
    }

    private func actions(_ peptide: TrackedPeptide) -> some View {
        let open = store.slots(on: store.todayKey).first { $0.peptide.id == peptideID && !$0.isExtra && $0.log == nil }
        return AppActionRow {
            AppActionTile(title: "Log dose", symbol: "checkmark", primary: true, identifier: "peptide.detail.log") {
                dose = open.map { .slot($0) } ?? .extra(dayKey: store.todayKey, peptideID: peptideID)
            }
            AppActionTile(title: "Plan break", symbol: "calendar.badge.minus", identifier: "peptide.detail.break") {
                plannedBreak = BreakEdit(peptide: peptide)
            }
            AppActionTile(title: peptide.isPaused ? "Resume" : "Pause", symbol: peptide.isPaused ? "play.fill" : "pause.fill",
                          identifier: "peptide.detail.pause") {
                if store.togglePause(peptide) { store.showToast(peptide.isPaused ? "\(peptide.name) resumed" : "\(peptide.name) paused") }
            }
        }
    }

    // MARK: Record

    private func record(_ peptide: TrackedPeptide, taken: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Record", trailing: "\(taken) \(taken == 1 ? "dose" : "doses") logged")
            VStack(alignment: .leading, spacing: 14) {
                PeptideHistoryGrid(peptide: peptide)
                // One line when it fits. Otherwise the date drops below, and every word keeps its size.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        legend(peptide)
                        Spacer(minLength: 0)
                        since(peptide)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        SetupFlowLayout(spacing: 12) { legend(peptide) }
                        since(peptide)
                    }
                }
                .font(.caption.weight(.medium)).foregroundStyle(Daybook.muted)
            }
            .padding(16).daybookCard()
        }
    }

    @ViewBuilder private func legend(_ peptide: TrackedPeptide) -> some View {
        key(.logged, "Logged", color: peptide.displayColor.color)
        if peptide.schedule.sortedTimes.count > 1 { key(.partial(0.5), "Part", color: peptide.displayColor.color) }
        key(.planned, "Planned", color: peptide.displayColor.color)
        key(.skipped, "Skipped", color: peptide.displayColor.color)
    }

    private func since(_ peptide: TrackedPeptide) -> some View {
        Text("\(peptide.startKey > store.todayKey ? "Starts" : "Since") \(DayIdentity.short(key: peptide.startKey))")
            .lineLimit(1)
    }

    private func key(_ state: PeptideDayState, _ title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            HistorySquare(state: state, color: color).frame(width: 13, height: 13)
            Text(title)
        }
    }

    private func latest(_ logs: [DoseLog]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppSectionTitle(title: "Latest doses")
                if logs.count > 4 {
                    Button("See all") { showHistory = true }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                        .frame(minHeight: 44).contentShape(Rectangle()).padding(.vertical, -12)
                        .accessibilityIdentifier("peptide.detail.see-all")
                }
            }
            VStack(spacing: 0) {
                ForEach(Array(logs.prefix(4).enumerated()), id: \.element.id) { index, log in
                    if index > 0 { Divider().overlay(Daybook.edge) }
                    DoseHistoryRow(log: log, peptide: store.peptide(log.peptideID), style: .onePeptide) { open(log) }
                }
            }
            .padding(.horizontal, 16).daybookCard()
        }
    }

    private struct SiteUse { var title: String, count = 0, last = Date.distantPast }

    /// Latest first. Written in steps because Xcode 26.3 gives up on it as one expression.
    private func siteUses(_ taken: [DoseLog]) -> [SiteUse] {
        var uses: [String: SiteUse] = [:]
        for log in taken {
            guard let title = log.site?.title ?? log.spot?.title else { continue }
            var use = uses[title] ?? SiteUse(title: title)
            use.count += 1
            use.last = max(use.last, log.takenAt)
            uses[title] = use
        }
        return uses.values.sorted { first, second in
            if first.last != second.last { return first.last > second.last }
            return first.title > second.title
        }
    }

    @ViewBuilder private func sites(_ taken: [DoseLog]) -> some View {
        let used = siteUses(taken)
        if !used.isEmpty {
            let most = used.map(\.count).max() ?? 1
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "Sites used", trailing: "Latest first")
                VStack(spacing: 14) {
                    ForEach(used.prefix(5), id: \.title) { item in
                        let share = CGFloat(item.count) / CGFloat(most)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                                Spacer(minLength: 8)
                                Text("\(item.count) \(item.count == 1 ? "time" : "times"), last \(DayIdentity.short(key: nil, rawDate: item.last))")
                                    .font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                            }
                            GeometryReader { proxy in
                                Capsule().fill(Daybook.well)
                                Capsule().fill(Daybook.cobalt).frame(width: max(8, proxy.size.width * share))
                            }
                            .frame(height: 7)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(16).daybookCard()
            }
        }
    }

    // MARK: Vials and notes

    /// Mixed vials first, then the oldest.
    private func vialsOnHand(for peptide: TrackedPeptide) -> [VaultVial] {
        let vials = store.journal.vault.filter { $0.state != .finished && store.journal.matches($0, peptide: peptide) }
        return vials.sorted { first, second in
            let isMixed = first.state == .mixed
            if isMixed != (second.state == .mixed) { return isMixed }
            return first.addedKey < second.addedKey
        }
    }

    @ViewBuilder private func vials(_ peptide: TrackedPeptide) -> some View {
        let onHand = vialsOnHand(for: peptide)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppSectionTitle(title: "Vials on hand", trailing: onHand.isEmpty ? nil : "\(onHand.count)")
                Button("Open Vault") { store.selectedTab = 3 }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    .frame(minHeight: 44).contentShape(Rectangle()).padding(.vertical, -12)
                    .accessibilityIdentifier("peptide.detail.vault")
            }
            if onHand.isEmpty {
                Text("None recorded. Add a vial in Vault to link each dose to the one it came from.")
                    .font(.subheadline).foregroundStyle(Daybook.muted)
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(VialStack.group(onHand).prefix(12)) { VialTile(vial: $0.vial, count: $0.count) }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden).scrollClipDisabled()
                .padding(.horizontal, -20)
            }
        }
    }

    private func notes(_ peptide: TrackedPeptide) -> some View {
        let linked = store.journal.journalNotes.filter { $0.peptideID == peptideID }.sorted { $0.dateKey > $1.dateKey }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppSectionTitle(title: "Notes")
                Button("Add note") { note = .new(peptideID: peptideID) }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    .frame(minHeight: 44).contentShape(Rectangle()).padding(.vertical, -12)
                    .accessibilityIdentifier("peptide.detail.add-note")
            }
            if !peptide.note.isEmpty || !linked.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    if !peptide.note.isEmpty {
                        Text(peptide.note).font(.subheadline).foregroundStyle(Daybook.ink).padding(.vertical, 14)
                    }
                    ForEach(Array(linked.prefix(3).enumerated()), id: \.element.id) { index, item in
                        if index > 0 || !peptide.note.isEmpty { Divider().overlay(Daybook.edge) }
                        Button { note = .edit(item) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(DayIdentity.formatted(key: item.dateKey, rawDate: .now)).font(.caption.weight(.semibold)).foregroundStyle(Daybook.muted)
                                Text(item.text).font(.subheadline).foregroundStyle(Daybook.ink).lineLimit(3)
                            }
                            .multilineTextAlignment(.leading)
                            .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(SetupPressStyle())
                    }
                }
                .padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading).daybookCard()
            } else {
                Text("Nothing written yet.").font(.subheadline).foregroundStyle(Daybook.muted)
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
            }
        }
    }
}

/// Vials a person can't tell apart by looking: same lot, label, state and amount left.
struct VialStack: Identifiable {
    let vials: [VaultVial]
    var vial: VaultVial { vials[0] }
    var count: Int { vials.count }
    var id: UUID { vial.id }

    static func group(_ vials: [VaultVial]) -> [VialStack] {
        var order: [String] = [], stacks: [String: [VaultVial]] = [:]
        for vial in vials {
            let key = [vial.peptideName, vial.lotTitle, vial.labelText, vial.state.rawValue, vial.mixedKey ?? "", vial.stateLine].joined(separator: "|")
            if stacks[key] == nil { order.append(key) }
            stacks[key, default: []].append(vial)
        }
        return order.compactMap { stacks[$0].map(VialStack.init) }
    }
}

/// A vial on a small card: picture, lot and where it stands.
struct VialTile: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var width: CGFloat = 122
    var vial: VaultVial
    var count = 1
    var selected: Bool?

    var body: some View {
        VStack(spacing: 8) {
            VialDrawing(fraction: vial.fillFraction, tint: vial.displayColor.cap, monogram: PeptideBadge.monogram(for: vial.peptideName))
                .frame(height: 76)
                .overlay(alignment: .topTrailing) {
                    if count > 1 {
                        Text("×\(count)").font(.caption2.weight(.heavy)).monospacedDigit().foregroundStyle(.white)
                            .dynamicTypeSize(...DynamicTypeSize.xxLarge).fixedSize()
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Daybook.action, in: Capsule())
                            .offset(x: 18, y: -2)
                    }
                }
            VStack(spacing: 1) {
                Text(vial.lotTitle).font(.footnote.weight(.bold)).foregroundStyle(Daybook.ink)
                Text(vial.stateLine).font(.caption).monospacedDigit().foregroundStyle(Daybook.muted)
            }
            .lineLimit(typeSize.isAccessibilitySize ? nil : 2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 10).padding(.vertical, 14)
        .frame(width: min(max(width, 122), 240))
        .frame(minHeight: 152, alignment: .top)
        .daybookCard(raised: selected == nil, radius: 20)
        .overlay {
            if selected == true {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Daybook.action, lineWidth: 2.5)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
