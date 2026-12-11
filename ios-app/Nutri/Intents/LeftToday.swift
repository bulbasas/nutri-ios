import AppIntents
import Foundation

/// "What is left today": the answer comes from the last snapshot, without the network and without opening the app.
struct LeftToday: AppIntent {
    static let title: LocalizedStringResource = "What is left today"
    // App Store Connect refuses an intent description that names the device (ITMS-90626).
    static let description: IntentDescription? = IntentDescription(
        "Says how many calories are left today, or that it is not known. Takes the last data nutri has saved.")
    /// What a person has eaten is not for whoever picks up a locked phone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    func perform() async throws -> some IntentResult & ProvidesDialog {
        // The sentence is translated already. No number is returned for other actions: without "at most" it would be a different answer.
        let face = DiaryFace(StorageFolders.snapshots()?.load(), at: Date())
        return .result(dialog: IntentDialog(LocalizedStringResource(stringLiteral: face.spoken)))
    }
}
