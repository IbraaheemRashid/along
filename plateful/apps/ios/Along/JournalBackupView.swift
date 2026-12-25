import SwiftUI
import UniformTypeIdentifiers

struct JournalBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw JournalBackup.Failure.unreadableFile }
        _ = try JournalBackup.decode(data)
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard data.count <= JournalBackup.maximumBytes else { throw JournalBackup.Failure.tooLarge }
        return FileWrapper(regularFileWithContents: data)
    }
}

/// The replacement closure must persist atomically before publishing state and
/// return false on failure. Membership/authentication are owned by the caller.
struct JournalBackupView: View {
    let journal: () -> Journal
    let replace: (Journal) -> Bool
    /// A plain-text copy for reading or sharing. It can't be restored.
    var readableCopy: String?
    /// Set when pushed onto an existing NavigationStack. As a sheet the view
    /// brings its own stack and a Done button.
    var isPushed = false
    @Environment(\.dismiss) private var dismiss
    @State private var document: JournalBackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var isReading = false
    @State private var pending: JournalBackup?
    @State private var confirmRestore = false
    @State private var outcome: Outcome?

    /// What just happened, as an alert's title and detail.
    private struct Outcome {
        var title: String, detail: String
        static let saved = Outcome(title: "Backup saved", detail: "The file isn’t encrypted, so keep it somewhere private.")
        static let notSaved = Outcome(title: "The backup wasn’t saved", detail: "Your journal is unchanged. Please try again.")
        static let unreadable = Outcome(title: "This file can’t be restored", detail: "Choose an Along backup smaller than 5 MB, from this version or an earlier one. Your journal is unchanged.")
        static let notRestored = Outcome(title: "Your journal wasn’t restored", detail: "The records you had are still here. Please try again.")
        static let restored = Outcome(title: "Journal restored", detail: "Your membership is unchanged.")
    }

    var body: some View {
        if isPushed {
            content
        } else {
            NavigationStack { content }
                .presentationDragIndicator(.visible)
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let pending { restorePreview(pending) }
                else if isEmpty(journal()) { restoreFirst }
                else { backUp; restore }
                Text("A backup is a file that isn’t encrypted. It holds your protocol, doses, sites, notes, Vault, weigh-ins and preferences, so keep it somewhere only you can open. Your membership and sign-in are never included. Deleting data in Along doesn’t remove copies you saved elsewhere.")
                    .font(.footnote).foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
            }
            .padding(20)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .tint(Daybook.cobalt)
        .navigationTitle("Backup & restore").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isPushed {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.disabled(isReading) }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .navigationBarBackButtonHidden(isReading)
        .interactiveDismissDisabled(isReading)
        .fileExporter(isPresented: $showExporter, document: document, contentType: .json,
                      defaultFilename: filename) { result in
            switch result {
            case .success: outcome = .saved
            case .failure(let error):
                if !isCancellation(error) { outcome = .notSaved }
            }
            document = nil
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                isReading = true
                Task { @MainActor in
                    defer { isReading = false }
                    do {
                        let backup = try await Task.detached(priority: .userInitiated) { try JournalBackup.read(from: url) }.value
                        pending = backup
                    } catch { outcome = .unreadable }
                }
            case .failure(let error):
                if !isCancellation(error) { outcome = .unreadable }
            }
        }
        .alert(outcome?.title ?? "", isPresented: Binding(get: { outcome != nil }, set: { if !$0 { outcome = nil } })) {
            Button("OK", role: .cancel) { outcome = nil }
        } message: { Text(outcome?.detail ?? "") }
    }

    private var backUp: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Save a backup").font(.title3.weight(.bold)).foregroundStyle(Daybook.ink).accessibilityAddTraits(.isHeader)
                Text("One file with everything in your journal.").font(.subheadline).foregroundStyle(Daybook.muted)
            }
            JournalContents(journal: journal())
            SetupPrimaryButton(title: "Save to Files", symbol: "square.and.arrow.down", enabled: !isReading, identifier: "backup.export") { exportBackup() }
            if let readableCopy {
                ShareLink(item: readableCopy, preview: SharePreview("Along journal", image: SharedFile.picture)) {
                    Text("Share a readable copy instead").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier("backup.readable")
                .padding(.top, -8)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(18)
        .daybookCard()
    }

    private func isEmpty(_ journal: Journal) -> Bool {
        journal.protocolPeptides.isEmpty && journal.protocolLogs.isEmpty && journal.vault.isEmpty && journal.bottles.isEmpty
            && journal.journalNotes.isEmpty && journal.weights.isEmpty
    }

    /// With nothing to save yet, bringing a journal back is the reason to be here.
    private var restoreFirst: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Bring your journal back").font(.title3.weight(.bold)).foregroundStyle(Daybook.ink).accessibilityAddTraits(.isHeader)
                Text("Choose the backup file you saved from Along. You’ll see what’s in it before anything changes.")
                    .font(.subheadline).foregroundStyle(Daybook.muted)
            }
            SetupPrimaryButton(title: isReading ? "Checking backup…" : "Choose backup file", symbol: "folder.fill", enabled: !isReading,
                               identifier: "backup.import") { pending = nil; showImporter = true }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(18)
        .daybookCard()
    }

    private var restore: some View {
        SettingsGroup(title: "Have a backup already?", footer: "Restoring replaces the journal on this iPhone. It doesn’t combine the two.") {
            SettingsButton(title: isReading ? "Checking backup…" : "Restore from a file", symbol: "arrow.counterclockwise", first: true,
                           identifier: "backup.import") { pending = nil; showImporter = true }
                .disabled(isReading)
        }
    }

    private func restorePreview(_ backup: JournalBackup) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Ready to restore").font(.title3.weight(.bold)).foregroundStyle(Daybook.ink).accessibilityAddTraits(.isHeader)
                Text("Saved \(backup.exportedAt.formatted(date: .abbreviated, time: .shortened))").font(.subheadline).foregroundStyle(Daybook.muted)
            }
            JournalContents(peptides: backup.content.peptides?.count ?? 0, doses: backup.content.doseLogs?.count ?? 0,
                            vault: (backup.content.vaultVials?.count ?? 0) + (backup.content.bacWaterBottles?.count ?? 0),
                            notes: backup.content.notes?.count ?? 0, weights: backup.content.weights.count)
            if backup.content.hasSampleData {
                Label("Contains fictional sample records", systemImage: "exclamationmark.triangle.fill").labelStyle(TightLabelStyle())
                    .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.caution)
            }
            Text("This replaces the journal on this iPhone. Your membership stays as it is.")
                .font(.subheadline).foregroundStyle(Daybook.ink)
            SetupPrimaryButton(title: "Replace current journal", identifier: "backup.restore.confirm") { confirmRestore = true }
                .confirmationDialog("Replace your current journal?", isPresented: $confirmRestore, titleVisibility: .visible) {
                    Button("Replace journal", role: .destructive) { restoreBackup() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("The records and preferences on this iPhone now are replaced. Without another backup, this can’t be undone.")
                }
            Button("Keep current journal") { pending = nil }
                .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("backup.restore.cancel")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(18)
        .daybookCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("backup.preview")
    }

    private var filename: String {
        let formatter = DateFormatter(); formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        return "Along-backup-\(formatter.string(from: .now))"
    }
    private func isCancellation(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == NSCocoaErrorDomain && error.code == NSUserCancelledError
    }
    private func exportBackup() {
        do {
            document = JournalBackupDocument(data: try JournalBackup.make(from: journal()).encoded())
            showExporter = true
        } catch {
            outcome = .notSaved
        }
    }
    private func restoreBackup() {
        guard let pending else { return }
        do {
            // Read destination flags at confirmation, not when the picker opened.
            let replacement = try pending.restoring(into: journal())
            guard replace(replacement) else {
                outcome = .notRestored
                return
            }
            self.pending = nil
            outcome = .restored
        } catch { outcome = .unreadable }
    }
}

/// How much a journal or backup holds, at a glance.
private struct JournalContents: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var items: [(count: Int, name: String)]

    init(peptides: Int, doses: Int, vault: Int, notes: Int, weights: Int) {
        items = [(peptides, peptides == 1 ? "peptide" : "peptides"), (doses, doses == 1 ? "dose" : "doses"), (vault, "in Vault"),
                 (notes, notes == 1 ? "note" : "notes"), (weights, weights == 1 ? "weigh-in" : "weigh-ins")]
    }
    init(journal: Journal) {
        self.init(peptides: journal.protocolPeptides.count, doses: journal.protocolLogs.count,
                  vault: journal.vault.count + journal.bottles.count, notes: journal.journalNotes.count, weights: journal.weights.count)
    }

    var body: some View {
        let shown = items.filter { $0.count > 0 }
        if shown.isEmpty {
            Text("Nothing recorded yet.").font(.subheadline).foregroundStyle(Daybook.muted)
        } else {
            SetupFlowLayout(spacing: 8) {
                ForEach(shown, id: \.name) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(item.count, format: .number).font(.body.weight(.bold)).monospacedDigit().foregroundStyle(Daybook.ink)
                        Text(item.name).font(.subheadline).foregroundStyle(Daybook.muted)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Daybook.well.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
