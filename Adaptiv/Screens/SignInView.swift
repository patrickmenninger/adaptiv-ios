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
                .font(.dm(28, .bold))
                .foregroundStyle(Theme.foreground)
                .multilineTextAlignment(.center)
                .padding(.top, 20)
                .accessibilityAddTraits(.isHeader)
            Text("Plan. Train. Progress.")
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
                .padding(.top, 4)
            if session.sessionEnded {
                NoticeView(tone: .info, text: "You were signed out. Sign in again.")
                    .padding(.top, 16)
            }
            fields
                .padding(.top, 32)
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 16) {
            field("Email") {
                TextField("", text: $email)
                    .textContentType(.username)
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
                    .textContentType(.password)
                    .focused($focus, equals: .password)
                    .submitLabel(.go)
                    .onSubmit { submit() }
                    .accessibilityLabel("Password")
                    .accessibilityIdentifier(AccessibilityID.signInPassword)
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.dm(15))
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.signInError)
            }
            Button(isSubmitting ? "Signing in…" : "Sign in") { submit() }
                .buttonStyle(.pill(.large))
                .disabled(isSubmitting)
                .padding(.top, 8)
                .accessibilityIdentifier(AccessibilityID.signInButton)
        }
    }

    private func field<Input: View>(_ label: String, @ViewBuilder input: () -> Input) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            input()
                .tint(Theme.structureText)
                .builderInput()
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
