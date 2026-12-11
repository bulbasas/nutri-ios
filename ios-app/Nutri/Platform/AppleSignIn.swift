import AuthenticationServices
import NutriKit
import UIKit

struct AppleSignInResult: Sendable {
    /// For `APIClient.signInWithApple` and `linkApple`. Use it at once: the server takes a token only once and Apple's code lives 5 minutes.
    var credential: AppleCredential
    /// Apple's id of the person, for `AppleAccount`.
    var userID: String
}

enum AppleSignInFailure: Error { case noIdentityToken }

protocol AppleSigningIn: Sendable {
    /// Shows Apple's sheet. nil: the person closed it.
    @MainActor func signIn() async throws -> AppleSignInResult?
    /// An element means: the person has stopped using Apple ID with nutri, sign out now. Looks once at the start and again whenever iOS
    /// says so; nothing comes for people who signed in another way. Listen for as long as the app runs.
    func revocations() -> AsyncStream<Void>
}

struct AppleSignIn: AppleSigningIn {
    @MainActor func signIn() async throws -> AppleSignInResult? {
        let nonce = AppleNonce()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        Self.prepare(request, nonce: nonce)
        return try await AppleSheet().show(request, nonce: nonce)
    }

    func revocations() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let (checks, check) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
            // Only read once more, to remove it.
            nonisolated(unsafe) let observer = NotificationCenter.default.addObserver(
                forName: ASAuthorizationAppleIDProvider.credentialRevokedNotification, object: nil, queue: nil) { _ in check.yield() }
            // The notification does not say whose account it is, and it does not come for what happened while the app was closed:
            // the answer is always the state of the remembered account.
            let task = Task { for await _ in checks where await AppleAccount.isRevoked() { continuation.yield() } }
            check.yield()
            continuation.onTermination = { _ in
                NotificationCenter.default.removeObserver(observer)
                task.cancel()
            }
        }
    }

    // The same two steps for SwiftUI's SignInWithAppleButton: `prepare` in onRequest, `result` in onCompletion.
    // Make a new nonce for every press and keep it between the two.

    /// Only the email is asked for: the diary does not need a name.
    static func prepare(_ request: ASAuthorizationAppleIDRequest, nonce: AppleNonce) {
        request.requestedScopes = [.email]
        request.nonce = nonce.hashed
    }
    /// nil: the person closed the sheet.
    static func result(of answer: Result<ASAuthorization, any Error>, nonce: AppleNonce) throws -> AppleSignInResult? {
        switch answer {
        case .failure(let error as ASAuthorizationError) where error.code == .canceled: return nil
        case .failure(let error): throw error
        case .success(let authorization):
            guard let id = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let credential = AppleCredential(identityToken: id.identityToken, nonce: nonce, authorizationCode: id.authorizationCode)
            else { throw AppleSignInFailure.noIdentityToken }
            return AppleSignInResult(credential: credential, userID: id.user)
        }
    }
}

/// One showing of the sheet. The controller keeps its delegate weakly; this object lives as long as `show` is awaited.
@MainActor
private final class AppleSheet: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<AppleSignInResult?, any Error>?
    private var controller: ASAuthorizationController?
    private var nonce = AppleNonce()

    func show(_ request: ASAuthorizationAppleIDRequest, nonce: AppleNonce) async throws -> AppleSignInResult? {
        self.nonce = nonce
        return try await withCheckedThrowingContinuation {
            continuation = $0
            let c = ASAuthorizationController(authorizationRequests: [request])
            c.delegate = self
            c.presentationContextProvider = self
            controller = c
            c.performRequests()
        }
    }
    private func finish(_ answer: Result<ASAuthorization, any Error>) {
        continuation?.resume(with: Result { try AppleSignIn.result(of: answer, nonce: nonce) })
        continuation = nil
        controller = nil
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        finish(.success(authorization))
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) { finish(.failure(error)) }
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { ActiveWindow.current }
}

/// The Apple account the person signed in with. Not kept for an account linked later in the profile: losing that link is not a sign-out.
enum AppleAccount {
    private static let item = KeychainItem(service: SessionKeychain.service, account: "apple-user")

    static func remember(_ userID: String) throws { try item.write(userID) }
    /// On sign-out, account deletion and sign-in by another way.
    static func forget() throws { try item.remove() }

    /// True when the person has stopped using Apple ID with the app (Settings > Apple Account > Sign in with Apple): then sign out.
    /// Any doubt (no network, a locked phone) is false. The app listens to `AppleSigningIn.revocations()` instead of asking here.
    static func isRevoked() async -> Bool {
        guard let userID = try? item.read() else { return false }
        return await withCheckedContinuation { continuation in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: userID) { state, _ in continuation.resume(returning: state == .revoked) }
        }
    }
}

/// The window the system sheets hang on.
enum ActiveWindow {
    @MainActor static var current: UIWindow {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return UIWindow() }
        return scene.keyWindow ?? scene.windows.first ?? UIWindow(windowScene: scene)
    }
}

/// For previews and tests.
struct AppleSignInStandIn: AppleSigningIn {
    var result: Result<AppleSignInResult?, any Error> = .success(nil)
    @MainActor func signIn() async throws -> AppleSignInResult? { try result.get() }
    func revocations() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
}
