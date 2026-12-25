import SwiftUI
import UniformTypeIdentifiers

/// Choose what goes in, read it through, then share it.
struct TrackerExportView: View {
    @Environment(JournalStore.self) private var store
    @State private var period = Period.month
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

    private enum Period: String, CaseIterable {
        case month = "30 days", quarter = "90 days", year = "1 year", all = "Everything", custom = "Choose dates"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if store.journal.hasSampleData {
                    Label("Switch to a personal journal to share records.", systemImage: "info.circle.fill").labelStyle(TightLabelStyle())
                        .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.ink)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading).daybookCard()
                } else {
                    AppSegmentedPicker(options: [(true, "PDF report", "transfer.format.pdf"), (false, "CSV table", "transfer.format.csv")], selection: $pdf)
                    VStack(alignment: .leading, spacing: 12) {
                        AppSectionTitle(title: "Period")
                        SetupFlowLayout(spacing: 8) {
                            ForEach(Period.allCases, id: \.self) { option in
                                AlongChip(title: option.rawValue, selected: period == option, symbol: option == .custom ? "calendar" : nil,
                                          identifier: "transfer.period.\(option)") { choose(option) }
                            }
                        }
                        if period == .custom {
                            FormCard {
                                FormLine(title: "From", first: true) {
                                    DatePicker("From", selection: $start, in: ...end, displayedComponents: .date).labelsHidden().fixedSize()
                                }
                                FormLine(title: "To") {
                                    DatePicker("To", selection: $end, in: Calendar.current.startOfDay(for: start)...Date.now, displayedComponents: .date).labelsHidden().fixedSize()
                                }
                            }
                        }
                    }
                    SettingsGroup(title: "Include", footer: "The file isn’t encrypted. Your account, Vault and reminders are left out. Share it only with people you trust.") {
                        SettingsToggle(title: "Doses", symbol: "syringe.fill", first: true, identifier: "transfer.include.doses", isOn: $doses)
                        SettingsToggle(title: "Injection sites", symbol: "figure.stand", identifier: "transfer.include.sites", isOn: $sites).disabled(!doses)
                        if store.journal.showWeight {
                            SettingsToggle(title: "Weight", symbol: "scalemass.fill", identifier: "transfer.include.weight", isOn: $weights)
                        }
                        SettingsToggle(title: "Feelings and symptoms", symbol: "heart.text.square.fill", identifier: "transfer.include.feelings", isOn: $checkIns)
                        SettingsToggle(title: "Notes", symbol: "note.text", identifier: "transfer.include.notes", isOn: $notes)
                    }
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.circle.fill").labelStyle(TightLabelStyle())
                            .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.caution).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !store.journal.hasSampleData {
                SetupPrimaryButton(title: "Review and share", symbol: "doc.text.magnifyingglass", enabled: doses || weights || checkIns || notes,
                                   identifier: "transfer.share") { prepare() }
                    .alongActionBar()
            }
        }
        .appBackground()
        .navigationTitle("Export a report").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onChange(of: [doses, sites, notes, weights, checkIns, pdf]) { problem = nil }
        .sheet(item: $file) { ReportReview(report: $0.data, pdf: $0.pdf, name: name) }
    }

    private var name: String? {
        let name = store.journal.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    private func choose(_ option: Period) {
        withAnimation(DaybookMotion.out(0.2)) { period = option }
        problem = nil
        let days: Int? = switch option { case .month: 30; case .quarter: 90; case .year: 365; case .all, .custom: nil }
        if let days {
            end = .now
            start = Calendar.current.date(byAdding: .day, value: 1 - days, to: end) ?? end
        } else if option == .all {
            let journal = store.journal
            let keys = journal.protocolLogs.map(\.dayKey) + journal.journalNotes.map(\.dateKey)
                + journal.orderedFeelings.map(\.dayKey) + journal.weights.compactMap { $0.dateKey ?? DayIdentity.key(for: $0.date) }
            end = .now
            if let key = keys.min(), let first = DayIdentity.date(for: key) { start = min(first, end) }
        }
    }

    private func prepare() {
        problem = nil
        guard let first = DayIdentity.key(for: start), let last = DayIdentity.key(for: end), first <= last else { return }
        do {
            let report = try TrackerTransfer.Report(journal: store.journal, days: first...last, doses: doses,
                                                    weights: weights, notes: notes, sites: sites && doses, checkIns: checkIns)
            guard !report.records.isEmpty else { problem = "Nothing you chose was recorded in this period."; return }
            if pdf && report.records.count > 2_000 {
                problem = "A PDF holds up to 2,000 entries. Pick a shorter period, or use CSV for the whole history."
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

/// Everything that is about to be shared, readable before it leaves the phone.
private struct ReportReview: View {
    @Environment(\.dismiss) private var dismiss
    var report: TrackerTransfer.Report
    var pdf: Bool
    var name: String?

    var body: some View {
        let days = Dictionary(grouping: report.records, by: \.day).sorted { $0.key > $1.key }
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).year()
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(report.records.count) \(report.records.count == 1 ? "record" : "records")")
                            .font(.title2.weight(.bold)).tracking(-0.4).foregroundStyle(Daybook.ink)
                        Text("\(DayIdentity.formatted(key: report.days.lowerBound, rawDate: .now, style: style)) – \(DayIdentity.formatted(key: report.days.upperBound, rawDate: .now, style: style))")
                            .font(.subheadline).foregroundStyle(Daybook.muted)
                    }
                    ForEach(days, id: \.key) { day, records in
                        VStack(alignment: .leading, spacing: 9) {
                            AppSectionTitle(title: DayIdentity.short(key: day, style: .dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                            FormCard {
                                ForEach(records.indices, id: \.self) { index in
                                    row(records[index].line, first: index == records.startIndex)
                                }
                            }
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Group {
                    if pdf { PreparedPDFLink(report: report, name: name) }
                    else {
                        ShareLink(item: ReportCSV(report: report), preview: SharePreview("Along records", image: SharedFile.picture)) {
                            ShareButtonLabel(title: "Share CSV")
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityIdentifier("report.csv.ready")
                    }
                }
                .alongActionBar()
            }
            .appBackground()
            .navigationTitle("Review records").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .tint(Daybook.cobalt)
        .alongSheet()
    }

    private func row(_ line: ReportLine, first: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !first { Divider().overlay(Daybook.edge) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(line.title).font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Spacer(minLength: 0)
                    if !line.clock.isEmpty { Text(line.clock).font(.footnote).monospacedDigit().foregroundStyle(Daybook.muted) }
                }
                if !line.detail.isEmpty { Text(line.detail).font(.subheadline).monospacedDigit().foregroundStyle(Daybook.muted) }
                if !line.note.isEmpty { Text(line.note).font(.subheadline).foregroundStyle(Daybook.ink) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 11)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Along's mark, for the report's first page and beside a file in the share sheet,
/// which shows a blank grid without a picture.
@MainActor enum SharedFile {
    static let mark: UIImage? = {
        let renderer = ImageRenderer(content: AlongMark(size: 40))
        renderer.scale = 4
        return renderer.uiImage
    }()
    static var picture: Image { mark.map { Image(uiImage: $0) } ?? Image(systemName: "doc.text.fill") }
}

/// The pinned share button on the report and the protocol summary.
struct ShareButtonLabel: View {
    var title: String
    var busy = false
    var body: some View {
        HStack(spacing: 8) {
            if busy { ProgressView().tint(Daybook.onCobalt) } else { Image(systemName: "square.and.arrow.up").font(.body.weight(.semibold)) }
            Text(title).font(.body.weight(.semibold))
        }
        .foregroundStyle(Daybook.onCobalt)
        .frame(maxWidth: .infinity, minHeight: 54)
        .background(Daybook.action, in: Capsule())
        .opacity(busy ? 0.6 : 1)
    }
}

private struct ReportCSV: Transferable {
    let report: TrackerTransfer.Report
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { $0.report.csv }
            .suggestedFileName { $0.report.fileName("Along records") + ".csv" }
    }
}

private struct PreparedPDFLink: View {
    let report: TrackerTransfer.Report
    var name: String?
    @State private var pdf: ReportPDF?
    @State private var error: String?

    var body: some View {
        if let pdf {
            ShareLink(item: pdf, preview: SharePreview("Along report", image: SharedFile.picture)) {
                ShareButtonLabel(title: "Share PDF · \(pdf.pages) \(pdf.pages == 1 ? "page" : "pages")")
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("report.pdf.ready")
        } else if let error {
            Text(error).font(.subheadline.weight(.medium)).foregroundStyle(Daybook.caution).frame(maxWidth: .infinity, minHeight: 54)
        } else {
            ShareButtonLabel(title: "Preparing PDF…", busy: true)
                .task { await prepare() }
        }
    }

    private func prepare() async {
        let mark = SharedFile.mark, source = report, owner = name
        let task = Task.detached(priority: .userInitiated) { try ReportPDF(report: source, name: owner, mark: mark) }
        do {
            let prepared = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            if !Task.isCancelled { pdf = prepared }
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}
