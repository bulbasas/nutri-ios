import Foundation

// What only the iPhone can do. The app implements these; the package and its tests use simple stand-ins.

/// The session token: Keychain in the app (AfterFirstUnlockThisDeviceOnly). Throw when the Keychain cannot be read right now
/// (a locked phone): that is not a sign-out. Return nil only when there is no token.
public protocol TokenStore: Sendable {
    func token() async throws -> String?
    /// nil removes the token.
    func setToken(_ token: String?) async throws
}

/// For previews and tests.
public actor MemoryTokenStore: TokenStore {
    private var value: String?
    public init(_ token: String? = nil) { value = token }
    public func token() -> String? { value }
    public func setToken(_ token: String?) { value = token }
}
