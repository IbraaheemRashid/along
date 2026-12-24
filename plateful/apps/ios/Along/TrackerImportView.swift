import SwiftUI
import UniformTypeIdentifiers

/// Brings a history over from another tracker. Nothing is added until it has been read through.
struct TrackerImportView: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var options = TrackerTransfer.Options()
    @State private var file: URL?
    @State private var preview: TrackerTransfer.Preview?
    /// Kept while the file is read again, so the questions don't blink away on every answer.
    @State private var asks = Set<TrackerTransfer.Question>()
    @State private var order = TrackerTransfer.Options.DateOrder.iso
    @State private var example: (text: String, dayFirst: String, monthFirst: String)?
    @State private var working = false
    @State private var confirm = false
    @State private var error: String?
    @State private var request = UUID()

    private var ready: TrackerTransfer.Preview? { preview.flatMap { $0.count > 0 ? $0 : nil } }
    private var waiting: Int { preview?.waiting ?? 0 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Bring your history with you").font(.title2.weight(.bold)).tracking(-0.4).foregroundStyle(Daybook.ink).accessibilityAddTraits(.isHeader)
                    Text("Use a CSV exported from Shotsy, from Along, or from your own spreadsheet. You’ll see what’s in it before anything is added.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                }
                .fixedSize(horizontal: false, vertical: true)

                if store.journal.hasSampleData {
                    notice("Switch to a personal journal before importing.", symbol: "info.circle.fill")
                } else {
                    if let file {
                        chosen(file)
                        if !asks.isEmpty { questions }
                    }
                    if working {
                        HStack(spacing: 10) { ProgressView(); Text("Checking records…").font(.subheadline).foregroundStyle(Daybook.muted) }
                    }
                    if let error { notice(error, symbol: "exclamationmark.triangle.fill") }
                    if let preview, preview.count > 0 || preview.waiting == 0 { found(preview) }
                    if let preview, !preview.issues.isEmpty { toCheck(preview.issues) }
                    if file == nil { columns }
                }
            }
            .padding(20)
            .frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !store.journal.hasSampleData {
                Group {
                    if let ready {
                        SetupPrimaryButton(title: "Add \(ready.count) \(ready.count == 1 ? "record" : "records")", symbol: "plus", identifier: "transfer.add") { confirm = true }
                            .confirmationDialog("Add these records?", isPresented: $confirm, titleVisibility: .visible) {
                                Button("Add \(ready.count == 1 ? "record" : "records")") { save() }
                                Button("Cancel", role: .cancel) {}
                            } message: { Text("This adds history to your journal. There is no bulk undo.") }
                    } else if waiting > 0 {
                        SetupPrimaryButton(title: asks.count == 1 ? "Answer the question" : "Answer the questions", enabled: false,
                                           identifier: "transfer.waiting") {}
                    } else {
                        SetupPrimaryButton(title: file == nil ? "Choose a CSV file" : "Choose another file", symbol: "folder.fill", enabled: !working,
                                           identifier: "transfer.choose") { picking = true }
                    }
                }
                .alongActionBar()
            }
        }
        .appBackground()
        .tint(Daybook.cobalt)
        .navigationTitle("Import history").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
            preview = nil
            switch result {
            case .success(let url):
                file = url
                asks = []
                order = .iso
                example = nil
                options = TrackerTransfer.Options()
                request = UUID()
            case .failure:
                file = nil
                error = "Files could not open that CSV."
            }
        }
        .onChange(of: options) { _, _ in
            preview = nil
            request = UUID()
        }
        .task(id: request) { await check() }
    }

    // MARK: The file

    private func chosen(_ file: URL) -> some View {
        AdaptiveRow {
            Image(systemName: "tablecells.fill").font(.body.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                .iconFrame(40).background(Daybook.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            Text(file.lastPathComponent).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink).lineLimit(3).truncationMode(.middle)
            Spacer(minLength: 8)
            if ready != nil || waiting > 0 {
                Button("Change") { picking = true }.font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    .frame(minWidth: 44, minHeight: 44).accessibilityIdentifier("transfer.choose")
            }
        }
        .padding(14)
        .daybookCard()
    }

    /// Only what this file leaves open.
    private var questions: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "About this file")
            FormCard {
                let shown = TrackerTransfer.Question.allCases.filter(asks.contains)
                ForEach(shown, id: \.self) { question in
                    switch question {
                    case .dates:
                        FormLine(title: example.map { "\($0.text) means" } ?? "Dates are written", first: question == shown.first) {
                            Picker("Date order", selection: Binding(get: { options.order == .iso ? order : options.order }, set: { options.order = $0 })) {
                                if options.order == .iso && order == .iso { Text("Choose").tag(TrackerTransfer.Options.DateOrder.iso) }
                                Text(example.map { DayIdentity.formatted(key: $0.dayFirst, rawDate: .now) } ?? "Day / month").tag(TrackerTransfer.Options.DateOrder.day)
                                Text(example.map { DayIdentity.formatted(key: $0.monthFirst, rawDate: .now) } ?? "Month / day").tag(TrackerTransfer.Options.DateOrder.month)
                            }
                            .labelsHidden()
                        }
                    case .taken:
                        VStack(spacing: 0) {
                            if question != shown.first { Divider().overlay(Daybook.edge) }
                            Toggle(isOn: $options.confirmTaken) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("I took these doses").font(.body).foregroundStyle(Daybook.ink)
                                    Text("The file doesn’t say taken or skipped.").font(.footnote).foregroundStyle(Daybook.muted)
                                }
                                .padding(.vertical, 12)
                            }
                            .tint(Daybook.action)
                            .accessibilityIdentifier("transfer.taken")
                        }
                    case .time:
                        FormLine(title: "Doses with no time", first: question == shown.first) {
                            Picker("Time for doses without one", selection: $options.time) {
                                Text("Choose").tag(DoseTime?.none)
                                ForEach([8, 12, 18, 21], id: \.self) { hour in
                                    let time = DoseTime(hour: hour, minute: 0)
                                    Text("Use \(time.text)").tag(DoseTime?.some(time))
                                }
                            }
                            .labelsHidden()
                        }
                    case .doseUnit:
                        FormLine(title: "Dose amounts are in", first: question == shown.first) {
                            Picker("Unit for doses without one", selection: $options.doseUnit) {
                                Text("Choose").tag(DoseUnit?.none)
                                ForEach(DoseUnit.allCases) { Text($0.title).tag(DoseUnit?.some($0)) }
                            }
                            .labelsHidden()
                        }
                    case .weightUnit:
                        FormLine(title: "Weights are in", first: question == shown.first) {
                            Picker("Unit for weights without one", selection: $options.weightUnit) {
                                Text("Choose").tag(WeightUnit?.none)
                                Text("kg").tag(WeightUnit?.some(.kg))
                                Text("lb").tag(WeightUnit?.some(.lb))
                            }
                            .labelsHidden()
                        }
                    }
                }
            }
            if waiting > 0 {
                Text("Along doesn’t guess. \(waiting == 1 ? "1 record is" : "\(waiting) records are") waiting for \(asks.count == 1 ? "this answer" : "these answers").")
                    .font(.footnote).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
                    .accessibilityIdentifier("transfer.waiting.count")
            }
        }
        .disabled(working)
    }

    // MARK: What's in it

    @ViewBuilder private func found(_ preview: TrackerTransfer.Preview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: preview.count > 0 ? "Ready to add" : "Nothing new to add")
            FormCard {
                let rows: [(String, Int)] = [("Doses", preview.doseCount), ("Weigh-ins", preview.weightCount),
                                             ("Check-ins", preview.feelingCount), ("Notes", preview.noteCount)].filter { $0.1 > 0 }
                if rows.isEmpty {
                    Text(preview.known == 0 ? "Along couldn’t read any records in this file."
                         : preview.issues.isEmpty ? "Everything in this file is already in your journal."
                         : "The records Along could read are already in your journal.")
                        .font(.subheadline).foregroundStyle(Daybook.muted).padding(.vertical, 14)
                }
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    FactLine(title: row.0, value: "\(row.1)", first: index == 0)
                }
                if !preview.addedNames.isEmpty {
                    FactLine(title: "New peptides, paused", value: preview.addedNames.joined(separator: ", "))
                }
                if preview.known > 0 { FactLine(title: "Already in your journal", value: "\(preview.known)") }
            }
            VStack(alignment: .leading, spacing: 6) {
                if preview.doseCount > 0 {
                    Text("Doses arrive in History as extra entries. Your schedules, reminders and Vault amounts stay as they are.")
                }
                if preview.weightCount > 0 && !store.journal.showWeight {
                    Text("Weight is turned off, so weigh-ins stay hidden until you turn on Track weight in Profile.")
                }
                if !preview.ignored.isEmpty { Text("Not used: \(preview.ignored.joined(separator: ", ")).") }
            }
            .font(.footnote).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("transfer.preview")
        if !preview.examples.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "For example")
                FormCard {
                    ForEach(preview.examples.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 0) {
                            if index > 0 { Divider().overlay(Daybook.edge) }
                            Text(preview.examples[index]).font(.subheadline).foregroundStyle(Daybook.ink)
                                .fixedSize(horizontal: false, vertical: true).padding(.vertical, 11)
                        }
                    }
                }
            }
        }
    }

    private func toCheck(_ issues: [String]) -> some View {
        SettingsGroup(footer: "What could be read is still added, and nothing you already have is replaced.") {
            SettingsLink(title: issues.count == 1 ? "1 thing to check" : "\(issues.count) things to check", symbol: "exclamationmark.triangle.fill",
                         first: true, identifier: "transfer.issues") { ItemsToCheck(issues: issues) }
        }
    }

    private func notice(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol).labelStyle(TightLabelStyle())
            .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).daybookCard()
    }

    private var columns: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Columns Along can read")
            FormCard {
                column("Doses", "A date and a peptide or medication. Time, amount, site, status and notes are read too.", first: true)
                column("Weight", "A date and a weight, with kg or lb anywhere in the row or the column name.")
                column("Notes", "A row with only a date and a note becomes a journal note.")
                column("Check-ins", "Only from a CSV that Along exported.")
            }
            Text("If the file leaves something open, like which way round its dates go, Along asks. Files can be up to 4 MB. If account backup is on, it will include what you import.")
                .font(.footnote).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
        }
    }

    private func column(_ title: String, _ text: String, first: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !first { Divider().overlay(Daybook.edge) }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                Text(text).font(.subheadline).foregroundStyle(Daybook.muted)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.vertical, 12)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Reading and saving

    private func check() async {
        guard let file else { return }
        working = true
        error = nil
        let settings = options
        let journal = store.journal
        let job = Task.detached(priority: .userInitiated) {
            let access = file.startAccessingSecurityScopedResource()
            defer { if access { file.stopAccessingSecurityScopedResource() } }
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            var data = Data()
            while data.count <= TrackerTransfer.maximumBytes {
                guard let chunk = try handle.read(upToCount: 65_536), !chunk.isEmpty else { break }
                data.append(chunk)
            }
            return try TrackerTransfer.preview(data, journal: journal, options: settings)
        }
        let result = await withTaskCancellationHandler { await job.result } onCancel: { job.cancel() }
        guard !Task.isCancelled else { return }
        working = false
        switch result {
        case .success(let value):
            preview = value
            asks = value.asks
            order = value.order
            example = value.example
        case .failure(let failure): error = (failure as? TrackerTransfer.Problem)?.message ?? "Choose the CSV again in Files."
        }
    }

    private func save() {
        guard let preview else { return }
        do {
            let updated = try preview.confirmed(against: store.journal)
            guard store.updateJournal({ $0 = updated }) else { return }
            store.showToast("\(preview.count) \(preview.count == 1 ? "record" : "records") added")
            dismiss()
        } catch {
            self.error = (error as? TrackerTransfer.Problem)?.message ?? "The records could not be validated. Try a smaller file."
            self.preview = nil
        }
    }
}

private struct ItemsToCheck: View {
    var issues: [String]
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(issues.indices, id: \.self) { index in
                    if index > 0 { Divider().overlay(Daybook.edge) }
                    Text(issues[index]).font(.subheadline).foregroundStyle(Daybook.ink)
                        .fixedSize(horizontal: false, vertical: true).padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 16).daybookCard().padding(20)
        }
        .appBackground()
        .navigationTitle("Things to check").navigationBarTitleDisplayMode(.inline)
    }
}
