import HealthKit
import SwiftUI

/// A one-time read, initiated by the user. No write types, background queries,
/// observers or access to any other Health categories.
struct AppleWeightImportView: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var days = 90
    @State private var loading = false
    @State private var samples: [WeightEntry]?
    @State private var message: String?
    @State private var request: Task<Void, Never>?
    @State private var confirming = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                AppCard {
                    Label("Weigh-ins only", systemImage: "heart.fill").font(.headline)
                    Text("Along reads weight only when you ask. Nothing is written to Apple Health. The last measurement on each day is used and existing entries are kept.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                }
                if store.journal.hasSampleData || store.journal.isDesignPreview == true {
                    Text("Apple Health is unavailable in preview journals.")
                } else if !HKHealthStore.isHealthDataAvailable() {
                    Text("Health data is unavailable on this device.")
                } else {
                    AppSegmentedPicker(options: [30, 90, 365].map { ($0, "\($0) days", "health.range.\($0)") }, selection: $days)
                        .disabled(loading)
                        .onChange(of: days) { samples = nil; message = nil }
                    SetupPrimaryButton(title: loading ? "Reading…" : "Review Apple Health data", symbol: "heart",
                                       enabled: !loading, identifier: "health.read") { request = Task { await load() } }
                    if let message { Text(message).foregroundStyle(Daybook.muted) }
                    if let samples, !samples.isEmpty {
                        AppSectionTitle(title: "New weigh-ins", trailing: "\(samples.count)")
                        Text("Saved entries appear in Weight and may be included in exports and your account backup if enabled. Disconnecting Health access won’t remove imported records.")
                            .font(.footnote).foregroundStyle(Daybook.muted)
                        if !store.journal.showWeight {
                            Text("Weight will stay hidden in Progress until you show it in Profile.").font(.footnote)
                        }
                        SetupPrimaryButton(title: "Import \(samples.count) weigh-ins", identifier: "health.import") { confirming = true }
                        LazyVStack(spacing: 12) {
                            ForEach(samples) { entry in
                                HStack {
                                    Text(entry.dateText())
                                    Spacer()
                                    Text("\(store.journal.weightUnit.display(entry.kilograms), format: .number.precision(.fractionLength(1))) \(store.journal.weightUnit.rawValue)")
                                }.monospacedDigit()
                            }
                        }
                    }
                }
            }
            .foregroundStyle(Daybook.ink).padding(20)
        }
        .navigationTitle("Apple Health").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .appBackground()
        .onDisappear { request?.cancel() }
        .confirmationDialog("Save these weigh-ins to Along?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Import weigh-ins") {
                if let samples, store.importHealthWeights(samples) {
                    store.showToast("Weigh-ins imported")
                    dismiss()
                }
            }
        }
    }

    @MainActor private func load() async {
        loading = true
        defer { loading = false }
        samples = nil
        message = nil
        let health = HKHealthStore()
        let type = HKQuantityType(.bodyMass)
        let now = Date.now
        let start = Calendar.current.date(byAdding: .day, value: 1 - days, to: Calendar.current.startOfDay(for: now))
        do {
            try await health.requestAuthorization(toShare: [], read: [type])
            try Task.checkCancellation()
            let dates = HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate)
            let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: type, predicate: dates)], sortDescriptors: [])
            let records = try await query.result(for: health)
            try Task.checkCancellation()
            let weights = records.map { WeightEntry(date: $0.startDate, kilograms: $0.quantity.doubleValue(for: .gramUnit(with: .kilo)), fromHealth: true) }
            samples = WeightImport.candidates(weights, journal: store.journal, now: now)
            if samples?.isEmpty == true {
                message = "No new weigh-ins available. Check the date range and Along’s read access in Apple Health."
            }
        } catch {
            if !Task.isCancelled { message = "Couldn’t read weigh-ins. Unlock your device and check Health access, then try again." }
        }
    }
}
