// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import UIKit
public typealias ASPresentationAnchor = UIWindow
public protocol ASAuthorizationCredential: NSObjectProtocol {}
open class ASAuthorization: NSObject { public struct Scope: Hashable, Sendable { public static let email = Scope() }; public var credential: any ASAuthorizationCredential { fatalError() } }
open class ASAuthorizationRequest: NSObject {}
open class ASAuthorizationOpenIDRequest: ASAuthorizationRequest { public var requestedScopes: [ASAuthorization.Scope]?; public var nonce: String? }
open class ASAuthorizationAppleIDRequest: ASAuthorizationOpenIDRequest {}
open class ASAuthorizationAppleIDCredential: NSObject, ASAuthorizationCredential { public var identityToken: Data? { nil }; public var authorizationCode: Data? { nil }; public var user: String { "" } }
open class ASAuthorizationAppleIDProvider: NSObject {
    public class var credentialRevokedNotification: NSNotification.Name { NSNotification.Name("ASAuthorizationAppleIDCredentialRevokedNotification") }
    public enum CredentialState: Int, Sendable { case revoked, authorized, notFound, transferred }
    public func createRequest() -> ASAuthorizationAppleIDRequest { ASAuthorizationAppleIDRequest() }
    public func getCredentialState(forUserID: String, completion: @escaping @Sendable (CredentialState, (any Error)?) -> Void) {}
}
public struct ASAuthorizationError: Error { public enum Code: Int, Sendable { case unknown = 1000, canceled, invalidResponse, notHandled, failed, notInteractive }; public var code: Code { .unknown } }
@MainActor public protocol ASAuthorizationControllerDelegate: NSObjectProtocol {
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization)
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error)
}
@MainActor public protocol ASAuthorizationControllerPresentationContextProviding: NSObjectProtocol { func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor }
@MainActor open class ASAuthorizationController: NSObject {
    public init(authorizationRequests: [ASAuthorizationRequest]) { super.init() }
    public weak var delegate: (any ASAuthorizationControllerDelegate)?
    public weak var presentationContextProvider: (any ASAuthorizationControllerPresentationContextProviding)?
    public func performRequests() {}
}
public struct ASWebAuthenticationSessionError: Error { public enum Code: Int, Sendable { case canceledLogin = 1, presentationContextNotProvided, presentationContextInvalid }; public var code: Code { .canceledLogin } }
@MainActor public protocol ASWebAuthenticationPresentationContextProviding: NSObjectProtocol { func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor }
@MainActor open class ASWebAuthenticationSession: NSObject {
    public struct Callback: Sendable { public static func customScheme(_ s: String) -> Callback { Callback() } }
    public init(url: URL, callback: Callback, completionHandler: @escaping (URL?, (any Error)?) -> Void) { super.init() }
    public weak var presentationContextProvider: (any ASWebAuthenticationPresentationContextProviding)?
    @discardableResult public func start() -> Bool { false }
}
