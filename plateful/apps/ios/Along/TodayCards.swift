import SwiftUI

/// The cobalt surface behind Today's one focal card.
struct HeroSurface: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: DaybookChrome.hero, style: .continuous)
        content
            .background {
                shape.fill(Daybook.hero(scheme))
                    .overlay { PostmarkWaves().stroke(.white.opacity(0.10), lineWidth: 2).clipShape(shape) }
                    .shadow(color: Color(red: 0.09, green: 0.21, blue: 0.67).opacity(scheme == .dark ? 0 : 0.28), radius: 18, y: 10)
            }
            .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 1).allowsHitTesting(false) }
    }
}

extension View {
    func heroSurface() -> some View { modifier(HeroSurface()) }
}

/// White capsule action for cobalt surfaces.
struct HeroButton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var symbol: String?
    var identifier: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol).font(.body.weight(.bold)) }
                Text(title).font(.body.weight(.bold)).multilineTextAlignment(.center)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color(red: 0.10, green: 0.23, blue: 0.70))
            .padding(.horizontal, 20).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 52)
            // A capsule on one line, a rounded card once large text needs several.
            .background(.white, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// The next unanswered dose, large enough to act on without reading the page.
struct NextDoseHero: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth: CGFloat = 16
    let slot: DoseSlot
    /// The one vial a single tap will link. Nil when there is none, or a choice to make.
    let vial: VaultVial?
    /// How full to draw the vial. Nil draws it sealed and unmixed.
    let fraction: Double?
    let lastSite: String?
    let open: () -> Void
    let log: () -> Void
    let skip: () -> Void

    private var rowID: String { "today.dose.\(slot.peptide.name)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Button(action: open) {
                HStack(alignment: .top, spacing: 8) {
                    details
                    Spacer(minLength: 0)
                    if !typeSize.isAccessibilitySize {
                        VialDrawing(fraction: fraction, tint: slot.peptide.displayColor.cap, monogram: PeptideBadge.monogram(for: slot.peptide.name))
                            .frame(height: 142)
                            .rotationEffect(.degrees(7))
                            .shadow(color: .black.opacity(0.25), radius: 12, x: -4, y: 10)
                            .padding(.trailing, 6)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([slot.peptide.name, slot.time?.text, slot.peptide.amountText, vial.map { "From \($0.chipTitle)" }, lastSite].compactMap { $0 }.joined(separator: ", "))
            .accessibilityValue("Not logged")
            .accessibilityHint("Opens dose details and skip options")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(rowID)

            let actions = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            actions {
                HeroButton(title: "Log dose", symbol: "checkmark", identifier: "\(rowID).toggle", action: log)
                    .accessibilityLabel("Log as taken, \(slot.peptide.name), \(slot.time?.text ?? "")")
                Menu {
                    Button("Add details", systemImage: "slider.horizontal.3", action: open)
                    Button("Skip this dose", systemImage: "forward", action: skip)
                } label: {
                    Group {
                        if typeSize.isAccessibilitySize {
                            Text("More").font(.body.weight(.bold)).frame(maxWidth: .infinity, minHeight: 52)
                        } else {
                            Image(systemName: "ellipsis").font(.body.weight(.bold)).frame(width: 52, height: 52)
                        }
                    }
                    .foregroundStyle(.white)
                    .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
                .accessibilityLabel("More for \(slot.peptide.name)")
                .accessibilityIdentifier("today.dose.more")
            }
        }
        .padding(20)
        .heroSurface()
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text.caps("Next dose").font(.caption.weight(.bold)).tracking(1).foregroundStyle(.white.opacity(0.78))
            Text(slot.peptide.name).font(.title.weight(.bold)).tracking(-0.4)
                .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
            if let amount = slot.peptide.amountText {
                Text(amount).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.92))
            }
            VStack(alignment: .leading, spacing: 5) {
                TimelineView(.everyMinute) { context in
                    line("clock.fill", timing(at: context.date))
                }
                if let vial { line("cross.vial.fill", vial.chipTitle) }
                if let lastSite { line("mappin", lastSite) }
            }
            .padding(.top, 6)
        }
        .foregroundStyle(.white)
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: symbol).font(.caption.weight(.semibold)).frame(width: iconWidth).opacity(0.85)
            Text(text).font(.subheadline.weight(.medium)).monospacedDigit()
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white.opacity(0.92))
    }

    /// States the plan and nothing more: a dose with no record is unknown, not late.
    private func timing(at now: Date) -> String {
        guard let time = slot.time, let moment = time.date(on: slot.dayKey) else { return "Any time" }
        let gap = moment.timeIntervalSince(now)
        if abs(gap) < 60 { return "\(time.text), now" }
        guard gap > 0 else { return "\(time.text), not logged yet" }
        let span = (now..<moment).formatted(.components(style: .narrow, fields: [.hour, .minute]))
        return "\(time.text), in \(span)"
    }
}

/// Today with nothing left to answer.
struct DayCompleteCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let date: Date
    let dayName: String
    let next: (slot: DoseSlot, at: Date)?
    let openDay: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("DAY COMPLETE").font(.caption.weight(.bold)).tracking(1).foregroundStyle(.white.opacity(0.78))
                    Text("All done for today").font(.title.weight(.bold)).tracking(-0.4)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Every scheduled dose has a record.").font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.88))
                }
                .foregroundStyle(.white)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize {
                    DoseStamp(status: .taken, date: date, size: 112, ink: .white, rim: "Along · \(dayName.prefix(3))")
                        .stampLanding(fresh: abs(date.timeIntervalSinceNow) < 4)
                }
            }
            .accessibilityElement(children: .combine)
            if let next { NextDayButton(next: next, onHero: true, openDay: openDay) }
        }
        .padding(20)
        .heroSurface()
    }
}

/// A day with nothing on the schedule.
struct RestDayCard: View {
    let isToday: Bool
    let isFuture: Bool
    let next: (slot: DoseSlot, at: Date)?
    let openDay: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "moon.stars.fill")
                    .font(.title3).foregroundStyle(Daybook.cobalt)
                    .iconFrame(48)
                    .background(Daybook.tint, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(isToday ? "No doses scheduled today." : "No doses scheduled for this day.")
                        .font(.headline).foregroundStyle(Daybook.ink)
                        .accessibilityIdentifier("today.day-off")
                    Text(isFuture ? "Your protocol has this day open." : "A rest day on your protocol. You can still log an extra dose.")
                        .font(.subheadline).foregroundStyle(Daybook.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            if let next { NextDayButton(next: next, onHero: false, openDay: openDay) }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .daybookCard(radius: DaybookChrome.hero)
    }
}

private struct NextDayButton: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    let next: (slot: DoseSlot, at: Date)
    let onHero: Bool
    let openDay: (String) -> Void

    var body: some View {
        let slot = next.slot
        Button { openDay(slot.dayKey) } label: {
            HStack(spacing: 12) {
                // The name needs the whole width at the largest text sizes, or it breaks mid-word.
                if !typeSize.isAccessibilitySize { PeptideBadge(name: slot.peptide.name, color: slot.peptide.displayColor, size: 36) }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Next: \(slot.peptide.name)").font(.subheadline.weight(.bold))
                    Text(ProtocolSchedule.phrase(next, today: store.todayKey))
                        .font(.footnote.weight(.medium)).monospacedDigit().opacity(0.8)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).opacity(0.7)
            }
            .foregroundStyle(onHero ? .white : Daybook.ink)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(onHero ? AnyShapeStyle(.white.opacity(0.15)) : AnyShapeStyle(Daybook.well), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.next")
    }
}

/// First run, before any peptide is tracked.
struct EmptyProtocolCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var identifier = "today.add-peptide"
    let add: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !typeSize.isAccessibilitySize {
                HStack(alignment: .bottom, spacing: 14) {
                    VialDrawing(fraction: 0.8, tint: PeptideColor.green.color).frame(height: 96).rotationEffect(.degrees(-7))
                    VialDrawing(fraction: 0.6, tint: PeptideColor.orange.color).frame(height: 118)
                    VialDrawing(fraction: nil, tint: PeptideColor.pink.color).frame(height: 96).rotationEffect(.degrees(7))
                }
                .shadow(color: .black.opacity(0.22), radius: 10, y: 8)
                .frame(maxWidth: .infinity)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Start with one peptide").font(.title2.weight(.bold)).tracking(-0.3)
                Text("Add its name and the schedule you’ve chosen. Each dose then shows up on Today, ready to log.")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.88))
            }
            .foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            HeroButton(title: "Add your first peptide", symbol: "plus", identifier: identifier, action: add)
        }
        .padding(20)
        .heroSurface()
    }
}

/// One dose on the selected day.
struct DoseRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.alongReducedMotion) private var reduceMotion
    let slot: DoseSlot
    let isToday: Bool
    let isFuture: Bool
    let lastSite: String?
    let open: () -> Void
    let log: () -> Void
    let skip: () -> Void
    let undo: () -> Void

    private var rowID: String { "today.dose.\(slot.peptide.name)" }
    private var site: String? { slot.log?.spot?.shortTitle ?? slot.log?.site?.shortTitle }
    /// The area is enough at a glance. The exact spot stays in the record.
    private var area: String? { slot.log?.site?.shortTitle ?? site }
    private var amount: String? {
        slot.log == nil && (isToday || isFuture) ? slot.peptide.amountText : slot.log?.amountText
    }

    /// What the row shows. The stamp carries the logged time, so it isn't repeated here.
    private var caption: String {
        var parts: [String] = []
        if slot.log == nil || slot.isSkipped, let time = slot.time { parts.append(time.text) }
        if !slot.isSkipped, let amount { parts.append(amount) }
        if slot.isExtra { parts.append("Extra") }
        if slot.isTaken, let area { parts.append(area) }
        if typeSize.isAccessibilitySize, let record = slot.log { parts.append(status(of: record)) }
        if slot.log == nil && !isToday && !isFuture { parts.append("No record") }
        return parts.joined(separator: " · ")
    }

    /// The whole record in words, for VoiceOver.
    private var spoken: String {
        var parts = [slot.peptide.name]
        if let time = slot.time { parts.append(time.text) }
        if !slot.isSkipped, let amount { parts.append(amount) }
        if slot.isExtra { parts.append("Extra dose") }
        if let record = slot.log {
            parts.append(status(of: record))
            if let site { parts.append(site) }
        } else if !isToday && !isFuture {
            parts.append("No record")
        }
        if let lastSite { parts.append(lastSite) }
        return parts.joined(separator: ", ")
    }

    private func status(of record: DoseLog) -> String {
        record.status == .skipped ? "Skipped" : "Taken at \(record.takenAt.formatted(date: .omitted, time: .shortened))"
    }

    private var state: String {
        if slot.isTaken { return "Taken" }
        if slot.isSkipped { return "Skipped" }
        return isFuture ? "Planned" : "Not logged"
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            if isFuture {
                information.accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken).accessibilityValue(state).accessibilityIdentifier(rowID)
            } else {
                Button(action: open) { information.contentShape(Rectangle()) }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken).accessibilityValue(state)
                    .accessibilityHint(slot.log == nil ? "Opens dose details and skip options" : "Opens this saved record for editing")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier(rowID)
                trailing
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .contextMenu {
            if !isFuture {
                Button(slot.log == nil ? "Add details" : "Edit record", systemImage: "slider.horizontal.3", action: open)
                if slot.log == nil, !slot.isExtra { Button("Skip this dose", systemImage: "forward", action: skip) }
                if slot.log != nil { Button("Remove record", systemImage: "arrow.uturn.backward", role: .destructive, action: undo) }
            }
        }
    }

    @ViewBuilder private var trailing: some View {
        if let record = slot.log {
            Button(action: undo) {
                Group {
                    if typeSize.isAccessibilitySize {
                        Text("Undo").font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                    } else {
                        DoseStamp(status: record.status, date: record.takenAt)
                            .stampLanding(fresh: record.isFresh())
                    }
                }
                .frame(minWidth: 54, minHeight: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("Undo \(slot.peptide.name)")
            .accessibilityIdentifier("\(rowID).toggle")
        } else {
            Button(action: log) {
                Text(isToday ? "Log" : "Add record")
                    .font(.subheadline.weight(.bold)).foregroundStyle(Daybook.cobalt)
                    .padding(.horizontal, 18).frame(minHeight: 40)
                    .background(Daybook.tint, in: Capsule())
                    .padding(.vertical, 2).contentShape(Rectangle())
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("\(isToday ? "Log as taken" : "Add record"), \(slot.peptide.name), \(slot.time?.text ?? "")")
            .accessibilityIdentifier("\(rowID).toggle")
        }
    }

    private var information: some View {
        HStack(spacing: 12) {
            PeptideBadge(name: slot.peptide.name, color: slot.peptide.displayColor, size: 42, dimmed: slot.isSkipped)
            VStack(alignment: .leading, spacing: 2) {
                Text(slot.peptide.name).font(.body.weight(.semibold))
                    .foregroundStyle(slot.isSkipped ? Daybook.muted : Daybook.ink)
                if !caption.isEmpty {
                    Text(caption).font(.subheadline).monospacedDigit().foregroundStyle(Daybook.muted)
                }
                if let lastSite {
                    Text(lastSite).font(.footnote).foregroundStyle(Daybook.muted)
                }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
    }
}
