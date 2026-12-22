import SwiftUI

struct SignInView: View {
    private enum Field {
        case email, password
    }

    @Environment(SessionModel.self) private var session
    @State private var email = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isSubmitting = false
    @FocusState private var focus: Field?

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                form
                    .frame(maxWidth: 384)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 40)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .screenBackground()
    }

    private var form: some View {
        VStack(spacing: 0) {
            LogoMark()
            Text("Sign in to \(Text("adaptiv").foregroundStyle(Theme.structureText))")
                .font(.title.bold())
                .foregroundStyle(Theme.foreground)
                .multilineTextAlignment(.center)
                .padding(.top, 20)
                .accessibilityAddTraits(.isHeader)
            Text("Plan. Train. Progress.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .padding(.top, 4)
            if session.sessionEnded {
                NoticeView(tone: .info, text: "You were signed out. Sign in again.")
                    .padding(.top, 16)
            }
            fields
                .padding(20)
                .card()
                .padding(.top, 24)
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 16) {
            field("Email") {
                TextField("", text: $email)
                    .textContentType(offersAutoFill ? .username : nil)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focus = .password }
                    .accessibilityLabel("Email")
                    .accessibilityIdentifier(AccessibilityID.signInEmail)
            }
            field("Password") {
                SecureField("", text: $password)
                    .textContentType(offersAutoFill ? .password : nil)
                    .focused($focus, equals: .password)
                    .submitLabel(.go)
                    .onSubmit { submit() }
                    .accessibilityLabel("Password")
                    .accessibilityIdentifier(AccessibilityID.signInPassword)
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.subheadline)
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.signInError)
            }
            Button {
                submit()
            } label: {
                Text(isSubmitting ? "Signing in…" : "Sign in")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isSubmitting)
            .accessibilityIdentifier(AccessibilityID.signInButton)
        }
    }

    /// Off under UI tests only, where the system's "Save Password?" sheet would cover the app.
    private var offersAutoFill: Bool {
        #if DEBUG
        UITestMode.scenario == nil
        #else
        true
        #endif
    }

    private func field<Input: View>(_ label: String, @ViewBuilder input: () -> Input) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.foreground)
                .accessibilityHidden(true)
            input()
                .foregroundStyle(Theme.foreground)
                .tint(Theme.structureText)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Theme.cell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Theme.line, lineWidth: 1))
        }
    }

    private func submit() {
        guard !isSubmitting else { return }
        // Both fields are required, as in the web form.
        if email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            focus = .email
            return
        }
        if password.isEmpty {
            focus = .password
            return
        }
        isSubmitting = true
        errorMessage = nil
        focus = nil
        Task {
            let message = await session.signIn(email: email, password: password)
            password = ""
            errorMessage = message
            isSubmitting = false
            if let message {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }
}
