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

    var body: some View {
        let journal = store.journal
        let totals = journal.vaultSpending
        let alerts = journal.lowStockAlerts
        let entries = VaultActivity.entries(in: journal).filter {
            Vault.matches(filter, fields: [$0.title, $0.dayKey, $0.detail])
        }
        let days = Dictionary(grouping: entries, by: \.dayKey)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if filter.isEmpty {
                    AppCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            AppSectionTitle(title: "Low stock")
                            ForEach(alerts) { alert in
                                Text("\(alert.peptideName) · \(alert.count(in: journal)) on hand · Alert at \(alert.threshold) or fewer")
                                    .font(.subheadline.bold()).foregroundStyle(Daybook.ink)
                            }
                            Button { showAlerts = true } label: {
                                Label("Manage vial alerts", systemImage: "bell")
                                    .font(.subheadline.bold()).foregroundStyle(Daybook.cobalt)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Daybook.sage, in: RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(SetupPressStyle())
                            .accessibilityIdentifier("vault.alerts")
                            Divider()
                            AppSectionTitle(title: "Recorded spending")
                            ForEach(totals.keys.sorted(), id: \.self) { currency in
                                Text(Vault.money(totals[currency] ?? 0, currency: currency))
                                    .font(.title3.bold()).monospacedDigit().foregroundStyle(Daybook.ink)
                            }
                            Text(totals.isEmpty ? "Add a cost per item under Lot, source & cost when adding or editing stock." :
                                    "All saved items, including Used up. Deleted and sample items are excluded.")
                                .font(.footnote).foregroundStyle(Daybook.muted)
                        }
                    }
                    Text("Saved items and their last \(VaultChange.limit) manual changes.")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                }
                if days.isEmpty {
                    Text(filter.isEmpty ? "No stock changes yet." : "No matching activity.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                }
                ForEach(days.keys.sorted(by: >), id: \.self) { key in
                    AppSectionTitle(title: DayIdentity.formatted(key: key, rawDate: .now))
                    ForEach(days[key] ?? []) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.sample ? "Sample · \(entry.title)" : entry.title)
                                .font(.subheadline.bold()).foregroundStyle(Daybook.ink)
                            Text(entry.detail).font(.footnote).foregroundStyle(Daybook.muted)
                            Divider().padding(.top, 6)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(20)
        }
        .appBackground()
        .navigationTitle("Vault activity")
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $filter, prompt: "Search activity or lot")
        .sheet(isPresented: $showAlerts) { VaultAlertSettings().alongSheet() }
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
