import SwiftUI
import UniformTypeIdentifiers

/// A record as people read it. The files keep the exact stored values.
struct ReportLine {
    var clock: String
    var title: String
    var detail: String
    var note: String
}

extension TrackerTransfer.Report.Record {
    var line: ReportLine {
        func number(_ text: String) -> String {
            Double(text)?.formatted(.number.precision(.fractionLength(0...3))) ?? text
        }
        let size = amount.isEmpty ? "" : "\(number(amount)) \(unit)"
        let state = status == DoseLog.Status.skipped.rawValue ? "Skipped" : ""
        switch kind {
        case "Weight":
            return ReportLine(clock: "", title: "Weigh-in", detail: "\(number(weight)) \(weightUnit)", note: "")
        case "Note":
            return ReportLine(clock: "", title: name.isEmpty ? "Note" : "Note · \(name)", detail: "", note: notes)
        case "Check-in":
            var ratings = feeling; ratings?.note = ""
            return ReportLine(clock: "", title: "Check-in", detail: ratings?.summary ?? "", note: notes)
        default:
            return ReportLine(clock: Self.clock(time), title: name, detail: [state, size, site].filter { !$0.isEmpty }.joined(separator: " · "), note: notes)
        }
    }

    /// Stored as "08:04:00+01:00", or a full date and time when travel moved the day.
    private static func clock(_ text: String) -> String {
        if text.contains("T"), let moment = ISO8601DateFormatter().date(from: text) {
            return moment.formatted(.dateTime.day().month(.abbreviated).hour().minute())
        }
        let parts = text.prefix(5).split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, let moment = Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: .now) else { return "" }
        return moment.formatted(date: .omitted, time: .shortened)
    }
}

extension TrackerTransfer.Report {
    /// Dated, so this month's file doesn't offer to replace last month's.
    func fileName(_ title: String) -> String {
        days.lowerBound == days.upperBound ? "\(title) \(days.lowerBound)" : "\(title) \(days.lowerBound) to \(days.upperBound)"
    }
}

/// The printed report: a summary by peptide, then every record by day.
struct ReportPDF: Transferable {
    let data: Data
    let pages: Int
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.data }
            .suggestedFileName { $0.fileName }
    }

    init(report: TrackerTransfer.Report, name: String?, mark: UIImage?) throws {
        var layout = ReportLayout()
        layout.cover(report: report, name: name, mark: mark)
        layout.summary(report)
        for (day, records) in Dictionary(grouping: report.records, by: \.day).sorted(by: { $0.key < $1.key }) {
            if Task.isCancelled { throw CancellationError() }
            layout.day(day, records: records)
            guard layout.pages.count <= 500 else { throw TrackerTransfer.Problem("Select a shorter period to share this PDF.") }
        }
        let count = layout.pages.count
        let output = UIGraphicsPDFRenderer(bounds: ReportLayout.page).pdfData { context in
            for (index, page) in layout.pages.enumerated() where !Task.isCancelled {
                context.beginPage()
                page.forEach { $0() }
                ReportLayout.footer(page: index + 1, of: count)
            }
        }
        // Never hand over a file that can't be opened again.
        guard let provider = CGDataProvider(data: output as CFData), let parsed = CGPDFDocument(provider), parsed.numberOfPages == count else {
            throw TrackerTransfer.Problem("Couldn’t prepare a PDF. Try a shorter period or choose CSV.")
        }
        data = output
        pages = count
        fileName = report.fileName("Along report") + ".pdf"
    }
}

/// Collects drawing by page first, so every footer knows the total.
private struct ReportLayout {
    static let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let left: CGFloat = 44, right: CGFloat = 551, bottom: CGFloat = 780
    private static let ink = UIColor(red: 0.09, green: 0.12, blue: 0.13, alpha: 1)
    private static let muted = UIColor(red: 0.40, green: 0.43, blue: 0.44, alpha: 1)
    private static let cobalt = UIColor(red: 0.12, green: 0.25, blue: 0.80, alpha: 1)
    private static let rule = UIColor(red: 0.87, green: 0.87, blue: 0.86, alpha: 1)

    private(set) var pages: [[() -> Void]] = [[]]
    private var y: CGFloat = 44

    // MARK: Pieces

    private static func text(_ value: String, _ size: CGFloat, _ weight: UIFont.Weight = .regular, _ color: UIColor = ink, tracking: CGFloat = 0) -> NSAttributedString {
        let style = NSMutableParagraphStyle(); style.lineSpacing = 1.5
        return NSAttributedString(string: value, attributes: [.font: UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight),
                                                              .foregroundColor: color, .kern: tracking, .paragraphStyle: style])
    }
    private static func height(_ value: NSAttributedString, width: CGFloat) -> CGFloat {
        guard value.length > 0 else { return 0 }
        return ceil(value.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
    }

    private mutating func breakPage() { pages.append([]); y = 44 }
    @discardableResult private mutating func reserve(_ height: CGFloat) -> Bool {
        guard y + height > Self.bottom else { return false }
        breakPage()
        return true
    }
    private mutating func draw(_ value: NSAttributedString, x: CGFloat, width: CGFloat, dy: CGFloat = 0) {
        let rect = CGRect(x: x, y: y + dy, width: width, height: Self.height(value, width: width) + 2)
        pages[pages.count - 1].append { value.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil) }
    }
    private mutating func line(dy: CGFloat = 0, from start: CGFloat = left) {
        let at = y + dy
        pages[pages.count - 1].append {
            Self.rule.setFill()
            UIRectFill(CGRect(x: start, y: at, width: Self.right - start, height: 0.7))
        }
    }

    private static func day(_ key: String, _ style: Date.FormatStyle) -> String {
        DayIdentity.formatted(key: key, rawDate: .now, style: style)
    }

    // MARK: Sections

    mutating func cover(report: TrackerTransfer.Report, name: String?, mark: UIImage?) {
        let markSize: CGFloat = 40
        if let mark {
            let rect = CGRect(x: Self.left, y: y, width: markSize, height: markSize)
            pages[0].append { mark.draw(in: rect) }
        }
        let x = mark == nil ? Self.left : Self.left + markSize + 13
        draw(Self.text("Journal report", 22, .bold, tracking: -0.4), x: x, width: 330, dy: -3)
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).year()
        let range = "\(Self.day(report.days.lowerBound, style)) – \(Self.day(report.days.upperBound, style))"
        draw(Self.text([name, range].compactMap { $0 }.joined(separator: "  ·  "), 11.5, .medium, Self.muted), x: x, width: 420, dy: 25)
        y += 62
    }

    mutating func summary(_ report: TrackerTransfer.Report) {
        let doses = Dictionary(grouping: report.records.filter { $0.kind == "Dose" }, by: \.name)
        let weights = report.records.filter { $0.kind == "Weight" }
        var rows: [(String, String, String)] = doses.sorted { $0.key < $1.key }.map { name, records in
            let taken = records.filter { $0.status == DoseLog.Status.taken.rawValue }.count
            let skipped = records.count - taken
            let short = Date.FormatStyle.dateTime.day().month(.abbreviated)
            let days = records.map(\.day)
            let span = days.min() == days.max() ? DayIdentity.short(key: days[0], style: short)
                : "\(DayIdentity.short(key: days.min(), style: short)) – \(DayIdentity.short(key: days.max(), style: short))"
            return (name, "\(taken) logged" + (skipped > 0 ? ", \(skipped) skipped" : ""), span)
        }
        if let first = weights.first?.line.detail, let last = weights.last?.line.detail {
            rows.append(("Weight", weights.count == 1 ? "1 weigh-in" : "\(weights.count) weigh-ins", first == last ? first : "\(first) to \(last)"))
        }
        let others = Dictionary(grouping: report.records.filter { $0.kind != "Dose" && $0.kind != "Weight" }, by: \.kind)
        rows += others.sorted { $0.key < $1.key }.map { ($0.key == "Note" ? "Notes" : "Check-ins", "\($0.value.count)", "") }
        guard !rows.isEmpty else { return }
        heading("Summary")
        for row in rows {
            reserve(24)
            line()
            draw(Self.text(row.0, 10.5, .semibold), x: Self.left, width: 190, dy: 6)
            draw(Self.text(row.1, 10.5), x: 240, width: 140, dy: 6)
            draw(Self.text(row.2, 10.5, .regular, Self.muted), x: 385, width: Self.right - 385, dy: 6)
            y += 24
        }
        line()
        y += 28
        reserve(70)
        heading("Day by day")
    }

    private mutating func heading(_ title: String) {
        draw(Self.text(title.uppercased(), 9, .bold, Self.cobalt, tracking: 1.1), x: Self.left, width: 300)
        y += 18
    }

    private struct Row {
        static let noteWidth = right - 112
        let clock, heading, detail, note: NSAttributedString
        let top, noteHeight: CGFloat
        var height: CGFloat { top + noteHeight + 7 }

        init(_ item: ReportLine) {
            clock = text(item.clock, 10.5, .regular, muted)
            heading = text(item.title, 10.5, .semibold)
            detail = text(item.detail, 10.5)
            note = text(item.note, 10, .regular, muted)
            top = max(ReportLayout.height(heading, width: 160), ReportLayout.height(detail, width: right - 280), 13)
            noteHeight = item.note.isEmpty ? 0 : ReportLayout.height(note, width: Self.noteWidth) + 3
        }
    }

    mutating func day(_ key: String, records: [TrackerTransfer.Report.Record]) {
        let date = Self.day(key, .dateTime.weekday(.wide).day().month(.wide).year())
        let rows = records.map { Row($0.line) }
        // A short day moves to the next page whole. A long one fills this page
        // first, but its date never sits alone at the foot.
        let whole = rows.reduce(27) { $0 + $1.height }
        reserve(whole < 240 ? whole : 52)
        line()
        draw(Self.text(date, 11, .bold), x: Self.left, width: 400, dy: 8)
        y += 27
        for row in rows {
            if reserve(row.height) {
                draw(Self.text("\(date), continued", 11, .bold), x: Self.left, width: 460)
                y += 19
            }
            draw(row.clock, x: Self.left, width: 64)
            draw(row.heading, x: 112, width: 160)
            draw(row.detail, x: 280, width: Self.right - 280)
            if row.noteHeight > 0 { draw(row.note, x: 112, width: Row.noteWidth, dy: row.top + 3) }
            y += row.height
        }
        y += 6
    }

    static func footer(page: Int, of count: Int) {
        rule.setFill()
        UIRectFill(CGRect(x: left, y: 796, width: right - left, height: 0.7))
        text("Self-reported in Along. A personal record, not a medical document.", 8.5, .regular, muted)
            .draw(at: CGPoint(x: left, y: 804))
        let number = text("Page \(page) of \(count)", 8.5, .medium, muted)
        number.draw(at: CGPoint(x: right - number.size().width, y: 804))
    }
}
