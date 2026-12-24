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

    private var unit: WeightUnit { store.journal.weightUnit }
    private var unavailable: String? {
        if store.journal.hasSampleData || store.journal.isDesignPreview == true { return "Apple Health is unavailable in preview journals." }
        if !HKHealthStore.isHealthDataAvailable() { return "Health data is unavailable on this device." }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Bring in your weigh-ins").font(.title2.weight(.bold)).tracking(-0.4).foregroundStyle(Daybook.ink).accessibilityAddTraits(.isHeader)
                    Text("Along reads weight only when you ask and never writes to Apple Health. It takes the last reading of each day and keeps the entries you already have.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                if let unavailable {
                    Label(unavailable, systemImage: "info.circle.fill").labelStyle(TightLabelStyle())
                        .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.ink)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading).daybookCard()
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        AppSectionTitle(title: "Look back")
                        AppSegmentedPicker(options: [(30, "30 days", "health.range.30"), (90, "90 days", "health.range.90"), (365, "1 year", "health.range.365")], selection: $days)
                            .disabled(loading)
                            .onChange(of: days) { samples = nil; message = nil }
                    }
                    if let message {
                        Text(message).font(.subheadline).foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    if let samples, !samples.isEmpty { found(samples) }
                }
            }
            .padding(20)
            .frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if unavailable == nil {
                Group {
                    if let samples, !samples.isEmpty {
                        SetupPrimaryButton(title: samples.count == 1 ? "Add 1 weigh-in" : "Add \(samples.count) weigh-ins", symbol: "plus", identifier: "health.import") { confirming = true }
                            .confirmationDialog("Add these weigh-ins to Along?", isPresented: $confirming, titleVisibility: .visible) {
                                Button("Add weigh-ins") {
                                    if store.importHealthWeights(samples) {
                                        store.showToast("Weigh-ins added")
                                        dismiss()
                                    }
                                }
                            }
                    } else {
                        SetupPrimaryButton(title: loading ? "Reading…" : "Look in Apple Health", symbol: "heart.fill", enabled: !loading, identifier: "health.read") {
                            request = Task { await load() }
                        }
                    }
                }
                .alongActionBar()
            }
        }
        .navigationTitle("Apple Health").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .appBackground()
        .onDisappear { request?.cancel() }
    }

    private func found(_ samples: [WeightEntry]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "New weigh-ins", trailing: "\(samples.count)")
            FormCard {
                ForEach(Array(samples.enumerated()), id: \.element.id) { index, entry in
                    FactLine(title: entry.shortDate, value: unit.weightLabel(entry.kilograms), first: index == 0)
                }
            }
            Text(store.journal.showWeight
                 ? "They’ll appear in Weight, and in any exports or account backup. Turning off Health access later won’t remove them."
                 : "Weight is turned off, so they stay hidden until you turn on Track weight in Profile.")
                .font(.footnote).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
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
