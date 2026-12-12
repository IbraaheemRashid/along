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
                        .font(.system(size: 26, weight: .regular, design: .serif))
                        .tracking(-0.8)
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
    @State private var revealed = 0
    private let days = ["M", "T", "W", "T", "F", "S", "S"]

    var body: some View {
        SetupCard {
            HStack {
                Text(title).font(.headline).foregroundStyle(SetupTheme.ink)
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

    private struct SealMilestone: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let detail: String
    }

    private let seals: [SealMilestone] = [
        SealMilestone(id: "first-log", symbol: "checkmark.seal.fill", title: "First log", detail: "Record your opening entry"),
        SealMilestone(id: "first-week", symbol: "calendar.badge.checkmark", title: "First week on plan", detail: "Log steadily across your first 7 days"),
        SealMilestone(id: "sites-rotated", symbol: "mappin.and.ellipse", title: "4 pin sites rotated", detail: "Track across four injection spots"),
        SealMilestone(id: "four-weeks", symbol: "book.closed.fill", title: "4 weeks recorded", detail: "A full month in your Daybook"),
    ]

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

            protocolSummaryCard.padding(.top, 22)
            awardsPreviewCard.padding(.top, 14)

            if draft.hasScheduledPeptides {
                SetupWeekCard(pattern: weekPattern, animated: false, title: "Your week",
                              footnote: draft.reminderSummary, planned: true)
                    .padding(.top, 14)
            }

            if draft.tracksWeightGoal {
                SetupCard {
                    HStack {
                        Text("Weight goal").font(.headline).foregroundStyle(SetupTheme.ink)
                        Spacer()
                        Text(draft.targetDirection).font(.footnote.weight(.medium)).foregroundStyle(SetupTheme.muted)
                    }
                    SetupGoalLine(start: draft.formattedWeight(draft.weightKg), end: draft.formattedWeight(draft.targetKg), descending: draft.targetChange < 0)
                        .frame(height: 110).padding(.top, 14)
                }.padding(.top, 14)
            }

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

            Text("You can edit your schedule in Settings → View protocol.").font(.footnote).foregroundStyle(SetupTheme.muted)
                .frame(maxWidth: .infinity).padding(.top, 16)
        }
        .accessibilityIdentifier("setup.plan")
    }

    private var protocolSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your protocol")
                    .font(.headline)
                    .foregroundStyle(Daybook.ink)
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if draft.compounds.isEmpty {
                Text("Open Today and tap Add a peptide to enter your first one.")
                    .font(.subheadline)
                    .foregroundStyle(Daybook.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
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

                if draft.hasScheduledPeptides || !draft.lastInjections.isEmpty {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        let peptides = draft.initialPeptides(startKey: DayIdentity.key(for: context.date) ?? "")
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(peptides, id: \.name) { peptide in
                                let name = peptide.name
                                let schedule = draft.schedule(for: name)
                                let logs = draft.lastInjections[name].map { [$0.log(for: peptide)] } ?? []
                                if draft.lastInjections[name] != nil || schedule.kind != .unscheduled {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(name).font(.footnote.weight(.semibold)).foregroundStyle(Daybook.ink)
                                        if schedule.kind != .unscheduled {
                                            Text("\(schedule.summary) · \(schedule.timesSummary)")
                                                .font(.caption).foregroundStyle(Daybook.muted)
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
            }

            Divider().overlay(Daybook.edge)

            VStack(alignment: .leading, spacing: 10) {
                summaryRow(symbol: "calendar.badge.clock", label: "Schedule", value: cadenceSummary)
                summaryRow(symbol: "bell", label: "Reminders", value: draft.reminderSummary)
            }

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

    private var awardsPreviewCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Seals you’ll earn as you stay on plan")
                .font(.headline)
                .foregroundStyle(Daybook.ink)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(seals.enumerated()), id: \.element.id) { index, seal in
                    if index > 0 { Divider().overlay(Daybook.edge) }
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: seal.symbol)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Daybook.cobalt)
                            .frame(width: 38, height: 38)
                            .background(Daybook.sage, in: Circle())
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(seal.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Daybook.ink)
                            Text(seal.detail)
                                .font(.caption)
                                .foregroundStyle(Daybook.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            Text("Cumulative milestones that celebrate consistency — missed days never reset your progress.")
                .font(.caption)
                .foregroundStyle(Daybook.muted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Daybook.sage, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard()
        .accessibilityIdentifier("setup.plan.seals")
    }

    private func summaryRow(symbol: String, label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Daybook.cobalt)
                .frame(width: 28, height: 28)
                .background(Daybook.sage, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Daybook.muted)
                Text(value)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Daybook.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var goalSubtitle: String {
        if let goal = draft.primaryGoal {
            return "\(goal.ambition) starts with a calm, steady routine."
        }
        return "A calm, steady routine starts with your first entry."
    }

    private var cadenceSummary: String {
        if let frequency = draft.frequency {
            return frequency.title
        }
        return "Set your schedule anytime in View protocol"
    }

    private var weekPattern: [Bool] {
        let schedules = draft.compounds.map { draft.schedule(for: $0) }
        return [2, 3, 4, 5, 6, 7, 1].map { day in
            schedules.contains { $0.kind == .daily || $0.weekdays.contains(day) }
        }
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

struct SetupGoalLine: View {
    var start: String
    var end: String
    var descending: Bool
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var drawn = false
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height - 22
            let top: CGFloat = 12, bottom = h - 10
            let a = CGPoint(x: 8, y: descending ? top : bottom), b = CGPoint(x: w - 8, y: descending ? bottom : top)
            let path = Path { p in
                p.move(to: a)
                p.addCurve(to: b, control1: CGPoint(x: w * 0.45, y: a.y), control2: CGPoint(x: w * 0.55, y: b.y))
            }
            ZStack(alignment: .topLeading) {
                Path { p in p.move(to: CGPoint(x: 0, y: h)); p.addLine(to: CGPoint(x: w, y: h)) }.stroke(SetupTheme.border, lineWidth: 1)
                path.trim(from: 0, to: drawn ? 1 : 0).stroke(SetupTheme.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                Circle().strokeBorder(SetupTheme.ink, lineWidth: 2).background(Circle().fill(SetupTheme.surface)).frame(width: 12, height: 12).position(a)
                Circle().fill(SetupTheme.highlight).frame(width: 14, height: 14).position(b).opacity(drawn ? 1 : 0)
                Text(start).font(.caption.weight(.medium)).foregroundStyle(SetupTheme.muted).position(x: 40, y: h + 13)
                Text(end).font(.caption.weight(.semibold)).foregroundStyle(SetupTheme.ink).position(x: w - 40, y: h + 13)
            }
        }
        .accessibilityElement().accessibilityLabel("From \(start) to \(end)")
        .onAppear {
            if reduceMotion { drawn = true }
            else { withAnimation(DaybookMotion.out(0.6).delay(0.12)) { drawn = true } }
        }
    }
}
