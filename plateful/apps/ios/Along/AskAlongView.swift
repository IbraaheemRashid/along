import SwiftUI

struct AskAlongView: View {
    /// Leaves the chat for the page an answer talks about: a tab, and a Progress segment.
    var open: ((_ tab: Int, _ segment: String?) -> Void)?
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.alongReducedMotion) private var reduceMotion
    @FocusState private var typing: Bool
    @State private var draft = ""
    @State private var turns: [Turn] = []
    @State private var pending: Task<Void, Never>?
    @State private var requestID: UUID?
    @State private var online = false
    @State private var consent = false
    @State private var sending: String?
    @State private var failure: String?
    @State private var confirmClear = false

    private struct Turn: Identifiable {
        let id = UUID()
        let question: String
        let topic: AskTopic
        let peptideID: UUID?
        let text: String
        let mode: AskService.Mode
    }

    private var suggestions: [AskTopic] { turns.last?.topic.suggestions ?? [] }
    private var canSend: Bool {
        pending == nil && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.utf8.count <= 1800
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        if turns.isEmpty && sending == nil { opening }
                        ForEach(turns) { turn in
                            AskQuestion(text: turn.question)
                            reply(turn)
                        }
                        if let sending {
                            AskQuestion(text: sending)
                            AskThinking()
                        }
                        if let failure {
                            Label(failure, systemImage: "exclamationmark.circle.fill").labelStyle(TightLabelStyle())
                                .font(.subheadline.weight(.medium)).foregroundStyle(Daybook.caution)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("ask.error")
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 16)
                    .frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: sending) { _, question in if question != nil { follow(scroll) } }
                .onChange(of: turns.count) { follow(scroll) }
                .onChange(of: typing) { _, focused in if focused && !turns.isEmpty { follow(scroll) } }
            }
            .appBackground()
            .safeAreaInset(edge: .bottom, spacing: 0) { composer }
            .navigationTitle("Ask Along").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.accessibilityIdentifier("ask.close") }
                ToolbarItem(placement: .primaryAction) {
                    Menu("Chat options", systemImage: "ellipsis") {
                        Button("Clear conversation", systemImage: "trash", role: .destructive) { confirmClear = true }
                            .disabled(turns.isEmpty && pending == nil)
                        if AskService.endpoint != nil, store.accountID != nil {
                            Button(online ? "Use on-device help" : "Use online AI", systemImage: online ? "iphone" : "network") {
                                if online { cancel(); online = false; failure = nil } else { consent = true }
                            }
                        }
                    }
                    .labelStyle(.iconOnly)
                    .confirmationDialog("Clear this conversation?", isPresented: $confirmClear, titleVisibility: .visible) {
                        Button("Clear conversation", role: .destructive) { reset() }
                        Button("Cancel", role: .cancel) {}
                    }
                }
            }
            .alert("Use online AI for this chat?", isPresented: $consent) {
                Button("Use online AI") { online = true; failure = nil }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Each question you send and the previous topic go through Cloudflare and OpenRouter to the AI provider. Keep personal details out of your message. Your saved entries stay on this device during chat.")
            }
        }
        .alongSheet()
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: turns.count) { old, new in new > old }
        .onDisappear { cancel() }
    }

    private func follow(_ scroll: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : DaybookMotion.out(0.28)) { scroll.scrollTo("end", anchor: .bottom) }
    }

    // MARK: Before the first question

    private var opening: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                if store.journal.hasSampleData || store.journal.isDesignPreview == true {
                    Label(store.journal.hasSampleData ? "Sample journal" : "Local preview", systemImage: "flask.fill").labelStyle(TightLabelStyle())
                        .font(.footnote.weight(.semibold)).foregroundStyle(Daybook.cobalt)
                }
                Text("What would you like to look up?").font(.title2.weight(.bold)).tracking(-0.4).foregroundStyle(Daybook.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Answers come from what you’ve recorded. Along can’t advise on doses, mixing or symptoms.")
                    .font(.subheadline).foregroundStyle(Daybook.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            questions("Your records", [(.nextScheduled, "calendar"), (.lastLogged, "clock.fill"), (.lastSite, "figure.stand"),
                                       (.todayLog, "checkmark.circle.fill"), (.inventory, "cross.vial.fill")])
            questions("Using Along", [(.historyHelp, "pencil"), (.reminders, "bell.fill"), (.vaultHelp, "waterbottle.fill")])
        }
    }

    private func questions(_ title: String, _ topics: [(topic: AskTopic, symbol: String)]) -> some View {
        SettingsGroup(title: title) {
            ForEach(topics, id: \.topic) { item in
                SettingsButton(title: item.topic.example, symbol: item.symbol, first: item.topic == topics[0].topic,
                               identifier: "ask.suggest.\(item.topic.rawValue)") { send(item.topic.example) }
            }
        }
    }

    // MARK: Answers

    private func reply(_ turn: Turn) -> some View {
        HStack(alignment: .top, spacing: 10) {
            AlongMark(size: 30).padding(.top, 2)
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: turn.text).font(.body).foregroundStyle(Daybook.ink).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ask.reply")
                if let place = turn.topic.place, let open {
                    AppCapsuleButton(title: place.title, symbol: "arrow.up.right", expands: false, identifier: "ask.open.\(turn.topic.rawValue)") {
                        open(place.tab, place.segment)
                    }
                }
                Text(turn.mode.rawValue).font(.caption).foregroundStyle(Daybook.muted)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .daybookCard(raised: false, radius: 20)
        }
    }

    // MARK: Asking

    private var composer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !suggestions.isEmpty && pending == nil && !typing {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.self) { topic in
                            AlongChip(title: topic.example, selected: false, identifier: "ask.suggest.\(topic.rawValue)") { send(topic.example) }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -16)
            }
            HStack(alignment: .bottom, spacing: 6) {
                TextField("Ask about your records", text: $draft, axis: .vertical)
                    .lineLimit(1...4).focused($typing)
                    .foregroundStyle(Daybook.ink)
                    .padding(.vertical, 13)
                    .accessibilityIdentifier("ask.question")
                Button { send(draft) } label: {
                    Image(systemName: "arrow.up").font(.body.weight(.bold)).foregroundStyle(canSend ? Daybook.onCobalt : Daybook.muted)
                        .iconFrame(38).background(canSend ? Daybook.action : Daybook.well, in: Circle())
                        .frame(width: 48, height: 48).contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .accessibilityLabel("Send question").accessibilityIdentifier("ask.send")
                .disabled(!canSend)
            }
            .padding(.leading, 18)
            .daybookCard(radius: 25)
            Text(draft.utf8.count > 1800 ? "Shorten your question to send it."
                 : online ? "Online AI is on for this chat. It clears when you close it." : "Stays on this iPhone and clears when you close it.")
                .font(.caption).foregroundStyle(online ? Daybook.ink : Daybook.muted)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8)
        .frame(maxWidth: 640).frame(maxWidth: .infinity)
        .background {
            LinearGradient(stops: [.init(color: Daybook.paper.opacity(0), location: 0), .init(color: Daybook.paper, location: 0.16)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }

    private func matchedPeptideID(in text: String) -> UUID? {
        if let exact = AskTopic.mentionedPeptide(in: text, journal: store.journal) {
            return exact
        }
        let normalized = AskTopic.normalized(text)
        let tokens = normalized.split(separator: " ").map(String.init)
        let compactQuery = normalized.replacingOccurrences(of: " ", with: "")
        guard !compactQuery.isEmpty else { return nil }
        return store.journal.protocolPeptides
            .sorted { $0.name.count > $1.name.count }
            .first { peptide in
                let compactName = AskTopic.normalized(peptide.name).replacingOccurrences(of: " ", with: "")
                guard !compactName.isEmpty else { return false }
                if tokens.contains(compactName) { return true }
                return compactName.count >= 4 && compactQuery.contains(compactName)
            }?.id
    }

    private func send(_ input: String) {
        let question = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard pending == nil, !question.isEmpty, question.utf8.count <= 1800 else { return }
        let previous = turns.last
        let normalizedQuestion = AskTopic.normalized(question)
        let paddedQuestion = " " + normalizedQuestion + " "
        let selectedID = matchedPeptideID(in: question)
        let pronounFollowUp = ["it", "that", "its", "there", "one"].contains { paddedQuestion.contains(" " + $0 + " ") }
        let isSiteFollowUp = normalizedQuestion == AskTopic.normalized(AskTopic.lastSite.example)
            || (previous?.peptideID != nil
                && ["site", "spot"].contains { paddedQuestion.contains(" " + $0 + " ") }
                && ["last", "recent"].contains { paddedQuestion.contains(" " + $0 + " ") })
        let followUp = pronounFollowUp || isSiteFollowUp
        let peptideID = selectedID ?? (followUp ? previous?.peptideID : nil)
        let id = UUID()
        let account = store.accountID
        let mode = online
        requestID = id; sending = question; draft = ""; typing = false; failure = nil
        pending = Task { @MainActor in
            defer { if requestID == id { pending = nil; sending = nil } }
            do {
                let answer = try await AskService.answer(question, previous: previous?.topic, online: mode, accountID: account)
                guard !Task.isCancelled, requestID == id, account == store.accountID else { return }
                let resolvedPeptideID = peptideID ?? (answer.topic == .lastSite ? previous?.peptideID : nil)
                let answerDate = max(store.referenceDate, .now)
                turns.append(Turn(question: question, topic: answer.topic, peptideID: resolvedPeptideID,
                                  text: answer.topic.reply(in: store.journal, at: answerDate, peptideID: resolvedPeptideID,
                                                         siteOfLastDose: previous?.topic == .lastLogged && pronounFollowUp),
                                  mode: answer.mode))
            } catch {
                guard !Task.isCancelled, requestID == id else { return }
                if draft.isEmpty { draft = question }
                failure = (error as? AskService.Failure)?.errorDescription ?? AskService.Failure.unavailable.errorDescription
            }
        }
    }

    private func cancel() { requestID = nil; pending?.cancel(); pending = nil; sending = nil }
    private func reset() { cancel(); turns = []; draft = ""; failure = nil; typing = false }
}

private struct AskQuestion: View {
    var text: String
    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 48)
            Text(verbatim: text).font(.body).foregroundStyle(Daybook.onCobalt)
                .padding(.horizontal, 15).padding(.vertical, 11)
                .background(Daybook.action, in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous))
                .accessibilityLabel("You: \(text)")
        }
    }
}

private struct AskThinking: View {
    @Environment(\.alongReducedMotion) private var reduceMotion
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AlongMark(size: 30).padding(.top, 2)
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle().fill(Daybook.muted).frame(width: 7, height: 7)
                            .opacity(reduceMotion ? 0.6 : 0.35 + 0.65 * max(0, sin(time * 5 - Double(index) * 0.8)))
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 17)
            .daybookCard(raised: false, radius: 20)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Finding an answer")
    }
}

extension AskTopic {
    /// The page that shows the record, or holds the control, this answer describes.
    var place: (title: String, tab: Int, segment: String?)? {
        switch self {
        case .nextScheduled, .scheduleHelp: ("Open Protocol", 1, nil)
        case .todayLog, .logHelp: ("Open Today", 0, nil)
        case .lastLogged, .historyHelp: ("Open History", 2, "history")
        case .lastSite, .sitesHelp: ("Open Sites", 2, "sites")
        case .notes: ("Open Notes", 2, "notes")
        case .inventory, .vaultHelp: ("Open Vault", 3, nil)
        case .reminders, .backup, .peptideDefinition, .urgent, .medical, .unknown: nil
        }
    }
}
