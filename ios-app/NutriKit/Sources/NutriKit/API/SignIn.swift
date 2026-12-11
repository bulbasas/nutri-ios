import Foundation

/// The proof key of one sign-in through the browser (RFC 7636, S256): the challenge goes out with the start, the verifier stays in the app
/// and is needed to swap the code, so a code caught by another app is useless.
public struct PKCE: Hashable, Sendable {
    public let verifier: String
    public let challenge: String
    public init() { self.init(verifier: RandomToken.make()) }
    init(verifier: String) {
        self.verifier = verifier
        challenge = Base64URL.encode(SHA256Digest.hash(verifier))
    }
}

/// One Sign in with Apple: `hashed` goes into ASAuthorizationAppleIDRequest.nonce, `raw` to our server, which compares them.
public struct AppleNonce: Hashable, Sendable {
    public let raw: String
    public let hashed: String
    public init() { self.init(raw: RandomToken.make()) }
    init(raw: String) { self.raw = raw; hashed = SHA256Digest.hex(raw) }
}

/// What ASAuthorizationAppleIDCredential gives, for our server.
public struct AppleCredential: Hashable, Sendable {
    public var identityToken: String
    public var nonce: String
    /// Lets the server revoke the tokens at Apple when the account is deleted.
    public var authorizationCode: String?
    public init(identityToken: String, nonce: AppleNonce, authorizationCode: String?) {
        self.identityToken = identityToken; self.nonce = nonce.raw; self.authorizationCode = authorizationCode
    }
    /// `identityToken` and `authorizationCode` as ASAuthorizationAppleIDCredential has them; nil without a readable token.
    public init?(identityToken: Data?, nonce: AppleNonce, authorizationCode: Data?) {
        guard let token = identityToken.flatMap({ String(data: $0, encoding: .utf8) }), !token.isEmpty else { return nil }
        self.init(identityToken: token, nonce: nonce, authorizationCode: authorizationCode.flatMap { String(data: $0, encoding: .utf8) })
    }
    var body: JSONValue {
        var o: [String: JSONValue] = ["identity_token": .string(identityToken), "nonce": .string(nonce)]
        if let c = authorizationCode, !c.isEmpty { o["authorization_code"] = .string(c) }
        return .object(o)
    }
}

/// What the browser brings back from Google: nutri://auth?login=<code> or ?login_error=<reason> after a sign-in, ?google_link=<code> or
/// ?link_error=<reason> after linking Google to the open account.
public enum AuthCallback: Hashable, Sendable {
    public static let scheme = "nutri"

    case code(String)
    case refused(APIError.Code)
    /// The person pressed Cancel at Google.
    case cancelled

    public enum Purpose: Sendable { case signIn, link }

    /// nil: the link is not an answer of the sign-in page. The code of one purpose is nothing for the other.
    public init?(_ url: URL, for purpose: Purpose = .signIn) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false), c.scheme?.lowercased() == Self.scheme, c.host?.lowercased() == "auth"
        else { return nil }
        func value(_ name: String) -> String? { c.queryItems?.first { $0.name == name }?.value.flatMap { $0.isEmpty ? nil : $0 } }
        if let code = value(purpose == .link ? "google_link" : "login") { self = .code(code) }
        else if let reason = value(purpose == .link ? "link_error" : "login_error") { self = .refused(APIError.Code(rawValue: reason)) }
        else { self = .cancelled }
    }
}

/// Links of the service the app opens itself: https://<host>/welcome?token=... and https://<host>/recipes/<id>.
public enum AppLink: Hashable, Sendable {
    case welcome(token: String)
    case recipe(id: String)

    public init?(_ url: URL, host: String?) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false), c.scheme?.lowercased() == "https", let host,
              c.host?.lowercased() == host.lowercased() else { return nil }
        let path = c.path.split(separator: "/").map(String.init)
        if path == ["welcome"], let t = c.queryItems?.first(where: { $0.name == "token" })?.value, !t.isEmpty { self = .welcome(token: t) }
        else if path.count == 2, path[0] == "recipes", UUID(uuidString: path[1]) != nil { self = .recipe(id: path[1].lowercased()) }
        else { return nil }
    }
}
