import SwiftUI

struct AskAlongView: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool
    @State private var draft = ""
    @State private var turns: [Turn] = []
    @State private var pending: Task<Void, Never>?
    @State private var requestID: UUID?
    @State private var online = false
    @State private var consent = false
    @State private var sending: String?
    @State private var failure: String?
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 40

    private struct Turn: Identifiable {
        let id = UUID()
        let question: String
        let topic: AskTopic
        let peptideID: UUID?
        let text: String
        let mode: AskService.Mode
    }

    private var defaultMode: AskService.Mode { online ? .online : (AskService.deviceAvailable ? .device : .guide) }
    private var suggestions: [AskTopic] { turns.last?.topic.suggestions ?? [.nextScheduled, .lastLogged, .peptideDefinition] }
    private var canSend: Bool {
        pending == nil && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.utf8.count <= 1800
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if store.journal.hasSampleData || store.journal.isDesignPreview == true {
                            Label(store.journal.hasSampleData ? "Sample journal" : "Local preview", systemImage: "book")
                                .font(.caption.bold())
                                .foregroundStyle(Daybook.muted)
                        }
                        if turns.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                DaybookArt(motif: .book, size: 96)
                                Text("Ask Along")
                                    .font(.system(size: titleSize, weight: .regular, design: .serif))
                                    .tracking(-1.2)
                                    .foregroundStyle(Daybook.ink)
                                    .accessibilityAddTraits(.isHeader)
                                Text("Ask about your saved entries, using Along, or peptide terminology.")
                                    .font(.subheadline)
                                    .foregroundStyle(Daybook.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.bottom, 8)
                        }
                        ForEach(turns) { turn in
                            Text(verbatim: turn.question)
                                .foregroundStyle(Daybook.ink)
                                .padding(12).background(Daybook.sage, in: RoundedRectangle(cornerRadius: 16))
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .accessibilityLabel("You: \(turn.question)")
                            VStack(alignment: .leading, spacing: 6) {
                                Text(turn.mode.rawValue).font(.caption.weight(.semibold)).foregroundStyle(Daybook.muted)
                                Text(verbatim: turn.text).foregroundStyle(Daybook.ink).textSelection(.enabled).accessibilityIdentifier("ask.reply")
                                if turn.topic == .peptideDefinition {
                                    Link("NCI Dictionary of Cancer Terms", destination: URL(string: "https://www.cancer.gov/publications/dictionaries/cancer-terms/def/peptide")!)
                                        .font(.footnote)
                                }
                            }
                        }
                        if let sending {
                            Text(verbatim: sending).foregroundStyle(Daybook.ink).padding(12)
                                .background(Daybook.sage, in: RoundedRectangle(cornerRadius: 16))
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        if let failure {
                            Text(failure).foregroundStyle(Daybook.muted).accessibilityIdentifier("ask.error")
                        }
                        if pending == nil {
                            SetupFlowLayout(spacing: 8) {
                                ForEach(suggestions, id: \.self) { topic in
                                    Button(topic.example) { send(topic.example) }
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Daybook.ink)
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: 44)
                                        .background(Daybook.sage, in: Capsule())
                                        .buttonStyle(SetupPressStyle())
                                        .accessibilityIdentifier("ask.suggest.\(topic.rawValue)")
                                }
                            }
                        } else { ProgressView("Finding an answer…") }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: sending) { _, question in if question != nil { scroll.scrollTo("end", anchor: .bottom) } }
                .onChange(of: turns.count) { _, _ in scroll.scrollTo("end", anchor: .bottom) }
            }
            .appBackground()
            .safeAreaInset(edge: .bottom, spacing: 0) { composer }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Ask Along")
                        .font(.system(size: 22, weight: .regular, design: .serif))
                        .foregroundStyle(Daybook.ink)
                }
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.accessibilityIdentifier("ask.close") }
                ToolbarItem(placement: .primaryAction) {
                    Menu("Chat options", systemImage: "ellipsis.circle") {
                        Button("Clear conversation", systemImage: "trash") { reset() }
                        if AskService.endpoint != nil, store.accountID != nil {
                            Button(online ? "Use on-device help" : "Use online AI") {
                                if online { cancel(); online = false; failure = nil } else { consent = true }
                            }
                        }
                    }
                    .labelStyle(.iconOnly)
                }
            }
            .alert("Use online AI for this chat?", isPresented: $consent) {
                Button("Use online AI") { online = true; failure = nil }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Each question you send and the previous topic go through Cloudflare and OpenRouter to the AI provider. Keep personal details out of your message. Your saved entries stay on this device during chat.")
            }
        }
        .alongKeyboardDismiss()
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: turns.count) { old, new in new > old }
        .onDisappear { cancel() }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 7) {
            Divider()
            Text(defaultMode.rawValue + " · Chat clears when closed")
                .font(.caption).foregroundStyle(Daybook.muted)
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Ask a question", text: $draft, axis: .vertical)
                    .lineLimit(1...4).focused($typing)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(Daybook.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Daybook.edge))
                    .accessibilityIdentifier("ask.question")
                Button { send(draft) } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title)
                        .foregroundStyle(Daybook.cobalt)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(SetupPressStyle())
                .opacity(canSend ? 1 : 0.35)
                .accessibilityLabel("Send question").accessibilityIdentifier("ask.send")
                .disabled(!canSend)
            }
            if draft.utf8.count > 1800 { Text("Shorten your question to send it.").font(.caption) }
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 8).background(Daybook.paper)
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
        let pronounFollowUp = ["it", "that", "its", "there", "one", "about", "for"].contains { paddedQuestion.contains(" " + $0 + " ") }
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
