import NutriKit
import SwiftUI
import UIKit

/// "Sign in with email". The reason of a refusal stands under the fields.
struct EmailSignInSheet: View {
    private enum Field { case email, password }
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var failure: String?
    @State private var isWorking = false
    @FocusState private var focus: Field?

    var body: some View {
        PasswordForm(title: "Sign in with email", hint: "Forgot the password? Write to support and we will send a reset link.", failure: failure) {
            TextField("Email", text: $email)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focus, equals: .email)
                .onSubmit { focus = .password }
                .signInField(isWrong: failure != nil)
                .accessibilityIdentifier("email-field")
            SecureField("Password", text: $password)
                .textContentType(.password)
                .submitLabel(.go)
                .focused($focus, equals: .password)
                .onSubmit { signIn() }
                .signInField(isWrong: failure != nil)
                .accessibilityIdentifier("password-field")
        } button: {
            MainButton(title: "Sign in", isWorking: isWorking, action: signIn)
                .disabled(!canSignIn)
        }
        .onAppear { focus = .email }
        .onChange(of: email + password) { failure = nil }
    }

    private var address: String { email.trimmingCharacters(in: .whitespaces) }
    private var canSignIn: Bool { address.contains("@") && !password.isEmpty && !isWorking }

    private func signIn() {
        guard canSignIn else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await app.signIn(email: address, password: password)
                dismiss()
            } catch {
                failure = SignInText.failure(error)
                app.play(.failed)
            }
        }
    }
}

/// A link from an invitation or a password reset: the first password, or a new one.
struct SetPasswordSheet: View {
    let token: String
    @Environment(AppModel.self) private var app
    @State private var password = ""
    @State private var again = ""
    @State private var failure: String?
    @State private var isWorking = false

    /// The server's rule.
    private static let shortest = 10

    var body: some View {
        PasswordForm(title: "Set password", hint: "At least 10 characters", failure: failure ?? mismatch) {
            SecureField("New password", text: $password)
                .textContentType(.newPassword)
                .signInField(isWrong: failure != nil)
            SecureField("Repeat the password", text: $again)
                .textContentType(.newPassword)
                .submitLabel(.go)
                .onSubmit { save() }
                .signInField(isWrong: failure != nil || mismatch != nil)
        } button: {
            MainButton(title: "Set password", isWorking: isWorking, action: save)
                .disabled(!canSave)
        }
        .onChange(of: password + again) { failure = nil }
    }

    /// Not while the second one is still being typed.
    private var mismatch: String? {
        again.count >= password.count && !again.isEmpty && again != password ? String(localized: "The passwords do not match") : nil
    }
    private var canSave: Bool { password.count >= Self.shortest && password == again && !isWorking }

    private func save() {
        guard canSave else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do { try await app.setPassword(password, token: token) } catch {
                failure = SignInText.failure(error)
                app.play(.failed)
            }
        }
    }
}

/// A sheet with two fields, one button and "Cancel".
private struct PasswordForm<Fields: View, Main: View>: View {
    let title: LocalizedStringKey
    let hint: LocalizedStringKey
    let failure: String?
    @ViewBuilder let fields: Fields
    @ViewBuilder let button: Main
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s3) {
                    fields
                    if let failure {
                        Label { Text(verbatim: failure) } icon: { Image(systemName: "exclamationmark.circle") }
                            .font(Typo.rowSub)
                            .foregroundStyle(Theme.over)
                            .accessibilityIdentifier("failure")
                    }
                    Text(hint).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                    button.padding(.top, Space.s2)
                }
                .padding(Space.s5)
            }
            .background(Theme.surface)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The main button that shows its own progress and keeps its size.
struct MainButton: View {
    let title: LocalizedStringKey
    var isWorking = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .opacity(isWorking ? 0 : 1)
                .overlay { if isWorking { ProgressView().tint(Theme.onAction) } }
        }
        .buttonStyle(.capsule(.action))
    }
}

private extension View {
    func signInField(isWrong: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.r2, style: .continuous)
        return font(Typo.rowTitle)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Space.s4)
            .frame(minHeight: Space.row)
            .background(Theme.field, in: shape)
            .overlay { if isWrong { shape.strokeBorder(Theme.over, lineWidth: Rule.strong) } }
    }
}

#Preview("Email") { EmailSignInSheet().demo(.signedOut) }
#Preview("Set password") { SetPasswordSheet(token: "demo").demo(.signedOut) }
