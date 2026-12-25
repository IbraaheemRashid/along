import SwiftUI

struct FutureLetterEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var text: String
    @State var remind: Bool
    let save: (String, Bool) -> Bool
    var allowRemoval = false
    @State private var saved: (text: String, remind: Bool)?
    @State private var confirmRemoval = false
    @State private var failed = false
    private static let limit = 300
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { JournalValidation.text(trimmed, limit: Self.limit, required: true) && trimmed.utf8.count <= 1200 }
    private var hasUnsavedChanges: Bool { saved.map { $0.text != text || $0.remind != remind } ?? false }

    private func commit(_ value: String) {
        if save(value, !value.isEmpty && remind) { dismiss() } else { failed = true }
    }

    var body: some View {
        VStack(spacing: 0) {
            AlongSheetHeader(title: "Letter to yourself", closeID: "letter.cancel") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Dear future me,").font(.title3.weight(.bold)).foregroundStyle(Daybook.ink)
                        TextField("What would you like to remember?", text: $text, axis: .vertical)
                            .lineLimit(5...14).font(.body).foregroundStyle(Daybook.ink)
                            .accessibilityLabel("Letter").accessibilityIdentifier("letter.editor")
                        // Only worth knowing near the limit.
                        if text.count > Self.limit * 4 / 5 {
                            Text("\(text.count) of \(Self.limit)").font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(text.count > Self.limit ? Color.red : Daybook.muted)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    .padding(18).daybookCard()
                    VStack(alignment: .leading, spacing: 8) {
                        FormCard {
                            Toggle("Show a link on medals I earn", isOn: $remind)
                                .font(.body).foregroundStyle(Daybook.ink).tint(Daybook.action).padding(.vertical, 12)
                                .accessibilityIdentifier("letter.remind")
                        }
                        Text("Your letter stays out of shared reports and notifications. Journal backups include it.")
                            .font(.footnote).foregroundStyle(Daybook.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
                    }
                    if failed {
                        Label("Couldn’t save the letter. Please try again.", systemImage: "exclamationmark.circle.fill")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.red).padding(.horizontal, 6)
                    }
                    if allowRemoval {
                        Button("Delete letter", role: .destructive) { confirmRemoval = true }
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                            .accessibilityIdentifier("letter.delete")
                            .confirmationDialog("Delete this letter?", isPresented: $confirmRemoval, titleVisibility: .visible) {
                                Button("Delete letter", role: .destructive) { commit("") }
                            }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
                .frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SetupPrimaryButton(title: "Save letter", enabled: canSave, identifier: "letter.save") { commit(trimmed) }.alongActionBar()
        }
        .onAppear { if saved == nil { saved = (text, remind) } }
        .interactiveDismissDisabled(hasUnsavedChanges)
        .alongSheet()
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
