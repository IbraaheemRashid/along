import SwiftUI

/// Vault: the vials and BAC water the person has on hand, with amounts they
/// enter themselves. Storage only — nothing here is calculated from doses,
/// and Along never works out concentration or how much BAC water to add.
struct VaultView: View {
    enum Segment: Hashable { case peptides, bac }
    enum Sheet: Identifiable {
        case stock(VaultStock)
        case add, update(VaultAmountTarget), mix(UUID), open(UUID), editVial(UUID), editBottle(UUID)
        var id: String {
            switch self {
            case .stock: "stock"
            case .add: "add"
            case .update(let target): "update.\(target.id)"
            case .mix(let id): "mix.\(id)"
            case .open(let id): "open.\(id)"
            case .editVial(let id): "edit.vial.\(id)"
            case .editBottle(let id): "edit.bottle.\(id)"
            }
        }
    }

    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var segment: Segment = .peptides
    @State private var sheet: Sheet?
    @State private var finishFeedback = 0
    @State private var pendingFinish: VaultAmountTarget?

    @State private var searchVisible = false
    @State private var query = ""
    @FocusState private var searching: Bool
    private var vials: [VaultVial] { store.journal.vault.filter { $0.matches(query) } }
    private var bottles: [BacWaterBottle] { store.journal.bottles.filter { $0.matches(query) } }
    private var isEmpty: Bool { store.journal.vault.isEmpty && store.journal.bottles.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !store.showsPlusFeatures {
                        DaybookTitle(title: "Vault", motif: .book, titleID: "vault.title", showMotif: false).padding(.top, 8)
                        let kept = store.journal.vault.count + store.journal.bottles.count
                        PlusLockedCard(feature: .vials, note: kept == 0 ? nil
                                       : "Your \(kept) saved \(kept == 1 ? "record is" : "records are") kept and come back with Plus.")
                    } else {
                    header
                    if isEmpty {
                        if !(store.journal.vaultAlerts ?? []).isEmpty || store.journal.protocolPeptides.contains(where: { !$0.isSample }) {
                            VaultActivityLink()
                        }
                        emptyState
                    } else {
                        AppSegmentedPicker(options: [(Segment.peptides, "Vials", "vault.segment.peptides"),
                                                     (Segment.bac, "BAC water", "vault.segment.bac")],
                                           selection: $segment)
                        if !searchVisible { VaultActivityLink() }
                        if searchVisible {
                            DaybookSearchField(placeholder: "Search lot, source, storage or note", text: $query,
                                               identifier: "vault.search.field", focus: $searching)
                                .onAppear { searching = true }
                        }
                        if segment == .peptides {
                            peptides
                        } else {
                            bacWater
                        }
                    }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .appBackground()
            .navigationTitle("Vault")
            .toolbar(.hidden, for: .navigationBar)
        }
        .sensoryFeedback(.success, trigger: finishFeedback)
        .sheet(item: $sheet) { item in
            switch item {
            case .stock(let group): VaultStockSheet(group: group)
            case .add:
                VaultAddSheet(initialKind: segment == .bac ? .bacWater : .vials) { savedKind in
                    query = ""
                    searchVisible = false
                    segment = savedKind == .bacWater ? .bac : .peptides
                }
            case .update(let target): VaultAmountSheet(target: target)
            case .mix(let id): VaultMixSheet(vialID: id)
            case .open(let id): VaultOpenBottleSheet(bottleID: id)
            case .editVial(let id): VaultMixedEditSheet(vialID: id)
            case .editBottle(let id): VaultBottleEditSheet(bottleID: id)
            }
        }
        .confirmationDialog(finishTitle, isPresented: Binding(get: { pendingFinish != nil }, set: { if !$0 { pendingFinish = nil } }),
                            titleVisibility: .visible) {
            Button("Mark as finished") { finishPending() }
                .accessibilityIdentifier("vault.finish.confirm")
            Button("Cancel", role: .cancel) { pendingFinish = nil }
        } message: {
            Text("It moves to Used up. You can restore it from there.")
        }
    }

    private var finishTitle: String {
        if case .bottle = pendingFinish { return "Is this bottle finished?" }
        return "Is this vial finished?"
    }

    private func finishPending() {
        guard let target = pendingFinish else { return }
        pendingFinish = nil
        let finished = switch target {
        case .vial(let id): store.finishVial(id)
        case .bottle(let id): store.finishBottle(id)
        }
        if finished {
            finishFeedback += 1
            store.showToast("Moved to Used up")
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            DaybookTitle(title: "Vault", motif: .file, titleID: "vault.title", showMotif: false)
            if !isEmpty {
                Button {
                    searchVisible.toggle()
                    if !searchVisible { query = "" }
                } label: {
                    Label(searchVisible ? "Close search" : "Search Vault", systemImage: searchVisible ? "xmark" : "magnifyingglass")
                        .labelStyle(.iconOnly).foregroundStyle(Daybook.ink)
                        .frame(width: 44, height: 44).background(Daybook.surface, in: Circle())
                }
                .accessibilityIdentifier("vault.search")
            }
            Button { sheet = .add } label: {
                Label("Add", systemImage: "plus").font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(Daybook.onCobalt)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(Daybook.cobalt, in: Capsule())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("Add to Vault")
            .accessibilityIdentifier("vault.add")
            .tutorialSpot(.shelf, chrome: .addControl, active: isEmpty)
        }
        .padding(.top, 8)
    }

    private var emptyState: some View {
        AppCard(padding: 22) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Nothing in your Vault yet. Add the vials and BAC water you have so you can keep track of what’s left.")
                    .font(.subheadline).foregroundStyle(SetupTheme.muted).fixedSize(horizontal: false, vertical: true)
                AppCapsuleButton(title: "Add to Vault", primary: true, identifier: "vault.empty.add") { sheet = .add }
            }
        }
        .accessibilityIdentifier("vault.empty")
    }

    // MARK: Peptides

    @ViewBuilder private var peptides: some View {
        let vials = self.vials
        let mixedVials = vials.filter { $0.state == .mixed }.sorted { ($0.discardByKey ?? "~", $0.peptideName) < ($1.discardByKey ?? "~", $1.peptideName) }
        let unmixedGroups = Vault.vialGroups(vials)
        let unmixedCount = vials.filter { $0.state == .unmixed }.count
        let usedUp = vials.filter { $0.state == .finished }.count
        if mixedVials.isEmpty && unmixedCount == 0 {
            sectionNote(!query.isEmpty ? "No active vials match this search." : "No vials in use. Add vials to keep track of what you have.")
        }
        if !mixedVials.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                AppSectionTitle(title: "Mixed, in use", trailing: "\(mixedVials.count)")
                ForEach(Array(mixedVials.enumerated()), id: \.element.id) { index, vial in
                    mixedCard(vial)
                        .tutorialSpot(.shelf, chrome: .card, active: unmixedGroups.isEmpty && index == 0)
                }
            }
        }
        if !unmixedGroups.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                AppSectionTitle(title: "Not mixed yet", trailing: unmixedCount == 1 ? "1 vial" : "\(unmixedCount) vials")
                // One card per sealed lot so the shelf spotlight can match the same
                // daybook chrome outline the person sees — not a row inside a list.
                ForEach(Array(unmixedGroups.enumerated()), id: \.element[0].id) { index, group in
                    sealedLotCard(group, first: index == 0)
                        .tutorialSpot(.shelf, chrome: .card, active: index == 0)
                }
            }
        }
        if usedUp > 0 {
            usedUpRow(.vials, count: usedUp, noun: usedUp == 1 ? "vial" : "vials", identifier: "vault.used.vials")
        }
    }

    private func mixedCard(_ vial: VaultVial) -> some View {
        let total = vial.bacWaterAddedML ?? 0
        let left = vial.remainingML ?? 0
        let details = [vial.mixedKey.map { "Mixed \(Self.short($0))" }, discardText(vial.discardByKey)]
            .compactMap { $0 }.joined(separator: " · ")
        return AppCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 4) {
                    layout(spacing: 16) {
                        VialDrawing(fraction: total > 0 ? left / total : 0, tint: vial.displayColor.color)
                            .frame(width: 40, height: 70)
                        VStack(alignment: .leading, spacing: 4) {
                            nameLine(vial.peptideName, color: vial.displayColor, sample: vial.isSample)
                            amountLine(left: left, total: total)
                            if !details.isEmpty { Text(details).font(.footnote).foregroundStyle(SetupTheme.muted) }
                            Text([vial.labelText + " label", vial.details?.caption]
                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") + "  #\(vial.shortID)")
                                .font(.footnote.weight(.medium)).foregroundStyle(Daybook.cobalt)
                            if !vial.note.isEmpty { Text(vial.note).font(.footnote).foregroundStyle(SetupTheme.muted).lineLimit(2) }
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(mixedLabel(vial, left: left, total: total))
                    .accessibilityIdentifier("vault.vial.\(vial.id.uuidString)")
                    Spacer(minLength: 0)
                    // Not prefixed "vault.vial." so it never reads as the card itself.
                    editButton(label: "Edit \(vial.peptideName) vial", identifier: "vault.edit.vial.\(vial.id.uuidString)") {
                        sheet = .editVial(vial.id)
                    }
                }
                layout(spacing: 10) {
                    AppCapsuleButton(title: "Update amount", primary: true, identifier: "vault.vial.\(vial.id.uuidString).update") {
                        sheet = .update(.vial(vial.id))
                    }
                    AppCapsuleButton(title: "Finished", identifier: "vault.vial.\(vial.id.uuidString).finish") {
                        pendingFinish = .vial(vial.id)
                    }
                }
            }
        }
    }

    private func mixedLabel(_ vial: VaultVial, left: Double, total: Double) -> String {
        var parts = ["\(vial.peptideName), \(Vault.ml(left)) millilitres left of \(Vault.ml(total))"]
        if let mixed = vial.mixedKey { parts.append("mixed \(Self.long(mixed))") }
        if let discard = vial.discardByKey { parts.append("discard by \(Self.long(discard))") }
        parts.append("\(vial.labelText) label, vial \(vial.shortID)")
        if let details = vial.details { parts.append(details.description) }
        if !vial.note.isEmpty { parts.append("note: \(vial.note)") }
        if vial.isSample { parts.append("sample") }
        return parts.joined(separator: ", ")
    }

    /// Sealed lot as its own daybook card so shelf coach marks share the card outline.
    private func sealedLotCard(_ group: [VaultVial], first isFirstRow: Bool) -> some View {
        unmixedRow(group, first: isFirstRow)
            .padding(.horizontal, 18)
            .padding(.vertical, 4)
            .daybookCard()
    }

    private func unmixedRow(_ group: [VaultVial], first isFirstRow: Bool) -> some View {
        let first = group[0]
        let count = group.count
        let amount = first.labelText
        return layout(spacing: 8) {
            Button { sheet = .stock(.vials(group)) } label: {
                HStack(spacing: 8) {
                    PeptideBadge(name: first.peptideName, color: first.displayColor, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        nameLine(first.peptideName, color: first.displayColor, sample: group.contains(where: \.isSample), dot: false)
                        Text(count == 1
                             ? "\(amount) label · Still sealed · #\(first.shortID)"
                             : "\(count) vials · \(amount) each")
                            .font(.footnote).foregroundStyle(SetupTheme.muted)
                        if let lot = first.details?.lot, !lot.isEmpty {
                            Text(count == 1 ? "Lot \(lot)" : "Lot \(lot) · \(count) sealed")
                                .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                        }
                        stockCaption(first.details.map { VaultDetails(source: $0.source, location: $0.location, certificate: $0.certificate, priceMinor: $0.priceMinor, currency: $0.currency) },
                                     note: first.note)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "pencil").font(.footnote).foregroundStyle(Daybook.cobalt)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(first.peptideName), \(count) unmixed \(count == 1 ? "vial" : "vials"), \(amount) each" + stockLabel(first.details, note: first.note, sample: first.isSample))
            .accessibilityHint("Edit details for this group")
            Button { sheet = .mix(first.id) } label: {
                Text("Mix one").font(.system(.subheadline, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(SetupTheme.tile, in: Capsule())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("Mix one \(first.peptideName) vial")
            .accessibilityIdentifier(isFirstRow ? "vault.mix" : "vault.mix.\(first.id.uuidString)")
        }
        .padding(.vertical, 12)
    }

    // MARK: BAC water

    @ViewBuilder private var bacWater: some View {
        let bottles = self.bottles
        let open = bottles.filter { $0.state == .open }.sorted { ($0.discardByKey ?? "~", $0.addedKey) < ($1.discardByKey ?? "~", $1.addedKey) }
        let unopened = bottles.filter { $0.state == .unopened }
        let usedUp = bottles.filter { $0.state == .finished }.count
        if open.isEmpty && unopened.isEmpty {
            sectionNote(!query.isEmpty ? "No active bottles match this search." : "No BAC water in use. Add bottles to keep track of what you have.")
        }
        if !open.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                AppSectionTitle(title: open.count == 1 ? "Open bottle" : "Open bottles", trailing: "\(open.count)")
                ForEach(open) { bottle in openCard(bottle) }
            }
        }
        if !unopened.isEmpty {
            let groups = Vault.bottleGroups(unopened)
            VStack(alignment: .leading, spacing: 12) {
                AppSectionTitle(title: "Unopened", trailing: unopened.count == 1 ? "1 bottle" : "\(unopened.count) bottles")
                listCard {
                    ForEach(Array(groups.enumerated()), id: \.element[0].id) { index, group in
                        if index > 0 { Divider().overlay(SetupTheme.border) }
                        unopenedRow(group)
                    }
                }
            }
        }
        if usedUp > 0 {
            usedUpRow(.bacWater, count: usedUp, noun: usedUp == 1 ? "bottle" : "bottles", identifier: "vault.used.bottles")
        }
    }

    private func bottleLabel(_ bottle: BacWaterBottle, left: Double) -> String {
        var parts = ["BAC water, \(Vault.ml(left)) millilitres left of \(Vault.ml(bottle.sizeML))"]
        if let opened = bottle.openedKey { parts.append("opened \(Self.long(opened))") }
        if let discard = bottle.discardByKey { parts.append("discard by \(Self.long(discard))") }
        if let details = bottle.details { parts.append(details.description) }
        if !bottle.note.isEmpty { parts.append(bottle.note) }
        if bottle.isSample { parts.append("sample") }
        return parts.joined(separator: ", ")
    }

    private func openCard(_ bottle: BacWaterBottle) -> some View {
        let left = bottle.remainingML ?? 0
        let details = [bottle.openedKey.map { "Opened \(Self.short($0))" }, discardText(bottle.discardByKey)]
            .compactMap { $0 }.joined(separator: " · ")
        return AppCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 4) {
                    layout(spacing: 16) {
                        BacBottleDrawing(fraction: bottle.sizeML > 0 ? left / bottle.sizeML : 0)
                            .frame(width: 44, height: 68)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: "drop.fill").font(.caption).foregroundStyle(VaultArt.bacCap)
                                Text("BAC water · \(Vault.ml(bottle.sizeML)) ml").font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
                                if bottle.isSample { sampleTag }
                            }
                            amountLine(left: left, total: bottle.sizeML)
                            if !details.isEmpty { Text(details).font(.footnote).foregroundStyle(SetupTheme.muted) }
                            stockCaption(bottle.details, note: "")
                            if !bottle.note.isEmpty { Text(bottle.note).font(.footnote).foregroundStyle(SetupTheme.muted).lineLimit(2) }
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(bottleLabel(bottle, left: left))
                    .accessibilityIdentifier("vault.bottle.\(bottle.id.uuidString)")
                    Spacer(minLength: 0)
                    editButton(label: "Edit BAC water bottle", identifier: "vault.edit.bottle.\(bottle.id.uuidString)") {
                        sheet = .editBottle(bottle.id)
                    }
                }
                layout(spacing: 10) {
                    AppCapsuleButton(title: "Update amount", primary: true, identifier: "vault.bottle.\(bottle.id.uuidString).update") {
                        sheet = .update(.bottle(bottle.id))
                    }
                    AppCapsuleButton(title: "Finished", identifier: "vault.bottle.\(bottle.id.uuidString).finish") {
                        pendingFinish = .bottle(bottle.id)
                    }
                }
            }
        }
    }

    private func unopenedRow(_ group: [BacWaterBottle]) -> some View {
        let first = group[0]
        return layout(spacing: 8) {
            Button { sheet = .stock(.bottles(group)) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "drop").foregroundStyle(Daybook.cobalt)
                        .frame(width: 36, height: 36).background(Daybook.paper, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("\(Vault.ml(first.sizeML)) ml").font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
                            if group.contains(where: \.isSample) { sampleTag }
                        }
                        Text("×\(group.count) · added \(Self.short(first.addedKey))").font(.footnote).foregroundStyle(SetupTheme.muted)
                        stockCaption(first.details, note: first.note)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "pencil").font(.footnote).foregroundStyle(Daybook.cobalt)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(group.count) unopened \(Vault.ml(first.sizeML)) millilitre \(group.count == 1 ? "bottle" : "bottles"), added \(Self.long(first.addedKey))" + stockLabel(first.details, note: first.note, sample: first.isSample))
            .accessibilityHint("Edit details for this group")
            Button { sheet = .open(first.id) } label: {
                Text("Open").font(.system(.subheadline, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                    .padding(.horizontal, 18).frame(minHeight: 44)
                    .background(SetupTheme.tile, in: Capsule())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("Open a \(Vault.ml(first.sizeML)) millilitre bottle")
            .accessibilityIdentifier("vault.bottle.\(first.id.uuidString).open")
        }
        .padding(.vertical, 12)
    }

    // MARK: Pieces

    private func editButton(label: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "pencil")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Daybook.cobalt)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    /// Side by side normally; stacked at accessibility text sizes.
    @ViewBuilder private func layout<Content: View>(spacing: CGFloat, @ViewBuilder _ content: () -> Content) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: spacing) { content() }
        } else {
            HStack(alignment: .center, spacing: spacing) { content() }
        }
    }

    private func listCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 18).padding(.vertical, 4)
            .daybookCard()
    }

    private func nameLine(_ name: String, color: PeptideColor, sample: Bool, dot: Bool = true) -> some View {
        let title = HStack(spacing: 6) {
            if dot { PeptideDot(color: color, size: 9) }
            Text(name).font(.system(.headline, weight: .bold)).foregroundStyle(SetupTheme.ink)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                title
                if sample { sampleTag }
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 3) {
                title
                if sample { sampleTag }
            }
        }
    }

    private var sampleTag: some View {
        Text("Sample").font(.caption.bold()).foregroundStyle(SetupTheme.muted)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(SetupTheme.tile, in: Capsule())
    }

    /// "1.2 ml left of 2 ml": exactly what the person entered.
    private func amountLine(left: Double, total: Double) -> some View {
        let amount = Text("\(Vault.ml(left)) ml").font(.system(.title, weight: .bold)).monospacedDigit().foregroundStyle(SetupTheme.ink)
        let total = Text("left of \(Vault.ml(total)) ml").font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(SetupTheme.muted)
        return Text("\(amount) \(total)").fixedSize(horizontal: false, vertical: true)
    }

    private func discardText(_ key: String?) -> String? {
        guard let key else { return nil }
        if key == store.todayKey { return "Discard date today" }
        if key < store.todayKey { return "Discard date passed · \(Self.short(key))" }
        return "Discard by \(Self.short(key))"
    }

    private func stockLabel(_ details: VaultDetails?, note: String, sample: Bool) -> String {
        [details?.description, note, sample ? "sample" : nil]
            .compactMap { $0 }.filter { !$0.isEmpty }.map { ", " + $0 }.joined()
    }

    @ViewBuilder private func stockCaption(_ details: VaultDetails?, note: String) -> some View {
        let text = [details?.description, note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        if !text.isEmpty {
            Text(text).font(.footnote.weight(.medium)).foregroundStyle(Daybook.cobalt)
        }
    }

    private func sectionNote(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(SetupTheme.muted).fixedSize(horizontal: false, vertical: true)
    }

    private func usedUpRow(_ kind: VaultAddSheet.Kind, count: Int, noun: String, identifier: String) -> some View {
        NavigationLink {
            VaultUsedUpView(kind: kind, query: query)
        } label: {
            HStack {
                Text("Used up").font(.system(.subheadline, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                Spacer()
                Text("\(count) \(noun)").font(.subheadline).foregroundStyle(SetupTheme.muted)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(SetupTheme.muted)
            }
            .padding(.horizontal, 18).frame(minHeight: 52)
            .daybookCard(raised: false, radius: DaybookChrome.soft)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }

    static func short(_ key: String) -> String {
        DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.month(.abbreviated).day())
    }

    static func long(_ key: String) -> String {
        DayIdentity.formatted(key: key, rawDate: .now, style: .dateTime.month(.wide).day())
    }
}
