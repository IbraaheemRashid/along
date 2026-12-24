import SwiftUI

/// Vault: the vials and BAC water the person has on hand, with amounts they
/// enter themselves. Storage only: nothing here is calculated from doses,
/// and Along never works out concentration or how much BAC water to add.
struct VaultView: View {
    enum Segment: Hashable { case peptides, bac }

    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var segment: Segment = .peptides
    @State private var sheet: VaultSheet?
    @State private var path: [VaultRoute] = []
    @State private var searchVisible = false
    @State private var query = ""
    @FocusState private var searching: Bool

    private var vials: [VaultVial] { store.journal.vault.filter { $0.matches(query) } }
    private var bottles: [BacWaterBottle] { store.journal.bottles.filter { $0.matches(query) } }
    private var isEmpty: Bool { store.journal.vault.isEmpty && store.journal.bottles.isEmpty }
    /// The banner already says "Sample journal"; tags only matter when the two are mixed.
    private var tagsSamples: Bool {
        let marks = store.journal.vault.map(\.isSample) + store.journal.bottles.map(\.isSample)
        return marks.contains(true) && marks.contains(false)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if isEmpty {
                        emptyShelf
                        if hasAlertChoices { records(usedUp: nil) }
                    } else {
                        AppSegmentedPicker(options: [(Segment.peptides, "Vials", "vault.segment.peptides"),
                                                     (Segment.bac, "BAC water", "vault.segment.bac")],
                                           selection: $segment)
                        if searchVisible {
                            DaybookSearchField(placeholder: "Search lot, source, storage or note", text: $query,
                                               identifier: "vault.search.field", focus: $searching)
                                .onAppear { searching = true }
                        } else if segment == .peptides {
                            lowStock
                        }
                        if segment == .peptides { peptides } else { bacWater }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 32)
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle("Vault")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: VaultRoute.self) { route in
                switch route {
                case .item(let target): VaultItemView(target: target)
                case .activity: VaultActivityView()
                case .usedUp(let kind, let query): VaultUsedUpView(kind: kind, query: query)
                }
            }
        }
        .tint(Daybook.cobalt)
        .sheet(item: $sheet) { $0 }
    }

    private func add() {
        sheet = .add(segment == .bac ? .bacWater : .vials) { savedKind in
            query = ""
            searchVisible = false
            segment = savedKind == .bacWater ? .bac : .peptides
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            DaybookTitle(title: "Vault", motif: .file, titleID: "vault.title", showMotif: false)
            if !isEmpty {
                AppIconButton(title: searchVisible ? "Close search" : "Search Vault", symbol: searchVisible ? "xmark" : "magnifyingglass",
                              identifier: "vault.search") {
                    searchVisible.toggle()
                    if !searchVisible { query = "" }
                }
                AppIconButton(title: "Add to Vault", symbol: "plus", filled: true, identifier: "vault.add", action: add)
            }
        }
        .padding(.top, 8)
    }

    // MARK: Empty

    private var emptyShelf: some View {
        let tracked = store.journal.protocolPeptides.prefix(3)
        let names = tracked.isEmpty ? [("BP", PeptideColor.green.cap), ("TI", PeptideColor.blue.cap), ("GH", PeptideColor.pink.cap)]
            : tracked.map { (PeptideBadge.monogram(for: $0.name), $0.displayColor.cap) }
        return VStack(spacing: 18) {
            HStack(alignment: .bottom, spacing: 22) {
                ForEach(Array(names.enumerated()), id: \.offset) { _, item in
                    VialDrawing(fraction: nil, tint: item.1, monogram: item.0).frame(height: 104)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 30).padding(.bottom, 16)
            .background { ShelfBackdrop(tint: Daybook.cobalt) }
            VStack(spacing: 8) {
                Text("Nothing on the shelf yet").font(.title3.weight(.bold)).foregroundStyle(Daybook.ink)
                Text("Save each vial’s lot and label amount, then link doses to the one they came from.")
                    .font(.subheadline).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center).padding(.horizontal, 20)
            SetupPrimaryButton(title: "Add to Vault", identifier: "vault.add", action: add)
                .padding(.horizontal, 18).padding(.bottom, 18)
        }
        .clipShape(RoundedRectangle(cornerRadius: DaybookChrome.hero, style: .continuous))
        .daybookCard(radius: DaybookChrome.hero)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("vault.empty")
        .tutorialSpot(.shelf, chrome: .hero, active: isEmpty)
    }

    // MARK: Vials

    @ViewBuilder private var peptides: some View {
        let vials = self.vials
        let mixed = vials.filter { $0.state == .mixed }.sorted { ($0.discardByKey ?? "~", $0.peptideName) < ($1.discardByKey ?? "~", $1.peptideName) }
        let sealed = Vault.vialGroups(vials)
        let sealedCount = vials.filter { $0.state == .unmixed }.count
        let usedUp = vials.filter { $0.state == .finished }.count
        if mixed.isEmpty && sealed.isEmpty {
            quietNote(query.isEmpty ? "No vials on the shelf. Use + to add one." : "No vials on the shelf match this search.")
        }
        if !mixed.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "In use", trailing: mixed.count == 1 ? "1 vial" : "\(mixed.count) vials")
                shelf(count: mixed.count) { wide in
                    ForEach(Array(mixed.enumerated()), id: \.element.id) { index, vial in
                        vialCard(vial, wide: wide)
                            .tutorialSpot(.shelf, chrome: .card, active: index == 0)
                    }
                }
            }
        }
        if !sealed.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "Sealed", trailing: sealedCount == 1 ? "1 vial" : "\(sealedCount) vials")
                VStack(spacing: 0) {
                    ForEach(Array(sealed.enumerated()), id: \.element[0].id) { index, group in
                        if index > 0 { Divider().overlay(Daybook.edge) }
                        sealedRow(group, first: index == 0)
                    }
                }
                .padding(.horizontal, 16).daybookCard()
                .tutorialSpot(.shelf, chrome: .card, active: mixed.isEmpty)
            }
        }
        records(usedUp: usedUp > 0 ? (.vials, usedUp == 1 ? "1 vial" : "\(usedUp) vials", "vault.used.vials") : nil)
    }

    /// Two open containers stand side by side; one gets the whole width.
    @ViewBuilder private func shelf<Cards: View>(count: Int, @ViewBuilder _ cards: @escaping (Bool) -> Cards) -> some View {
        if count == 1 || typeSize >= .xxxLarge {
            VStack(spacing: 12) { cards(!typeSize.isAccessibilitySize) }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 12)], alignment: .leading, spacing: 12) { cards(false) }
        }
    }

    private func vialCard(_ vial: VaultVial, wide: Bool) -> some View {
        let target = VaultAmountTarget.vial(vial.id)
        return ShelfCard(target: target, title: vial.peptideName, tint: vial.displayColor.cap, wash: vial.displayColor.color,
                         left: vial.remainingML ?? 0, total: vial.bacWaterAddedML ?? 0, label: vial.lotTitle,
                         discardKey: vial.discardByKey, today: store.todayKey, isSample: vial.isSample && tagsSamples, wide: wide,
                         identifier: "vault.vial.\(vial.id.uuidString)", spoken: spoken(vial)) {
            VialDrawing(fraction: vial.fillFraction ?? 0, tint: vial.displayColor.cap, monogram: PeptideBadge.monogram(for: vial.peptideName))
        } update: {
            sheet = .update(target)
        }
        .contextMenu { quickActions(target) }
    }

    private func spoken(_ vial: VaultVial) -> String {
        var parts = ["\(vial.peptideName), \(Vault.ml(vial.remainingML ?? 0)) millilitres left of \(Vault.ml(vial.bacWaterAddedML ?? 0))"]
        if let mixed = vial.mixedKey { parts.append("mixed \(VaultDay.long(mixed))") }
        if let discard = vial.discardByKey { parts.append("discard by \(VaultDay.long(discard))") }
        parts.append("\(vial.labelText) label")
        if let details = vial.details { parts.append(details.description) }
        if !vial.note.isEmpty { parts.append("note: \(vial.note)") }
        if vial.isSample { parts.append("sample") }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder private func quickActions(_ target: VaultAmountTarget) -> some View {
        Button("Update amount", systemImage: "drop.halffull") { sheet = .update(target) }
        Button("Edit details", systemImage: "pencil") { sheet = .edit(target) }
        Button("Open details", systemImage: "doc.text.magnifyingglass") { path.append(.item(target)) }
    }

    private func sealedRow(_ group: [VaultVial], first isFirstRow: Bool) -> some View {
        let first = group[0], count = group.count
        let caption = [first.details?.caption, first.note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return stockRow(target: .vial(first.id), title: first.peptideName,
                        detail: count == 1 ? "\(first.labelText) vial" : "\(count) vials, \(first.labelText.unbroken) each",
                        caption: caption, isSample: first.isSample && tagsSamples,
                        spoken: "\(first.peptideName), \(count) unmixed \(count == 1 ? "vial" : "vials"), \(first.labelText) each"
                            + stockLabel(first.details, note: first.note, sample: first.isSample)) {
            VialCluster(count: count, tint: first.displayColor.cap, monogram: PeptideBadge.monogram(for: first.peptideName))
        } action: {
            AppCapsuleButton(title: "Mix one", expands: typeSize.isAccessibilitySize,
                             identifier: isFirstRow ? "vault.mix" : "vault.mix.\(first.id.uuidString)") { sheet = .mix(first.id) }
                .accessibilityLabel("Mix one \(first.peptideName) vial")
        }
    }

    // MARK: BAC water

    @ViewBuilder private var bacWater: some View {
        let bottles = self.bottles
        let open = bottles.filter { $0.state == .open }.sorted { ($0.discardByKey ?? "~", $0.addedKey) < ($1.discardByKey ?? "~", $1.addedKey) }
        let unopened = bottles.filter { $0.state == .unopened }
        let groups = Vault.bottleGroups(unopened)
        let usedUp = bottles.filter { $0.state == .finished }.count
        if open.isEmpty && unopened.isEmpty {
            quietNote(query.isEmpty ? "No BAC water on the shelf. Use + to add a bottle." : "No bottles on the shelf match this search.")
        }
        if !open.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "Open", trailing: open.count == 1 ? "1 bottle" : "\(open.count) bottles")
                shelf(count: open.count) { wide in ForEach(open) { bottleCard($0, wide: wide) } }
            }
        }
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "Sealed", trailing: unopened.count == 1 ? "1 bottle" : "\(unopened.count) bottles")
                VStack(spacing: 0) {
                    ForEach(Array(groups.enumerated()), id: \.element[0].id) { index, group in
                        if index > 0 { Divider().overlay(Daybook.edge) }
                        unopenedRow(group)
                    }
                }
                .padding(.horizontal, 16).daybookCard()
            }
        }
        records(usedUp: usedUp > 0 ? (.bacWater, usedUp == 1 ? "1 bottle" : "\(usedUp) bottles", "vault.used.bottles") : nil)
    }

    private func bottleCard(_ bottle: BacWaterBottle, wide: Bool) -> some View {
        let target = VaultAmountTarget.bottle(bottle.id), left = bottle.remainingML ?? 0
        let lot = bottle.details?.lot ?? ""
        return ShelfCard(target: target, title: "BAC water", tint: VaultArt.bacCap, wash: VaultArt.bacCap, left: left, total: bottle.sizeML,
                         label: lot.isEmpty ? "\(Vault.ml(bottle.sizeML)) ml bottle" : "Lot \(lot)",
                         discardKey: bottle.discardByKey, today: store.todayKey, isSample: bottle.isSample && tagsSamples, wide: wide,
                         identifier: "vault.bottle.\(bottle.id.uuidString)", spoken: spoken(bottle, left: left)) {
            BacBottleDrawing(fraction: bottle.sizeML > 0 ? left / bottle.sizeML : 0)
        } update: {
            sheet = .update(target)
        }
        .contextMenu { quickActions(target) }
    }

    private func spoken(_ bottle: BacWaterBottle, left: Double) -> String {
        var parts = ["BAC water, \(Vault.ml(left)) millilitres left of \(Vault.ml(bottle.sizeML))"]
        if let opened = bottle.openedKey { parts.append("opened \(VaultDay.long(opened))") }
        if let discard = bottle.discardByKey { parts.append("discard by \(VaultDay.long(discard))") }
        if let details = bottle.details { parts.append(details.description) }
        if !bottle.note.isEmpty { parts.append(bottle.note) }
        if bottle.isSample { parts.append("sample") }
        return parts.joined(separator: ", ")
    }

    private func unopenedRow(_ group: [BacWaterBottle]) -> some View {
        let first = group[0], count = group.count
        let caption = [first.details?.caption, first.note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return stockRow(target: .bottle(first.id), title: "\(Vault.ml(first.sizeML)) ml",
                        detail: "\(count == 1 ? "1 bottle" : "\(count) bottles"), added \(VaultDay.short(first.addedKey).unbroken)",
                        caption: caption, isSample: first.isSample && tagsSamples,
                        spoken: "\(count) unopened \(Vault.ml(first.sizeML)) millilitre \(count == 1 ? "bottle" : "bottles"), added \(VaultDay.long(first.addedKey))"
                            + stockLabel(first.details, note: first.note, sample: first.isSample)) {
            BottleCluster(count: count)
        } action: {
            AppCapsuleButton(title: "Open", expands: typeSize.isAccessibilitySize, identifier: "vault.bottle.\(first.id.uuidString).open") { sheet = .open(first.id) }
                .accessibilityLabel("Open a \(Vault.ml(first.sizeML)) millilitre bottle")
        }
    }

    // MARK: Shared rows

    private func stockRow<Art: View, Action: View>(target: VaultAmountTarget, title: String, detail: String, caption: String, isSample: Bool,
                                                   spoken: String, @ViewBuilder art: () -> Art, @ViewBuilder action: () -> Action) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            NavigationLink(value: VaultRoute.item(target)) {
                HStack(spacing: 14) {
                    art()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.headline).foregroundStyle(Daybook.ink)
                        Text(detail).font(.subheadline).monospacedDigit().foregroundStyle(Daybook.muted)
                        if !caption.isEmpty { Text(caption).font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted).lineLimit(2) }
                        if isSample { SampleTag() }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 60)
                .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityHint("Shows its details")
            .accessibilityAddTraits(.isButton)
            action()
        }
        .padding(.vertical, 12)
    }

    private func stockLabel(_ details: VaultDetails?, note: String, sample: Bool) -> String {
        [details?.description, note, sample ? "sample" : nil]
            .compactMap { $0 }.filter { !$0.isEmpty }.map { ", " + $0 }.joined()
    }

    private func quietNote(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true)
            .padding(18).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
    }

    // MARK: Low stock and records

    @ViewBuilder private var lowStock: some View {
        let alerts = store.journal.lowStockAlerts
        if let first = alerts.first {
            let count = first.count(in: store.journal)
            NavigationLink(value: VaultRoute.activity) {
                HStack(spacing: 12) {
                    Image(systemName: "bell.badge.fill").foregroundStyle(Daybook.caution).accessibilityHidden(true)
                    Text(alerts.count == 1 ? "\(first.peptideName) is running low: \(count) \(count == 1 ? "vial" : "vials") on hand"
                         : "\(alerts.count) peptides are running low")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Daybook.muted).accessibilityHidden(true)
                }
                .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 52)
                .daybookCard(raised: false, radius: DaybookChrome.soft)
                .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("vault.low-stock")
        }
    }

    private var hasAlertChoices: Bool {
        !(store.journal.vaultAlerts ?? []).isEmpty || store.journal.protocolPeptides.contains { !$0.isSample }
    }

    /// What's behind you: finished items, then the timeline with spending and alerts.
    @ViewBuilder private func records(usedUp: (kind: VaultAddSheet.Kind, count: String, identifier: String)?) -> some View {
        if usedUp != nil || !searchVisible {
            VStack(spacing: 0) {
                if let usedUp {
                    recordRow("Used up", symbol: "archivebox", value: usedUp.count, route: .usedUp(usedUp.kind, query: query),
                              identifier: usedUp.identifier)
                    if !searchVisible { Divider().overlay(Daybook.edge).padding(.leading, 40) }
                }
                if !searchVisible {
                    recordRow("Activity, spending and alerts", symbol: "clock.arrow.circlepath", value: nil, route: .activity,
                              identifier: "vault.activity")
                }
            }
            .padding(.horizontal, 16).daybookCard(raised: false)
        }
    }

    private func recordRow(_ title: String, symbol: String, value: String?, route: VaultRoute, identifier: String) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.body.weight(.medium)).foregroundStyle(Daybook.cobalt).frame(width: 28).accessibilityHidden(true)
                Text(title).font(.body.weight(.medium)).foregroundStyle(Daybook.ink).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if let value { Text(value).font(.subheadline).monospacedDigit().foregroundStyle(Daybook.muted) }
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Daybook.muted).accessibilityHidden(true)
            }
            .frame(minHeight: 54).contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

extension String {
    /// Stays on one line when the words around it wrap: "5 mg", "3 Jan 2027".
    var unbroken: String { replacingOccurrences(of: " ", with: "\u{a0}") }
}

// MARK: - Shelf pieces

/// Vault dates: "13 Jan" on screen, "13 January" when spoken or on a page.
enum VaultDay {
    static func short(_ key: String) -> String {
        DayIdentity.short(key: key)
    }
    static func long(_ key: String) -> String {
        DayIdentity.short(key: key, style: .dateTime.month(.wide).day())
    }
    /// The person's own discard date, and whether it needs a look.
    static func discard(_ key: String?, today: String) -> (text: String, flagged: Bool)? {
        guard let key else { return nil }
        if key == today { return ("Discard date is today", true) }
        if key < today { return ("Discard date passed \(short(key).unbroken)", true) }
        return ("Discard by \(short(key).unbroken)", false)
    }
}

/// The wall and ledge a vial stands on.
struct ShelfBackdrop: View {
    var tint: Color
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [tint.opacity(0.10), tint.opacity(0.22)], startPoint: .top, endPoint: .bottom)
            Rectangle().fill(tint.opacity(0.34)).frame(height: 2)
            tint.opacity(0.13).frame(height: 14)
        }
    }
}

struct SampleTag: View {
    var body: some View {
        Text("Sample").font(.caption.weight(.bold)).foregroundStyle(Daybook.muted)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Daybook.well, in: Capsule())
    }
}

/// An open vial or bottle on the shelf. The card opens its page; the button
/// updates the one thing that changes, the amount left.
private struct ShelfCard<Art: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var target: VaultAmountTarget
    var title: String
    var tint: Color
    var wash: Color
    var left: Double
    var total: Double
    var label: String
    var discardKey: String?
    var today: String
    var isSample: Bool
    var wide: Bool
    var identifier: String
    var spoken: String
    @ViewBuilder var art: Art
    var update: () -> Void

    var body: some View {
        Group { if wide { wideCard } else { tile } }
            .clipShape(RoundedRectangle(cornerRadius: DaybookChrome.card, style: .continuous))
            .daybookCard()
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: DaybookChrome.card, style: .continuous))
    }

    /// Picture above, facts below, for two or more side by side.
    private var tile: some View {
        VStack(spacing: 0) {
            link {
                VStack(spacing: 0) {
                    art.frame(height: 112).padding(.top, 28).padding(.bottom, 13)
                        .frame(maxWidth: .infinity)
                        .background { ShelfBackdrop(tint: wash) }
                    facts.padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 10)
                    Spacer(minLength: 0)
                }
            }
            button.padding(.horizontal, 12).padding(.bottom, 12)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Picture on the left when it has the row to itself.
    private var wideCard: some View {
        link {
            HStack(spacing: 0) {
                art.frame(height: 126).padding(.top, 30).padding(.bottom, 13)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .frame(width: 132)
                    .background { ShelfBackdrop(tint: wash) }
                facts.padding(.top, 16).padding(.bottom, 72)
                    .frame(maxHeight: .infinity, alignment: .center)
                    .padding(.horizontal, 16)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .overlay(alignment: .bottomTrailing) {
            button.padding(.leading, 148).padding(.trailing, 16).padding(.bottom, 16)
        }
    }

    private func link<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        NavigationLink(value: VaultRoute.item(target)) { label().contentShape(Rectangle()) }
            .buttonStyle(SetupPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityHint("Shows its details")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(identifier)
    }

    private var button: some View {
        AppCapsuleButton(title: "Update amount", identifier: "\(identifier).update", action: update)
            .accessibilityLabel("Update the amount left in \(title)")
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.headline).foregroundStyle(Daybook.ink).lineLimit(2)
            Text("\(Text("\(Vault.ml(left)) ml").font(.title2.weight(.bold)).foregroundStyle(Daybook.ink)) \(Text("of \(Vault.ml(total))").font(.subheadline.weight(.medium)).foregroundStyle(Daybook.muted))")
                .monospacedDigit().contentTransition(.numericText(value: left))
            Text(label).font(.footnote.weight(.semibold)).foregroundStyle(Daybook.muted).padding(.top, 2)
            if let discard = VaultDay.discard(discardKey, today: today) {
                if discard.flagged {
                    Label(discard.text, systemImage: "exclamationmark.circle.fill")
                        .labelStyle(TightLabelStyle()).font(.footnote.weight(.semibold)).foregroundStyle(Daybook.caution)
                } else {
                    Text(discard.text).font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted)
                }
            }
            if isSample { SampleTag().padding(.top, 2) }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Icon hugging its words, for one-line flags.
struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) { configuration.icon; configuration.title }
    }
}

/// Up to three sealed vials standing together.
struct VialCluster: View {
    var count: Int
    var tint: Color
    var monogram: String
    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(0..<min(max(count, 1), 3), id: \.self) { index in
                VialDrawing(fraction: nil, tint: tint, monogram: monogram).frame(width: 29, height: 55).offset(x: CGFloat(index) * 14)
            }
        }
        .frame(width: 58, height: 55, alignment: .leading)
        .offset(x: count == 1 ? 14 : count == 2 ? 7 : 0)
        .accessibilityHidden(true)
    }
}

struct BottleCluster: View {
    var count: Int
    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(0..<min(max(count, 1), 3), id: \.self) { index in
                BacBottleDrawing(fraction: nil).frame(width: 36, height: 54).offset(x: CGFloat(index) * 11)
            }
        }
        .frame(width: 58, height: 55, alignment: .leading)
        .offset(x: count == 1 ? 11 : count == 2 ? 5 : 0)
        .accessibilityHidden(true)
    }
}
