import SwiftUI

extension SetupDraft {
    /// The plan in a few words, for the card on the plan page and the paywall.
    func planLines(today: String) -> [(symbol: String, text: String)] {
        var lines: [(symbol: String, text: String)] = []
        let schedules = Set(compounds.map { schedule(for: $0) }.filter { $0.kind != .unscheduled }.map { "\($0.summary) · \($0.timesSummary)" })
        if compounds.isEmpty {
            lines.append(("plus", "Add one whenever you’re ready"))
        } else if let only = schedules.first, schedules.count == 1 {
            lines.append(("calendar", only))
        } else {
            lines.append(("calendar", schedules.isEmpty ? "Schedule to be set" : "Each on its own schedule"))
        }
        if remindersRequested == true { lines.append(("bell.fill", "Reminders on")) }
        if showsGoalCalendar { lines.append(("flag.fill", "Goal \(weightUnit.display(targetKg).formatted(.number.precision(.fractionLength(0...1)))) \(weightUnit.rawValue)")) }
        let labelled = setupVials.values.filter(\.hasLabel).count
        if labelled > 0 { lines.append(("cross.vial.fill", labelled == 1 ? "1 vial on the shelf" : "\(labelled) vials on the shelf")) }
        return Array(lines.prefix(3))
    }
}

/// What the answers turned into, before an account or a price is mentioned.
struct SetupPlanView<Extras: View>: View {
    var draft: SetupDraft
    @Binding var includeReflection: Bool
    var editSchedule: () -> Void
    @ViewBuilder var extras: Extras
    private enum Preview { case today, progress, vault }
    @State private var preview = Preview.today

    var body: some View {
        // The minute tick keeps "next" honest when the page stays open past a dose or midnight.
        TimelineView(.everyMinute) { context in
            let today = DayIdentity.key(for: context.date) ?? ""
            let peptides = draft.initialPeptides(startKey: today)
            SetupScrollPage {
                SetupHeading(title: "Your plan is ready", subtitle: draft.horizon?.plan ?? "Here’s what you’ll open Along to.")
                DaybookReveal {
                    PlanHero(peptides: peptides, lines: draft.planLines(today: today),
                             week: draft.hasScheduledPeptides ? draft.previewWeek(starting: today) : [])
                }
                .padding(.top, SetupSpacing.section)

                VStack(alignment: .leading, spacing: 12) {
                    AppSegmentedPicker(options: [(Preview.today, "Today", "setup.preview.today"),
                                                 (.progress, "Progress", "setup.preview.progress"),
                                                 (.vault, "Vault", "setup.preview.vault")], selection: $preview)
                    switch preview {
                    case .today: todayPreview(peptides, now: context.date)
                    case .progress: progressPreview
                    case .vault: vaultPreview(peptides)
                    }
                }
                .padding(.top, SetupSpacing.section)

                if let question = draft.weeklyQuestion { weekly(question).padding(.top, SetupSpacing.section) }
                if !draft.obstacles.isEmpty { help.padding(.top, SetupSpacing.section) }
                extras
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setup.plan")
    }

    // MARK: Previews

    @ViewBuilder private func todayPreview(_ peptides: [TrackedPeptide], now: Date) -> some View {
        if peptides.isEmpty {
            note("list.clipboard.fill", "Add your first peptide in Protocol", "It appears on Today with a button to log each dose.")
        } else {
            FormCard {
                ForEach(Array(peptides.enumerated()), id: \.offset) { index, peptide in
                    PeptideScheduleRow(peptide: peptide, first: index == 0) {
                        let last = draft.lastInjections[peptide.name]
                        if let last {
                            Text("Last logged \(DayIdentity.formatted(key: last.dayKey, rawDate: last.takenAt)) at \(last.takenAt.formatted(date: .omitted, time: .shortened))")
                                .font(.footnote).foregroundStyle(Daybook.muted)
                                .accessibilityIdentifier("setup.last-logged.\(peptide.name)")
                        }
                        if peptide.schedule.kind != .unscheduled,
                           let next = ProtocolSchedule.nextDose(after: now, peptides: [peptide], logs: last.map { [$0.log(for: peptide)] } ?? []) {
                            Text("Next: \(ProtocolSchedule.phrase(next, today: DayIdentity.key(for: now) ?? ""))")
                                .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                                .accessibilityIdentifier("setup.next.\(peptide.name)")
                        }
                    }
                }
                Divider().overlay(Daybook.edge)
                Button(action: editSchedule) {
                    Label(draft.asksForSchedule ? "Edit schedule" : "Set a schedule", systemImage: "calendar")
                        .labelStyle(TightLabelStyle()).font(.body.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                        .frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityIdentifier("setup.edit-schedule")
            }
        }
    }

    @ViewBuilder private var progressPreview: some View {
        if draft.showsGoalCalendar {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    weight("Starting at", draft.weightKg, alignment: .leading)
                    Spacer(minLength: 12)
                    weight("Your goal", draft.targetKg, alignment: .trailing)
                }
                HStack(spacing: 0) {
                    Circle().fill(Daybook.action).frame(width: 16, height: 16).overlay { Circle().strokeBorder(Daybook.surface, lineWidth: 3) }
                        .background { Circle().fill(Daybook.action).padding(-2) }
                    Capsule().fill(Daybook.well).frame(height: 6)
                    Image(systemName: "flag.fill").font(.footnote.weight(.bold)).foregroundStyle(Daybook.cobalt).padding(.leading, 6)
                }
                .accessibilityHidden(true)
                Text("Add a weigh-in whenever you like. Your trend sits beside your doses.").font(.footnote).foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18).daybookCard()
        } else {
            FormCard {
                fact("calendar", "Every dose on a calendar", "Tap a day to see what you logged", first: true)
                fact("figure.stand", "Each site on a 3D body", "See which spots you’ve used lately")
                fact("face.smiling.inverse", "How you felt", "Optional check-ins, week by week")
            }
        }
    }

    @ViewBuilder private func vaultPreview(_ peptides: [TrackedPeptide]) -> some View {
        let labelled = peptides.filter { draft.setupVials[$0.name]?.hasLabel == true }
        if labelled.isEmpty {
            note("cross.vial.fill", "Your vials and BAC water live here", "Add them from the label whenever you like.")
        } else {
            FormCard {
                ForEach(Array(labelled.enumerated()), id: \.offset) { index, peptide in
                    let vial = draft.setupVials[peptide.name] ?? SetupVial()
                    let lot = vial.lot.trimmingCharacters(in: .whitespacesAndNewlines)
                    if index > 0 { Divider().overlay(Daybook.edge).padding(.leading, 52) }
                    HStack(spacing: 14) {
                        VialDrawing(fraction: nil, tint: peptide.displayColor.cap, monogram: PeptideBadge.monogram(for: peptide.name)).frame(width: 38, height: 38 / VialDrawing.ratio)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(peptide.name).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                            Text([vial.amountText, lot.isEmpty ? nil : "Lot \(lot)", "Unmixed"].compactMap { $0 }.joined(separator: " · "))
                                .font(.subheadline).monospacedDigit().foregroundStyle(Daybook.muted)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: Answers

    private func weekly(_ question: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "Your weekly question")
            VStack(alignment: .leading, spacing: 0) {
                Text(question).font(.title3.weight(.semibold)).foregroundStyle(Daybook.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 16)
                if draft.showsGoalCalendar {
                    Divider().overlay(Daybook.edge)
                    Toggle("Ask me in Progress", isOn: $includeReflection)
                        .font(.body.weight(.medium)).tint(Daybook.action).frame(minHeight: 54)
                        .accessibilityIdentifier("setup.plan.reflection")
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .daybookCard()
        }
    }

    private var help: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionTitle(title: "What you wanted help with")
            FormCard {
                ForEach(Array(SetupObstacle.allCases.filter(draft.obstacles.contains).enumerated()), id: \.offset) { index, obstacle in
                    fact(obstacle.symbol, obstacle.title, answer(for: obstacle), first: index == 0)
                }
            }
        }
    }

    private func answer(for obstacle: SetupObstacle) -> String {
        switch obstacle {
        case .forgetting: draft.remindersRequested == true ? "Reminders are on for your schedule" : "Turn on reminders whenever you like"
        case .schedules: "Each peptide keeps its own days and times"
        case .tracking: "One tap saves the dose and the time"
        case .response: "Check-ins for mood, energy and symptoms"
        case .progress: draft.tracksWeightGoal ? "Your weight trend beside every dose" : "A full history to look back on"
        }
    }

    // MARK: Pieces

    private func weight(_ label: String, _ kilograms: Double, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label).font(.footnote).foregroundStyle(Daybook.muted)
            Text(draft.formattedWeight(kilograms)).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(Daybook.ink)
        }
    }

    private func fact(_ symbol: String, _ title: String, _ detail: String, first: Bool = false) -> some View {
        VStack(spacing: 0) {
            if !first { Divider().overlay(Daybook.edge).padding(.leading, 50) }
            HStack(spacing: 14) {
                SetupIconTile(symbol: symbol, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                    Text(detail).font(.subheadline).foregroundStyle(Daybook.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
        }
        .accessibilityElement(children: .combine)
    }

    private func note(_ symbol: String, _ title: String, _ detail: String) -> some View {
        FormCard { fact(symbol, title, detail, first: true) }
    }
}
