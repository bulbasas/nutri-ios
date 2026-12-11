import AuthenticationServices
import NutriKit
import SwiftUI

/// The first screen: what nutri is, a still life, the ways in.
struct SignInScreen: View {
    @Environment(AppModel.self) private var app
    @State private var isEmailOpen = false
    @State private var isWorking = false
    @State private var failure: String?
    @State private var page: ServicePage?

    var body: some View {
        GeometryReader { box in
            ScrollView {
                VStack(spacing: Space.s6) {
                    Spacer(minLength: Space.s5)
                    SignInHead()
                    Spacer(minLength: Space.s5)
                    ways
                    links
                }
                .padding(.horizontal, Space.s5)
                .padding(.bottom, Space.s3)
                .frame(maxWidth: .infinity, minHeight: box.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.bg)
        .sheet(isPresented: $isEmailOpen) { EmailSignInSheet() }
        .servicePage($page)
    }

    private var ways: some View {
        VStack(spacing: Space.s3) {
            if let failure {
                NoteBox(failure, isWarning: true)
            } else if app.phase == .expired {
                NoteBox(String(localized: "The session has ended. Please sign in again."))
            } else if app.config?.openSignup == false {
                Text("Sign-in is by invitation.").font(Typo.rowSub).foregroundStyle(Theme.ink2)
            }
            OutsideButtons(hasApple: app.config?.apple ?? true, hasGoogle: GoogleOffer.isShown(app.config), apple: appleAnswered, google: google)
            Button { isEmailOpen = true } label: {
                Text("Sign in with email")
                    .font(Typo.button)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: Space.tap)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("email")
        }
        .disabled(isWorking)
        .overlay { if isWorking { ProgressView() } }
    }

    private var links: some View {
        // Three words in a row, or one under the other when the text is large.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s4) { linkButtons }
            // Large text.
            VStack(spacing: 0) { linkButtons }
        }
        .font(Typo.micro)
        .foregroundStyle(Theme.ink2)
    }
    @ViewBuilder
    private var linkButtons: some View {
        link("Privacy", .privacy)
        link("Terms", .terms)
        link("Data sources", .sources)
    }
    private func link(_ title: LocalizedStringKey, _ target: ServicePage) -> some View {
        Button { page = target } label: {
            Text(title).underline().frame(minHeight: Space.tap).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func appleAnswered(_ answer: Result<ASAuthorization, any Error>, _ nonce: AppleNonce) {
        enter { if let result = try AppleSignIn.result(of: answer, nonce: nonce) { try await app.signIn(result) } }
    }
    private func google() { enter { try await app.signInWithGoogle() } }

    private func enter(_ work: @escaping () async throws -> Void) {
        failure = nil
        isWorking = true
        Task {
            defer { isWorking = false }
            do { try await work() } catch {
                guard let text = SignInText.failure(error) else { return }
                failure = text
                app.play(.failed)
            }
        }
    }
}

enum SignInText {
    /// nil: there is nothing to say. What Apple and the system's sheet throw has no words for a person.
    static func failure(_ error: any Error) -> String? {
        if error is CancellationError { return nil }
        guard error is APIError else { return String(localized: "Could not sign in. Try again or sign in with your password.") }
        return ErrorText.text(error)
    }
}

/// The icon, the name, one sentence and a still life of good food.
struct SignInHead: View {
    @ScaledMetric(relativeTo: .largeTitle) private var icon: CGFloat = 72
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: Space.s4) {
            Image("appGlyph")
                .resizable()
                .scaledToFit()
                .frame(width: min(icon, 120), height: min(icon, 120))
                .clipShape(RoundedRectangle(cornerRadius: min(icon, 120) * 0.2237, style: .continuous))
                .accessibilityHidden(true)
            Text(verbatim: "nutri")
                .font(Typo.screenTitle)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("The food diary you and your AI keep together. Free, without ads.")
                .font(Typo.rowTitle)
                .foregroundStyle(Theme.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // Decoration. Its ground is the background of the light look; in the dark the round corners make a picture of it.
            if !typeSize.isAccessibilitySize {
                Image(decorative: "welcome")
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .frame(maxWidth: 375)
                    .accessibilityIgnoresInvertColors()
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// "Continue with Apple" and "Continue with Google": the same size, the same shape, the same weight of the words. Apple's own button draws its
/// words at 43 % of the height, so ours does the same, and both grow with the text size through the height.
private struct OutsideButtons: View {
    let hasApple: Bool
    let hasGoogle: Bool
    let apple: (Result<ASAuthorization, any Error>, AppleNonce) -> Void
    let google: () -> Void
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .title3) private var scaled: CGFloat = 50
    @State private var nonce = AppleNonce()

    private var height: CGFloat { min(max(scaled, 50), 76) }

    var body: some View {
        VStack(spacing: Space.s3) {
            if hasApple { appleButton }
            if hasGoogle { googleButton }
        }
        // Apple's button is not made wider than this.
        .frame(maxWidth: 375)
    }

    private var appleButton: some View {
        SignInWithAppleButton(.continue) { request in
            nonce = AppleNonce()
            AppleSignIn.prepare(request, nonce: nonce)
        } onCompletion: { apple($0, nonce) }
            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
            // The button keeps its first style otherwise.
            .id(scheme)
            .frame(height: height)
            .clipShape(Capsule())
    }

    private var googleButton: some View {
        Button(action: google) {
            HStack(spacing: Space.s2) {
                Image("googleG")
                    .resizable()
                    .scaledToFit()
                    .frame(width: height * 0.36, height: height * 0.36)
                    .accessibilityHidden(true)
                Text("Continue with Google")
                    .font(.system(size: height * 0.4, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Space.s4)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(Theme.surface, in: Capsule())
            .overlay { Capsule().strokeBorder(Theme.ink3, lineWidth: Rule.hair) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("google")
    }
}

enum GoogleOffer {
    #if DEBUG
    static let isRelease = false
    #else
    static let isRelease = true
    #endif
    /// A build for TestFlight testers (GOOGLE_WITHOUT_APPLE in project.yml): Apple does not review it for internal testers. Never in a build for
    /// the App Store.
    static let isTestBuild = (Bundle.main.object(forInfoDictionaryKey: "NutriGoogleWithoutApple") as? String) == "YES"
    /// App Store Review Guidelines, 4.8: an app that offers Google has to offer an equal way that keeps the email private, here "Sign in with
    /// Apple". While the server does not take Apple, the released app has only the email. A developer and a tester still see Google.
    static func isShown(_ config: ServerConfig?, isRelease: Bool = isRelease, isTestBuild: Bool = isTestBuild) -> Bool {
        guard let config else { return true }
        return config.google && (config.apple || !isRelease || isTestBuild)
    }
}

/// Instead of everything when the server does not work with this version any more.
struct UpdateRequiredScreen: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        GeometryReader { box in
            ScrollView {
                VStack(spacing: Space.s6) {
                    Spacer(minLength: Space.s5)
                    SignInHead()
                    VStack(spacing: Space.s2) {
                        Text("This version is no longer supported")
                            .font(Typo.section)
                            .foregroundStyle(Theme.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text("The diary is safe in the account. Update nutri to go on.")
                            .font(Typo.rowSub)
                            .foregroundStyle(Theme.ink2)
                    }
                    .multilineTextAlignment(.center)
                    Spacer(minLength: Space.s5)
                    Button("Update") { openURL(SystemLinks.appStore) }
                        .buttonStyle(.capsule(.action))
                        .accessibilityIdentifier("update")
                }
                .padding(Space.s5)
                .frame(maxWidth: .infinity, minHeight: box.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.bg)
    }
}

extension SystemLinks {
    /// The app's page in the App Store. Its number is known only after the app is registered (APP_STORE_ID in project.yml); until then the
    /// updates of the store open.
    static var appStore: URL {
        let id = Bundle.main.object(forInfoDictionaryKey: "AppStoreID") as? String ?? ""
        let page = id.isEmpty || !id.allSatisfy(\.isNumber) ? nil : URL(string: "itms-apps://apps.apple.com/app/id" + id)
        return page ?? URL(string: "itms-apps://apps.apple.com/updates")!
    }
}

#Preview("Sign in") { SignInScreen().demo(.signedOut) }
#Preview("Old version") { UpdateRequiredScreen() }
