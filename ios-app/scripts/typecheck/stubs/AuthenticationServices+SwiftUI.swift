// The button of AuthenticationServices for SwiftUI (there it is a cross-import overlay).
import SwiftUI
@MainActor @preconcurrency public struct SignInWithAppleButton: View {
    public struct Label: Sendable { public static let signIn = Label(), `continue` = Label(), signUp = Label() }
    public struct Style: Sendable { public static let black = Style(), white = Style(), whiteOutline = Style() }
    public init(_ label: Label = .signIn, onRequest: @escaping (ASAuthorizationAppleIDRequest) -> Void, onCompletion: @escaping (Result<ASAuthorization, any Error>) -> Void) {}
    public var body: Never { fatalError() }
}
extension View { public func signInWithAppleButtonStyle(_ style: SignInWithAppleButton.Style) -> some View { EmptyView() } }
