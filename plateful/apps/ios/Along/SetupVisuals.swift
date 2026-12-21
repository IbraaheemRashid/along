import SwiftUI

/// Welcome hero: an example Today screen. Two peptides with their own times,
/// one logged with a single tap, then the week ahead.
struct SetupPhoneDemo: View {
    var reduceMotion: Bool
    /// 0–1 doses waiting · 2 first dose logged · 3 the week ahead
    @State private var beat = 0
    private let doses: [(name: String, detail: String)] = [
        ("BPC-157", "Every day · 08:00"),
        ("Tirzepatide", "Sundays · 09:00"),
    ]
    private let week: [(day: String, dots: Int)] = [
        ("S", 2), ("M", 1), ("T", 1), ("W", 1), ("T", 1), ("F", 1), ("S", 1),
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
        .accessibilityLabel("Example of Along: BPC-157 every day at 08:00 and Tirzepatide on Sundays at 09:00, the first dose logged with one tap, then the week ahead")
        .task {
            guard !reduceMotion else { beat = 3; return }
            while !Task.isCancelled {
                for next in 0...3 {
                    withAnimation(DaybookMotion.out(0.22)) { beat = next }
                    try? await Task.sleep(for: .seconds(next == 3 ? 2.2 : 0.9))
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
                    Text("Example")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Daybook.cobalt)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Daybook.sage, in: Capsule())
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)

                Text("SUNDAY")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(Daybook.muted)
                    .padding(.horizontal, 18)
                    .padding(.top, 16)

                VStack(spacing: 8) {
                    ForEach(Array(doses.enumerated()), id: \.offset) { index, dose in
                        doseRow(dose, logged: beat >= 2 && index == 0)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)

                if beat >= 3 {
                    weekCard
                        .padding(.horizontal, 14)
                        .padding(.top, 14)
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

    private var weekCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("YOUR WEEK")
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Daybook.muted)
            HStack(spacing: 0) {
                ForEach(Array(week.enumerated()), id: \.offset) { index, day in
                    VStack(spacing: 5) {
                        Text(day.day)
                            .font(.system(size: 10, weight: index == 0 ? .bold : .medium))
                            .foregroundStyle(index == 0 ? Daybook.cobalt : Daybook.ink)
                        HStack(spacing: 2) {
                            ForEach(0..<day.dots, id: \.self) { dot in
                                Circle()
                                    .fill(index == 0 && dot == 0 ? Daybook.cobalt : Daybook.edge)
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .frame(height: 5)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(12)
        .background(Daybook.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Daybook.edge, lineWidth: 0.8))
    }

    private func doseRow(_ dose: (name: String, detail: String), logged: Bool) -> some View {
        HStack(spacing: 10) {
            PeptideBadge(
                name: dose.name,
                color: PeptideColor.default(for: Peptide.category(for: dose.name)),
                size: 32
            )
            VStack(alignment: .leading, spacing: 1) {
                Text(dose.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Daybook.ink)
                Text(dose.detail)
                    .font(.system(size: 10))
                    .foregroundStyle(Daybook.muted)
            }
            Spacer(minLength: 0)
            Image(systemName: logged ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(logged ? Daybook.cobalt : Daybook.edge)
                .scaleEffect(logged ? 1.08 : 1)
        }
        .padding(.horizontal, 10)
        .frame(height: 54)
        .background(logged ? Daybook.sage : Daybook.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(logged ? Daybook.cobalt.opacity(0.28) : Daybook.edge, lineWidth: 0.8)
        )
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
                    Text("Your letter stays out of shared reports and notifications. Full backups include it.")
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

