import Charts
import SwiftUI

extension FeelingEntry.Measure {
    /// Asked on Today for the one measure the person cares about most.
    var question: String {
        switch self {
        case .mood: "How’s your mood today?"
        case .energy: "How’s your energy today?"
        case .sleep: "How did you sleep?"
        case .recovery: "How’s your recovery today?"
        case .appetite: "How’s your appetite today?"
        }
    }

    static func preferred(in journal: Journal) -> Self {
        Self(rawValue: journal.setupProfile?.preferredFeelingMeasure ?? "") ?? .energy
    }
}

/// Five taps wide: one rating from 1 to 5. Tapping the current choice clears it.
struct RatingScale: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.alongReducedMotion) private var reduceMotion
    let measure: FeelingEntry.Measure
    let value: Int?
    let select: (Int?) -> Void

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { step in
                    let chosen = value == step
                    let below = (value ?? 0) > step
                    Button { select(chosen ? nil : step) } label: {
                        Text("\(step)")
                            .font(.callout.weight(.bold)).monospacedDigit()
                            .foregroundStyle(chosen ? Daybook.onCobalt : below ? Daybook.cobalt : Daybook.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(chosen ? AnyShapeStyle(Daybook.action) : below ? AnyShapeStyle(Daybook.tint) : AnyShapeStyle(Daybook.well),
                                        in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityLabel("\(measure.rawValue), \(step) of 5, \(measure.scale[step - 1])")
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                    .accessibilityIdentifier("feeling.\(measure.rawValue).\(step)")
                }
            }
            if !typeSize.isAccessibilitySize {
                HStack {
                    Text(measure.scale[0])
                    Spacer()
                    Text(measure.scale[4])
                }
                .font(.caption.weight(.medium)).foregroundStyle(Daybook.muted)
                .padding(.horizontal, 2).accessibilityHidden(true)
            }
        }
        .animation(reduceMotion ? nil : DaybookMotion.out(0.2), value: value)
        .sensoryFeedback(.selection, trigger: value)
    }
}

/// Today's check-in: one rating in a single tap, the rest behind Details.
struct CheckInCard: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft: FeelingEntry?

    private var entry: FeelingEntry? { store.journal.feelings?.first { $0.dayKey == store.todayKey } }

    var body: some View {
        let entry = entry
        let measure = FeelingEntry.Measure.preferred(in: store.journal)
        let extras = entry.map { extraDetail($0, besides: measure) } ?? nil
        let isLarge = typeSize.isAccessibilitySize
        let heading = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        VStack(alignment: .leading, spacing: 14) {
            heading {
                Text(measure.question).font(.headline).foregroundStyle(Daybook.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !isLarge { Spacer(minLength: 0) }
                Button { draft = entry ?? FeelingEntry(dayKey: store.todayKey) } label: {
                    Text(entry == nil ? "Details" : "Edit")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                }
                .padding(.vertical, -12)
                .accessibilityLabel(entry == nil ? "Add check-in details" : "Edit today’s check-in")
                .accessibilityIdentifier("feeling.today")
            }
            RatingScale(measure: measure, value: entry?.ratings[measure.rawValue]) { rate(measure, $0) }
            if let extras {
                Label(extras, systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted)
                    .symbolRenderingMode(.palette).foregroundStyle(Daybook.leaf, Daybook.muted)
            }
        }
        .padding(18)
        .daybookCard()
        .sheet(item: $draft) { FeelingEditor(entry: $0) }
    }

    private func extraDetail(_ entry: FeelingEntry, besides measure: FeelingEntry.Measure) -> String? {
        var rest = entry
        rest.ratings[measure.rawValue] = nil
        let text = rest.summary
        return text.isEmpty ? nil : text
    }

    private func rate(_ measure: FeelingEntry.Measure, _ value: Int?) {
        var next = entry ?? FeelingEntry(dayKey: store.todayKey)
        next.ratings[measure.rawValue] = value
        if next.isValid() { store.saveFeeling(next) } else { _ = store.removeFeeling(next.dayKey) }
    }
}

struct FeelingEditor: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var entry: FeelingEntry
    @State private var original: FeelingEntry?
    @State private var custom = ""
    @State private var deleting = false

    private var symptomNames: [String] {
        FeelingEntry.common + entry.symptoms.keys.filter { !FeelingEntry.common.contains($0) }.sorted()
    }
    private var customName: String { custom.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canAdd: Bool {
        !customName.isEmpty && customName.count <= 40 && entry.symptoms.count < 20 &&
        !symptomNames.contains { $0.caseInsensitiveCompare(customName) == .orderedSame }
    }
    private var isSaved: Bool { store.journal.feelings?.contains { $0.dayKey == entry.dayKey } == true }
    private var changed: Bool { original != nil && original != entry }

    var body: some View {
        VStack(spacing: 0) {
            AlongSheetHeader(title: "Check-in", closeID: "feeling.close") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: DayIdentity.short(key: entry.dayKey, style: .dateTime.weekday(.wide).month(.wide).day()))
                        VStack(spacing: 0) {
                            ForEach(Array(FeelingEntry.Measure.allCases.enumerated()), id: \.element) { index, measure in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                rating(measure)
                            }
                        }
                        .padding(.horizontal, 16).daybookCard()
                        Text("Record what matters today. Anything you leave blank stays blank.")
                            .font(.footnote).foregroundStyle(Daybook.muted).padding(.horizontal, 4)
                    }
                    symptoms
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: "Note", trailing: entry.note.count > 260 ? "\(entry.note.count) of 300" : nil)
                        TextField("What stood out?", text: $entry.note, axis: .vertical)
                            .lineLimit(2...5).font(.body)
                            .padding(16).daybookCard()
                            .accessibilityIdentifier("feeling.note")
                    }
                    if isSaved {
                        Button("Delete check-in", role: .destructive) { deleting = true }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .confirmationDialog("Delete this check-in?", isPresented: $deleting, titleVisibility: .visible) {
                                Button("Delete check-in", role: .destructive) {
                                    if store.removeFeeling(entry.dayKey) { dismiss() }
                                }
                            }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SetupPrimaryButton(title: "Save check-in", enabled: entry.isValid() && (entry.symptomFree || customName.isEmpty), identifier: "feeling.save") {
                entry.note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
                if store.saveFeeling(entry) { dismiss() }
            }
            .alongActionBar()
        }
        .interactiveDismissDisabled(changed)
        .onAppear { if original == nil { original = entry } }
        .alongSheet()
    }

    private func rating(_ measure: FeelingEntry.Measure) -> some View {
        let value = entry.ratings[measure.rawValue]
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(measure.rawValue).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                Spacer(minLength: 8)
                Text(value.map { measure.scale[$0 - 1] } ?? "Not recorded")
                    .font(.subheadline.weight(.medium)).foregroundStyle(value == nil ? Daybook.muted : Daybook.cobalt)
            }
            .accessibilityElement(children: .combine)
            RatingScale(measure: measure, value: value) { entry.ratings[measure.rawValue] = $0 }
        }
        .padding(.vertical, 14)
    }

    private var symptoms: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Symptoms")
            VStack(alignment: .leading, spacing: 14) {
                Toggle("No symptoms", isOn: $entry.symptomFree)
                    .font(.body.weight(.semibold)).tint(Daybook.leaf)
                    .disabled(!entry.symptoms.isEmpty)
                    .accessibilityIdentifier("feeling.none")
                if !entry.symptomFree {
                    Divider().overlay(Daybook.edge)
                    SetupFlowLayout {
                        ForEach(symptomNames, id: \.self) { symptomChip($0) }
                    }
                    HStack(spacing: 10) {
                        TextField("Other symptom", text: $custom)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(Daybook.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        Menu("Add") {
                            ForEach(1...3, id: \.self) { n in
                                Button(FeelingEntry.severity[n - 1]) { entry.symptoms[customName] = n; custom = "" }
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44).disabled(!canAdd)
                    }
                }
            }
            .padding(16).daybookCard()
        }
    }

    private func symptomChip(_ name: String) -> some View {
        let level = entry.symptoms[name]
        return Menu {
            ForEach(1...3, id: \.self) { n in
                Button(FeelingEntry.severity[n - 1], systemImage: level == n ? "checkmark" : "") { entry.symptoms[name] = n }
            }
            if level != nil { Button("Remove", role: .destructive) { entry.symptoms[name] = nil } }
        } label: {
            Text(level.map { "\(name), \(FeelingEntry.severity[$0 - 1].lowercased())" } ?? name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(level == nil ? Daybook.ink : Daybook.onCobalt)
                .padding(.horizontal, 14).frame(minHeight: 40)
                .background(level == nil ? AnyShapeStyle(Daybook.well) : AnyShapeStyle(Daybook.action), in: Capsule())
        }
        .accessibilityIdentifier("feeling.symptom.\(name)")
    }
}

/// Every check-in, with one measure or symptom charted at a time.
struct FeelingHistory: View {
    @Environment(JournalStore.self) private var store
    @State private var selected: FeelingEntry?
    @State private var measure: FeelingEntry.Measure = .energy
    @State private var didApplyPreferredMeasure = false
    @State private var period = 30
    @State private var symptom: String?
    @State private var choosingDate = false
    @State private var date = Date.now

    private struct Point: Identifiable {
        let id: String
        let date: Date
        let value: Int
    }

    private var days: [FeelingEntry] {
        let cutoff = ProtocolSchedule.key(store.todayKey, adding: 1 - period) ?? store.todayKey
        return store.journal.orderedFeelings.filter { $0.dayKey >= cutoff && $0.dayKey <= store.todayKey }
    }

    var body: some View {
        let records = days
        let names = Set(records.flatMap { $0.symptoms.keys }).sorted()
        let active = symptom.flatMap { names.contains($0) ? $0 : nil }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                chartCard(records, names: names, symptom: active)
                VStack(alignment: .leading, spacing: 10) {
                    AppSectionTitle(title: "Check-ins", trailing: records.count == 1 ? "1 day" : "\(records.count) days")
                    if records.isEmpty {
                        Text("No check-ins in this period.").font(.subheadline).foregroundStyle(Daybook.muted)
                            .padding(18).frame(maxWidth: .infinity, alignment: .leading).daybookCard(raised: false)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(records.enumerated()), id: \.element.id) { index, entry in
                                if index > 0 { Divider().overlay(Daybook.edge) }
                                row(entry)
                            }
                        }
                        .padding(.horizontal, 16).daybookCard()
                    }
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .appBackground()
        .navigationTitle("How you felt").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add check-in", systemImage: "plus") { date = .now; choosingDate = true }
                    .accessibilityIdentifier("feelings.add")
            }
        }
        .onAppear {
            guard !didApplyPreferredMeasure else { return }
            didApplyPreferredMeasure = true
            measure = .preferred(in: store.journal)
            // Open on something that has been rated, if the preferred one never was.
            let rated = store.journal.orderedFeelings
            if !rated.contains(where: { $0.ratings[measure.rawValue] != nil }),
               let other = FeelingEntry.Measure.allCases.first(where: { m in rated.contains { $0.ratings[m.rawValue] != nil } }) { measure = other }
        }
        .sheet(isPresented: $choosingDate) { dayPicker }
        .sheet(item: $selected) { FeelingEditor(entry: $0) }
    }

    // MARK: Chart

    private func chartCard(_ records: [FeelingEntry], names: [String], symptom: String?) -> some View {
        let points = records.reversed().compactMap { entry -> Point? in
            guard let day = DayIdentity.date(for: entry.dayKey), let value = value(entry, symptom: symptom) else { return nil }
            return Point(id: entry.dayKey, date: day, value: value)
        }
        return VStack(alignment: .leading, spacing: 16) {
            Menu {
                Picker("Measure", selection: Binding(get: { symptom == nil ? measure : nil }, set: { if let value = $0 { measure = value; self.symptom = nil } })) {
                    ForEach(FeelingEntry.Measure.allCases) { Text($0.rawValue).tag(FeelingEntry.Measure?.some($0)) }
                }
                if !names.isEmpty {
                    Picker("Symptoms", selection: $symptom) { ForEach(names, id: \.self) { Text($0).tag(String?.some($0)) } }
                }
            } label: {
                HStack(spacing: 7) {
                    Text(symptom ?? measure.rawValue).font(.title3.weight(.bold)).foregroundStyle(Daybook.ink)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Daybook.muted)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Showing \(symptom ?? measure.rawValue)")
            .accessibilityIdentifier("feelings.measure")
            .padding(.vertical, -6)
            if points.isEmpty {
                Text("Nothing recorded for this in the last \(period) days.").font(.subheadline).foregroundStyle(Daybook.muted)
                    .multilineTextAlignment(.center).padding(.horizontal, 24)
                    .frame(maxWidth: .infinity, minHeight: 170)
                    .background(Daybook.well.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                chart(points, symptom: symptom)
            }
            AppSegmentedPicker(options: [7, 30, 90].map { ($0, "\($0) days", "feelings.days.\($0)") }, selection: $period)
        }
        .padding(18).daybookCard()
    }

    private func chart(_ points: [Point], symptom: String?) -> some View {
        let scale = symptom == nil ? measure.scale : ["None"] + FeelingEntry.severity
        let first = symptom == nil ? 1 : 0
        let range = first...(first + scale.count - 1)
        let end = DayIdentity.date(for: store.todayKey) ?? .now
        let start = ProtocolSchedule.key(store.todayKey, adding: 1 - period).flatMap { DayIdentity.date(for: $0) } ?? end
        let size: CGFloat = period == 90 ? 8 : 11
        return Chart {
            // A line only joins neighbouring days: a gap means nothing was recorded.
            ForEach(runs(points), id: \.first!.id) { run in
                ForEach(run) { point in
                    LineMark(x: .value("Day", point.date), y: .value("Rating", point.value), series: .value("Run", run[0].id))
                        .foregroundStyle(Daybook.action.opacity(0.45))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .accessibilityHidden(true)
                }
            }
            ForEach(points) { point in
                PointMark(x: .value("Day", point.date), y: .value("Rating", point.value))
                    .symbol { Circle().fill(Daybook.action).frame(width: size, height: size).padding(1.5).background(Daybook.surface, in: Circle()) }
                    .accessibilityLabel(DayIdentity.formatted(key: point.id, rawDate: .now))
                    .accessibilityValue(scale[point.value - first])
            }
        }
        .chartXScale(domain: start...end, range: .plotDimension(startPadding: 8, endPadding: 8))
        .chartYScale(domain: Double(range.lowerBound) - 0.35...Double(range.upperBound) + 0.35)
        .chartYAxis {
            AxisMarks(position: .leading, values: Array(range)) { mark in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.7)).foregroundStyle(Daybook.edge)
                AxisValueLabel {
                    if let step = mark.as(Int.self), scale.indices.contains(step - first) {
                        Text(scale[step - first]).font(.caption).foregroundStyle(Daybook.muted)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: [start, end]) { tick in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day(), anchor: tick.index == 0 ? .topLeading : .topTrailing)
                    .font(.caption).foregroundStyle(Daybook.muted)
            }
        }
        .frame(height: 190)
        .accessibilityLabel("\(symptom ?? measure.rawValue) over the last \(period) days")
        .accessibilityIdentifier("feelings.chart")
    }

    private func runs(_ points: [Point]) -> [[Point]] {
        points.reduce(into: [[Point]]()) { runs, point in
            if let last = runs.last?.last, ProtocolSchedule.key(last.id, adding: 1) == point.id { runs[runs.count - 1].append(point) }
            else { runs.append([point]) }
        }
    }

    private func value(_ entry: FeelingEntry, symptom: String?) -> Int? {
        guard let symptom else { return entry.ratings[measure.rawValue] }
        return entry.symptomFree ? 0 : entry.symptoms[symptom]
    }

    // MARK: List

    private func row(_ entry: FeelingEntry) -> some View {
        let doses = store.journal.protocolLogs.filter { $0.dayKey == entry.dayKey && $0.status == .taken }
        let peptides = store.journal.protocolPeptides.filter { peptide in doses.contains { $0.peptideID == peptide.id } }
        return Button { selected = entry } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(DayIdentity.short(key: entry.dayKey, style: .dateTime.weekday(.wide).month(.abbreviated).day()))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Spacer(minLength: 8)
                    HStack(spacing: 3) { ForEach(peptides.prefix(5)) { PeptideDot(color: $0.displayColor, size: 7) } }
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Daybook.muted.opacity(0.7))
                }
                Text(entry.summary).font(.subheadline).foregroundStyle(Daybook.ink)
                if !peptides.isEmpty {
                    Text("Logged that day: \(peptides.map(\.name).formatted(.list(type: .and)))").font(.footnote).foregroundStyle(Daybook.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
            .padding(.vertical, 13).contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityHint("Edit this check-in")
        .accessibilityIdentifier("feelings.entry.\(entry.dayKey)")
    }

    /// Checking in for another day starts by naming the day.
    private var dayPicker: some View {
        VStack(spacing: 0) {
            AlongSheetHeader(title: "Which day?", closeID: "feelings.day.close") { choosingDate = false }
            DatePicker("Check-in day", selection: $date, in: ...Date.now, displayedComponents: .date)
                .datePickerStyle(.graphical).tint(Daybook.action)
                .padding(.horizontal, 20)
            Spacer(minLength: 0)
            SetupPrimaryButton(title: "Continue", identifier: "feelings.day.continue") {
                guard let key = DayIdentity.key(for: date) else { return }
                choosingDate = false
                let entry = store.journal.feelings?.first { $0.dayKey == key } ?? FeelingEntry(dayKey: key)
                // The second sheet can only open once the first has gone.
                Task { try? await Task.sleep(for: .milliseconds(450)); selected = entry }
            }
            .alongActionBar()
        }
        .alongSheet(detents: [.height(560), .large])
    }
}
