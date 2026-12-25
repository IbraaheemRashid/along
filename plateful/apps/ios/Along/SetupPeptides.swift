import SwiftUI

// MARK: - Choosing peptides

struct SetupCompoundsPage: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var search = ""
    @FocusState private var searching: Bool

    private var draft: SetupDraft { store.setup }
    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var peptides: [TrackedPeptide] { draft.initialPeptides(startKey: store.todayKey) }
    private var limitHint: String? {
        draft.compounds.count >= SetupDraft.compoundLimit ? "\(SetupDraft.compoundLimit) maximum selected" : nil
    }

    var body: some View {
        SetupScrollPage {
            // Results sit right under the field, clear of the keyboard, while someone types.
            if !searching {
                Group {
                    SetupHeading(title: "Which peptides do you want to track?")
                    SetupShelf(peptides: peptides).padding(.top, 18)
                }
                .transition(.opacity)
            }
            searchField.padding(.top, searching ? 0 : 18)
            if query.isEmpty { browse } else { results }
        }
        .animation(reduceMotion ? nil : DaybookMotion.out(0.22), value: searching)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.body.weight(.semibold)).foregroundStyle(Daybook.muted).accessibilityHidden(true)
            TextField("Search \(Peptide.library.count) peptides", text: $search).focused($searching)
                .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done)
                .onSubmit { searching = false }
                .accessibilityIdentifier("setup.compounds.search")
            if !search.isEmpty {
                Button { search = "" } label: {
                    Label("Clear search", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                        .foregroundStyle(Daybook.muted).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 16).padding(.trailing, search.isEmpty ? 16 : 4).frame(minHeight: 52)
        .daybookCard(radius: DaybookChrome.search)
    }

    @ViewBuilder private var browse: some View {
        section("Commonly tracked", hint: limitHint) {
            ForEach(Peptide.popular) { chip($0.name) }
        }
        let others = draft.compounds.filter { name in !Peptide.popular.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame } }
        if !others.isEmpty {
            section("Also added") { ForEach(others, id: \.self) { chip($0) } }
        }
    }

    @ViewBuilder private var results: some View {
        let matches = Peptide.matches(query)
        if matches.isEmpty {
            if let limitHint { limitText(limitHint).padding(.top, 16) }
            MissingPeptideActions(query: query, customIdentifier: "setup.compounds.add", addCustom: addCustom).padding(.top, 14)
        } else {
            section("Results", hint: limitHint) {
                ForEach(matches) { chip($0.name, matching: Peptide.matchedAlias(for: $0.name, query: query)) }
                if !matches.contains(where: { $0.name.caseInsensitiveCompare(query) == .orderedSame }) && SetupDraft.validCompound(query) {
                    AlongChip(title: "Add “\(query)”", selected: false, symbol: "plus", identifier: "setup.compounds.add", action: addCustom)
                }
            }
        }
    }

    private func chip(_ name: String, matching alias: String? = nil) -> some View {
        AlongChip(title: name, detail: alias, selected: draft.contains(name), dot: color(of: name), identifier: "setup.compound.\(name)") {
            let before = draft.compounds
            store.setup.toggleCompound(name)
            // At the limit nothing changes, so keep the search and its hint on screen.
            if !query.isEmpty && draft.compounds != before { search = ""; searching = false }
        }
    }

    /// Chosen peptides already wear the colour they will have in the app.
    private func color(of name: String) -> PeptideColor {
        peptides.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.displayColor
            ?? .default(for: Peptide.category(for: name))
    }

    private func addCustom() {
        guard SetupDraft.validCompound(query) else { return }
        let canonical = Peptide.library.first { $0.name.caseInsensitiveCompare(query) == .orderedSame }?.name ?? query
        if !draft.contains(canonical) { store.setup.toggleCompound(canonical) }
        searching = false
        if draft.contains(canonical) { search = "" }
    }

    private func limitText(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(Daybook.cobalt)
            .accessibilityIdentifier("setup.compounds.limit")
    }

    private func section<Content: View>(_ title: String, hint: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                AppSectionTitle(title: title)
                if let hint { limitText(hint) }
            }
            SetupFlowLayout(spacing: 7) { content() }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 20)
    }
}

struct MissingPeptideActions: View {
    @Environment(JournalStore.self) private var store
    let query: String
    let customIdentifier: String
    let addCustom: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("No match for “\(query)”").font(.headline).foregroundStyle(Daybook.ink)
            if SetupDraft.validCompound(query) {
                SetupFlowLayout {
                    AppCapsuleButton(title: "Add as custom", symbol: "plus", primary: true, identifier: customIdentifier, action: addCustom)
                    AppCapsuleButton(title: "Request this peptide", identifier: "peptide.request") { store.requestPeptide(query) }
                        .disabled(store.hasRequestedPeptide(query))
                        .opacity(store.hasRequestedPeptide(query) ? 0.5 : 1)
                }
                Text(store.hasRequestedPeptide(query) ? "Request saved on this device." : "Custom peptides work like any other. A request saves a note on this iPhone.")
                    .font(.footnote).foregroundStyle(Daybook.muted)
                    .accessibilityIdentifier("peptide.request.status")
            } else {
                Text("Enter a name of up to \(SetupDraft.compoundNameLimit) characters.")
                    .font(.footnote).foregroundStyle(Daybook.muted)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard()
    }
}

// MARK: - What's on the shelf

/// The first vials, copied from their labels. Everything here is optional.
struct SetupShelfPage: View {
    @Environment(JournalStore.self) private var store
    @State private var amounts: [String: String] = [:]

    var body: some View {
        SetupScrollPage {
            SetupHeading(title: "What’s on the shelf?", subtitle: "Copy the label of a vial you have. The lot number tells two vials apart. Skip any that haven’t arrived.")
            VStack(spacing: 14) {
                ForEach(store.setup.initialPeptides(startKey: store.todayKey), id: \.name) { peptide in
                    card(for: peptide)
                }
            }
            .padding(.top, SetupSpacing.section)
            Text("Along never works out a dose from a label. Linking a dose later only records which vial it came from.")
                .font(.footnote).foregroundStyle(Daybook.muted).padding(.horizontal, 4).padding(.top, 16)
        }
        .keyboardRoom()
    }

    private func card(for peptide: TrackedPeptide) -> some View {
        let name = peptide.name
        let vial = store.setup.setupVials[name] ?? SetupVial()
        let lot = vial.lot.trimmingCharacters(in: .whitespacesAndNewlines)
        return FormCard {
            HStack(spacing: 16) {
                VialDrawing(fraction: nil, tint: peptide.displayColor.cap, monogram: PeptideBadge.monogram(for: name))
                    .frame(height: 74)
                    .saturation(vial.hasLabel ? 1 : 0.15).opacity(vial.hasLabel ? 1 : 0.55)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.title3.weight(.bold)).foregroundStyle(Daybook.ink)
                    Text(vial.hasLabel ? [vial.amountText, lot.isEmpty ? nil : "Lot \(lot)"].compactMap { $0 }.joined(separator: " · ") : "Nothing added yet")
                        .font(.subheadline).monospacedDigit().foregroundStyle(vial.hasLabel ? Daybook.cobalt : Daybook.muted)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 14)
            .animation(DaybookMotion.out(0.2), value: vial.hasLabel)
            .accessibilityElement(children: .combine)
            FormLine(title: "Amount on label") {
                HStack(spacing: 10) {
                    FormNumberField(title: "Amount on \(name) label", text: amountText(for: name), identifier: "setup.shelf.amount.\(name)")
                    FormUnitMenu(unit: Binding(get: { store.setup.setupVials[name]?.labelUnit ?? .mg }, set: { unit in update(name) { $0.labelUnit = unit } }),
                                 identifier: "setup.shelf.unit.\(name)")
                }
            }
            FormTextLine(title: "Lot number", placeholder: "Printed on the vial",
                         text: Binding(get: { store.setup.setupVials[name]?.lot ?? "" }, set: { value in update(name) { $0.lot = value } }),
                         capitals: .characters, identifier: "setup.shelf.lot.\(name)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setup.shelf.card.\(name)")
    }

    private func amountText(for name: String) -> Binding<String> {
        Binding(get: {
            amounts[name] ?? store.setup.setupVials[name]?.labelAmount.map {
                $0.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
            } ?? ""
        }, set: { raw in
            amounts[name] = raw
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { update(name) { $0.labelAmount = nil } }
            else if let value = Vault.parse(trimmed) { update(name) { $0.labelAmount = value } }
        })
    }

    private func update(_ name: String, _ change: (inout SetupVial) -> Void) {
        var vial = store.setup.setupVials[name] ?? SetupVial()
        change(&vial)
        store.setup.setupVials[name] = vial == SetupVial() ? nil : vial
    }
}
