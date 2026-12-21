import SwiftUI

/// A single entry on both Vault shelves. The alert stays visible even if all
/// matching vials have been removed or moved to Used up.
struct VaultActivityLink: View {
    @Environment(JournalStore.self) private var store

    var body: some View {
        let alerts = store.journal.lowStockAlerts
        NavigationLink {
            VaultActivityView()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: alerts.isEmpty ? "clock.arrow.circlepath" : "bell.badge.fill")
                VStack(alignment: .leading, spacing: 3) {
                    if let alert = alerts.first {
                        let count = alert.count(in: store.journal)
                        Text("Low stock · \(alert.peptideName) · \(count) \(count == 1 ? "vial" : "vials")")
                            .font(.subheadline.bold())
                        Text(alerts.count == 1 ? "Activity, spending & alerts" : "View all \(alerts.count) low-stock alerts")
                            .font(.footnote).foregroundStyle(Daybook.muted)
                    } else {
                        Text("Activity, spending & alerts").font(.subheadline.weight(.semibold))
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold())
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(Daybook.cobalt)
            .padding(.horizontal, 14).padding(.vertical, alerts.isEmpty ? 0 : 10)
            .frame(minHeight: 44)
            .background(Daybook.sage, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("vault.activity")
    }
}

private struct VaultActivityView: View {
    @Environment(JournalStore.self) private var store
    @State private var filter = ""
    @State private var showAlerts = false
    @State private var selected: VaultActivity?

    var body: some View {
        let journal = store.journal
        let alerts = journal.lowStockAlerts
        let entries = VaultActivity.entries(in: journal)
        let months = Dictionary(grouping: entries.filter { $0.matches(filter) }, by: \.month)
        let allSamples = !entries.isEmpty && entries.allSatisfy(\.sample)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if filter.isEmpty {
                    if !alerts.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Low stock", systemImage: "bell.badge.fill").font(.headline)
                            ForEach(alerts) { alert in
                                Text("\(alert.peptideName) · \(alert.count(in: journal)) on hand · Alert at \(alert.threshold) or fewer")
                                    .font(.subheadline)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16).daybookCard(fill: Daybook.sage)
                    }
                    VaultSpending(journal: journal, today: store.todayKey)
                }
                if months.isEmpty {
                    Text(filter.isEmpty ? "Your activity will appear here when you add stock." : "No matching activity.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                }
                ForEach(months.keys.sorted(by: >), id: \.self) { month in
                    let rows = months[month] ?? []
                    AppSectionTitle(title: DayIdentity.formatted(key: rows.first?.dayKey, rawDate: .now,
                                                                 style: .dateTime.month(.wide).year()))
                        .padding(.top, 8)
                    ForEach(rows) { entry in
                        Button { selected = entry } label: {
                            VaultActivityRow(entry: entry, markSample: entry.sample && !allSamples)
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityHint("View item details")
                        .accessibilityIdentifier("vault.event.\(entry.id)")
                        if entry.id != rows.last?.id { Divider().overlay(Daybook.edge).padding(.leading, 54) }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 44)
        }
        .appBackground()
        .navigationTitle("Vault activity")
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Manage vial alerts", systemImage: alerts.isEmpty ? "bell" : "bell.badge") { showAlerts = true }
                    .accessibilityIdentifier("vault.alerts")
            }
        }
        .searchable(text: $filter, prompt: "Search item, lot or ID")
        .sheet(isPresented: $showAlerts) { VaultAlertSettings().alongSheet() }
        .sheet(item: $selected) { entry in
            VaultActivityDetail(entry: entry, events: entries.filter { $0.containerID == entry.containerID })
                .alongSheet(detents: [.medium, .large])
        }
    }
}

private struct VaultSpending: View {
    let journal: Journal
    let today: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let totals = journal.vaultSpending
        let month = journal.vaultSpending(inMonthOf: today)
        AppCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "Spending")
                if totals.isEmpty {
                    Text("Add a cost to a vial or bottle to see monthly and total spending.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                } else {
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                    layout {
                        column("This month", values: month, currencies: totals.keys.sorted())
                        column("All time", values: totals, currencies: totals.keys.sorted())
                    }
                    Text("By date added · Includes used-up items. Excludes samples and deleted items.")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                }
            }
        }
        .accessibilityIdentifier("vault.spending")
    }

    private func column(_ title: String, values: [String: Int], currencies: [String]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline).foregroundStyle(Daybook.muted)
            ForEach(currencies, id: \.self) { code in
                Text(Vault.money(values[code] ?? 0, currency: code))
                    .font(.headline).monospacedDigit().fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct VaultActivityRow: View {
    let entry: VaultActivity
    let markSample: Bool
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        HStack(spacing: 12) {
            Group {
                if let color = entry.color {
                    VialDrawing(fraction: nil, tint: color.color, coloredCap: true)
                } else {
                    BacBottleDrawing(fraction: nil)
                }
            }
            .frame(width: 26, height: 36)
            .frame(width: 44, height: 48)
            .background(Daybook.surface, in: RoundedRectangle(cornerRadius: 14))
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.name).font(.headline)
                    Text([entry.detail, entry.lot.isEmpty ? nil : "Lot \(entry.lot)", markSample ? "Sample" : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: size.isAccessibilitySize ? .leading : .trailing, spacing: 4) {
                    Text(DayIdentity.formatted(key: entry.dayKey, rawDate: .now, style: .dateTime.month(.abbreviated).day()))
                        .font(.footnote).foregroundStyle(Daybook.muted)
                    if let cost = entry.cost { Text(cost).font(.subheadline.bold()).monospacedDigit() }
                }
            }
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Daybook.muted).accessibilityHidden(true)
        }
        .foregroundStyle(Daybook.ink).multilineTextAlignment(.leading)
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

private struct VaultActivityDetail: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let entry: VaultActivity
    let events: [VaultActivity]

    var body: some View {
        let vial = store.vial(entry.containerID)
        let bottle = store.bottle(entry.containerID)
        let details = vial?.details ?? bottle?.details
        NavigationStack {
            Form {
                Section {
                    Text(entry.name).font(.title3.bold())
                    LabeledContent(entry.isVial ? "Vial ID" : "Bottle ID", value: entry.shortID)
                        .textSelection(.enabled).accessibilityIdentifier("vault.item.id")
                    if let vial { LabeledContent("Label", value: vial.labelText) }
                    if let bottle { LabeledContent("Size", value: "\(Vault.ml(bottle.sizeML)) ml") }
                    if let details {
                        field("Lot", details.lot)
                        field("Source", details.source)
                        field("Location", details.location)
                        field("Certificate", details.certificate)
                        field("Cost", details.price)
                    }
                    if let key = vial?.discardByKey ?? bottle?.discardByKey {
                        field("Discard by", DayIdentity.formatted(key: key, rawDate: .now))
                    }
                    field("Note", vial?.note ?? bottle?.note)
                } header: {
                    if entry.sample { Text("Sample item") }
                }
                Section("Activity") {
                    ForEach(events) { event in
                        LabeledContent(event.detail, value: DayIdentity.formatted(key: event.dayKey, rawDate: .now))
                            .foregroundStyle(entry.id == event.id ? Daybook.cobalt : Daybook.ink)
                    }
                }
            }
            .scrollContentBackground(.hidden).appBackground()
            .navigationTitle(entry.isVial ? "Vial details" : "Bottle details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    @ViewBuilder private func field(_ title: String, _ value: String?) -> some View {
        if let value, !value.isEmpty { LabeledContent(title, value: value).textSelection(.enabled) }
    }
}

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

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Text("Choose a count for each peptide. Vault shows an alert at or below that count, including zero. Mixed and unmixed vials count until marked used up. No push notifications.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                    if names.isEmpty {
                        Text("Add a vial or peptide to set an alert. Sample items don’t count.")
                            .font(.headline).foregroundStyle(Daybook.ink)
                    }
                    ForEach(names, id: \.self) { name in
                        let rule = store.journal.vaultAlerts?.first { $0.id == name.lowercased() }
                        let item = rule ?? VaultAlert(peptideName: name, threshold: 0)
                        Button { editing = item } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(name).font(.headline).foregroundStyle(Daybook.ink)
                                    Text("\(item.count(in: store.journal)) on hand")
                                        .font(.footnote).foregroundStyle(Daybook.muted)
                                }
                                Spacer()
                                Text(rule.map { "≤ \($0.threshold)" } ?? "Off").font(.subheadline.bold())
                                Image(systemName: "chevron.right").font(.caption.bold())
                            }
                            .foregroundStyle(Daybook.cobalt)
                            .multilineTextAlignment(.leading)
                            .padding(16).daybookCard()
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityIdentifier("vault.alert.\(name)")
                    }
                }
                .padding(20)
            }
            .appBackground()
            .navigationTitle("Vial alerts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $editing) { alert in
                VaultThresholdSheet(alert: alert).alongSheet(detents: [.medium, .large])
            }
        }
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(alert.peptideName).font(.title2.bold()).foregroundStyle(Daybook.ink)
                    Stepper(value: $threshold, in: 0...VaultVial.limit) {
                        Text("Alert at \(threshold) or fewer").font(.headline).foregroundStyle(Daybook.ink)
                    }
                    .frame(minHeight: 44).accessibilityIdentifier("vault.alert.threshold")
                    SetupPrimaryButton(title: "Save alert", identifier: "vault.alert.save") { save(threshold) }
                    if store.journal.vaultAlerts?.contains(where: { $0.id == alert.id }) == true {
                        Button("Turn off alert") { save(nil) }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(Daybook.cobalt)
                            .accessibilityIdentifier("vault.alert.disable")
                    }
                }
                .padding(20)
            }
            .appBackground()
            .navigationTitle("Low stock")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func save(_ value: Int?) {
        if store.setVaultAlert(for: alert.peptideName, threshold: value) { dismiss() }
    }
}
