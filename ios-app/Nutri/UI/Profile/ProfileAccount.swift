import NutriKit
import SwiftUI

/// "Ways to sign in": the password, Apple, Google. The last way in cannot be taken away.
struct ProfileSignInScreen: View {
    @Environment(AppModel.self) private var app
    @State private var isWorking = false
    @State private var isAskingUnlink = false
    @State private var isAskingUnlinkGoogle = false
    @State private var failure: String?

    var body: some View {
        Form {
            if let me = app.me {
                let ways = SignInWays(me)
                Section {
                    NavigationLink { ProfilePasswordScreen() } label: {
                        LabeledContent { state(ways.hasPassword) } label: { Text(ways.hasPassword ? "Change password" : "Set password") }
                    }
                } footer: {
                    if !ways.hasPassword { Text("You sign in without a password now. With one you can also sign in by email.") }
                }
                if app.config?.apple == true || ways.hasApple { apple(ways) }
                if offersGoogle || ways.hasGoogle { google(ways) }
            }
            if let failure { Section { Text(verbatim: failure).font(Typo.rowSub).foregroundStyle(Theme.over) } }
        }
        .foregroundStyle(Theme.ink)
        .profileForm("Ways to sign in")
    }
    private func state(_ isOn: Bool) -> some View { Text(isOn ? "Set" : "Not set").foregroundStyle(Theme.ink2) }

    private func apple(_ ways: SignInWays) -> some View {
        Section {
            LabeledContent("Apple") { Text(ways.hasApple ? "Linked" : "Not linked").foregroundStyle(Theme.ink2) }
            if ways.hasApple {
                Button("Unlink Apple", role: .destructive) { isAskingUnlink = true }
                    .foregroundStyle(ways.canUnlinkApple ? Theme.danger : Theme.ink3)
                    .disabled(!ways.canUnlinkApple || isWorking)
                    .confirmationDialog("Unlink Apple?", isPresented: $isAskingUnlink, titleVisibility: .visible) {
                        Button("Unlink", role: .destructive) { Task { await work(.apple) { try await app.session.api.unlinkApple() } } }
                    } message: { Text("You will not be able to sign in with Apple until you link it again.") }
            } else {
                Button("Link Apple") { Task { await link() } }.disabled(isWorking)
            }
        } footer: {
            if ways.hasApple, !ways.canUnlinkApple { Text("This is the only way into the account. Set a password first.") }
        }
    }
    /// The same rule as on the sign-in screen.
    private var offersGoogle: Bool { app.config != nil && GoogleOffer.isShown(app.config) }
    private func google(_ ways: SignInWays) -> some View {
        Section {
            LabeledContent("Google") { Text(ways.hasGoogle ? "Linked" : "Not linked").foregroundStyle(Theme.ink2) }
            if app.config?.linksGoogle == true {
                if ways.hasGoogle {
                    Button("Unlink Google", role: .destructive) { isAskingUnlinkGoogle = true }
                        .foregroundStyle(ways.canUnlinkGoogle ? Theme.danger : Theme.ink3)
                        .disabled(!ways.canUnlinkGoogle || isWorking)
                        .confirmationDialog("Unlink Google?", isPresented: $isAskingUnlinkGoogle, titleVisibility: .visible) {
                            Button("Unlink", role: .destructive) { Task { await work(.google) { try await app.session.api.unlinkGoogle() } } }
                        } message: { Text("It will no longer be a way into this account. You can link it again here.") }
                } else {
                    Button("Link Google") { Task { await linkGoogle() } }.disabled(isWorking)
                }
            }
        } footer: {
            if app.config?.linksGoogle == true {
                if ways.hasGoogle, !ways.canUnlinkGoogle { Text("This is the only way into the account. Set a password first.") }
            } else if ways.hasGoogle {
                // Before 0.6.0 the server links Google by itself when a person signs in with the same email, and has no way to unlink it.
                Text("Google is linked to the email of the account and stays linked.")
            } else {
                Text("To link Google, sign out and choose Google with the same email address. It works for Gmail and Google Workspace addresses.")
            }
        }
    }

    private func link() async {
        await work(.apple) {
            guard let answer = try await app.platform.apple.signIn() else { return }
            try await app.session.api.linkApple(answer.credential)
        }
    }
    private func linkGoogle() async { await work(.google) { try await app.linkGoogle() } }
    private func work(_ service: SignInService, _ action: () async throws -> Void) async {
        isWorking = true
        failure = nil
        defer { isWorking = false }
        do {
            try await action()
            _ = try await app.session.refreshProfile()
        } catch {
            failure = service.failure(error)
        }
    }
}

/// A new password. Everyone else who is signed in with this account is signed out.
struct ProfilePasswordScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var draft = PasswordDraft()
    @State private var isWorking = false
    @State private var failure: String?

    private var needsCurrent: Bool { app.me?.hasPassword ?? true }

    var body: some View {
        Form {
            Section {
                if needsCurrent { SecureField("Current password", text: $draft.current).textContentType(.password) }
                SecureField("New password", text: $draft.new).textContentType(.newPassword)
                SecureField("Repeat the password", text: $draft.again).textContentType(.newPassword)
            } footer: {
                VStack(alignment: .leading, spacing: Space.s1) {
                    Text("At least 10 characters")
                    Text("Other devices will be signed out.")
                    if draft.isMismatch { Text("The passwords do not match").foregroundStyle(Theme.over) }
                    if let failure { Text(verbatim: failure).foregroundStyle(Theme.over) }
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .profileForm(needsCurrent ? "Change password" : "Set password")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }.disabled(!draft.canSave(needsCurrent: needsCurrent) || isWorking)
            }
        }
        .onChange(of: draft) { failure = nil }
    }
    private func save() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await app.session.api.changePassword(current: needsCurrent ? draft.current : nil, new: draft.new)
            // Not a failure of the password: the profile is read again later.
            _ = try? await app.session.refreshProfile()
            app.notice = UndoNotice(String(localized: "The password is saved"))
            dismiss()
        } catch {
            failure = (error as? APIError)?.code == .badCredentials ? String(localized: "The current password is wrong.") : ErrorText.optional(error)
            app.play(.failed)
        }
    }
}

/// When the consent was given, and how to take it back.
struct ProfileConsentScreen: View {
    @Environment(AppModel.self) private var app
    @State private var isAsking = false
    @State private var isWorking = false
    @State private var failure: String?

    var body: some View {
        Form {
            Section {
                if let date = app.me?.user.healthConsentAt {
                    LabeledContent("Given", value: ProfileDate.day(date, in: app.clock.timeZone))
                }
                Button("Withdraw consent", role: .destructive) { isAsking = true }
                    .foregroundStyle(Theme.danger)
                    .disabled(isWorking)
                    .confirmationDialog("Withdraw the consent?", isPresented: $isAsking, titleVisibility: .visible) {
                        Button("Withdraw consent", role: .destructive) { Task { await revoke() } }
                    } message: { explanation }
            } footer: {
                VStack(alignment: .leading, spacing: Space.s2) {
                    explanation
                    if let failure { Text(verbatim: failure).foregroundStyle(Theme.over) }
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .profileForm("Consent to health data")
    }
    private var explanation: Text {
        Text("The diary, the statistics and the connected AI will stop, and every AI will be disconnected. Nothing is erased: you can still export the data or delete the account. To keep a diary again, give the consent once more.")
    }
    private func revoke() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await app.session.revokeHealthConsent()
            app.router.sheet = nil
        } catch { failure = ErrorText.optional(error) }
    }
}

/// Deleting the account: what is lost, what can be taken along, and the word that has to be typed.
struct ProfileDeletionScreen: View {
    /// The same word in every language, as on the web.
    private static let word = "DELETE"
    @Environment(AppModel.self) private var app
    @State private var text = ""
    @State private var isWorking = false
    @State private var isRemoved = false
    @State private var failure: String?

    private var isConfirmed: Bool { text.trimmingCharacters(in: .whitespaces).uppercased() == Self.word }

    var body: some View {
        Form {
            Section {
                Text("The diary, weights, targets, recipes and photos are erased from the server at once and for good, and from backups after about two weeks.")
                Text("Connected AIs lose access. The account cannot be restored.")
            }
            Section {
                ExportDataRow()
            } footer: { Text("Take the data with you first. Photos are not in the file.") }
            if app.platform.health.isAvailable {
                Section {
                    Button("Remove what nutri has written to Health") { Task { await removeFromHealth() } }
                        .disabled(isWorking || isRemoved)
                } footer: {
                    if isRemoved {
                        Text("Removed from Apple Health.")
                    } else {
                        Text("Food and weight in Apple Health are not erased with the account.")
                    }
                }
            }
            Section {
                TextField("Type DELETE to confirm", text: $text, prompt: Text(verbatim: Self.word))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .frame(minHeight: Space.tap)
                Button(role: .destructive) { Task { await delete() } } label: {
                    HStack {
                        Text("Delete the account for good").font(Typo.button)
                        Spacer(minLength: 0)
                        if isWorking { ProgressView() }
                    }
                }
                .foregroundStyle(isConfirmed ? Theme.danger : Theme.ink3)
                .disabled(!isConfirmed || isWorking)
            } header: {
                Text("Type DELETE to confirm")
            } footer: {
                if let failure { Text(verbatim: failure).foregroundStyle(Theme.over) }
            }
        }
        .foregroundStyle(Theme.ink)
        .profileForm("Delete account")
    }
    private func delete() async {
        isWorking = true
        defer { isWorking = false }
        do { try await app.deleteAccount() } catch {
            failure = ErrorText.optional(error)
            app.play(.failed)
        }
    }
    private func removeFromHealth() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await app.removeFromHealth()
            isRemoved = true
        } catch { failure = ProfileHealthText.failure(error) }
    }
}

#Preview("Ways to sign in") { NavigationStack { ProfileSignInScreen() }.demo() }
#Preview("Deletion") { NavigationStack { ProfileDeletionScreen() }.demo() }
