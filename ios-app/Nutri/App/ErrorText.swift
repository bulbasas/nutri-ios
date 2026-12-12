import Foundation
import NutriKit

/// What went wrong, in the person's language: facts and what to do, without codes.
///
///     LoadFailure(reason: ErrorText.text(error)) { ... }
enum ErrorText {
    /// nil for a cancelled request: there is nothing to say.
    static func optional(_ error: any Error) -> String? { error is CancellationError ? nil : text(error) }

    static func text(_ error: any Error) -> String {
        guard let error = error as? APIError else { return String(localized: "Something went wrong. Please try again.") }
        return switch error.code {
        case .offline: String(localized: "No connection")
        case .noAnswer, .badResponse, .unavailable, .serverError: String(localized: "The server is not answering. Please try again later.")
        case .unauthorized, .tokenUnavailable: String(localized: "Please sign in again.")
        case .consentRequired, .consentIncomplete: String(localized: "All three confirmations are needed to keep a diary.")

        case .badCredentials: String(localized: "Wrong email or password")
        case .tooManyAttempts: String(localized: "Too many attempts. Try again in 15 minutes.")
        case .accountDisabled, .disabled: String(localized: "This account has been switched off by the owner of the service.")
        case .notInvited: String(localized: "This account has not been invited. Sign-in is by invitation.")
        case .emailUnverified: String(localized: "The email of this account is not verified. Verify it at Google or Apple, or sign in with your password.")
        case APIError.Code(rawValue: "account_exists"):
            String(localized: "This email already has a nutri account. Sign in the way you did before, for example with your password.")
        case .full: String(localized: "There are no places for new users right now. Please try later.")
        case .tooMany: String(localized: "Too many new accounts from this network. Try again in an hour.")
        case .expired: String(localized: "Sign-in was interrupted or has expired. Please try again.")
        case .failed: String(localized: "Could not sign in. Try again or sign in with your password.")
        case .linkExpired: String(localized: "This link has expired or was already used. Ask for a new one.")

        case .notFound: String(localized: "It is not there any more.")
        case APIError.Code(rawValue: "under_age"): String(localized: "nutri is for people of 18 or older")
        case .limitReached: String(localized: "The limit of the account is reached. Try again tomorrow.")
        case .rateLimited, .aiBusy: String(localized: "Too many requests. Try again in a minute.")
        case .tooLarge, .badImage: String(localized: "This photo cannot be used. Choose another one.")
        case .barcodeServiceDown: String(localized: "The product database is not answering. Please try again later.")
        case .aiDisabled, .aiBudget: String(localized: "The AI is not available now.")
        case .aiRefused, .aiUnreadable, .aiFailed: String(localized: "The AI could not read it. Try another photo or other words.")
        case .aiNotFood: String(localized: "No food was found in it.")
        // The server's own text is in English, but it says more than "something went wrong".
        default: error.message.isEmpty ? String(localized: "Something went wrong. Please try again.") : error.message
        }
    }
}
