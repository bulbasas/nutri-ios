import Foundation
import NutriKit
import Security

/// One text in the Keychain: readable after the first unlock (the background refresh needs it), never synced and not restored on another phone.
struct KeychainItem: Sendable {
    enum Failure: Error, Equatable {
        /// The phone has not been unlocked since it was switched on. Not the same as "there is no value".
        case locked
        case unreadable
        case status(OSStatus)

        init(_ status: OSStatus) { self = status == errSecInteractionNotAllowed ? .locked : .status(status) }
    }

    let service: String
    let account: String

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    /// nil only when there is no value.
    func read() throws -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw Failure(status) }
        guard let data = found as? Data, let text = String(data: data, encoding: .utf8) else { throw Failure.unreadable }
        return text
    }

    func write(_ text: String) throws {
        let values: [String: Any] = [kSecValueData as String: Data(text.utf8),
                                     kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(query.merging(values) { $1 } as CFDictionary, nil) }
        guard status == errSecSuccess else { throw Failure(status) }
    }

    func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status) }
    }
}

/// The session token. The widgets do not need it: they only show the last snapshot.
struct SessionKeychain: TokenStore {
    static let service = "lt.impulsera.nutri.session"
    private let item: KeychainItem

    init(service: String = SessionKeychain.service) { item = KeychainItem(service: service, account: "token") }

    func token() async throws -> String? { try item.read() }
    func setToken(_ token: String?) async throws {
        if let token { try item.write(token) } else { try item.remove() }
    }

    /// The Keychain survives the deletion of the app, the settings do not. Without this a reinstalled app would open signed in.
    /// Call once at launch, before the session is restored. On a phone that was not unlocked yet it changes nothing:
    /// the settings cannot be read then either and would look like a fresh install.
    func forgetAfterReinstall(_ settings: UserDefaults = .standard) {
        let mark = "session.installed"
        guard !settings.bool(forKey: mark) else { return }
        do {
            if try item.read() != nil { try item.remove() }
            try AppleAccount.forget()
            settings.set(true, forKey: mark)
        } catch {}
    }
}
