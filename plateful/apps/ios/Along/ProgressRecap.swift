import SwiftUI

/// Only actual saved records count here. No goal extrapolation or imputation
/// of days without an entry.
struct ProgressRecap: View {
    @Environment(JournalStore.self) private var store
    let open: (ProgressScreen.Segment) -> Void
    let logWeight: () -> Void
    @State private var showPlan = false
    @State private var reflection = false
    private var journal: Journal { store.journal }
    private var days: [String] { (-6...0).compactMap { ProtocolSchedule.key(store.todayKey, adding: $0) } }
    private func weeklyTrend(_ entries: [FeelingEntry]) -> String? {
        let preferred = FeelingEntry.Measure(rawValue: journal.setupProfile?.preferredFeelingMeasure ?? "") ?? .energy
        for measure in [preferred] + FeelingEntry.Measure.allCases.filter({ $0 != preferred }) {
            let ratings = entries.compactMap { $0.ratings[measure.rawValue] }
            if ratings.count >= 2, let earliest = ratings.last, let latest = ratings.first {
                return "\(measure.rawValue) · \(earliest)/5 to \(latest)/5 over \(ratings.count) check-ins this week"
            }
        }
        return nil
    }

    private var wantsFeelingHelp: Bool {
        journal.setupProfile?.obstacles.contains(.response) == true
    }

    private var wantsProgressHelp: Bool {
        journal.setupProfile?.obstacles.contains(.progress) == true
    }

    var body: some View {
        let week = days
        let logs = journal.protocolLogs.filter { week.contains($0.dayKey) }
        let feelings = journal.orderedFeelings.filter { week.contains($0.dayKey) }
        let notes = journal.journalNotes.filter { week.contains($0.dateKey) }
        let active = Set(logs.map(\.dayKey) + feelings.map(\.dayKey) + notes.map(\.dateKey))
        VStack(alignment: .leading, spacing: 16) {
            if journal.offersStartingWeight {
                HStack(spacing: 4) {
                    Button(action: logWeight) {
                        HStack(spacing: 12) {
                            Image(systemName: "scalemass").font(.title3)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Add starting weight").font(.headline)
                                Text("See your trend as you log weigh-ins.").font(.footnote).foregroundStyle(Daybook.muted)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .multilineTextAlignment(.leading).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("recap.weight.add")
                    Button("Dismiss weight prompt", systemImage: "xmark") {
                        store.updateJournal { $0.weightPromptDismissed = true }
                    }
                    .labelStyle(.iconOnly).font(.subheadline.bold()).foregroundStyle(Daybook.muted)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
                    .accessibilityIdentifier("recap.weight.dismiss")
                }
                .buttonStyle(SetupPressStyle())
                .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 12)
                .daybookCard()
            } else if journal.showWeight, let latest = journal.weights.max(by: { $0.displayDate < $1.displayDate }) {
                AppCard(padding: 16) {
                    Button { open(.weight) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(journal.activePlan?.kind == .range ? "Maintenance" : store.medals.weightGoal == nil ? "Weight" : "Your weight goal").font(.headline)
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.bold())
                            }
                            Text(journal.weightUnit.weightLabel(latest.kilograms))
                                .font(.largeTitle.bold()).monospacedDigit()
                            Text("Latest · \(latest.dateText())").font(.footnote).foregroundStyle(Daybook.muted)
                            if let first = journal.weights.min(by: { $0.displayDate < $1.displayDate }), first.id != latest.id {
                                let delta = journal.weightUnit.display(latest.kilograms - first.kilograms)
                                let change = delta.formatted(.number.sign(strategy: .always(includingZero: false)).precision(.fractionLength(1)))
                                Text("\(change) \(journal.weightUnit.rawValue) since \(first.dateText())")
                                    .font(.subheadline.weight(.medium)).monospacedDigit()
                            }
                            if let goal = store.medals.weightGoal {
                                if !goal.maintaining {
                                    ProgressView(value: goal.current).tint(Daybook.cobalt)
                                        .accessibilityLabel("Weight goal progress")
                                }
                                Text("Start \(journal.weightUnit.weightLabel(goal.start)) · Goal \(journal.weightUnit.weightLabel(goal.target))")
                                    .font(.subheadline.weight(.medium))
                            } else if let plan = journal.activePlan, plan.kind == .range {
                                MaintenanceSummary(plan: plan)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        .foregroundStyle(Daybook.ink).multilineTextAlignment(.leading)
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityIdentifier("recap.weight")
                    if store.medals.weightGoal?.firstKey(at: 100) != nil {
                        Button { showPlan = true } label: {
                            Label("Goal reached · Review your plan", systemImage: "trophy.fill")
                                .font(.subheadline.bold()).frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("recap.review")
                    }
                }
            }
            Button { open(.history) } label: {
                VStack(alignment: .leading, spacing: 12) {
                    AppSectionTitle(title: "Your week", trailing: "Last 7 days")
                    HStack(spacing: 0) {
                        ForEach(week, id: \.self) { day in
                            VStack(spacing: 6) {
                                Text(DayIdentity.formatted(key: day, rawDate: .now, style: .dateTime.weekday(.narrow)))
                                    .font(.caption.bold())
                                Circle().fill(active.contains(day) ? Daybook.cobalt : Daybook.edge)
                                    .frame(width: 12, height: 12)
                            }.frame(maxWidth: .infinity)
                        }
                    }
                    .accessibilityHidden(true)
                    Text("\(active.count) journal \(active.count == 1 ? "day" : "days") · \(feelings.count) \(feelings.count == 1 ? "check-in" : "check-ins")")
                        .font(.subheadline.bold())
                    Text("\(logs.filter { $0.status == .taken }.count) taken · \(logs.filter { $0.status == .skipped }.count) marked skipped")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                }
                .foregroundStyle(Daybook.ink).frame(maxWidth: .infinity, alignment: .leading)
                .padding(16).daybookCard()
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("recap.week")

            if let profile = journal.setupProfile, profile.weeklyQuestion != nil || !profile.letter.isEmpty {
                AppCard(padding: 16) {
                    if let question = profile.weeklyQuestion {
                        AppSectionTitle(title: "This week")
                        Text(question).font(.headline).foregroundStyle(Daybook.ink).padding(.top, 6)
                        Button { reflection = true } label: {
                            Label("Write a note", systemImage: "square.and.pencil")
                                .font(.subheadline.bold()).frame(minHeight: 44)
                        }.accessibilityIdentifier("recap.reflect")
                    }
                    FutureLetterButton()
                }
                .sheet(isPresented: $reflection) {
                    NoteEditorSheet(mode: .new(peptideID: nil), prompt: profile.weeklyQuestion)
                }
            }

            NavigationLink {
                FeelingHistory()
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("How you felt", systemImage: "heart.text.square").font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }
                    if let last = feelings.first {
                        if let trend = weeklyTrend(feelings) {
                            Text(trend).font(.subheadline.bold()).foregroundStyle(Daybook.cobalt)
                        }
                        Text(last.summary).font(.subheadline).lineLimit(3)
                        Text("Latest · \(DayIdentity.formatted(key: last.dayKey, rawDate: .now))").font(.caption)
                    } else {
                        Text(wantsFeelingHelp
                             ? "You said remembering how you felt was hard. Start with a short check-in."
                             : "Review mood, sleep, symptoms and more.")
                            .font(.subheadline)
                    }
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading).foregroundStyle(Daybook.ink).daybookCard(fill: Daybook.sage)
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityIdentifier("recap.feelings")
            FeelingShortcut()
            if wantsProgressHelp, feelings.isEmpty, logs.isEmpty, notes.isEmpty {
                Text("Your Progress fills in from doses, check-ins and notes — nothing is guessed.")
                    .font(.footnote).foregroundStyle(Daybook.muted)
                    .accessibilityIdentifier("recap.progress-hint")
            }
        }
        .tint(Daybook.cobalt)
        .sheet(isPresented: $showPlan) { WeightPlanView() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.recap")
    }
}
