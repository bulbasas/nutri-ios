import NutriKit
import SwiftUI

/// The app: who is signed in, the day on the screen, the changes waiting for the network. One object, in the environment of every screen:
///
///     @Environment(AppModel.self) private var app
///
///     await app.log([.food(food, grams: 180, date: target.date, meal: target.meal)])   // shown at once, sent later, with "Undo"
///     await app.delete(entry)                                                          // with "Undo"
///     await app.update(entry, EntryChange(grams: 200))
///     await app.attempt { try await app.session.api.deleteRecipe(id: id) }             // needs the network; says why when it fails
///     app.router.sheet = .entry(entry)
///     app.openAdd(meal: .dinner)
///     app.go(.recipe(id: id))
///     app.notice = UndoNotice(String(localized: "Copied"))
///
/// Screens read the rest from `app.store`. `recentFoods`, `recipes` and `progress` in `versions` grow when the phone has newer data:
///
///     .task(id: app.versions.recipes) { recipes = await app.store?.recipes()?.value ?? [] }
@MainActor @Observable
final class AppModel {
    enum Phase: Hashable {
        /// The account is being opened. `startFailure` says why it takes long.
        case starting
        /// The server does not work with this version any more.
        case updateRequired
        case signedOut
        /// The server ended the session; the diary and the unsent changes are still on the phone.
        case expired
        case consent(Me)
        case ready
    }
    /// How often the phone has got newer data of a kind.
    struct Versions: Hashable {
        var recentFoods = 0
        var recipes = 0
        var progress = 0
    }
    struct Feedback: Equatable {
        let id: Int
        let haptic: Haptic
    }

    let session: NutriSession
    let platform: PlatformServices
    let settings: AppSettings
    let router = Router()
    /// In previews, UI tests and screenshots: nothing of the system is touched.
    let isDemo: Bool
    /// The language the app is shown in; the account follows it (`followLanguage`). The system starts the app anew when the person picks
    /// another one in Settings > Apps > nutri, so only tests change it.
    @ObservationIgnored var language: AppLanguage

    private(set) var phase: Phase = .starting
    /// Why the account could not be opened yet; the starting screen shows it with "Retry".
    private(set) var startFailure: String?
    private(set) var me: Me?
    private(set) var config: ServerConfig?
    /// nil before the consent and after sign-out.
    private(set) var store: DiaryStore?
    private(set) var photos: PhotoLibrary

    /// The phone has a network. It does not promise that the server answers.
    private(set) var isOnline = true
    /// Changes the server does not have yet, and those it has refused, of all days.
    private(set) var pendingCount = 0
    private(set) var rejected: [RejectedOperation] = []

    /// The last attempt to send the queue has reached the server.
    private var isServerReached = true
    /// Say so on the screen: something waits, and it cannot be sent now.
    var isWaitingForNetwork: Bool { pendingCount > 0 && !(isOnline && isServerReached) }

    /// The network is back and what has waited is on its way.
    private(set) var isSending = false

    /// Today by the clock of the profile. Never `Date()`.
    private(set) var today: DiaryDate
    /// The time zone of the iPhone. The diary has its own, see `clock`.
    private(set) var phoneZone: TimeZone
    /// The day on the screen. Change it with `show`.
    private(set) var date: DiaryDate
    /// nil before the phone has read it, and for a moment after the midnight. A day the person opens replaces it whole (see `turn`).
    private(set) var day: DayState?
    /// Why the last refresh of the day failed; nil after a good one.
    private(set) var dayFailure: String?

    /// Why the diary could not be written to Apple Health. Only Profile > Apple Health shows it; the diary works.
    var healthFailure: HealthFailure?

    /// nil: not asked yet. The empty day offers to connect an AI only to those who have none.
    var hasAIConnection: Bool?
    /// Entries of the AI written after this are new to the person; nil: none is. See AppModel+Day.swift.
    var aiNewSince: Date?

    private(set) var versions = Versions()
    private(set) var feedback: Feedback?
    /// The capsule at the bottom of the screen: "Deleted · Undo", or only words.
    var notice: UndoNotice?
    /// The open sheets that show the notice themselves, the topmost last: the tabs are silent meanwhile. See `sheetNotices`.
    var noticeHosts: [UUID] = []
    /// Where the food of "Add" goes: the screen shows it at the top and lets the person change it. `openAdd` sets it.
    var addTarget: AddTarget

    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let readPhoneZone: @Sendable () -> TimeZone
    /// A meal is being copied: a second tap would copy it twice. See AppModel+Day.swift.
    @ObservationIgnored var isCopying = false
    /// The day being read for the screen after a tap; the arrows count from it, so a quick second tap is not lost. See `turnDay`.
    @ObservationIgnored var opening: DiaryDate?
    @ObservationIgnored private var starting: Task<Void, Never>?
    @ObservationIgnored private var listeners: [Task<Void, Never>] = []
    @ObservationIgnored private var storeListener: Task<Void, Never>?
    @ObservationIgnored private var retry: Task<Void, Never>?
    /// See AppModel+Health.swift.
    @ObservationIgnored var healthWeights: Task<Void, Never>?
    @ObservationIgnored private var waitingRoute: Route?
    @ObservationIgnored private var profileCheckedAt: Date?
    @ObservationIgnored private var reminderCenter: ReminderCenter?
    /// The language is on its way to the account: a second call would send it twice.
    @ObservationIgnored private var isSendingLanguage = false

    init(session: NutriSession, platform: PlatformServices, settings: AppSettings, isDemo: Bool = false, language: AppLanguage = .app,
         now: @escaping @Sendable () -> Date = { Date() }, phoneZone: @escaping @Sendable () -> TimeZone = { .current }) {
        self.session = session
        self.platform = platform
        self.settings = settings
        self.isDemo = isDemo
        self.language = language
        self.now = now
        readPhoneZone = phoneZone
        self.phoneZone = phoneZone()
        photos = Self.photoLibrary(session)
        let clock = DiaryClock(timeZone: phoneZone(), now: now)
        today = clock.today
        date = clock.today
        addTarget = AddTarget(date: clock.today, meal: clock.currentMeal)
    }

    /// The real one. Throws when the folders of the app cannot be opened (a phone that was not unlocked since it was switched on).
    static func live() throws -> AppModel {
        let keychain = SessionKeychain()
        keychain.forgetAfterReinstall()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        let info = AppInfo(version: version, build: build, system: "iOS " + ProcessInfo.processInfo.shortSystemVersion)
        var platform = PlatformServices.live
        platform.tokens = keychain
        let session = NutriSession(configuration: .init(baseURL: Service.url, app: info, language: .app), tokens: keychain,
                                   storage: try StorageFolders.diary(), snapshots: StorageFolders.snapshots())
        let model = AppModel(session: session, platform: platform, settings: AppSettings())
        let center = ReminderCenter()
        center.start { [weak model] action in model?.perform(action) }
        model.reminderCenter = center
        // Siri, Shortcuts and the "Scan" control.
        IntentRoutes.shared.start { [weak model] route in model?.go(route) }
        return model
    }

    private static func photoLibrary(_ session: NutriSession) -> PhotoLibrary {
        let api = session.api
        return PhotoLibrary { id in try await api.photo(id: id) }
    }

    // MARK: Start

    /// Opens the last account from the phone, then asks the server. Safe to call again: after a failure it tries once more.
    func start() async {
        if let starting { return await starting.value }
        let task = Task { await open() }
        starting = task
        await task.value
        if phase == .starting { starting = nil }
    }
    private func open() async {
        startFailure = nil
        ExportFile.removeAll()
        listen()
        do { try await session.restore() } catch {
            // Not a sign-out: a locked phone, or the first start without a network.
            startFailure = ErrorText.optional(error)
            return
        }
        await follow(await session.state)
        listeners.append(Task { [weak self, session] in
            for await state in await session.states() { await self?.follow(state) }
        })
        // The person has stopped using Apple ID with nutri.
        listeners.append(Task { [weak self, platform] in
            for await _ in platform.apple.revocations() { await self?.appleIDWasRevoked() }
        })
        Task { await refreshAccount() }
    }
    private func listen() {
        guard listeners.isEmpty else { return }
        listeners.append(Task { [weak self, platform] in
            for await online in platform.network.changes() { await self?.networkChanged(online) }
        })
    }

    private func follow(_ state: SessionState) async {
        if phase == .updateRequired { return }
        let before = phase
        // The session has erased the snapshot already: the widgets must not go on showing the diary.
        defer { if phase != .ready, phase != before { platform.widgets.reloadWidgets() } }
        switch state {
        case .signedOut:
            closeDiary()
            me = nil
            phase = .signedOut
        case .expired:
            me = nil
            router.sheet = nil
            phase = .expired
        case .consentRequired(let me):
            closeDiary()
            self.me = me
            phase = .consent(me)
            // The settings stay: `openDiary` plans the reminders again after the consent.
            await platform.reminders.cancelAll()
            if !isDemo { BackgroundRefresh.cancel() }
        case .ready(let me):
            // The norms of vitamins follow the sex and the age, and the day on the phone has the old ones.
            let hasOtherNorms = self.me.map { $0.user.sex != me.user.sex || $0.user.birthYear != me.user.birthYear } ?? false
            self.me = me
            await openDiary()
            // Meanwhile the server may have refused this version, or the person has left.
            guard phase != .updateRequired, self.me != nil else { return }
            phase = .ready
            if hasOtherNorms { Task { await refresh() } }
            if me.user.language != language { Task { await followLanguage() } }
            if let route = waitingRoute {
                waitingRoute = nil
                go(route)
            }
        }
    }

    /// The server's word about the app and the account. Without a network everything stays as it was.
    func refreshAccount() async {
        if let config = try? await session.api.config() {
            self.config = config
            if config.requiresUpdate(appVersion: session.api.configuration.app.version) {
                phase = .updateRequired
                return
            }
        }
        guard me != nil, (try? await session.refreshProfile()) != nil else { return }
        profileCheckedAt = now()
    }

    /// The account speaks the language of the app: the server names the foods of its catalogue in it, in the day, the recent foods and the search.
    /// Another language in Settings > Apps > nutri, or on another device, is put back quietly: at the start, on the return to the app and when the
    /// network comes back. Without a network nothing changes until then. Afterwards the day and the recent foods are read again, with the new names.
    func followLanguage() async {
        guard phase == .ready, let me, me.user.language != language, !isSendingLanguage else { return }
        isSendingLanguage = true
        defer { isSendingLanguage = false }
        guard (try? await session.updateProfile(ProfileChange(language: language))) != nil else { return }
        await refresh()
        _ = try? await store?.refreshRecentFoods()
    }

    // MARK: Life of the app

    /// The app has come to the front.
    func becameActive() async {
        aiNewSince = settings.aiSeenAt
        if phase == .starting { return await start() }
        await moveToToday()
        if profileCheckedAt.map({ now().timeIntervalSince($0) > 3600 }) ?? true { Task { await refreshAccount() } }
        Task { await followLanguage() }
        await sync()
        await refresh()
        await planReminders()
    }
    func wentToBackground() {
        settings.aiSeenAt = now()
        if !isDemo, phase == .ready { BackgroundRefresh.schedule() }
    }

    /// A short run in the background: sends the queue, loads today, which also writes the snapshot for the widgets.
    func refreshInBackground() async {
        BackgroundRefresh.schedule()
        await start()
        guard let store else {
            // Nobody's diary is open: nothing to refresh until somebody opens it. A locked phone is asked again.
            if phase != .starting { BackgroundRefresh.cancel() }
            return
        }
        await store.sync()
        _ = try? await store.refreshDay()
        await updateHealth()
        await planReminders()
    }

    /// Waits for the midnight of the profile: an open app turns its page. Run it while the diary is on the screen.
    func followMidnight() async {
        while !Task.isCancelled {
            let wait = max(1, clock.nextMidnight.timeIntervalSince(now()) + 1)
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            await moveToToday()
            await refresh()
        }
    }
    private func moveToToday() async { if turnPage() { await readDay() } }
    /// A new day has begun, or the diary has moved to another time zone. The day on the screen and the food of "Add" go along if they were on
    /// "today"; another day the person has chosen stays. true: the day on the screen is another one now and has to be read.
    private func turnPage() -> Bool {
        let old = today
        today = clock.today
        phoneZone = readPhoneZone()
        guard old != today else { return false }
        if addTarget.date == old { addTarget = AddTarget(date: today, meal: currentMeal) }
        guard date == old else { return false }
        leaf(to: today)
        return true
    }
    /// Before an action that begins with "today": it may come from a notification or from Siri to an app that has slept over the midnight.
    private func checkToday() {
        if turnPage() {
            Task {
                await readDay()
                await refresh()
            }
        }
    }

    private func networkChanged(_ online: Bool) async {
        let returned = online && !isOnline
        isOnline = online
        guard returned else { return }
        if phase == .starting { return await start() }
        isSending = pendingCount > 0
        Task { await followLanguage() }
        await sync()
        await refresh()
    }

    // MARK: The day

    /// The clock of the profile: which day and which meal it is.
    var clock: DiaryClock { DiaryClock(timeZone: me?.user.timeZone ?? phoneZone, now: now) }
    var currentMeal: Meal { clock.currentMeal }
    var isToday: Bool { date == today }

    /// Opens a day: from the phone at once, then from the server.
    func show(_ date: DiaryDate) async {
        await turn(to: date)
        // A later tap may have asked for another day meanwhile.
        if date == self.date { await refresh() }
    }
    /// The date and its day change together, once the phone has read the day: the list changes in place instead of blinking empty.
    private func turn(to date: DiaryDate) async {
        guard date != (opening ?? self.date) else { return }
        guard let store else { return leaf(to: date) }
        opening = date
        let state = await store.day(date)
        guard opening == date else { return }
        opening = nil
        self.date = date
        dayFailure = nil
        day = state
    }
    private func leaf(to date: DiaryDate) {
        guard date != self.date else { return }
        self.date = date
        dayFailure = nil
        day = nil
    }
    /// Asks the server for the day on the screen. The reason of a failure is in `dayFailure`.
    func refresh() async {
        guard let store else { return }
        let asked = date
        do {
            let fresh = try await store.refreshDay(asked)
            guard asked == date else { return }
            day = fresh
            dayFailure = nil
            // What the AI or the site has logged.
            Task { await updateHealth() }
        } catch {
            if asked == date { dayFailure = ErrorText.optional(error) }
        }
    }
    /// The day as the phone has it now.
    func readDay() async {
        guard let store else { return }
        let asked = date, state = await store.day(asked)
        if asked == date { day = state }
    }

    private func openDiary() async {
        let current = await session.store
        guard current !== store else {
            checkToday()
            // Signed in again after the session has ended: what has waited goes out now.
            if phase == .expired { catchUp() }
            return
        }
        closeDiary()
        // The last person is remembered in the settings: after an expired session and a restart there is no diary to compare with.
        if let current, let last = settings.personID, last != current.userID { forgetPerson() }
        store = current
        photos = Self.photoLibrary(session)
        _ = turnPage()
        date = today
        addTarget = AddTarget(date: today, meal: currentMeal)
        guard let current else { return }
        settings.personID = current.userID
        storeListener = Task { [weak self] in
            for await change in await current.changes() { await self?.follow(change) }
        }
        await readDay()
        await readQueue()
        followHealthWeights()
        catchUp()
    }
    private func catchUp() {
        Task {
            await sync()
            await refresh()
            await planReminders()
        }
    }
    private func closeDiary() {
        storeListener?.cancel()
        retry?.cancel()
        healthWeights?.cancel()
        healthFailure = nil
        hasAIConnection = nil
        store = nil
        day = nil
        opening = nil
        dayFailure = nil
        pendingCount = 0
        rejected = []
        notice = nil
    }

    private func follow(_ change: StoreChange) async {
        switch change {
        case .day(let changed): if changed == date { await readDay() }
        case .queue: await readQueue()
        case .snapshot: platform.widgets.reloadWidgets()
        case .recentFoods: versions.recentFoods += 1
        case .recipes: versions.recipes += 1
        case .progress: versions.progress += 1
        }
    }
    private func readQueue() async {
        guard let store else { return }
        pendingCount = await store.pendingCount
        rejected = await store.rejected
    }

    // MARK: Changes of the diary. They work without a network: shown at once, sent later.

    /// Logs food with a haptic and the capsule "Logged: Dinner · Undo". false: the phone could not save it, the capsule says so.
    /// - Parameter text: other words for the capsule.
    @discardableResult
    func log(_ entries: [NewEntry], text: String? = nil) async -> Bool {
        guard let first = entries.first else { return false }
        return await change(.saved, UndoNotice(text ?? String(localized: "Logged: \(first.meal.title)")) { [weak self] in
            Task { await self?.takeBack(entries) }
        }) { try await $0.add(entries) }
    }
    private func takeBack(_ entries: [NewEntry]) async {
        await change(.deleted) { store in
            for new in entries {
                // It may have been sent or edited in the meantime.
                let current = await store.day(new.date).day.entries.first { $0.id == new.id }
                try await store.delete(current ?? new.entry)
            }
        }
    }

    /// Deletes with the capsule "Deleted · Undo".
    @discardableResult
    func delete(_ entry: DiaryEntry) async -> Bool {
        await change(.deleted, UndoNotice(String(localized: "Deleted")) { [weak self] in
            Task { await self?.change(.saved) { try await $0.restore(entry) } }
        }) { try await $0.delete(entry) }
    }
    /// `entry` as it is on the screen now.
    @discardableResult
    func update(_ entry: DiaryEntry, _ edit: EntryChange) async -> Bool {
        guard !edit.isEmpty else { return true }
        return await change(.saved) { try await $0.update(entry, edit) }
    }
    /// The weight of a day, new or corrected. nil: today. It goes to Apple Health too when that is switched on.
    @discardableResult
    func logWeight(_ kg: Double, on date: DiaryDate? = nil) async -> Bool {
        guard await change(.saved, nil, { try await $0.logWeight(kg, on: date) }) else { return false }
        if settings.health.writesWeight {
            let sample = HealthWeightSample(kg: kg, on: date ?? today, timeZone: clock.timeZone, now: now())
            healthFailure = await failure { try await platform.health.save(sample) }
        }
        return true
    }
    @discardableResult
    func deleteWeight(on date: DiaryDate) async -> Bool {
        guard await change(.deleted, nil, { try await $0.deleteWeight(on: date) }) else { return false }
        if settings.health.writesWeight {
            healthFailure = await failure { try await platform.health.deleteWeighings([date.description]) }
        }
        return true
    }
    private func failure(_ work: () async throws -> Void) async -> HealthFailure? {
        do { try await work() } catch { return error as? HealthFailure }
        return nil
    }

    /// Any change of the diary: runs it on the store, gives the haptic, shows the notice, sends the queue.
    @discardableResult
    func change(_ haptic: Haptic, _ notice: UndoNotice? = nil, _ work: (DiaryStore) async throws -> Void) async -> Bool {
        guard let store else { return false }
        do { try await work(store) } catch {
            report(error)
            return false
        }
        await readDay()
        await readQueue()
        play(haptic)
        if let notice { self.notice = notice }
        Task {
            await sync()
            await planReminders()
        }
        return true
    }

    /// Sends what is waiting. Nothing is lost when it does not work.
    func sync() async {
        guard let store else { return }
        retry?.cancel()
        isSending = isOnline && pendingCount > 0 && !isServerReached || isSending
        let outcome = await store.sync()
        isServerReached = outcome != .offline
        isSending = false
        Task { await updateHealth() }
        switch outcome {
        case .done, .signInRequired, .consentRequired: return
        case .offline, .postponed: break
        }
        // Once more in half a minute, while the app is open. A network that comes back does not wait for it.
        retry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            await self?.sync()
        }
    }
    /// The buttons of "Not saved".
    func retryRejected(_ id: UUID) async { await change(.saved) { try await $0.retryRejected(id) } }
    func discardRejected(_ id: UUID) async { await change(.deleted) { try await $0.discardRejected(id) } }

    // MARK: What needs the network

    /// Runs the work; when it fails, a capsule at the bottom says why. false: it failed or was cancelled.
    /// To show the reason in place instead, catch the error and use `ErrorText`.
    @discardableResult
    func attempt(_ work: () async throws -> Void) async -> Bool {
        do {
            try await work()
            return true
        } catch {
            report(error)
            return false
        }
    }
    func report(_ error: any Error) {
        guard let text = ErrorText.optional(error) else { return }
        notice = UndoNotice(text)
        play(.failed)
    }
    func play(_ haptic: Haptic) { feedback = Feedback(id: (feedback?.id ?? 0) + 1, haptic: haptic) }

    // MARK: Places

    /// Opens "Add". Without a meal: the meal of this hour; without a date: the day on the screen.
    func openAdd(meal: Meal? = nil, date: DiaryDate? = nil, action: AddAction? = nil) {
        checkToday()
        addTarget = AddTarget(date: date ?? self.date, meal: meal ?? currentMeal)
        router.addAction = action
        router.sheet = nil
        router.tab = .add
    }
    func openProfile(_ page: ProfilePage? = nil) {
        router.profilePage = page
        router.sheet = .profile
    }
    /// After logging: back to the diary, on the day that has changed.
    func openDiary(_ date: DiaryDate? = nil) {
        router.sheet = nil
        router.tab = .diary
        if let date, date != self.date { Task { await show(date) } }
    }

    func open(_ url: URL) { if let route = Route(url, host: Service.url.host) { go(route) } }
    /// A place that needs the diary waits until the person has signed in.
    func go(_ route: Route) {
        if case .welcome(let token) = route {
            router.sheet = .setPassword(token: token)
            return
        }
        guard phase == .ready else {
            waitingRoute = route
            return
        }
        checkToday()
        switch route {
        case .diary(let date): openDiary(date ?? today)
        case .add(let meal): openAdd(meal: meal, date: today)
        case .scan(let meal): openAdd(meal: meal, date: today, action: .scan)
        case .recipes, .recipe:
            router.sheet = nil
            router.recipes = NavigationPath()
            if case .recipe(let id) = route { router.recipes.append(RecipeLink(id: id)) }
            router.tab = .recipes
        case .progress, .weigh:
            router.sheet = nil
            router.isWeighing = route == .weigh
            router.tab = .progress
        case .profile: router.sheet = .profile
        case .welcome: break
        }
    }

    // MARK: Reminders

    /// Puts the waiting notifications in line with the settings and with what is logged. Call it after a change of `settings.reminders`.
    func planReminders() async {
        guard let store else { return }
        let state = await store.day(), weights = await store.pendingWeights, report = await store.progress()?.value
        // The diary may have been closed meanwhile, and its reminders with it.
        guard self.store === store else { return }
        let isWeighed = weights[state.day.date].map { $0 != .clear } ?? (report?.weight.latest?.date == state.day.date)
        await platform.reminders.plan(settings.reminders, today: ReminderToday(day: state.day.date, loggedMeals: Set(state.day.entries.map(\.meal)),
                                                                               hasWeight: isWeighed))
    }
    private func perform(_ action: ReminderAction) {
        switch action {
        case .log(let meal): go(.add(meal: meal))
        case .scan(let meal): go(.scan(meal: meal))
        case .weigh: go(.weigh)
        }
    }

    // MARK: Signing in and leaving. The sign-in screen shows the thrown errors in place, with `ErrorText`.

    func signIn(email: String, password: String) async throws { try await enter { try await session.signIn(email: email, password: password) } }
    func signIn(_ apple: AppleSignInResult) async throws {
        try await enter { try await session.signInWithApple(apple.credential) }
        if !isDemo { try? AppleAccount.remember(apple.userID) }
    }
    /// Opens the page in the system's browser sheet. Closing it changes nothing.
    func signInWithGoogle() async throws {
        guard let answer = try await platform.google.open(await session.beginGoogleSignIn()) else { return }
        try await enter { try await session.finishGoogleSignIn(callback: answer) }
    }
    /// Adds Google to the open account, the same way. Read the profile afterwards. A `nutri://auth` link that another app opens never gets here:
    /// the answer comes only from the sheet this call has shown.
    func linkGoogle() async throws {
        guard let answer = try await platform.google.open(await session.beginGoogleLink()) else { return }
        try await session.finishGoogleLink(callback: answer)
    }
    /// With the token of `AppSheet.setPassword`.
    func setPassword(_ password: String, token: String) async throws {
        try await enter { try await session.setPassword(linkToken: token, password: password) }
        router.sheet = nil
    }
    private func enter(_ work: () async throws -> SessionState) async throws {
        if !isDemo { try? AppleAccount.forget() }
        await follow(try await work())
        profileCheckedAt = now()
    }
    func giveConsent(_ marks: ConsentMarks) async throws {
        await follow(try await session.giveConsent(marks, language: language, timeZone: readPhoneZone()))
    }

    /// Changes a sign-out would lose: say how many before asking "Sign out?".
    func unsentChanges() async -> Int { await session.unsentChanges }
    /// Erases everything on the phone, also what was not sent.
    func signOut() async {
        await session.signOut()
        await leave()
    }
    /// The person has stopped using Apple ID with nutri, in Settings. Not a sign-out when the phone has changes that were not sent: they wait, as
    /// after an expired session, for the next sign-in to the account.
    func appleIDWasRevoked() async {
        if await session.endSession() == .signedOut { return await leave() }
        // Otherwise the next start would hear of it again.
        if !isDemo { try? AppleAccount.forget() }
        await follow(await session.state)
    }
    /// Final. Throws without a network, and then nothing is erased.
    func deleteAccount() async throws {
        try await session.deleteAccount()
        await leave()
    }
    private func leave() async {
        forgetPerson()
        ExportFile.removeAll()
        await platform.reminders.cancelAll()
        if !isDemo {
            BackgroundRefresh.cancel()
            try? AppleAccount.forget()
        }
        await follow(await session.state)
    }
    private func forgetPerson() {
        settings.reset()
        router.reset()
        waitingRoute = nil
        versions = Versions()
    }
}

/// Where the server is: NUTRI_SERVER in project.yml.
enum Service {
    static let url: URL = {
        let text = Bundle.main.object(forInfoDictionaryKey: "NutriServer") as? String ?? ""
        return URL(string: text).flatMap { $0.scheme == "https" ? $0 : nil } ?? URL(string: "https://invalid.invalid")!
    }()
    /// A page of the service: "privacy", "terms", "sources".
    static func page(_ path: String) -> URL { url.appendingPathComponent(path) }
}

private extension ProcessInfo {
    /// "18.1"
    var shortSystemVersion: String {
        let v = operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion)"
    }
}
