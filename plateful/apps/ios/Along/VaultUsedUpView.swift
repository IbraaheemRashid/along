import SwiftUI

/// Finished vials or bottles by the day they ran out. Each keeps its record
/// and can go back on the shelf.
struct VaultUsedUpView: View {
    var kind: VaultAddSheet.Kind
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var query: String
    @State private var restoreFeedback = 0

    init(kind: VaultAddSheet.Kind, query: String = "") {
        self.kind = kind
        _query = State(initialValue: query)
    }

    private struct Item: Identifiable {
        var target: VaultAmountTarget
        var day: String
        var title: String
        var detail: String
        var art: AnyView
        var id: UUID { target.uuid }
    }

    private var items: [Item] {
        let all: [Item] = switch kind {
        case .vials:
            store.journal.vault.filter { $0.state == .finished && $0.matches(query) }.map { vial in
                Item(target: .vial(vial.id), day: vial.finishedKey ?? "", title: vial.peptideName,
                     detail: [vial.lotTitle, last(vial.remainingML, of: vial.bacWaterAddedML) ?? "Never mixed"].joined(separator: "\n"),
                     art: AnyView(VialDrawing(fraction: vial.fillFraction, tint: vial.displayColor.cap, monogram: PeptideBadge.monogram(for: vial.peptideName))))
            }
        case .bacWater:
            store.journal.bottles.filter { $0.state == .finished && $0.matches(query) }.map { bottle in
                Item(target: .bottle(bottle.id), day: bottle.finishedKey ?? "", title: "BAC water",
                     detail: [bottle.details.flatMap { $0.lot.isEmpty ? nil : "Lot \($0.lot)" } ?? "\(Vault.ml(bottle.sizeML)) ml bottle",
                              last(bottle.remainingML, of: bottle.sizeML) ?? "Never opened"].joined(separator: "\n"),
                     art: AnyView(BacBottleDrawing(fraction: bottle.openedKey == nil ? nil : (bottle.remainingML ?? 0) / max(bottle.sizeML, 0.01))))
            }
        }
        return all.sorted { $0.day > $1.day }
    }

    private func last(_ left: Double?, of total: Double?) -> String? {
        guard let left, let total else { return nil }
        return "Last entry \(Vault.ml(left)) of \(Vault.ml(total)) ml"
    }

    var body: some View {
        let items = self.items
        let days = Dictionary(grouping: items, by: \.day)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                if items.isEmpty {
                    Text(query.isEmpty ? "Nothing used up yet." : "No used-up items match this search.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                        .padding(18).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
                }
                ForEach(days.keys.sorted(by: >), id: \.self) { day in
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: DayIdentity.formatted(key: day, rawDate: .now))
                        VStack(spacing: 0) {
                            ForEach(Array((days[day] ?? []).enumerated()), id: \.element.id) { index, item in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                row(item)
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
        .searchable(text: $query, prompt: "Search used-up items")
        .navigationTitle("Used up").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sensoryFeedback(.success, trigger: restoreFeedback)
    }

    private func row(_ item: Item) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            NavigationLink(value: VaultRoute.item(item.target)) {
                HStack(spacing: 14) {
                    item.art.frame(width: 40, height: 60).saturation(0.35).opacity(0.75)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.headline).foregroundStyle(Daybook.ink)
                        Text(item.detail).font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows its details")
            AppCapsuleButton(title: "Restore", expands: typeSize.isAccessibilitySize, identifier: "vault.used.\(item.id.uuidString).restore") {
                let done = switch item.target {
                case .vial(let id): store.restoreVial(id)
                case .bottle(let id): store.restoreBottle(id)
                }
                if done { restoreFeedback += 1; store.showToast("Back on the shelf") }
            }
            .accessibilityLabel("Restore \(item.title)")
        }
        .padding(.vertical, 12)
    }
}

/// Corrects when an item ran out.
struct VaultDateCorrection: View {
    let target: VaultAmountTarget
    @State var date: Date
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?

    var body: some View {
        VaultSheetFrame(title: "Used-up date", action: "Save date", actionID: "vault.used.date.save", enabled: true, cancel: { dismiss() }) {
            guard let key = DayIdentity.key(for: date) else { return }
            let isVial = if case .vial = target { true } else { false }
            if store.editUsedUpDate(id: target.uuid, isVial: isVial, dayKey: key) {
                dismiss()
            } else {
                message = store.error
                store.error = nil
            }
        } content: {
            FormCard {
                FormLine(title: "Used up on", first: true) {
                    DatePicker("Used up on", selection: $date, in: ...Date.now, displayedComponents: .date).labelsHidden()
                        .accessibilityIdentifier("vault.used.date")
                }
            }
            if let message {
                Label(message, systemImage: "exclamationmark.circle.fill").labelStyle(TightLabelStyle())
                    .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.caution).fixedSize(horizontal: false, vertical: true)
            }
        }
        .alongSheet(detents: [.medium, .large])
    }
}
