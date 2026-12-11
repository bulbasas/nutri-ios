import Foundation

public enum SessionState: Hashable, Sendable {
    case signedOut
    /// The server ended the session. The diary and its unsent changes stay on the phone until the person signs in again or signs out.
    case expired
    /// Signed in, but the consent screen comes first. Export and deletion work.
    case consentRequired(Me)
    case ready(Me)

    public var me: Me? {
        switch self {
        case .consentRequired(let m), .ready(let m): m
        case .signedOut, .expired: nil
        }
    }
}

/// Who is signed in, and the diary of that account. One object for the whole app.
public actor NutriSession {
    /// For everything that does not go through the store. Its refused sessions and consent requests reach this session by themselves.
    public nonisolated let api: APIClient
    public private(set) var state: SessionState = .signedOut
    /// Open while the diary may be used, and kept while the session is expired. nil before the consent and after sign-out.
    public private(set) var store: DiaryStore?

    private let tokens: TokenStore
    private let storage: LocalStorage
    private let snapshots: SnapshotStore?
    private let now: @Sendable () -> Date
    private var google: PKCE?
    /// Of linking Google to the open account.
    private var googleLink: PKCE?
    /// Grows with every sign-in and sign-out: an answer that belongs to the time before must not open the account again.
    private var era = 0
    private var listeners: [UUID: AsyncStream<SessionState>.Continuation] = [:]

    public init(configuration: APIClient.Configuration, transport: HTTPTransport = URLSessionTransport(), tokens: TokenStore, storage: LocalStorage,
                snapshots: SnapshotStore? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        self.tokens = tokens
        self.storage = storage
        self.snapshots = snapshots
        self.now = now
        let relay = Relay()
        api = APIClient(configuration: configuration, transport: transport, tokens: tokens, onRefusal: { await relay.session?.refused($0, token: $1) })
        relay.session = self
    }

    private final class Relay: @unchecked Sendable {
        private let lock = NSLock()
        private weak var value: NutriSession?
        var session: NutriSession? {
            get { lock.lock(); defer { lock.unlock() }; return value }
            set { lock.lock(); defer { lock.unlock() }; value = newValue }
        }
    }

    /// At launch. Opens the last account from the phone without waiting for the network; `refreshProfile` then asks the server.
    /// Throws when the token cannot be read now (a locked phone), or when there is nothing on the phone yet and no network.
    @discardableResult
    public func restore() async throws -> SessionState {
        guard let token = try await tokens.token(), !token.isEmpty else {
            set(storage.activeAccount == nil ? .signedOut : .expired)
            return state
        }
        if let id = storage.activeAccount, let me = profileFile(id).loadOrDiscard()?.value { try await open(me, era); return state }
        return try await refreshProfile()
    }

    @discardableResult
    public func refreshProfile() async throws -> SessionState {
        let asked = era
        let me = try await api.me()
        try await open(me, asked)
        return state
    }

    // MARK: Signing in. Each ends with the profile loaded; `consentRequired` is a normal result for a new account.

    @discardableResult
    public func signIn(email: String, password: String) async throws -> SessionState {
        try await enter(with: try await api.signIn(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password))
    }
    @discardableResult
    public func signInWithApple(_ credential: AppleCredential) async throws -> SessionState { try await enter(with: try await api.signInWithApple(credential)) }
    /// An invitation or a password reset.
    @discardableResult
    public func setPassword(linkToken: String, password: String) async throws -> SessionState {
        try await enter(with: try await api.setPassword(linkToken: linkToken, password: password))
    }
    /// The page for ASWebAuthenticationSession with the callback scheme `AuthCallback.scheme`.
    public func beginGoogleSignIn() -> URL {
        let p = PKCE()
        google = p
        return api.googleSignInURL(challenge: p.challenge)
    }
    /// The address ASWebAuthenticationSession returned. The person cancelled: the state as it was. A refusal is thrown as APIError with the reason
    /// as its code (not_invited, full, ...).
    @discardableResult
    public func finishGoogleSignIn(callback: URL) async throws -> SessionState {
        guard let answer = AuthCallback(callback) else { throw APIError(status: 400, code: .failed, message: "not a sign-in link") }
        guard let pkce = google else { throw APIError(status: 400, code: .expired, message: "no sign-in was started") }
        google = nil
        switch answer {
        case .cancelled: return state
        case .refused(let reason): throw APIError(status: 400, code: reason)
        case .code(let code): return try await enter(with: try await api.exchange(code: code, verifier: pkce.verifier))
        }
    }

    /// The page that links Google to the open account, for ASWebAuthenticationSession like `beginGoogleSignIn`.
    public func beginGoogleLink() -> URL {
        let p = PKCE()
        googleLink = p
        return api.googleLinkURL(challenge: p.challenge)
    }
    /// false: the person cancelled. Only the answer to `beginGoogleLink` of this account counts: a `nutri://auth?google_link=` from elsewhere is
    /// not sent at all, and a code somebody has slipped in does not fit the verifier. Read the profile afterwards.
    @discardableResult
    public func finishGoogleLink(callback: URL) async throws -> Bool {
        guard let answer = AuthCallback(callback, for: .link) else { throw APIError(status: 400, code: .failed, message: "not a link of the sign-in page") }
        guard let pkce = googleLink else { throw APIError(status: 400, code: .expired, message: "no linking was started") }
        googleLink = nil
        switch answer {
        case .cancelled: return false
        case .refused(let reason): throw APIError(status: 400, code: reason)
        case .code(let code):
            try await api.linkGoogle(code: code, verifier: pkce.verifier)
            return true
        }
    }

    private func enter(with token: String) async throws -> SessionState {
        googleLink = nil
        // Until the server says whose token this is, no account may open from the phone.
        let last = storage.activeAccount
        try storage.setActiveAccount(nil)
        do { try await tokens.setToken(token) } catch {
            try? storage.setActiveAccount(last)
            throw error
        }
        era += 1
        return try await refreshProfile()
    }

    // MARK: Consent

    /// All three marks are needed. The language picked on the consent screen becomes the account's. So does the time zone of the phone, but only
    /// with the first consent in the life of the account: the server starts everyone in Vilnius, later the zone is the person's own choice.
    @discardableResult
    public func giveConsent(_ marks: ConsentMarks, language: AppLanguage? = nil, timeZone: TimeZone? = nil) async throws -> SessionState {
        let before = state.me
        _ = try await api.giveConsent(marks)
        var change = ProfileChange()
        if let language, language != before?.user.language { change.language = language }
        if let timeZone, before?.consentReason == .firstTime, timeZone.identifier != before?.user.timeZoneID { change.timeZoneID = timeZone.identifier }
        // The profile opens only after the consent.
        if change != ProfileChange() { _ = try? await api.updateProfile(change) }
        return try await refreshProfile()
    }
    /// The diary closes here and every AI connection is revoked. Unsent changes wait on the phone in case the consent is given again.
    @discardableResult
    public func revokeHealthConsent() async throws -> SessionState {
        try await api.revokeHealthConsent()
        return try await refreshProfile()
    }
    @discardableResult
    public func updateProfile(_ change: ProfileChange) async throws -> SessionState {
        _ = try await api.updateProfile(change)
        return try await refreshProfile()
    }

    // MARK: Leaving

    /// Changes that a sign-out would lose: warn first, or call `store?.sync()`.
    public var unsentChanges: Int { get async { await store?.pendingCount ?? 0 } }

    /// Ends the session on the server if it can be reached, and erases everything on the phone.
    public func signOut() async {
        _ = try? await api.signOut()
        await erase()
    }
    /// The way in is gone: the person has stopped using Apple ID with nutri. What waits is sent first. When nothing is left that only this
    /// phone has, it ends as `signOut`; otherwise as `expired`, and the changes go out after the next sign-in to the account.
    @discardableResult
    public func endSession() async -> SessionState {
        await store?.sync()
        guard let id = storage.activeAccount, storage.hasUnsentChanges(id) else {
            await signOut()
            return state
        }
        _ = try? await api.signOut()
        era += 1
        googleLink = nil
        try? await tokens.setToken(nil)
        snapshots?.erase()
        set(.expired)
        return state
    }
    /// Final. Nothing is erased on the phone unless the server has confirmed.
    public func deleteAccount() async throws {
        try await api.deleteAccount()
        await erase()
    }

    private func erase() async {
        era += 1
        await store?.close()
        store = nil
        google = nil
        googleLink = nil
        try? await tokens.setToken(nil)
        try? storage.eraseAll()
        snapshots?.erase()
        set(.signedOut)
    }

    // MARK: Apple Health

    /// Takes everything the app has written out of Health. It works without the diary too: before the consent and after it was taken back.
    public func removeFromHealth(with writer: HealthWriter) async throws {
        if let store { return try await store.removeFromHealth(with: writer) }
        guard let id = storage.activeAccount else { return try await writer.deleteEverything(knowsOfMeals: false) }
        let ledger = DiaryStore.healthLedger(in: storage.folder(for: id))
        try await writer.deleteEverything(knowsOfMeals: ledger.loadOrDiscard()?.value.records.isEmpty == false)
        ledger.remove()
    }

    // MARK: State

    private func open(_ me: Me, _ asked: Int) async throws {
        guard asked == era else { throw CancellationError() }
        if let s = store, me.consentRequired || s.userID != me.user.id { await closeStore(s) }
        if let s = store { await s.setTimeZone(id: me.user.timeZoneID) }
        guard asked == era else { throw CancellationError() }
        // From here on nothing waits, so no other call can come in between.
        if !me.consentRequired, store == nil {
            let clock = DiaryClock(timeZoneID: me.user.timeZoneID, now: now)
            store = try DiaryStore(userID: me.user.id, api: api, storage: storage, clock: clock, snapshots: snapshots)
        }
        try? storage.setActiveAccount(me.user.id)
        try? profileFile(me.user.id).save(me, at: now())
        storage.removeOthers(than: me.user.id)
        set(me.consentRequired ? .consentRequired(me) : .ready(me))
    }
    /// Without consent the diary is not shown anywhere, the widgets included. Its files stay.
    private func closeStore(_ s: DiaryStore) async {
        if store === s { store = nil }
        await s.close()
        snapshots?.erase()
    }
    private func profileFile(_ userID: String) -> DiskFile<Me> { DiskFile(storage.folder(for: userID).appendingPathComponent("me.json")) }

    private func refused(_ error: APIError, token: String) async {
        if error.code == .consentRequired {
            guard case .ready = state else { return }
            // First the diary and the snapshot: whoever hears of the new state reads the widgets again.
            if let s = store { await closeStore(s) }
            guard store == nil, case .ready(var me) = state else { return }
            me.consentRequired = true
            try? profileFile(me.user.id).save(me, at: now())
            set(.consentRequired(me))
            return
        }
        // Only the token that was refused: a late answer to an old one must not end a new session.
        guard let current = try? await tokens.token(), current == token else { return }
        try? await tokens.setToken(nil)
        snapshots?.erase()
        set(.expired)
    }

    /// The current state first, then every change.
    public func states() -> AsyncStream<SessionState> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: SessionState.self, bufferingPolicy: .bufferingNewest(10))
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.forget(id) } }
        continuation.yield(state)
        return stream
    }
    private func forget(_ id: UUID) { listeners[id] = nil }
    private func set(_ new: SessionState) {
        guard new != state else { return }
        state = new
        for l in listeners.values { l.yield(new) }
    }
}
