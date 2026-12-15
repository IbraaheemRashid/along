import SwiftUI

/// Welcome hero: a phone showing Vault lots, then a dose linked to one vial.
struct SetupPhoneDemo: View {
    var reduceMotion: Bool
    /// 0 idle · 1 first vial · 2 second vial · 3 dose linked to lot A-4721
    @State private var beat = 0
    private let vials: [(name: String, lot: String, amount: String)] = [
        ("Tirzepatide", "A-4721", "10 mg"),
        ("Tirzepatide", "B-1180", "10 mg"),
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
        .accessibilityLabel("Along showing two Tirzepatide lots on the Vault shelf, then a dose linked to lot A-4721")
        .task {
            guard !reduceMotion else { beat = 3; return }
            while !Task.isCancelled {
                for next in 0...3 {
                    withAnimation(DaybookMotion.out(0.22)) { beat = next }
                    try? await Task.sleep(for: .seconds(next == 3 ? 2.0 : 0.85))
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
                    Text("Vault")
                        .font(.system(size: 24, weight: .bold))
                        .tracking(-0.4)
                        .foregroundStyle(Daybook.ink)
                    Spacer(minLength: 4)
                    Text("Example shelf")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Daybook.sage, in: Capsule())
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)

                Text("Search lot, source or note")
                    .font(.system(size: 11))
                    .foregroundStyle(Daybook.muted)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Daybook.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Daybook.edge, lineWidth: 0.7))
                    .padding(.horizontal, 14)
                    .padding(.top, 12)

                Text("SEALED")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(Daybook.muted)
                    .padding(.horizontal, 18)
                    .padding(.top, 16)

                VStack(spacing: 8) {
                    ForEach(Array(vials.enumerated()), id: \.offset) { index, vial in
                        vialRow(vial, visible: beat > index, linked: beat >= 3 && index == 0)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)

                if beat >= 3 {
                    linkedDose
                        .padding(.horizontal, 14)
                        .padding(.top, 12)
                        .transition(.opacity.combined(with: .offset(y: 8)))
                }

                Spacer(minLength: 0)
            }
            .background(Daybook.paper, in: RoundedRectangle(cornerRadius: 38, style: .continuous))
            .padding(8)
            Capsule().fill(Color(white: 0.09)).frame(width: 84, height: 24).padding(.top, 16)
        }
        .environment(\.colorScheme, .light)
    }

    private var linkedDose: some View {
        HStack(spacing: 10) {
            Image(systemName: "link")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Daybook.cobalt)
                .frame(width: 28, height: 28)
                .background(Daybook.sage, in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text("Today’s dose").font(.system(size: 12, weight: .semibold)).foregroundStyle(Daybook.ink)
                Text("Linked to lot A-4721").font(.system(size: 10)).foregroundStyle(Daybook.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 48)
        .background(Daybook.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Daybook.cobalt.opacity(0.28), lineWidth: 0.9))
    }

    private func vialRow(_ vial: (name: String, lot: String, amount: String), visible: Bool, linked: Bool) -> some View {
        HStack(spacing: 10) {
            PeptideBadge(
                name: vial.name,
                color: PeptideColor.default(for: Peptide.category(for: vial.name)),
                size: 32
            )
            VStack(alignment: .leading, spacing: 1) {
                Text(vial.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Daybook.ink)
                Text("Lot \(vial.lot) · \(vial.amount)")
                    .font(.system(size: 10))
                    .foregroundStyle(linked ? Daybook.cobalt : Daybook.muted)
            }
            Spacer(minLength: 0)
            Text(linked ? "Linked" : "Sealed")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(linked ? Daybook.cobalt : Daybook.muted)
        }
        .padding(.horizontal, 10)
        .frame(height: 54)
        .background(linked ? Daybook.sage : Daybook.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(linked ? Daybook.cobalt.opacity(0.28) : Daybook.edge, lineWidth: 0.8)
        )
        .opacity(visible ? 1 : 0)
        .offset(y: visible ? 0 : 8)
        .accessibilityHidden(!visible)
    }
}

/// A small entrance for the page that responds to a choice. Never holds up Continue.
struct DaybookReveal<Content: View>: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var shown = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 8)
            .animation(reduceMotion ? nil : DaybookMotion.out(0.24), value: shown)
            .onAppear { shown = true }
    }
}

struct SetupMomentView: View {
    let focus: SetupFocus
    let weight: Bool
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var stamped = false
    var body: some View {
        SetupScrollPage {
            SetupHeading(title: weight ? "The scale would’ve missed this." : "A moment worth remembering.")
            DaybookReveal {
                SetupCard {
                    AppSectionTitle(title: "Example entry")
                    Text(weight ? "Weight unchanged this week" : "A page from an ordinary week")
                        .font(.subheadline).foregroundStyle(Daybook.muted).padding(.top, 18)
                    Divider().padding(.vertical, 14)
                    Text(focus.example).font(.title3.weight(.semibold)).lineSpacing(3)
                        .foregroundStyle(Daybook.ink).fixedSize(horizontal: false, vertical: true)
                }
                .overlay(alignment: .topTrailing) {
                    DaybookArt(motif: .book, size: 88)
                        .rotationEffect(.degrees(stamped || reduceMotion ? 5 : -9))
                        .offset(y: -36)
                        .animation(reduceMotion ? nil : DaybookMotion.out(0.32), value: stamped)
                }
            }.padding(.top, 44)
            VStack(alignment: .leading, spacing: 10) {
                AppSectionTitle(title: "Your weekly question")
                Text(focus.question).font(.headline).foregroundStyle(Daybook.ink)
                Text("Add this to Progress to reflect on your week whenever you’re ready.")
                    .font(.subheadline).foregroundStyle(Daybook.muted)
            }.padding(.top, SetupSpacing.section)
        }
        .onAppear { stamped = true }
    }
}

/// A self-contained sample. Replaying the checkmarks never writes to the journal.
struct SetupWeekCard: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var revealed = 0
    @State private var replay = 0
    private let days = ["M", "T", "W", "T", "F", "S", "S"]
    private let sampleDays = [0, 1, 3, 4, 6]

    var body: some View {
        Button { replay += 1 } label: {
            SetupCard {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                layout {
                    Text("This week").font(.headline)
                    Text("Example").font(.caption2.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(Daybook.sage, in: Capsule())
                    if !typeSize.isAccessibilitySize { Spacer() }
                    Text("\(revealed) of \(sampleDays.count) logged")
                        .font(.footnote.weight(.medium)).foregroundStyle(SetupTheme.muted)
                        .contentTransition(.numericText())
                }
                HStack(spacing: 0) {
                    ForEach(days.indices, id: \.self) { index in
                        VStack(spacing: 10) {
                            Text(days[index]).font(.caption.weight(.medium)).foregroundStyle(SetupTheme.muted)
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            mark(index)
                        }.frame(maxWidth: .infinity)
                    }
                }.padding(.top, 18)
                Divider().padding(.vertical, 16)
                Label("Next · BPC-157, tomorrow at 8:00", systemImage: "bell").font(.subheadline)
            }.foregroundStyle(SetupTheme.ink)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier("setup.example.try")
        .accessibilityLabel("Example week. Five of five logged. Next example, BPC-157 tomorrow at eight.")
        .accessibilityHint("Replay the example")
        .sensoryFeedback(.selection, trigger: replay)
        .task(id: replay) {
            guard !reduceMotion else { revealed = sampleDays.count; return }
            revealed = 0
            for count in 1...sampleDays.count {
                do { try await Task.sleep(for: .seconds(count == 1 ? 0.45 : 0.25)) }
                catch { return }
                withAnimation(DaybookMotion.out(0.22)) { revealed = count }
            }
        }
    }

    private func mark(_ index: Int) -> some View {
        ZStack {
            if let order = sampleDays.firstIndex(of: index) {
                Circle().strokeBorder(SetupTheme.border, lineWidth: 1.5)
                if order < revealed {
                    Circle().fill(SetupTheme.ink)
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                        .foregroundStyle(SetupTheme.surface).transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            } else {
                Circle().fill(SetupTheme.border).frame(width: 6, height: 6)
            }
        }.frame(maxWidth: 32, maxHeight: 32).aspectRatio(1, contentMode: .fit)
    }
}

/// Keep the illustration, heading and detail card aligned across confirmation steps.
struct SetupSummaryPage<Rows: View>: View {
    let symbol: String
    let title: Text
    let subtitle: String
    let identifier: String
    var showsUsageChoice = false
    @ViewBuilder var rows: () -> Rows

    var body: some View {
        SetupScrollPage {
            VStack(spacing: SetupSpacing.section) {
                SetupRingArtwork(symbol: symbol)
                SetupHeading(title: title, subtitle: subtitle, centered: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(identifier)
                VStack(alignment: .leading, spacing: 14) { rows() }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SetupTheme.tile, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                if showsUsageChoice { UsageAnalyticsToggle() }
            }
        }
    }
}

struct SetupSummaryRow: View {
    let symbol: String
    let title: String
    let detail: String

    init(_ symbol: String, _ title: String, _ detail: String) {
        self.symbol = symbol
        self.title = title
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .top, spacing: SetupSpacing.row) {
            SetupIconTile(icon: .symbol(symbol), size: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.ink)
                Text(detail).font(.footnote).foregroundStyle(SetupTheme.muted)
            }.fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 56, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct SetupRingArtwork: View {
    let symbol: String
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var appeared = false

    var body: some View {
        let size: CGFloat = typeSize.isAccessibilitySize ? 116 : 184
        let pink = Color(red: 0.96, green: 0.84, blue: 0.88)
        let blue = Color(red: 0.84, green: 0.88, blue: 0.97)
        let lilac = Color(red: 0.93, green: 0.90, blue: 0.97)
        Circle()
            .fill(SetupTheme.surface)
            .overlay {
                Circle().strokeBorder(
                    AngularGradient(colors: [pink, blue, lilac, pink], center: .center),
                    lineWidth: size * 0.12
                )
                Image(systemName: symbol)
                    .font(.system(size: size * 0.30, weight: .thin))
                    .foregroundStyle(SetupTheme.ink)
                    .scaleEffect(reduceMotion || appeared ? 1 : 0.96)
                    .opacity(reduceMotion || appeared ? 1 : 0)
                    .animation(reduceMotion ? nil : DaybookMotion.out(0.32).delay(0.08), value: appeared)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
            .onAppear { appeared = true }
    }
}

struct FutureLetterEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var text: String
    @State var remind: Bool
    let save: (String, Bool) -> Bool
    @State private var confirmRemoval = false
    @State private var failed = false
    var allowRemoval = false
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func commit(_ value: String) {
        if save(value, !value.isEmpty && remind) { dismiss() } else { failed = true }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Dear future me,").font(.title2.bold())
                    TextField("What would you like to remember?", text: $text, axis: .vertical)
                        .lineLimit(4...10).font(.body).padding(16).daybookCard(radius: 18)
                        .accessibilityIdentifier("letter.editor")
                    Text("\(text.count) / 300").font(.caption.monospacedDigit()).foregroundStyle(Daybook.muted)
                    Toggle("Show a link on medals I earn", isOn: $remind)
                        .accessibilityIdentifier("letter.remind")
                    Text("Your letter stays out of shared reports and notifications. Full journal backups include it.")
                        .font(.footnote).foregroundStyle(Daybook.muted)
                    if allowRemoval {
                        Button("Delete letter", role: .destructive) { confirmRemoval = true }
                            .frame(minHeight: 44).accessibilityIdentifier("letter.delete")
                    }
                    if failed { Text("Couldn’t save the letter. Please try again.").foregroundStyle(.red) }
                }.padding(22).foregroundStyle(Daybook.ink)
            }
            .appBackground().navigationTitle("A letter to yourself").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commit(trimmed) }
                        .disabled(!JournalValidation.text(trimmed, limit: 300, required: true) || trimmed.utf8.count > 1200)
                        .accessibilityIdentifier("letter.save")
                }
            }
            .confirmationDialog("Delete this letter?", isPresented: $confirmRemoval, titleVisibility: .visible) {
                Button("Delete letter", role: .destructive) { commit("") }
            }
        }.alongSheet()
    }
}

struct FutureLetterButton: View {
    @Environment(JournalStore.self) private var store
    @State private var reading = false
    var body: some View {
        if let profile = store.journal.setupProfile, !profile.letter.isEmpty {
            Button { reading = true } label: {
                Label("Open my letter", systemImage: "envelope").font(.subheadline.bold())
                    .foregroundStyle(Daybook.cobalt).frame(minHeight: 44)
            }
            .accessibilityIdentifier("progress.letter")
            .sheet(isPresented: $reading) {
                FutureLetterEditor(text: profile.letter, remind: profile.remindAtMilestones, save: { text, remind in
                    store.updateJournal { journal in
                        journal.setupProfile?.setLetter(text)
                        journal.setupProfile?.remindAtMilestones = remind
                    }
                }, allowRemoval: true)
            }
        }
    }
}

struct SetupPlanView<Referral: View>: View {
    var draft: SetupDraft
    @Binding var includeReflection: Bool
    var editSchedule: () -> Void
    @ViewBuilder var referral: Referral
    private enum Preview { case today, progress, vault }
    @State private var preview: Preview
    @Environment(\.dynamicTypeSize) private var typeSize

    init(draft: SetupDraft, includeReflection: Binding<Bool>, editSchedule: @escaping () -> Void, @ViewBuilder referral: () -> Referral) {
        self.draft = draft
        self._includeReflection = includeReflection
        self.editSchedule = editSchedule
        self.referral = referral()
        let hasShelf = draft.setupVials.values.contains(where: \.hasLabel)
        _preview = State(initialValue: hasShelf ? .vault : .today)
    }

    var body: some View {
        SetupScrollPage {
            VStack(spacing: SetupSpacing.row) {
                DaybookReveal { DaybookArt(motif: .stamp, size: 72) }
                SetupHeading(title: "Your Daybook is ready", subtitle: goalSubtitle, centered: true)
            }

            if let question = draft.showsGoalCalendar ? draft.focus?.question : draft.weeklyQuestion {
                DaybookReveal {
                    VStack(alignment: .leading, spacing: 8) {
                        AppSectionTitle(title: "Your weekly question", trailing: draft.showsGoalCalendar ? nil : "In Progress")
                        Text(question).font(.headline).foregroundStyle(Daybook.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if draft.showsGoalCalendar {
                            Toggle("Add to Progress", isOn: $includeReflection)
                                .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                                .accessibilityIdentifier("setup.plan.reflection")
                        }
                    }.padding(16).daybookCard(fill: Daybook.sage, raised: false)
                }.padding(.top, 18)
            }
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

            if draft.firstPage != nil || !draft.letter.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    if draft.firstPage != nil { Label("First entry ready for Notes", systemImage: "book.closed") }
                    if !draft.letter.isEmpty { Label("Personal note ready in Progress", systemImage: "envelope") }
                }.font(.subheadline.weight(.medium)).foregroundStyle(Daybook.ink).padding(.top, 16)
            }
            if !draft.obstacles.isEmpty {
                SetupCard {
                    Text("What you wanted help with").font(.headline).foregroundStyle(SetupTheme.ink)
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
            AppSectionTitle(title: "Your shelf")
            if let name = draft.compounds.first {
                let vial = draft.setupVials[name]
                HStack(spacing: 12) {
                    PeptideBadge(name: name, color: .default(for: Peptide.category(for: name)))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(.headline)
                        if let amount = vial?.labelAmount, vial?.hasLabel == true {
                            let lot = vial?.lot.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                            Text(lot.isEmpty
                                 ? "\(amount.formatted(.number.precision(.fractionLength(0...2)))) \((vial?.labelUnit ?? .mg).title) label · sealed"
                                 : "Lot \(lot) · \(amount.formatted(.number.precision(.fractionLength(0...2)))) \((vial?.labelUnit ?? .mg).title)")
                                .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                        } else {
                            Text("Ready for your first vial").font(.footnote).foregroundStyle(Daybook.muted)
                        }
                    }
                }
            } else {
                Label("Your vials and BAC water", systemImage: "archivebox").font(.headline)
            }
            Text("Two vials with the same label stay distinct by lot. A linked dose only records which one you used.")
                .font(.footnote).foregroundStyle(Daybook.muted)
        }
        .foregroundStyle(Daybook.ink)
        .frame(maxWidth: .infinity, alignment: .leading).padding(18).daybookCard()
    }

    private var goalSubtitle: String {
        if let horizon = draft.horizon { return horizon.plan }
        if draft.setupVials.values.contains(where: \.hasLabel) {
            return "Schedule, notes and lot-aware Vault — ready when you open Along."
        }
        return draft.compounds.isEmpty ? "Your Daybook is ready for your first entry." : summary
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
        case .tracking: "A one-tap log with the time you recorded"
        case .response: "Check-ins for mood, energy and symptoms"
        case .progress: draft.tracksWeightGoal ? "Your weight trend alongside every dose" : "A full history you can look back on"
        }
    }
}
