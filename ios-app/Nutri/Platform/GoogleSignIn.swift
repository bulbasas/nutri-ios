import AuthenticationServices
import NutriKit

protocol GoogleSigningIn: Sendable {
    /// Opens our sign-in page (`NutriSession.beginGoogleSignIn()`) in the system browser sheet and returns the `nutri://auth...` address for
    /// `NutriSession.finishGoogleSignIn(callback:)`, which also knows the refusals and "Cancel" pressed at Google.
    /// nil: the person closed the sheet. Our server gives the attempt 10 minutes and the code in the answer 2 minutes.
    @MainActor func open(_ page: URL) async throws -> URL?
}

enum GoogleSignInFailure: Error { case notStarted }

struct GoogleSignIn: GoogleSigningIn {
    @MainActor func open(_ page: URL) async throws -> URL? {
        do { return try await BrowserSheet().open(page) } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin { return nil }
    }
}

/// One showing of the sheet. It shares cookies with Safari, so a person signed in to Google there only picks the account.
@MainActor
private final class BrowserSheet: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func open(_ page: URL) async throws -> URL {
        defer { session = nil }
        return try await withCheckedThrowingContinuation { continuation in
            let once = Once(continuation)
            let s = ASWebAuthenticationSession(url: page, callback: .customScheme(AuthCallback.scheme)) { @Sendable url, error in
                once.resume(with: url.map { .success($0) } ?? .failure(error ?? GoogleSignInFailure.notStarted))
            }
            s.presentationContextProvider = self
            session = s
            if !s.start() { once.resume(with: .failure(GoogleSignInFailure.notStarted)) }
        }
    }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { ActiveWindow.current }
}

/// The session may both refuse to start and call its completion, on any thread: only the first answer counts.
private final class Once<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, any Error>?

    init(_ continuation: CheckedContinuation<Value, any Error>) { self.continuation = continuation }
    func resume(with result: Result<Value, any Error>) {
        lock.lock()
        let first = continuation
        continuation = nil
        lock.unlock()
        first?.resume(with: result)
    }
}

/// For previews and tests.
struct GoogleSignInStandIn: GoogleSigningIn {
    var answer: URL?
    @MainActor func open(_ page: URL) async throws -> URL? { answer }
}
