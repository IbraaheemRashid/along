import SwiftUI

/// Welcome hero: a phone showing today's protocol, with doses being logged.
struct SetupPhoneDemo: View {
    var reduceMotion: Bool
    @State private var logged = 0
    private let doses: [(String, String)] = [
        ("BPC-157", "Morning schedule"),
        ("Tirzepatide", "Weekly schedule"),
        ("GHK-Cu", "Evening schedule"),
    ]
    private let design = CGSize(width: 270, height: 540)

    var body: some View {
        GeometryReader { proxy in
            let scale = min(1, proxy.size.height / design.height, proxy.size.width / design.width)
            phone
                .frame(width: design.width, height: design.height)
                .scaleEffect(scale)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement()
        .accessibilityLabel("Along showing an example protocol with today’s doses being logged")
        .task {
            guard !reduceMotion else { logged = 2; return }
            while !Task.isCancelled {
                for count in 0...doses.count {
                    withAnimation(DaybookMotion.out(0.28)) { logged = count }
                    try? await Task.sleep(for: .seconds(count == doses.count ? 2.4 : 1.3))
                }
            }
        }
    }

    private var phone: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 46, style: .continuous)
                .fill(Color(white: 0.09))
                .overlay(
                    RoundedRectangle(cornerRadius: 46, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("9:41").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Image(systemName: "battery.75").font(.system(size: 12))
                }
                .foregroundStyle(Daybook.ink)
                .padding(.horizontal, 22)
                .padding(.top, 16)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Today")
                        .font(.system(size: 24, weight: .bold))
                        .tracking(-0.4)
                        .foregroundStyle(Daybook.ink)
                    Spacer(minLength: 4)
                    Text("Example protocol")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Daybook.sage, in: Capsule())
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)

                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: 11))
                    .foregroundStyle(Daybook.muted)
                    .padding(.horizontal, 18)
                    .padding(.top, 2)

                ring.padding(.top, 14).frame(maxWidth: .infinity)
                VStack(spacing: 8) {
                    ForEach(Array(doses.enumerated()), id: \.offset) { index, dose in row(dose, done: index < logged) }
                }.padding(.horizontal, 14).padding(.top, 16)
                trend.padding(.horizontal, 14).padding(.top, 10)
                Spacer(minLength: 0)
            }
            .background(Daybook.paper, in: RoundedRectangle(cornerRadius: 38, style: .continuous))
            .padding(8)
            Capsule().fill(Color(white: 0.09)).frame(width: 84, height: 24).padding(.top, 16)
        }
        .environment(\.colorScheme, .light)
    }

    private var trend: some View {
        HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Weight").font(.system(size: 10, weight: .medium)).foregroundStyle(Daybook.muted)
                Text("84.2 kg").font(.system(size: 17, weight: .bold)).monospacedDigit().foregroundStyle(Daybook.ink)
                Text("From your weigh-ins").font(.system(size: 10, weight: .medium)).foregroundStyle(Daybook.muted)
            }
            Spacer(minLength: 0)
            Path { path in
                let points: [CGFloat] = [0.1, 0.18, 0.15, 0.32, 0.4, 0.38, 0.55, 0.62, 0.7, 0.86]
                for (index, value) in points.enumerated() {
                    let point = CGPoint(x: CGFloat(index) / CGFloat(points.count - 1) * 96, y: value * 40)
                    if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
            .stroke(Daybook.cobalt, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .frame(width: 96, height: 40)
        }
        .padding(12)
        .background(Daybook.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Daybook.edge, lineWidth: 0.7))
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Daybook.sage, lineWidth: 11)
            Circle().trim(from: 0, to: CGFloat(logged) / CGFloat(doses.count))
                .stroke(Daybook.cobalt, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(logged)/\(doses.count)")
                    .font(.system(size: 25, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Daybook.ink)
                    .contentTransition(.numericText())
                Text("doses").font(.system(size: 11)).foregroundStyle(Daybook.muted)
            }
        }.frame(width: 114, height: 114)
    }

    private func row(_ dose: (String, String), done: Bool) -> some View {
        HStack(spacing: 10) {
            PeptideBadge(
                name: dose.0,
                color: PeptideColor.default(for: Peptide.category(for: dose.0)),
                size: 32
            )
            VStack(alignment: .leading, spacing: 1) {
                Text(dose.0).font(.system(size: 13, weight: .semibold)).foregroundStyle(Daybook.ink)
                Text(dose.1).font(.system(size: 10)).foregroundStyle(Daybook.muted)
            }
            Spacer()
            ZStack {
                Circle().strokeBorder(done ? Daybook.cobalt : Daybook.edge, lineWidth: 1.4)
                if done {
                    Circle().fill(Daybook.cobalt)
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Daybook.onCobalt)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
            }.frame(width: 22, height: 22)
        }
        .padding(.horizontal, 10)
        .frame(height: 50)
        .background(done ? Daybook.sage : Daybook.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(done ? Daybook.cobalt.opacity(0.24) : Daybook.edge, lineWidth: 0.8)
        )
    }
}

/// Seven-day strip with doses checking off in sequence.
struct SetupWeekCard: View {
    var pattern: [Bool]
    var animated: Bool
    var title = "This week"
    var footnote: String? = "Next dose · Tomorrow, 8:00 AM"
    var planned = false
    /// Marks sample content so it never reads as a real record.
    var badge: String? = nil
    @State private var revealed = 0
    private let days = ["M", "T", "W", "T", "F", "S", "S"]

    var body: some View {
        SetupCard {
            HStack {
                Text(title).font(.headline).foregroundStyle(SetupTheme.ink)
                if let badge {
                    Text(badge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Daybook.sage, in: Capsule())
                }
                Spacer()
                let count = pattern.filter { $0 }.count
                Text(planned ? "\(count) dose \(count == 1 ? "day" : "days")" : "\(min(revealed, count)) of \(count) logged")
                    .font(.footnote.weight(.medium)).foregroundStyle(SetupTheme.muted).contentTransition(.numericText())
            }
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { index in
                    VStack(spacing: 10) {
                        Text(days[index]).font(.caption.weight(.medium)).foregroundStyle(SetupTheme.muted)
                        dot(index)
                    }.frame(maxWidth: .infinity)
                }
            }.padding(.top, 18)
            if let footnote {
                Divider().padding(.vertical, 16)
                Label(footnote, systemImage: "bell").font(.subheadline).foregroundStyle(SetupTheme.ink)
            }
        }
        .accessibilityElement(children: .combine)
        .task {
            let total = pattern.filter { $0 }.count
            guard animated else { revealed = total; return }
            revealed = 0
            try? await Task.sleep(for: .seconds(0.4))
            for count in 1...max(1, total) {
                try? await Task.sleep(for: .seconds(0.28))
                withAnimation(DaybookMotion.out(0.22)) { revealed = count }
            }
        }
    }

    @ViewBuilder private func dot(_ index: Int) -> some View {
        let order = pattern.prefix(index + 1).filter { $0 }.count
        let done = pattern[index] && order <= revealed
        ZStack {
            if pattern[index] {
                Circle().strokeBorder(done || planned ? SetupTheme.ink : SetupTheme.border, lineWidth: 1.5)
                if planned {
                    Image(systemName: "syringe.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(SetupTheme.ink)
                } else if done {
                    Circle().fill(SetupTheme.ink)
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(SetupTheme.inverseInk).transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
            } else {
                Circle().fill(SetupTheme.border).frame(width: 6, height: 6)
            }
        }.frame(width: 32, height: 32)
    }
}

/// KFF measured self-reported use and reasons for use, never treatment outcomes.
struct SetupGLPSurveyView: View {
    let survey: SetupDraft.GLPSurvey
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var appeared = false
    @ScaledMetric(relativeTo: .largeTitle) private var figureSize: CGFloat = 76

    private var weightGoal: Bool { survey == .weightGoal }
    private var statement: String {
        weightGoal
            ? "of U.S. adults who had used a GLP-1 said losing weight was one of their reasons."
            : "of U.S. adults said they were taking a GLP-1 medication at the time of the survey."
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 24)
                    Text(weightGoal ? "Why people take GLP-1s" : "GLP-1 use in the U.S.")
                        .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    dots.padding(.vertical, 28)
                    VStack(spacing: 8) {
                        Text("\(survey.percent)%")
                            .font(.system(size: min(figureSize, 108), weight: .bold))
                            .foregroundStyle(Daybook.cobalt)
                        Text(statement).font(.title3.weight(.medium))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("setup.survey.stat")
                    Link(destination: URL(string: "https://www.kff.org/public-opinion/kff-health-tracking-poll-prescription-drug-costs-views-on-trump-administration-actions-and-glp-1-use/")!) {
                        Label {
                            Text("KFF Health Tracking Poll · Nov 2025")
                        } icon: {
                            Image(systemName: "arrow.up.right.square")
                        }
                        .font(.footnote.weight(.medium))
                        .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("setup.survey.source")
                    Spacer(minLength: 26)
                    Text(weightGoal
                         ? "In Along, you can see your weight trend alongside your dose history and check-ins."
                         : "Keep your dose history and how you feel in one place, ready for your next appointment.")
                        .font(.body).foregroundStyle(SetupTheme.muted)
                        .padding(.bottom, 24)
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
                .foregroundStyle(SetupTheme.ink)
                .padding(.horizontal, 26)
                .frame(maxWidth: 500, minHeight: proxy.size.height)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var dots: some View {
        VStack(spacing: 6) {
            ForEach(0..<5, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(0..<20, id: \.self) { column in
                        let index = row * 20 + column
                        Circle()
                            .fill(index < survey.percent && (reduceMotion || appeared) ? Daybook.cobalt : Daybook.muted.opacity(0.2))
                            .aspectRatio(1, contentMode: .fit)
                            .animation(reduceMotion ? nil : DaybookMotion.out(0.2).delay(Double(index) * 0.005), value: appeared)
                    }
                }
            }
        }
        .frame(maxWidth: 314)
        .accessibilityHidden(true)
        .onAppear { appeared = true }
    }
}

struct SetupRingArtwork: View {
    var symbol: String
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var appeared = false
    var body: some View {
        ZStack {
            Circle().stroke(AngularGradient(colors: [Color(red: 0.96, green: 0.84, blue: 0.88), Color(red: 0.84, green: 0.88, blue: 0.97), Color(red: 0.93, green: 0.90, blue: 0.97), Color(red: 0.96, green: 0.84, blue: 0.88)], center: .center), lineWidth: 26)
            Circle().fill(SetupTheme.surface).padding(13)
            Image(systemName: symbol).font(.system(size: 64, weight: .thin)).foregroundStyle(SetupTheme.ink)
                .scaleEffect(reduceMotion || appeared ? 1 : 0.96).opacity(appeared ? 1 : 0)
        }
        .frame(width: 190, height: 190)
        .accessibilityHidden(true)
        .onAppear {
            if reduceMotion { appeared = true }
            else { withAnimation(DaybookMotion.out(0.32).delay(0.08)) { appeared = true } }
        }
    }
}

/// The payoff: the person's own answers arranged as a celebratory Daybook protocol.
struct SetupPlanView<Referral: View>: View {
    var draft: SetupDraft
    var editSchedule: () -> Void
    @ViewBuilder var referral: Referral
    private enum Preview { case today, progress, vault }
    @State private var preview = Preview.today
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SetupScrollPage {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Daybook.cobalt)
                    .frame(width: 52, height: 52)
                    .background(Daybook.sage, in: Circle())
                    .overlay(Circle().strokeBorder(Daybook.edge, lineWidth: 0.7))
                    .accessibilityHidden(true)
                Text("Your Daybook protocol is ready")
                    .setupTitleFont()
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Daybook.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(goalSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(Daybook.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 12) {
                AppSectionTitle(title: "Preview your Daybook")
                AppSegmentedPicker(options: [(Preview.today, "Today", "setup.preview.today"),
                                             (.progress, "Progress", "setup.preview.progress"),
                                             (.vault, "Vault", "setup.preview.vault")],
                                   selection: $preview)
                switch preview {
                case .today: protocolSummaryCard
                case .progress: progressPreview
                case .vault: vaultPreview
                }
            }
            .padding(.top, 18)

            if !draft.obstacles.isEmpty {
                SetupCard {
                    Text("Built around what gets in your way").font(.headline).foregroundStyle(SetupTheme.ink)
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(SetupObstacle.allCases.filter(draft.obstacles.contains)) { obstacle in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Daybook.cobalt)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(answer(for: obstacle)).font(.subheadline.weight(.medium)).foregroundStyle(SetupTheme.ink)
                                    Text(obstacle.title).font(.caption).foregroundStyle(SetupTheme.muted)
                                }
                            }
                        }
                    }.padding(.top, 12)
                }.padding(.top, 14)
            }

            referral

            if draft.asksForSchedule {
                Text("You can edit your schedule in the Protocol tab.").font(.footnote).foregroundStyle(SetupTheme.muted)
                    .frame(maxWidth: .infinity).padding(.top, 16)
            }
        }
        .accessibilityIdentifier("setup.plan")
    }

    private var protocolSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if draft.hasScheduledPeptides {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let week = draft.previewWeek(starting: DayIdentity.key(for: context.date) ?? "")
                    let count = week.filter(\.scheduled).count
                    AppSectionTitle(title: "Next 7 days", trailing: "\(count) scheduled \(count == 1 ? "day" : "days")")
                    HStack(spacing: 0) {
                        ForEach(week, id: \.key) { day in
                            let label = DayIdentity.formatted(key: day.key, rawDate: context.date, style: .dateTime.weekday(.wide).month().day())
                            VStack(spacing: 6) {
                                Text(DayIdentity.formatted(key: day.key, rawDate: context.date, style: .dateTime.weekday(.narrow)))
                                    .font(.caption.weight(.semibold)).foregroundStyle(Daybook.muted)
                                Text(String(Int(day.key.suffix(2)) ?? 0))
                                    .font(.footnote.bold()).monospacedDigit()
                                    .frame(width: 32, height: 32)
                                    .foregroundStyle(day.scheduled ? Daybook.onCobalt : Daybook.ink)
                                    .background(day.scheduled ? Daybook.cobalt : Daybook.paper, in: Circle())
                            }
                            .frame(maxWidth: .infinity)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(label), \(day.scheduled ? "scheduled" : "nothing scheduled")")
                        }
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
            } else if !draft.compounds.isEmpty {
                Text(summary).font(.subheadline.weight(.medium)).foregroundStyle(Daybook.ink)
            }

            if draft.compounds.isEmpty {
                Text("Add your first peptide in the Protocol tab.")
                    .font(.subheadline)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                // Named once: chips when there's no detail to list, rows when there is.
                if !draft.hasScheduledPeptides && draft.lastInjections.isEmpty {
                    SetupFlowLayout(spacing: 8) {
                      ForEach(draft.compounds, id: \.self) { name in
                          HStack(spacing: 7) {
                              PeptideDot(color: PeptideColor.default(for: Peptide.category(for: name)), size: 9)
                              Text(name)
                                  .font(.subheadline.weight(.medium))
                                  .foregroundStyle(Daybook.ink)
                          }
                          .padding(.horizontal, 12)
                          .padding(.vertical, 7)
                          .background(Daybook.paper, in: Capsule())
                          .overlay(Capsule().strokeBorder(Daybook.edge, lineWidth: 0.7))
                      }
                    }
                } else {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        let peptides = draft.initialPeptides(startKey: DayIdentity.key(for: context.date) ?? "")
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(peptides, id: \.name) { peptide in
                                let name = peptide.name
                                let schedule = draft.schedule(for: name)
                                let logs = draft.lastInjections[name].map { [$0.log(for: peptide)] } ?? []
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(name).font(.footnote.weight(.semibold)).foregroundStyle(Daybook.ink)
                                    if schedule.kind != .unscheduled {
                                        Text("\(schedule.summary) · \(schedule.timesSummary)")
                                            .font(.caption).foregroundStyle(Daybook.muted)
                                    } else {
                                        Text("No schedule yet").font(.caption).foregroundStyle(Daybook.muted)
                                    }
                                    if let last = draft.lastInjections[name] {
                                        Text("Last logged: \(DayIdentity.formatted(key: last.dayKey, rawDate: last.takenAt)) · \(last.takenAt.formatted(date: .omitted, time: .shortened))")
                                            .font(.caption).foregroundStyle(Daybook.muted)
                                            .accessibilityIdentifier("setup.last-logged.\(name)")
                                    }
                                    if schedule.kind != .unscheduled,
                                       let next = ProtocolSchedule.nextDose(after: context.date, peptides: [peptide], logs: logs) {
                                        Text("Next scheduled: \(next.at.formatted(.dateTime.weekday().month().day().hour().minute()))")
                                            .font(.caption.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                                            .accessibilityIdentifier("setup.next.\(name)")
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(Daybook.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                    }
                }
            }

            Label(draft.reminderSummary, systemImage: draft.remindersRequested == true ? "bell" : "bell.slash")
                .font(.footnote.weight(.medium)).foregroundStyle(Daybook.muted)

            if !draft.compounds.isEmpty && draft.asksForSchedule {
                Button("Edit schedule", action: editSchedule)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Daybook.cobalt)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("setup.edit-schedule")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard()
    }

    private var progressPreview: some View {
        VStack(alignment: .leading, spacing: 14) {
            if draft.hasChosenTarget && draft.steps.contains(.target) {
                AppSectionTitle(title: "Your weight goal")
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                layout {
                    weight(label: "Starting weight", kg: draft.weightKg)
                    if !typeSize.isAccessibilitySize { Spacer() }
                    weight(label: "Your goal", kg: draft.targetKg)
                }
                if abs(draft.targetChange) >= 0.5 {
                    Label("Your first milestone is a quarter of the way to your goal.", systemImage: "medal")
                        .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.cobalt)
                }
            } else {
                AppSectionTitle(title: draft.primaryGoal?.title ?? "Your history")
                if !draft.lastInjections.isEmpty {
                    ForEach(draft.compounds.filter { draft.lastInjections[$0] != nil }, id: \.self) { name in
                        if let entry = draft.lastInjections[name] {
                            Label("\(name) · \(DayIdentity.formatted(key: entry.dayKey, rawDate: entry.takenAt))", systemImage: "calendar")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                }
                Label("Your journal milestones count across breaks.", systemImage: "medal")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.cobalt)
            }
            Text("Review your mood, energy and symptoms alongside your recorded doses.")
                .font(.footnote).foregroundStyle(Daybook.muted)
        }
        .foregroundStyle(Daybook.ink)
        .frame(maxWidth: .infinity, alignment: .leading).padding(18).daybookCard()
    }

    private func weight(label: String, kg: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(Daybook.muted)
            Text(draft.formattedWeight(kg)).font(.title3.bold()).monospacedDigit()
        }
    }

    private var vaultPreview: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "Manual inventory")
            if let name = draft.compounds.first {
                HStack(spacing: 12) {
                    PeptideBadge(name: name, color: .default(for: Peptide.category(for: name)))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(.headline)
                        Text("Ready for your first vial").font(.footnote).foregroundStyle(Daybook.muted)
                    }
                }
            } else {
                Label("Your vials and BAC water", systemImage: "archivebox").font(.headline)
            }
            Text("Save lot numbers, locations and discard dates. Logging a dose leaves your stock unchanged.")
                .font(.footnote).foregroundStyle(Daybook.muted)
        }
        .foregroundStyle(Daybook.ink)
        .frame(maxWidth: .infinity, alignment: .leading).padding(18).daybookCard()
    }

    private var goalSubtitle: String {
        if let goal = draft.primaryGoal {
            return "\(goal.ambition) starts with a calm, steady routine."
        }
        return "A calm, steady routine starts with your first entry."
    }

    private var summary: String {
        guard !draft.compounds.isEmpty else { return "You can add a peptide when you’re ready." }
        let names = draft.compounds.prefix(3).joined(separator: " + ")
        let peptides = draft.compounds.count > 3 ? "\(names) + \(draft.compounds.count - 3) more" : names
        guard draft.hasScheduledPeptides, let frequency = draft.frequency else { return "\(peptides) · No schedule yet" }
        return "\(peptides) · \(frequency.title)"
    }

    private func answer(for obstacle: SetupObstacle) -> String {
        switch obstacle {
        case .forgetting: draft.remindersRequested == true ? draft.reminderSummary : "Reminders, whenever you turn them on"
        case .schedules: "Each peptide on its own schedule"
        case .tracking: "A one-tap log: peptide, amount and time"
        case .response: "A quick note with any dose"
        case .progress: draft.tracksWeightGoal ? "Your weight trend alongside every dose" : "A full history you can look back on"
        }
    }
}
