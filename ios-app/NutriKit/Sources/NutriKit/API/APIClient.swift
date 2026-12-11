import Foundation

/// What the server learns about the app: versions only, no name, device name or identifier of the person.
public struct AppInfo: Hashable, Sendable {
    /// CFBundleShortVersionString, for example "1.0.0".
    public var version: String
    public var build: String
    /// For example "iOS 17.4".
    public var system: String
    public init(version: String, build: String, system: String) { self.version = version; self.build = build; self.system = system }

    public var userAgent: String {
        func safe(_ s: String) -> String { String(s.filter { $0.isASCII && ($0.isLetter || $0.isNumber || ". _-".contains($0)) }.prefix(40)) }
        return "nutri-ios/\(safe(version)) (build \(safe(build)); \(safe(system)))"
    }
}

/// The server's REST API (/api/v1). A value: copy it freely.
///
/// Only reading (GET) is repeated by itself after a broken connection. Writes are never repeated here: the offline queue does it,
/// with ids made on the phone.
public struct APIClient: Sendable {
    public struct Configuration: Sendable {
        /// The address of the service, for example https://example.org: without /api/v1.
        public var baseURL: URL
        public var app: AppInfo
        /// The language of a new account and of nothing else; the profile keeps its own.
        public var language: AppLanguage
        public var timeout: TimeInterval
        /// Pauses before the second, third ... try of a GET.
        public var retryDelays: [TimeInterval]

        public init(baseURL: URL, app: AppInfo, language: AppLanguage = .en, timeout: TimeInterval = 20, retryDelays: [TimeInterval] = [0.4, 1.2]) {
            self.baseURL = baseURL; self.app = app; self.language = language; self.timeout = timeout; self.retryDelays = retryDelays
        }
    }

    public let configuration: Configuration
    let transport: HTTPTransport
    let tokens: TokenStore
    /// Called when the server refuses the session (`unauthorized`, with the token that was refused) or asks for consent.
    let onRefusal: (@Sendable (APIError, _ token: String) async -> Void)?
    let sleep: @Sendable (TimeInterval) async throws -> Void

    public init(configuration: Configuration, transport: HTTPTransport = URLSessionTransport(), tokens: TokenStore,
                onRefusal: (@Sendable (APIError, _ token: String) async -> Void)? = nil,
                sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }) {
        self.configuration = configuration; self.transport = transport; self.tokens = tokens; self.onRefusal = onRefusal; self.sleep = sleep
    }

    enum Body {
        case none, json(JSONValue), form(MultipartForm)
    }

    func url(_ path: String, _ query: [(String, String)] = []) -> URL {
        var s = configuration.baseURL.absoluteString
        while s.hasSuffix("/") { s.removeLast() }
        s += "/api/v1" + path
        if !query.isEmpty { s += "?" + query.map { "\(Self.escape($0.0))=\(Self.escape($0.1))" }.joined(separator: "&") }
        return URL(string: s) ?? configuration.baseURL
    }
    /// Only unreserved characters stay: "&", "+" and "/" in a name or an id never change the address.
    static func escape(_ s: String) -> String {
        s.utf8.map { b in
            let c = Character(UnicodeScalar(b))
            if b < 128, c.isLetter || c.isNumber || "-._~".contains(c) { return String(c) }
            let h = String(b, radix: 16, uppercase: true)
            return "%" + (h.count == 1 ? "0" + h : h)
        }.joined()
    }

    /// Sends and returns the raw 2xx answer. `auth: false` only for what works before sign-in.
    func data(_ method: String, _ path: String, query: [(String, String)] = [], body: Body = .none, auth: Bool = true,
              timeout: TimeInterval? = nil) async throws -> HTTPResponse {
        var r = HTTPRequest(method: method, url: url(path, query), timeout: timeout ?? configuration.timeout)
        r.headers = ["Accept": "application/json", "User-Agent": configuration.app.userAgent, "Accept-Language": configuration.language.rawValue]
        switch body {
        case .none: break
        case .json(let v):
            let e = JSONEncoder()
            e.outputFormatting = [.sortedKeys]
            r.body = try e.encode(v)
            r.headers["Content-Type"] = "application/json"
        case .form(let f):
            r.body = f.body
            r.headers["Content-Type"] = f.contentType
        }
        var sent = ""
        if auth {
            let token: String?
            do { token = try await tokens.token() } catch { throw APIError(code: .tokenUnavailable, message: String(describing: type(of: error))) }
            guard let token, !token.isEmpty else { throw APIError(status: 401, code: .unauthorized, message: "Not signed in") }
            r.headers["Authorization"] = "Bearer \(token)"
            sent = token
        }
        var delays = method == "GET" ? configuration.retryDelays[...] : []
        while true {
            let error: APIError
            do {
                let answer = try await transport.send(r)
                if (200..<300).contains(answer.status) { return answer }
                error = APIError.from(answer)
            } catch let thrown {
                let known = APIError.from(thrown)
                guard let e = known as? APIError else { throw known }
                error = e
            }
            // Offline is certain and quick to say; an answer of our server will not change either.
            if error.code == .noAnswer || error.code == .unavailable, let pause = delays.popFirst() {
                try await sleep(pause)
                continue
            }
            if auth, error.code == .unauthorized || error.code == .consentRequired { await onRefusal?(error, sent) }
            throw error
        }
    }

    func send<T: Decodable>(_ method: String, _ path: String, query: [(String, String)] = [], body: Body = .none, auth: Bool = true,
                            timeout: TimeInterval? = nil, as type: T.Type = T.self) async throws -> T {
        let r = try await data(method, path, query: query, body: body, auth: auth, timeout: timeout)
        do { return try JSONDecoder().decode(T.self, from: r.body) } catch {
            throw APIError(status: r.status, code: .badResponse, message: "\(method) \(path.split(separator: "/").first ?? ""): \(Self.reason(error))")
        }
    }
    func run(_ method: String, _ path: String, body: Body = .none, auth: Bool = true) async throws {
        _ = try await data(method, path, body: body, auth: auth)
    }

    /// Where the decoding failed, without the values: they are health data and messages end up in logs.
    private static func reason(_ error: Error) -> String {
        guard let e = error as? DecodingError else { return "unreadable" }
        let context: DecodingError.Context
        switch e {
        case .keyNotFound(let key, let c): return "no \((c.codingPath + [key]).map(\.stringValue).joined(separator: "."))"
        case .typeMismatch(_, let c), .valueNotFound(_, let c), .dataCorrupted(let c): context = c
        @unknown default: return "unreadable"
        }
        return "bad \(context.codingPath.map(\.stringValue).joined(separator: "."))"
    }
}
