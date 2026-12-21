import SwiftUI
import UniformTypeIdentifiers
import CoreText

struct TrackerImportView: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var options = TrackerTransfer.Options()
    @State private var file: URL?
    @State private var preview: TrackerTransfer.Preview?
    @State private var working = false
    @State private var confirm = false
    @State private var error: String?
    @State private var request = UUID()

    var body: some View {
        Form {
            if store.journal.hasSampleData {
                Text("Switch from sample data before importing.")
            } else {
                Section {
                    Button {
                        picking = true
                    } label: {
                        Label(file == nil ? "Choose CSV in Files" : "Choose another CSV", systemImage: "doc.badge.plus")
                    }
                    .accessibilityIdentifier("transfer.choose")
                    .disabled(working)
                    if let file { Text(file.lastPathComponent).font(.footnote) }
                    DisclosureGroup("Supported columns") {
                        Text("Use a UTF-8 CSV up to 4 MB with a Date header. Along recognises compatible Shotsy exports and spreadsheets.")
                        Text("Doses need a Time, Peptide or Medication, and Status (taken or skipped). Supply amounts with their units, or use a combined Shot column. Use a 24-hour time or include AM or PM. Times without an offset use this device’s time zone.")
                        Text("For check-ins, use an Along CSV with its original columns. Ratings run from 1 to 5. Symptom severity uses 1 for mild, 2 for moderate and 3 for severe.")
                        Text("Use Weight (kg), Weight (lb) or a Weight and Weight unit column. Use Notes on its own for standalone notes. Use a decimal point for numbers.")
                    }.font(.subheadline)
                } footer: {
                    Text("Imports add records to your history. Keep the original file. If account backup is on, it will include your imported records.")
                }
                if file != nil {
                    Section("Check file settings") {
                        Picker("Date format", selection: $options.order) {
                            ForEach(TrackerTransfer.Options.DateOrder.allCases, id: \.self) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                        Picker("Weights without units", selection: $options.weightUnit) {
                            Text("Skip").tag(WeightUnit?.none)
                            Text("kg").tag(WeightUnit?.some(.kg))
                            Text("lb").tag(WeightUnit?.some(.lb))
                        }
                        Toggle("I took every dose with a blank status", isOn: $options.confirmTaken)
                    }.disabled(working)
                }
                if working { ProgressView("Checking records…") }
                if let error { Text(error).foregroundStyle(Daybook.ink) }
                if let preview {
                    Section("Ready to add") {
                        LabeledContent("Dose records", value: "\(preview.doseCount)")
                        LabeledContent("Weights", value: "\(preview.weightCount)")
                        if preview.feelingCount > 0 { LabeledContent("Check-ins", value: "\(preview.feelingCount)") }
                        LabeledContent("Notes", value: "\(preview.noteCount)")
                        if preview.weightCount > 0 && !store.journal.showWeight {
                            Text("Weight stays hidden until you enable it in Profile.").font(.footnote)
                        }
                        if !preview.addedNames.isEmpty {
                            Text("New paused protocols · \(preview.addedNames.joined(separator: ", "))")
                        }
                        if preview.doseCount > 0 {
                            Text("These doses appear in history as unscheduled entries. Existing scheduled slots, reminders and Vault amounts stay unchanged.")
                                .font(.footnote)
                        }
                        ForEach(preview.examples.indices, id: \.self) { index in
                            Text(preview.examples[index]).font(.footnote).foregroundStyle(Daybook.muted)
                        }
                    }.accessibilityIdentifier("transfer.preview")
                    if !preview.ignored.isEmpty {
                        Section("Ignored columns") { Text(preview.ignored.joined(separator: ", ")).font(.footnote) }
                    }
                    if !preview.issues.isEmpty {
                        Section {
                            NavigationLink("\(preview.issues.count) skipped items") {
                                List(preview.issues.indices, id: \.self) { index in
                                    Text(preview.issues[index]).font(.subheadline)
                                }.navigationTitle("Skipped items")
                            }
                        } footer: {
                            Text("A row can contain several records. Valid items can still be added. Existing records are never replaced.")
                        }
                    }
                    if preview.count > 0 {
                        Button("Add \(preview.count) records") { confirm = true }
                            .accessibilityIdentifier("transfer.add")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Daybook.paper.ignoresSafeArea())
        .tint(Daybook.cobalt)
        .navigationTitle("Import history")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
            preview = nil
            switch result {
            case .success(let url):
                file = url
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
        .task(id: request) {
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
            case .success(let value): preview = value
            case .failure(let failure): error = (failure as? TrackerTransfer.Problem)?.message ?? "Choose the CSV again in Files."
            }
        }
        .confirmationDialog("Add the reviewed records?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Import records") { save() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This adds history to Along. There is no bulk undo.")
        }
    }

    private func save() {
        guard let preview else { return }
        do {
            let updated = try preview.confirmed(against: store.journal)
            guard store.updateJournal({ $0 = updated }) else { return }
            store.showToast("\(preview.count) records added")
            dismiss()
        } catch {
            self.error = (error as? TrackerTransfer.Problem)?.message ?? "The records could not be validated. Try a smaller file."
            self.preview = nil
        }
    }
}

struct TrackerExportView: View {
    @Environment(JournalStore.self) private var store
    @State private var start = Calendar.current.date(byAdding: .day, value: -29, to: Date.now) ?? Date.now
    @State private var end = Date.now
    @State private var pdf = true
    @State private var doses = true
    @State private var sites = false
    @State private var notes = false
    @State private var weights = false
    @State private var checkIns = false
    @State private var file: SharedReport?
    @State private var problem: String?

    var body: some View {
        Form {
            if store.journal.hasSampleData {
                Text("Switch from sample data to share records.")
            } else if !store.hasPlus {
                PlusLockedCard(feature: .export)
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            } else {
                Section {
                    Picker("Format", selection: $pdf) {
                        Text("PDF report").tag(true)
                        Text("CSV table").tag(false)
                    }.pickerStyle(.segmented)
                    DatePicker("From", selection: $start, in: ...end, displayedComponents: .date)
                    DatePicker("Through", selection: $end, in: Calendar.current.startOfDay(for: start)...Date.now, displayedComponents: .date)
                    Button("All recorded dates") {
                        let journal = store.journal
                        let keys = journal.protocolLogs.map(\.dayKey) + journal.journalNotes.map(\.dateKey)
                            + journal.orderedFeelings.map(\.dayKey) + journal.weights.compactMap { $0.dateKey ?? DayIdentity.key(for: $0.date) }
                        end = Date.now
                        if let key = keys.min(), let first = DayIdentity.date(for: key) { start = min(first, end) }
                    }
                }
                Section("Include") {
                    Toggle("Dose history", isOn: $doses)
                    if doses { Toggle("Injection sites", isOn: $sites) }
                    if store.journal.showWeight { Toggle("Weight", isOn: $weights) }
                    Toggle("Feelings and symptoms", isOn: $checkIns)
                    Toggle("Notes and dose notes", isOn: $notes)
                }
                Section {
                    Button {
                        prepare()
                    } label: {
                        Label("Review and share", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("transfer.share")
                } footer: {
                    Text("Exports contain unencrypted personal records. Your account details, Vault records and reminders are excluded. Only share with people you trust.")
                }
                if let problem { Text(problem) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Daybook.paper.ignoresSafeArea())
        .tint(Daybook.cobalt)
        .navigationTitle("Export records")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $file) { report in
            NavigationStack {
                List {
                    Section {
                        Text("\(report.data.days.lowerBound) – \(report.data.days.upperBound)")
                        Text("\(report.data.records.count) records · \(report.pdf ? "PDF" : "CSV")")
                        if report.pdf {
                            PreparedPDFLink(report: report.data)
                        } else {
                            ShareLink(item: ReportCSV(report: report.data), preview: SharePreview("Along records")) {
                                Label("Share CSV", systemImage: "square.and.arrow.up")
                            }
                        }
                    }
                    Section("Records to share") {
                        ForEach(report.data.records.indices, id: \.self) { index in
                            let row = report.data.records[index]
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(row.day) \(row.time) · \(row.kind)").font(.caption.bold()).foregroundStyle(Daybook.muted)
                                Text(row.detail).font(.subheadline)
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .appBackground()
                .navigationTitle("Review records")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { file = nil } } }
            }
            .tint(Daybook.cobalt)
            .alongSheet()
        }
    }

    private func prepare() {
        problem = nil
        guard let first = DayIdentity.key(for: start), let last = DayIdentity.key(for: end), first <= last else { return }
        do {
            let report = try TrackerTransfer.Report(journal: store.journal, days: first...last, doses: doses,
                                                    weights: weights, notes: notes, sites: sites, checkIns: checkIns)
            guard !report.records.isEmpty else { problem = "No selected records in this period."; return }
            if pdf && report.records.count > 2_000 {
                problem = "For a PDF, select a shorter period with up to 2,000 entries. CSV supports a longer history."
                return
            }
            file = SharedReport(data: report, pdf: pdf)
        } catch { problem = error.localizedDescription }
    }

    private struct SharedReport: Identifiable {
        let id = UUID()
        let data: TrackerTransfer.Report
        let pdf: Bool
    }
}

private struct ReportCSV: Transferable {
    let report: TrackerTransfer.Report
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { $0.report.csv }
            .suggestedFileName("Along-records.csv")
    }
}

private struct PreparedPDFLink: View {
    let report: TrackerTransfer.Report
    @State private var pdf: ReportPDF?
    @State private var error: String?

    var body: some View {
        if let pdf {
            ShareLink(item: pdf, preview: SharePreview("Along report")) {
                Label("Share PDF · \(pdf.pages) \(pdf.pages == 1 ? "page" : "pages")", systemImage: "square.and.arrow.up")
            }
            .accessibilityIdentifier("report.pdf.ready")
        } else if let error {
            Text(error)
        } else {
            ProgressView("Preparing PDF…")
                .task {
                    let source = report
                    let task = Task.detached(priority: .userInitiated) { try ReportPDF(report: source) }
                    do {
                        let prepared = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
                        if !Task.isCancelled { pdf = prepared }
                    } catch {
                        if !Task.isCancelled { self.error = error.localizedDescription }
                    }
                }
        }
    }
}

private struct ReportPDF: Transferable {
    let data: Data
    let pages: Int
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.data }
            .suggestedFileName("Along-report.pdf")
    }

    init(report: TrackerTransfer.Report) throws {
        let ink = UIColor(red: 0.09, green: 0.17, blue: 0.17, alpha: 1)
        let blue = UIColor(red: 0.13, green: 0.25, blue: 0.62, alpha: 1)
        let body = NSMutableAttributedString()
        func append(_ text: String, font: UIFont, color: UIColor) {
            body.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
        }
        let counts = Dictionary(grouping: report.records, by: \.kind).sorted { $0.key < $1.key }
        append(counts.map { "\($0.key) × \($0.value.count)" }.joined(separator: "     ") + "\n\n",
               font: .boldSystemFont(ofSize: 12), color: ink)
        for record in report.records {
            append("\(record.day) \(record.time)   ·   \(record.kind)\n", font: .boldSystemFont(ofSize: 10), color: blue)
            append(record.detail + "\n\n", font: .systemFont(ofSize: 12), color: ink)
        }
        let framesetter = CTFramesetterCreateWithAttributedString(body)
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let path = CGPath(rect: CGRect(x: 40, y: 58, width: 515, height: 682), transform: nil)
        var offset = 0, number = 0
        let data = UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            while offset < body.length && number < 500 && !Task.isCancelled {
                context.beginPage()
                number += 1
                func label(_ value: String, y: CGFloat, font: UIFont, color: UIColor) {
                    value.draw(at: CGPoint(x: 40, y: y), withAttributes: [.font: font, .foregroundColor: color])
                }
                label("Along  /  History report", y: 36, font: .boldSystemFont(ofSize: 22), color: ink)
                label("\(report.days.lowerBound) – \(report.days.upperBound)", y: 68, font: .systemFont(ofSize: 12), color: blue)
                label("Private   ·   Self-reported entries   ·   Page \(number)", y: 802, font: .systemFont(ofSize: 10), color: ink)
                let graphics = context.cgContext
                graphics.saveGState()
                graphics.translateBy(x: 0, y: page.height)
                graphics.scaleBy(x: 1, y: -1)
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: 0), path, nil)
                CTFrameDraw(frame, graphics)
                graphics.restoreGState()
                let length = CTFrameGetVisibleStringRange(frame).length
                guard length > 0 else { break }
                offset += length
            }
        }
        guard offset == body.length else { throw TrackerTransfer.Problem("Select a shorter period to share this PDF.") }
        guard let provider = CGDataProvider(data: data as CFData), let parsed = CGPDFDocument(provider),
              parsed.numberOfPages == number, number > 0 else {
            throw TrackerTransfer.Problem("Couldn’t prepare a PDF. Try a shorter period or choose CSV.")
        }
        self.data = data
        self.pages = number
    }
}
