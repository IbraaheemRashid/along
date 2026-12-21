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
    /// Set when pushed onto an existing NavigationStack. As a sheet the view
    /// brings its own stack and a Done button.
    var isPushed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(JournalStore.self) private var store
    @State private var document: JournalBackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var isReading = false
    @State private var pending: JournalBackup?
    @State private var confirmRestore = false
    @State private var message: String?

    var body: some View {
        if isPushed {
            content
        } else {
            NavigationStack { content }
                .presentationDragIndicator(.visible)
        }
    }

    private var content: some View {
        Form {
            Section {
                Label("Keep a copy of your protocol", systemImage: "externaldrive")
                    .font(.system(.title3, weight: .bold))
                    .foregroundStyle(Daybook.ink)
                Text("Save a backup you can restore in Along. This is separate from the readable export.")
                    .foregroundStyle(Daybook.muted)
            }
            Section("Your private information") {
                Text("The backup is an unencrypted JSON file. It contains your peptide protocol, dose logs, pin sites, notes, vials, optional weight records and preferences. Anyone who can open the file can read it.")
                Text("Choose a trusted place in Files. If you choose a cloud provider, that provider will store your copy. Along does not enable automatic cloud or device backup here.")
                Text("Membership, sign-in credentials and payment information are not included. Deleting data in Along will not remove copies you saved elsewhere.")
            }
            .font(.subheadline)
            .foregroundStyle(Daybook.ink)
            Section("Save a backup") {
                recordCounts(journal())
                if store.hasPlus {
                    Button { exportBackup() } label: {
                        Label("Save backup to Files", systemImage: "square.and.arrow.up")
                    }.accessibilityIdentifier("backup.export").disabled(isReading)
                } else {
                    // Restoring stays free: nobody is locked out of their own backup.
                    PlusLockedCard(feature: .backup, note: "Restoring a backup you already have is always free.")
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
            }
            Section("Restore a backup") {
                Text("Restoring replaces this device’s protocol, dose history, vials and preferences. It does not combine two backups. Save a backup of your current data first if you want to keep it.")
                    .font(.subheadline)
                    .foregroundStyle(Daybook.muted)
                Button { pending = nil; showImporter = true } label: {
                    Label("Choose backup file", systemImage: "square.and.arrow.down")
                }.accessibilityIdentifier("backup.import").disabled(isReading)
                if isReading { ProgressView("Checking backup…") }
            }
            if let pending {
                Section("Backup ready to restore") {
                    LabeledContent("Saved", value: pending.exportedAt.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("Peptides", value: "\(pending.content.peptides?.count ?? 0)")
                    LabeledContent("Dose logs", value: "\(pending.content.doseLogs?.count ?? 0)")
                    LabeledContent("Vials and bottles", value: "\((pending.content.vaultVials?.count ?? 0) + (pending.content.bacWaterBottles?.count ?? 0))")
                    LabeledContent("Notes", value: "\(pending.content.notes?.count ?? 0)")
                    LabeledContent("Weight records", value: "\(pending.content.weights.count)")
                    if pending.content.hasSampleData {
                        Label("Contains fictional sample records", systemImage: "exclamationmark.circle").font(.subheadline)
                    }
                    Text("Your current Along data will be replaced. Membership and purchase status stay unchanged.").font(.subheadline)
                    Button("Replace current data", role: .destructive) { confirmRestore = true }
                        .accessibilityIdentifier("backup.restore.confirm")
                    Button("Keep current data", role: .cancel) { self.pending = nil }
                        .accessibilityIdentifier("backup.restore.cancel")
                }.accessibilityIdentifier("backup.preview")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Daybook.paper.ignoresSafeArea())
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
            case .success: message = "Your backup was saved to the location you chose. Keep it somewhere private."
            case .failure(let error):
                if !isCancellation(error) { message = "The backup could not be saved. Your Along data is unchanged. Please try again." }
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
                    } catch { message = importError }
                }
            case .failure(let error):
                if !isCancellation(error) { message = importError }
            }
        }
        .confirmationDialog("Replace your current data?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Replace data", role: .destructive) { restoreBackup() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This replaces the records and preferences on this device. It cannot be undone without another backup. Your membership is unchanged.")
        }
        .alert("Backup & restore", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
    }

    @ViewBuilder private func recordCounts(_ value: Journal) -> some View {
        LabeledContent("Peptides", value: "\(value.protocolPeptides.count)")
        LabeledContent("Dose logs", value: "\(value.protocolLogs.count)")
        LabeledContent("Vials and bottles", value: "\(value.vault.count + value.bottles.count)")
        LabeledContent("Notes", value: "\(value.journalNotes.count)")
        LabeledContent("Weight records", value: "\(value.weights.count)")
    }
    private var filename: String {
        let formatter = DateFormatter(); formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        return "Along-backup-\(formatter.string(from: .now))"
    }
    private var importError: String {
        "This file could not be restored. Choose a valid Along backup smaller than 5 MB from a supported version. Your current data is unchanged."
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
            message = "A backup could not be prepared. Your Along data is unchanged. Please try again."
        }
    }
    private func restoreBackup() {
        guard let pending else { return }
        do {
            // Read destination flags at confirmation, not when the picker opened.
            let replacement = try pending.restoring(into: journal())
            guard replace(replacement) else {
                message = "The restored data could not be saved. Your current data has been kept. Please try again."
                return
            }
            self.pending = nil
            message = "Your Along data was restored. Your membership is unchanged."
        } catch { message = importError }
    }
}
