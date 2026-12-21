import Charts
import SwiftUI

struct FeelingShortcut: View {
    @Environment(JournalStore.self) private var store
    @State private var draft: FeelingEntry?

    private var prompt: String {
        let entry = store.journal.feelings?.first { $0.dayKey == store.todayKey }
        if entry != nil { return "Edit today’s check-in" }
        if store.journal.setupProfile?.obstacles.contains(.response) == true {
            return "Log how you felt today"
        }
        return "How are you feeling?"
    }

    var body: some View {
        let entry = store.journal.feelings?.first { $0.dayKey == store.todayKey }
        Button { draft = entry ?? FeelingEntry(dayKey: store.todayKey) } label: {
            HStack(spacing: 10) {
                Image(systemName: "heart.text.square").font(.title3)
                Text(prompt).font(.subheadline.bold())
                Spacer()
                Image(systemName: entry == nil ? "plus" : "checkmark.circle.fill")
            }
            .padding(.horizontal, 16).frame(minHeight: 50)
            .foregroundStyle(Daybook.cobalt).daybookCard(fill: Daybook.sage, raised: false)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("feeling.today")
        .sheet(item: $draft) { FeelingEditor(entry: $0) }
    }
}

private struct FeelingEditor: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var entry: FeelingEntry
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

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(FeelingEntry.Measure.allCases) { measure in
                        Picker(measure.rawValue, selection: Binding(
                            get: { entry.ratings[measure.rawValue] ?? 0 },
                            set: { entry.ratings[measure.rawValue] = $0 == 0 ? nil : $0 }
                        )) {
                            Text("Not recorded").tag(0)
                            ForEach(1...5, id: \.self) { n in Text("\(n) · \(measure.scale[n - 1])").tag(n) }
                        }
                        .frame(minHeight: 44)
                        .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
                        .accessibilityIdentifier("feeling.\(measure.rawValue)")
                    }
                } header: {
                    Text(DayIdentity.formatted(key: entry.dayKey, rawDate: .now))
                } footer: { Text("Choose what matters today. Unanswered items stay blank.") }
                Section("Symptoms") {
                    Toggle("No symptoms", isOn: $entry.symptomFree)
                        .disabled(!entry.symptoms.isEmpty)
                        .accessibilityIdentifier("feeling.none")
                    if !entry.symptomFree {
                        ForEach(symptomNames, id: \.self) { name in
                            Picker(name, selection: Binding(
                                get: { entry.symptoms[name] ?? 0 },
                                set: { entry.symptoms[name] = $0 == 0 ? nil : $0 }
                            )) {
                                Text("Not recorded").tag(0)
                                ForEach(1...3, id: \.self) { n in Text(FeelingEntry.severity[n - 1]).tag(n) }
                            }
                            .frame(minHeight: 44)
                            .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
                        }
                        HStack {
                            TextField("Other symptom", text: $custom)
                            Menu("Add") {
                                ForEach(1...3, id: \.self) { n in
                                    Button(FeelingEntry.severity[n - 1]) { entry.symptoms[customName] = n; custom = "" }
                                }
                            }
                            .frame(minWidth: 44, minHeight: 44).disabled(!canAdd)
                        }
                    }
                }
                Section("Optional note") {
                    TextField("What stood out?", text: $entry.note, axis: .vertical)
                        .lineLimit(2...5).accessibilityIdentifier("feeling.note")
                    if entry.note.count > 260 { Text("\(entry.note.count) / 300").font(.footnote) }
                }
                if store.journal.feelings?.contains(where: { $0.dayKey == entry.dayKey }) == true {
                    Button("Delete check-in", role: .destructive) { deleting = true }
                        .confirmationDialog("Delete this check-in?", isPresented: $deleting) {
                            Button("Delete check-in", role: .destructive) {
                                if store.removeFeeling(entry.dayKey) { dismiss() }
                            }
                        }
                }
            }
            .scrollContentBackground(.hidden).appBackground().tint(Daybook.cobalt)
            .navigationTitle("Check-in").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entry.note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
                        if store.saveFeeling(entry) { dismiss() }
                    }
                    .disabled(!entry.isValid() || (!entry.symptomFree && !customName.isEmpty))
                    .accessibilityIdentifier("feeling.save")
                }
            }
        }
        .alongSheet()
    }
}

struct FeelingHistory: View {
    @Environment(JournalStore.self) private var store
    @State private var selected: FeelingEntry?
    @State private var date = Date.now
    @State private var measure: FeelingEntry.Measure = .energy
    @State private var didApplyPreferredMeasure = false
    @State private var period = 30
    @State private var symptom: String?
    private var days: [FeelingEntry] {
        let cutoff = ProtocolSchedule.key(store.todayKey, adding: 1 - period) ?? store.todayKey
        return store.journal.orderedFeelings.filter { $0.dayKey >= cutoff && $0.dayKey <= store.todayKey }
    }

    var body: some View {
        let records = days
        let names = Set(records.flatMap { $0.symptoms.keys }).sorted()
        let active = symptom.flatMap { names.contains($0) ? $0 : nil }
        let points = records.reversed().filter { value($0, symptom: active) != nil }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                let fourWeeks = store.fourWeekStatus
                if case .ready(let summary) = fourWeeks {
                    FourWeekCard(summary: summary, isExample: store.journal.hasSampleData, locked: !store.showsPlusFeatures)
                } else {
                    FourWeekCountdown(status: fourWeeks)
                }
                AppSegmentedPicker(options: [7, 30, 90].map { ($0, "\($0) days", "feelings.days.\($0)") }, selection: $period)
                AppCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Menu {
                            ForEach(FeelingEntry.Measure.allCases) { item in
                                Button(item.rawValue) { measure = item; symptom = nil }
                            }
                            if !names.isEmpty {
                                Section("Symptom severity") {
                                    ForEach(names, id: \.self) { name in Button(name) { symptom = name } }
                                }
                            }
                        } label: {
                            Label(active ?? measure.rawValue, systemImage: "chevron.up.chevron.down")
                                .font(.headline).frame(minHeight: 44)
                        }
                        if points.count >= 2 {
                            Chart(points) { item in
                                if let date = DayIdentity.date(for: item.dayKey), let n = value(item, symptom: active) {
                                    PointMark(x: .value("Date", date), y: .value(active ?? measure.rawValue, n))
                                }
                            }
                            .chartYScale(domain: active == nil ? 1...5 : 0...3)
                            .chartYAxis { AxisMarks(values: active == nil ? [1, 2, 3, 4, 5] : [0, 1, 2, 3]) }
                            .foregroundStyle(Daybook.cobalt).frame(height: 140)
                            Text(active == nil ? "Ratings from 1 to 5 · \(points.count) days" : "0 none · 1 mild · 2 moderate · 3 severe")
                                .font(.caption).foregroundStyle(Daybook.muted)
                        } else {
                            Text("A chart appears after two recorded days for this item.").font(.subheadline).foregroundStyle(Daybook.muted)
                        }
                    }
                }
                DatePicker("Check-in date", selection: $date, in: ...Date.now, displayedComponents: .date)
                Button {
                    guard let key = DayIdentity.key(for: date) else { return }
                    selected = store.journal.feelings?.first { $0.dayKey == key } ?? FeelingEntry(dayKey: key)
                } label: {
                    Label("Add or edit check-in", systemImage: "square.and.pencil").frame(maxWidth: .infinity, minHeight: 48)
                        .background(Daybook.sage, in: Capsule())
                }
                AppSectionTitle(title: "Check-ins", trailing: records.count == 1 ? "1 day" : "\(records.count) days")
                ForEach(records) { item in
                    Button { selected = item } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(DayIdentity.formatted(key: item.dayKey, rawDate: .now)).font(.headline)
                            Text(item.summary).font(.subheadline)
                            let logs = store.journal.protocolLogs.filter { $0.dayKey == item.dayKey && $0.status == .taken }
                            if !logs.isEmpty {
                                Text(logs.compactMap { store.peptide($0.peptideID)?.name }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(Daybook.muted)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading).foregroundStyle(Daybook.ink)
                        .padding(16).daybookCard()
                    }
                }
            }
            .padding(20)
        }
        .appBackground().tint(Daybook.cobalt)
        .navigationTitle("How you felt").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear {
            guard !didApplyPreferredMeasure else { return }
            didApplyPreferredMeasure = true
            if let preferred = FeelingEntry.Measure(rawValue: store.journal.setupProfile?.preferredFeelingMeasure ?? "") {
                measure = preferred
            }
        }
        .sheet(item: $selected) { FeelingEditor(entry: $0) }
    }

    private func value(_ entry: FeelingEntry, symptom: String?) -> Int? {
        guard let symptom else { return entry.ratings[measure.rawValue] }
        return entry.symptomFree ? 0 : entry.symptoms[symptom]
    }
}
