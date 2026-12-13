import SwiftUI

struct PinnedMedal: View {
    let medal: JournalMedal
    @State private var showingDetail = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        Button { showingDetail = true } label: {
            HStack(spacing: 12) {
                MedalArt(medal: medal, size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(medal.title).font(.headline).foregroundStyle(Daybook.ink)
                    Text("Earned \(DayIdentity.formatted(key: medal.earnedKey, rawDate: .now))")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "pin.fill").foregroundStyle(Daybook.cobalt)
            }
            .padding(12)
            .daybookCard()
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityLabel("Pinned medal, \(medal.title), earned \(DayIdentity.formatted(key: medal.earnedKey, rawDate: .now))")
        .accessibilityIdentifier("today.medals")
        .sheet(isPresented: $showingDetail) {
            MedalDetail(medal: medal, sample: false)
                .alongSheet(detents: size.isAccessibilitySize ? [.large] : [.medium, .large])
        }
    }
}

private struct MedalSummary: View {
    let collection: JournalMedals
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.alongReducedMotion) private var reduceMotion

    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            if let medal = collection.next ?? collection.latest {
                MedalArt(medal: medal, size: 84, preview: true)
                    .id(medal.id)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(collection.isSample ? "SAMPLE MEDALS" : "MEDALS")
                        .font(.caption2.bold()).tracking(1)
                    Spacer(minLength: 4)
                    Text("\(collection.earned.count) of \(collection.items.count)")
                        .font(.caption.bold()).monospacedDigit()
                }
                .foregroundStyle(Daybook.cobalt)
                if let goal = collection.next {
                    Text("Next up · \(goal.title)").font(.headline).foregroundStyle(Daybook.ink)
                    ProgressView(value: goal.fraction).tint(Daybook.cobalt)
                        .animation(reduceMotion ? nil : DaybookMotion.out(0.35), value: goal.fraction)
                        .accessibilityHidden(true)
                    Text(goal.progressText).font(.footnote).foregroundStyle(Daybook.muted)
                } else {
                    Text(collection.earned.count == collection.items.count ? "Collection complete" : "All journal goals reached")
                        .font(.headline).foregroundStyle(Daybook.ink)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(16)
        .daybookCard(fill: Daybook.sage)
        .accessibilityElement(children: .combine)
    }
}

struct MedalCollectionView: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size
    @State private var selected: JournalMedal?

    var body: some View {
        let collection = store.medals
        let count = size.isAccessibilitySize ? 1 : size >= .xxLarge ? 2 : 3
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                MedalSummary(collection: collection)
                    .accessibilityIdentifier("medals.summary")
                ForEach(JournalMedal.Series.allCases.filter { series in collection.items.contains { $0.series == series } }, id: \.self) { series in
                    let group = collection.items.filter { $0.series == series }
                    VStack(spacing: 14) {
                        AppSectionTitle(title: series.rawValue, trailing: "\(group.filter(\.earned).count) of \(group.count)")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: count), spacing: 18) {
                            ForEach(group) { medal in
                                Button { selected = medal } label: {
                                    VStack(spacing: 5) {
                                        MedalArt(medal: medal, size: 78)
                                        Text(medal.title).font(.subheadline.bold())
                                            .foregroundStyle(Daybook.ink)
                                        if medal.earned {
                                            Label("Earned", systemImage: "checkmark.seal.fill")
                                                .foregroundStyle(Daybook.cobalt)
                                        } else if medal.series == .goal {
                                            Text("\(medal.target)% of goal").foregroundStyle(Daybook.muted)
                                        } else {
                                            Text(medal.target == 1 ? "Locked" : "\(medal.progress) / \(medal.target)")
                                                .foregroundStyle(Daybook.muted)
                                        }
                                    }
                                    .font(.caption.weight(.medium)).monospacedDigit()
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                                }
                                .buttonStyle(SetupPressStyle())
                                .accessibilityLabel(medal.title)
                                .accessibilityValue(medal.earned ? "Earned" : medal.progressText)
                                .accessibilityHint("Shows medal details")
                                .accessibilityIdentifier("medals.\(medal.id)")
                            }
                        }
                    }
                }
                Text("Journal days include check-ins, notes and doses marked taken or skipped. Each day counts once. Breaks never reset progress. Medals reflect your saved entries.")
                    .font(.footnote).foregroundStyle(Daybook.muted)
                ProtocolAdherenceCard(adherence: ProtocolAdherence(peptides: store.journal.protocolPeptides,
                                                                  logs: store.journal.protocolLogs, todayKey: store.todayKey))
            }
            .padding(20)
        }
        .appBackground()
        .navigationTitle(collection.isSample ? "Sample medals" : "Medals")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("progress.marks.detail")
        .sheet(item: $selected) { medal in
            MedalDetail(medal: medal, sample: collection.isSample)
                .alongSheet(detents: size.isAccessibilitySize ? [.large] : [.medium, .large])
        }
    }
}

struct MedalDetail: View {
    let medal: JournalMedal
    let sample: Bool
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var revealed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    MedalArt(medal: medal, size: 126, preview: true)
                        .rotationEffect(.degrees(revealed || reduceMotion ? 0 : -12))
                        .scaleEffect(revealed || reduceMotion ? 1 : 0.75)
                        .animation(.spring(duration: 0.55, bounce: 0.32), value: revealed)
                        .onAppear { revealed = true }
                    Text(medal.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    if let key = medal.earnedKey {
                        Label("Earned \(DayIdentity.formatted(key: key, rawDate: .now))", systemImage: "checkmark.seal.fill")
                            .font(.headline).foregroundStyle(Daybook.cobalt)
                            .accessibilityIdentifier("medals.earned")
                    } else {
                        ProgressView(value: medal.fraction).tint(Daybook.cobalt)
                            .frame(maxWidth: 240).accessibilityHidden(true)
                        Text(medal.progressText).font(.headline).foregroundStyle(Daybook.cobalt)
                    }
                    if medal.series == .goal && !medal.earned {
                        Text(medal.target == 100 ? "Reach the weight goal you set in your plan." : "Mark \(medal.target)% of the distance to the goal in your plan.")
                            .foregroundStyle(Daybook.muted)
                    } else {
                        Text(medal.criterion).foregroundStyle(Daybook.muted)
                    }
                    if medal.earned && !sample {
                        if store.journal.setupProfile?.remindAtMilestones == true { FutureLetterButton() }
                        let pinned = store.pinnedMedal?.id == medal.id
                        Button {
                            if store.pinMedal(pinned ? nil : medal.id) { dismiss() }
                        } label: {
                            Label(pinned ? "Unpin from Today" : "Pin to Today", systemImage: pinned ? "pin.slash" : "pin.fill")
                                .font(.headline).foregroundStyle(Daybook.onCobalt)
                                .padding(.horizontal, 20).frame(minHeight: 46)
                                .background(Daybook.cobalt, in: Capsule())
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityIdentifier("medals.pin")
                    }
                    if medal.series == .days || medal.series == .weeks {
                        Text("Check-ins, notes, taken doses and recorded skips all count. Breaks are fine.")
                            .font(.footnote).foregroundStyle(Daybook.muted)
                    }
                }
                .foregroundStyle(Daybook.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24).padding(.bottom, 20)
                .frame(maxWidth: .infinity)
            }
            .appBackground()
            .navigationTitle(sample ? "Sample medal" : medal.series.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("medals.detail.done")
                }
            }
        }
    }
}

struct MedalCelebration: View {
    let medals: [JournalMedal]
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var revealed = false
    private var title: String { medals.count == 1 ? "Saved · Medal earned" : "Saved · \(medals.count) medals earned" }
    private var names: String { medals.map(\.title).joined(separator: " · ") }

    var body: some View {
        HStack(spacing: 12) {
            if let first = medals.first {
                MedalArt(medal: first, size: 52)
                    .scaleEffect(revealed || reduceMotion ? 1 : 0.4)
                    .animation(.spring(duration: 0.6, bounce: 0.38), value: revealed)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title.uppercased()).tracking(1).font(.caption.bold()).foregroundStyle(Daybook.cobalt)
                Text(names).font(.headline).foregroundStyle(Daybook.ink)
            }
        }
        .padding(.vertical, 10).padding(.horizontal, 18)
        .daybookCard()
        .accessibilityElement(children: .combine)
        .onAppear {
            revealed = true
            AccessibilityNotification.Announcement("\(title). \(names)").post()
        }
    }
}
