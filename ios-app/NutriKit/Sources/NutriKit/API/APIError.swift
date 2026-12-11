import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Why a request failed. `code` is the server's own code where it answered, otherwise one of the connection codes.
public struct APIError: Error, Hashable, Sendable, Codable {
    public struct Code: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        // No answer.
        /// The request never left the phone (no network, no route): nothing happened on the server.
        public static let offline = Code(rawValue: "offline")
        /// The connection broke or timed out: the server may have done what was asked.
        public static let noAnswer = Code(rawValue: "no_answer")
        /// An answer that is not from our server (a hotel Wi-Fi page) or that cannot be read.
        public static let badResponse = Code(rawValue: "bad_response")
        /// The session token could not be read from the Keychain now (locked phone). Try again later; this is not a sign-out.
        public static let tokenUnavailable = Code(rawValue: "token_unavailable")

        // Session and consent.
        public static let unauthorized = Code(rawValue: "unauthorized")
        public static let consentRequired = Code(rawValue: "consent_required")
        public static let consentIncomplete = Code(rawValue: "consent_incomplete")

        // Sign-in. The first eight come from Google and Apple sign-in alike.
        public static let notInvited = Code(rawValue: "not_invited")
        /// This email already has an account with another way in, and Google or Apple does not vouch for the address. Trying again does not
        /// help: the person signs in the way they did before.
        public static let accountExists = Code(rawValue: "account_exists")
        public static let emailUnverified = Code(rawValue: "email_unverified")
        public static let expired = Code(rawValue: "expired")
        public static let failed = Code(rawValue: "failed")
        public static let full = Code(rawValue: "full")
        public static let tooMany = Code(rawValue: "too_many")
        public static let disabled = Code(rawValue: "disabled")
        public static let badCredentials = Code(rawValue: "bad_credentials")
        public static let accountDisabled = Code(rawValue: "account_disabled")
        public static let tooManyAttempts = Code(rawValue: "too_many_attempts")
        public static let linkExpired = Code(rawValue: "link_expired")

        // Linking Apple and Google to the open account.
        /// This Apple or Google belongs to another account of the service.
        public static let appleTaken = Code(rawValue: "apple_taken")
        public static let googleTaken = Code(rawValue: "google_taken")
        /// The account has another Apple or Google already.
        public static let alreadyLinked = Code(rawValue: "already_linked")
        public static let lastSignIn = Code(rawValue: "last_sign_in")

        // The diary.
        public static let badRequest = Code(rawValue: "bad_request")
        public static let validation = Code(rawValue: "validation")
        public static let notFound = Code(rawValue: "not_found")
        /// The id made on the phone is taken (409).
        public static let idTaken = Code(rawValue: "id_taken")
        /// A daily or total limit of the account (429): trying again at once does not help.
        public static let limitReached = Code(rawValue: "limit_reached")
        public static let rateLimited = Code(rawValue: "rate_limited")
        public static let copyOntoItself = Code(rawValue: "copy_onto_itself")
        public static let tooManyKeys = Code(rawValue: "too_many_keys")
        public static let tooLarge = Code(rawValue: "too_large")
        public static let badImage = Code(rawValue: "bad_image")
        /// Open Food Facts did not answer (502).
        public static let barcodeServiceDown = Code(rawValue: "off_unavailable")

        // The server's AI.
        public static let aiDisabled = Code(rawValue: "ai_disabled")
        public static let aiBudget = Code(rawValue: "ai_budget")
        public static let aiBusy = Code(rawValue: "ai_busy")
        public static let aiRefused = Code(rawValue: "ai_refused")
        public static let aiUnreadable = Code(rawValue: "ai_unreadable")
        public static let aiNotFood = Code(rawValue: "ai_not_food")
        public static let aiFailed = Code(rawValue: "ai_failed")

        /// The server is restarting or overloaded (5xx without an answer of our own).
        public static let unavailable = Code(rawValue: "unavailable")
        public static let serverError = Code(rawValue: "internal")
    }

    /// 0: there was no answer.
    public var status: Int
    public var code: Code
    /// The server's text in English. For the log and for codes the app has no text of its own for.
    public var message: String

    public init(status: Int = 0, code: Code, message: String = "") { self.status = status; self.code = code; self.message = message }

    /// "No connection" for the person: there was no usable answer.
    public var isConnection: Bool { [.offline, .noAnswer, .badResponse, .unavailable].contains(code) }

    /// Turns whatever the transport threw into an APIError. A cancelled request stays a CancellationError.
    static func from(_ error: Error) -> Error {
        if error is CancellationError || error is APIError { return error }
        guard let e = error as? URLError else { return APIError(code: .noAnswer, message: String(describing: type(of: error))) }
        switch e.code {
        case .cancelled: return CancellationError()
        case .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff, .callIsActive:
            return APIError(code: .offline)
        default: return APIError(code: .noAnswer, message: "URLError \(e.code.rawValue)")
        }
    }

    /// The error of an answer that is not 2xx.
    static func from(_ response: HTTPResponse) -> APIError {
        struct Body: Decodable { var error: String?; var message: String? }
        let b = try? JSONDecoder().decode(Body.self, from: response.body)
        if let code = b?.error, !code.isEmpty { return APIError(status: response.status, code: Code(rawValue: code), message: b?.message ?? "") }
        // Not our API: nginx in front of it, or something on the way (a Wi-Fi sign-in page). Such an answer proves nothing about the request,
        // so it must not sign the person out or count as "this entry does not exist".
        let code: Code = switch response.status {
        case 413: .tooLarge
        case 429: .rateLimited
        case 500...: .unavailable
        default: .badResponse
        }
        return APIError(status: response.status, code: code)
    }
}
