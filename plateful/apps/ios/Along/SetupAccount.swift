import AuthenticationServices
import SwiftUI

// MARK: - The account page

/// Apple and Google first, then email. The provider buttons step aside while
/// someone types, so both fields stay above the keyboard.
struct SetupAccountPage: View {
    @Environment(AuthStore.self) private var auth
    @Environment(BillingStore.self) private var billing
    @Environment(\.alongReducedMotion) private var reduceMotion
    @Binding var email: String
    @Binding var password: String
    var submit: () -> Void
    var continueWithApple: () -> Void
    var continueWithGoogle: () -> Void
    @State private var typing = false

    var body: some View {
        SetupScrollPage {
            SetupHeading(title: auth.isSignedIn ? "Your account" : billing.isEntitled ? "Connect your journal" : "Create your account",
                         subtitle: typing ? nil : subtitle)
            if auth.isSignedIn {
                FormCard {
                    HStack(spacing: 14) {
                        SetupIconTile(symbol: "checkmark", size: 40)
                        Text(auth.user?.email ?? "Signed in").font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
                            .lineLimit(1).truncationMode(.middle)
                            .accessibilityIdentifier("setup.account.signed-in")
                    }
                    .padding(.vertical, 14)
                }
                .padding(.top, SetupSpacing.section)
            } else {
                VStack(spacing: 12) {
                    if !typing {
                        Group {
                            AppleAccountButton(type: .continue, isEnabled: !auth.isBusy, identifier: "setup.account.apple", action: continueWithApple)
                            AccountProviderButton(title: "Continue with Google", identifier: "setup.account.google", action: continueWithGoogle) { GoogleMark() }
                            OrDivider().padding(.vertical, 6)
                        }
                        .transition(.opacity)
                    }
                    AccountFields(email: $email, password: $password, emailID: "setup.account.email", passwordID: "setup.account.password", submit: submit)
                    Text(auth.message ?? "Use at least 6 characters for your password.")
                        .font(.footnote).foregroundStyle(Daybook.muted).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity).padding(.horizontal, 8)
                        .accessibilityIdentifier("setup.account.notice")
                }
                .padding(.top, SetupSpacing.section)
            }
        }
        .disabled(auth.isBusy)
        .animation(reduceMotion ? nil : DaybookMotion.out(0.22), value: typing)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
    }

    private var subtitle: String {
        if auth.isSignedIn { return "Your journal is linked to this account." }
        if billing.isEntitled { return "Your membership is active. Confirm your account to open your journal." }
        return "Back up your journal and open it on another device."
    }
}

/// Email and password on one card.
private struct AccountFields: View {
    @Binding var email: String
    @Binding var password: String
    var emailID: String
    var passwordID: String
    var submit: () -> Void
    @State private var revealed = false

    var body: some View {
        FormCard {
            HStack(spacing: 12) {
                Image(systemName: "envelope.fill").foregroundStyle(Daybook.muted).frame(width: 22).accessibilityHidden(true)
                AlongTextField(text: $email, kind: .email, placeholder: "Email", onSubmit: nil)
                    .frame(maxWidth: .infinity, minHeight: 24)
                    .accessibilityIdentifier(emailID)
            }
            .frame(minHeight: 56)
            Divider().overlay(Daybook.edge)
            HStack(spacing: 12) {
                Image(systemName: "lock.fill").foregroundStyle(Daybook.muted).frame(width: 22).accessibilityHidden(true)
                SetupPasswordField(text: $password, revealed: revealed, placeholder: "Password", onSubmit: submit)
                    .frame(maxWidth: .infinity, minHeight: 24)
                    .accessibilityIdentifier(passwordID)
                Button { revealed.toggle() } label: {
                    Label(revealed ? "Hide password" : "Show password", systemImage: revealed ? "eye.slash.fill" : "eye.fill")
                        .labelStyle(.iconOnly).foregroundStyle(Daybook.muted)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(SetupPressStyle())
                .padding(.trailing, -10)
                .accessibilityIdentifier("\(passwordID).reveal")
            }
            .frame(minHeight: 56)
        }
    }
}

private struct OrDivider: View {
    var body: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Daybook.edge).frame(height: 1)
            Text("or").font(.footnote.weight(.semibold)).foregroundStyle(Daybook.muted)
            Rectangle().fill(Daybook.edge).frame(height: 1)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Provider buttons

/// Google and email, at the same size as Apple's button.
struct AccountProviderButton<Icon: View>: View {
    var title: String
    var identifier: String
    var action: () -> Void
    @ViewBuilder var icon: Icon

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon
                Text(title).font(.body.weight(.semibold)).foregroundStyle(Daybook.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Daybook.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Daybook.edge, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// Apple's own control, rebuilt when the appearance changes because its style is fixed at creation.
struct AppleAccountButton: View {
    @Environment(\.colorScheme) private var scheme
    var type: ASAuthorizationAppleIDButton.ButtonType
    var isEnabled: Bool
    var identifier: String
    var action: () -> Void

    var body: some View {
        Control(type: type, style: scheme == .dark ? .white : .black, isEnabled: isEnabled, identifier: identifier, action: action)
            .id(scheme)
            .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
            .accessibilityIdentifier(identifier)
    }

    private struct Control: UIViewRepresentable {
        var type: ASAuthorizationAppleIDButton.ButtonType
        var style: ASAuthorizationAppleIDButton.Style
        var isEnabled: Bool
        var identifier: String
        var action: () -> Void

        final class Coordinator: NSObject {
            var action: () -> Void
            init(action: @escaping () -> Void) { self.action = action }
            @objc func tapped() { action() }
        }

        func makeCoordinator() -> Coordinator { Coordinator(action: action) }

        func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
            let button = ASAuthorizationAppleIDButton(authorizationButtonType: type, authorizationButtonStyle: style)
            button.cornerRadius = 28
            button.isEnabled = isEnabled
            button.accessibilityIdentifier = identifier
            button.addTarget(context.coordinator, action: #selector(Coordinator.tapped), for: .touchUpInside)
            return button
        }

        func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) {
            context.coordinator.action = action
            button.isEnabled = isEnabled
            button.accessibilityIdentifier = identifier
        }
    }
}

// MARK: - Signing in

struct SetupSignInSheet: View {
    var restoreBackup: (() -> Void)?
    var onSignedIn: (() -> Void)? = nil
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var email = ""
    @State private var password = ""
    @State private var showEmailForm = false

    private var canSubmit: Bool {
        !auth.isBusy && SetupDraft.validEmail(email.trimmingCharacters(in: .whitespacesAndNewlines)) && password.count >= 6
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                SheetCloseButton(identifier: "setup.sign-in.close") { dismiss() }
            }
            .padding(.horizontal, 16).padding(.top, 16)
            ScrollView {
                VStack(spacing: 12) {
                    AlongMark(size: 64).shadow(color: Daybook.shade.opacity(0.2), radius: 12, y: 6)
                    SetupHeading(title: "Welcome back", subtitle: "Sign in to open your Along journal.", centered: true)
                        .padding(.top, 8).padding(.bottom, 18)
                    if auth.isConfigured {
                        AppleAccountButton(type: .signIn, isEnabled: !auth.isBusy, identifier: "setup.sign-in.apple") {
                            Task { finish(await auth.signInWithApple()) }
                        }
                        AccountProviderButton(title: "Sign in with Google", identifier: "setup.sign-in.google") {
                            Task { finish(await auth.signInWithGoogle()) }
                        } icon: { GoogleMark() }
                        if showEmailForm {
                            OrDivider().padding(.vertical, 6)
                            AccountFields(email: $email, password: $password, emailID: "setup.sign-in.email.field",
                                          passwordID: "setup.sign-in.password.field", submit: submitEmail)
                            SetupPrimaryButton(title: auth.isBusy ? "Please wait…" : "Sign in", enabled: canSubmit,
                                               identifier: "setup.sign-in.email.submit", action: submitEmail)
                            SetupTextButton(title: "Forgot password?", identifier: "setup.sign-in.reset-password") {
                                hideKeyboard()
                                let address = email
                                Task { await auth.requestPasswordReset(email: address) }
                            }
                        } else {
                            AccountProviderButton(title: "Continue with email", identifier: "setup.sign-in.email") {
                                withAnimation(reduceMotion ? nil : DaybookMotion.out(0.22)) { showEmailForm = true }
                                auth.beginEmailSignIn()
                            } icon: {
                                Image(systemName: "envelope.fill").font(.body).foregroundStyle(Daybook.cobalt)
                            }
                        }
                    }
                    if let notice = auth.message {
                        Text(notice).font(.footnote).foregroundStyle(Daybook.muted).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
                            .accessibilityIdentifier("setup.sign-in.notice")
                    }
                }
                .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 16)
                .frame(maxWidth: SetupSpacing.maxWidth).frame(maxWidth: .infinity)
                .disabled(auth.isBusy)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            if let restoreBackup {
                Button(action: restoreBackup) {
                    Text("\(Text("Have a backup file? ").foregroundStyle(Daybook.muted))\(Text("Restore it").fontWeight(.semibold).foregroundStyle(Daybook.cobalt))")
                        .font(.subheadline).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .accessibilityIdentifier("setup.restore-backup")
                .padding(.bottom, 6)
            }
        }
        .alongKeyboardDismiss()
        .alongSheet()
        .onAppear {
            email = auth.emailDraft
            showEmailForm = auth.showsEmailForm
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func finish(_ id: String?) {
        guard let id, auth.user?.id == id else { return }
        onSignedIn?()
        dismiss()
    }

    private func submitEmail() {
        hideKeyboard()
        guard auth.isConfigured, !auth.isBusy else { return }
        Task { [email, password] in finish(await auth.signInWithEmail(email, password: password)) }
    }
}
