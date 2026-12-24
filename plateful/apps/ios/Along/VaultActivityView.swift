import SwiftUI

/// Everything that happened in the Vault, newest first, with what it cost and
/// the low-stock alerts the person set.
struct VaultActivityView: View {
    @Environment(JournalStore.self) private var store
    @State private var filter = ""
    @State private var editsAlerts = false

    var body: some View {
        let journal = store.journal
        let alerts = journal.lowStockAlerts
        let entries = VaultActivity.entries(in: journal)
        let months = Dictionary(grouping: entries.filter { $0.matches(filter) }, by: \.month)
        let allSamples = !entries.isEmpty && entries.allSatisfy(\.sample)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                if filter.isEmpty {
                    if !alerts.isEmpty { lowStock(alerts) }
                    if !entries.isEmpty { VaultSpending(journal: journal, today: store.todayKey) }
                }
                if months.isEmpty {
                    Text(filter.isEmpty ? "What you add, mix and finish will be listed here." : "No matching activity.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                        .padding(18).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
                }
                ForEach(months.keys.sorted(by: >), id: \.self) { month in
                    let rows = VaultActivityRow.grouped(months[month] ?? [])
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: DayIdentity.formatted(key: rows.first?.entry.dayKey, rawDate: .now, style: .dateTime.month(.wide).year()))
                        LazyVStack(spacing: 0) {
                            ForEach(Array(rows.enumerated()), id: \.element.entry.id) { index, row in
                                let entry = row.entry
                                if index > 0 { Divider().overlay(Daybook.edge).padding(.leading, 44) }
                                NavigationLink(value: VaultRoute.item(entry.target)) {
                                    VaultActivityRow(entry: entry, count: row.count, markSample: entry.sample && !allSamples)
                                }
                                .buttonStyle(SetupPressStyle())
                                .accessibilityHint("Shows its details")
                                .accessibilityIdentifier("vault.event.\(entry.id)")
                            }
                        }
                        .padding(.horizontal, 16).daybookCard()
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .navigationTitle("Vault activity")
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Vial alerts", systemImage: alerts.isEmpty ? "bell" : "bell.badge") { editsAlerts = true }
                    .accessibilityIdentifier("vault.alerts")
            }
        }
        .searchable(text: $filter, prompt: "Search peptide, lot or ID")
        .sheet(isPresented: $editsAlerts) { VaultAlertSettings() }
    }

    private func lowStock(_ alerts: [VaultAlert]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppSectionTitle(title: "Low stock")
                Button("Edit alerts") { editsAlerts = true }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    .frame(minHeight: 44).contentShape(Rectangle()).padding(.vertical, -12)
                    .accessibilityIdentifier("vault.alerts.edit")
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(alerts.enumerated()), id: \.element.id) { index, alert in
                    if index > 0 { Divider().overlay(Daybook.edge) }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "bell.badge.fill").font(.subheadline).foregroundStyle(Daybook.caution).accessibilityHidden(true)
                        Text("\(alert.peptideName) · \(alert.count(in: store.journal)) on hand · Alert at \(alert.threshold) or fewer")
                            .font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 14)
                }
            }
            .padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading).daybookCard()
        }
    }
}

extension VaultActivity {
    var target: VaultAmountTarget { isVial ? .vial(containerID) : .bottle(containerID) }
}

private struct VaultSpending: View {
    let journal: Journal
    let today: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let totals = journal.vaultSpending
        let month = journal.vaultSpending(inMonthOf: today)
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Spending")
            VStack(alignment: .leading, spacing: 12) {
                if totals.isEmpty {
                    Text("Add what a vial or bottle cost to see monthly and total spending here.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                } else {
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                    layout {
                        column("This month", values: month, currencies: totals.keys.sorted())
                        column("All time", values: totals, currencies: totals.keys.sorted())
                    }
                    Text("Counted by the date you added each item, used-up ones included.")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).daybookCard()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("vault.spending")
    }

    private func column(_ title: String, values: [String: Int], currencies: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted)
            ForEach(currencies, id: \.self) { code in
                Text(Vault.money(values[code] ?? 0, currency: code))
                    .font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct VaultActivityRow: View {
    let entry: VaultActivity
    var count = 1
    let markSample: Bool
    @Environment(\.dynamicTypeSize) private var size

    /// Identical vials added together read as one event: "3 vials added".
    static func grouped(_ entries: [VaultActivity]) -> [(entry: VaultActivity, count: Int)] {
        var rows: [(entry: VaultActivity, count: Int)] = [], positions: [[String]: Int] = [:]
        for entry in entries {
            let key = [entry.dayKey, entry.name, entry.lot, entry.cost ?? "", "\(entry.sample)"]
            if entry.id.hasSuffix(".added"), let position = positions[key] {
                rows[position].count += 1
            } else {
                if entry.id.hasSuffix(".added") { positions[key] = rows.count }
                rows.append((entry, 1))
            }
        }
        return rows
    }

    private var detail: String { count == 1 ? entry.detail : "\(count) \(entry.isVial ? "vials" : "bottles") added" }

    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        HStack(spacing: 14) {
            Group {
                if let color = entry.color {
                    VialDrawing(fraction: nil, tint: color.cap, monogram: PeptideBadge.monogram(for: entry.name))
                } else {
                    BacBottleDrawing(fraction: nil)
                }
            }
            .frame(width: 30, height: 46)
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Text([detail, entry.lot.isEmpty ? nil : "Lot \(entry.lot)", markSample ? "Sample" : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: size.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                    Text(VaultDay.short(entry.dayKey)).font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Daybook.muted)
                    if let cost = entry.cost { Text(count == 1 ? cost : "\(cost) each").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Daybook.ink) }
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 11)
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

// MARK: - Low-stock alerts

private struct VaultAlertSettings: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(JournalStore.self) private var store
    @State private var editing: VaultAlert?

    private var names: [String] {
        let journal = store.journal
        let items = journal.vault.filter { !$0.isSample }.map(\.peptideName)
            + journal.protocolPeptides.filter { !$0.isSample }.map(\.name)
            + (journal.vaultAlerts ?? []).map(\.peptideName)
        var keys = Set<String>()
        return items.filter { keys.insert($0.lowercased()).inserted }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func color(for name: String) -> PeptideColor {
        store.journal.protocolPeptides.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.displayColor
            ?? store.journal.vault.last { $0.peptideName.caseInsensitiveCompare(name) == .orderedSame }?.displayColor
            ?? .default(for: Peptide.category(for: name))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(names.isEmpty ? "Add a vial or a peptide first. Sample items don’t count."
                         : "Vault tells you when you’re down to the number you choose. Sealed and mixed vials both count, and nothing is sent to your lock screen.")
                        .font(.subheadline).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !names.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(Array(names.enumerated()), id: \.element) { index, name in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                row(name)
                            }
                        }
                        .padding(.horizontal, 16).daybookCard()
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .appBackground()
            .navigationTitle("Vial alerts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $editing) { VaultThresholdSheet(alert: $0) }
        }
        .tint(Daybook.cobalt)
        .alongSheet()
    }

    private func row(_ name: String) -> some View {
        let rule = store.journal.vaultAlerts?.first { $0.id == name.lowercased() }
        let item = rule ?? VaultAlert(peptideName: name, threshold: 1), onHand = item.count(in: store.journal)
        return Button { editing = item } label: {
            AdaptiveRow {
                PeptideBadge(name: name, color: color(for: name), size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Text("\(onHand) on hand").font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text(rule.map { $0.threshold == 0 ? "At 0" : "At \($0.threshold) or fewer" } ?? "Off")
                    .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(rule == nil ? Daybook.muted : Daybook.cobalt)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Daybook.muted).accessibilityHidden(true)
            }
            .padding(.vertical, 11).contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("vault.alert.\(name)")
    }
}

private struct VaultThresholdSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(JournalStore.self) private var store
    let alert: VaultAlert
    @State private var threshold: Int

    init(alert: VaultAlert) {
        self.alert = alert
        _threshold = State(initialValue: alert.threshold)
    }

    private var isOn: Bool { store.journal.vaultAlerts?.contains { $0.id == alert.id } == true }

    var body: some View {
        VaultSheetFrame(title: alert.peptideName, action: "Save alert", actionID: "vault.alert.save", enabled: true, cancel: { dismiss() }) {
            save(threshold)
        } content: {
            FormCard {
                FormLine(title: "Tell me at", first: true) {
                    FormCountStepper(value: $threshold, range: 0...VaultVial.limit, noun: "vials", identifier: "vault.alert.threshold")
                }
            }
            Text(threshold == 0 ? "You’ll see a notice in Vault when none are left." : "You’ll see a notice in Vault at \(threshold) \(threshold == 1 ? "vial" : "vials") or fewer.")
                .font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted).padding(.horizontal, 4)
            if isOn {
                Button("Turn off this alert") { save(nil) }
                    .font(.body.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("vault.alert.disable")
            }
        }
        .alongSheet(detents: [.medium, .large])
    }

    private func save(_ value: Int?) {
        if store.setVaultAlert(for: alert.peptideName, threshold: value) { dismiss() }
    }
}
