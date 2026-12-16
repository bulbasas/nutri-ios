#if DEBUG
import NutriKit
import SwiftUI

// The app without a server, an account and the questions of the system.
//
//     #Preview { RecipesScreen().demo() }            // a screen with its data
//     #Preview { RecipesScreen().demo(.offline) }
//
//     simctl launch booted lt.impulsera.nutri -UITestDemo -UITestScreen recipe -UITestNow 2026-12-10T19:04:00+02:00 -AppleLanguages "(ru)" -AppleLocale ru_RU
//
// `-UITestScreen`: see `DemoScreen`. `-UITestDark`: the dark appearance. `-UITestSlow`: "Undo" stays for half a minute. The language and the
// writing of numbers are iOS's own parameters. None of this is in the release build.

enum DemoState: Hashable {
    case usual
    /// The morning: nothing is logged today, no AI is connected.
    case emptyDay
    /// Calories have a target, protein, fat and carbs have none.
    case noMacros
    /// Just after the consent: no target, nothing in the profile, no weight, nothing logged. The morning.
    case newAccount
    case offline
    /// The server has refused an entry.
    case refused
    case signedOut
    /// Signed out, and the consent comes after the sign-in.
    case newcomer
    case consent, oldVersion
}

enum DemoScreen: String, CaseIterable {
    case diary
    case diaryEmpty = "diary-empty"
    /// The diary scrolled to lunch, where the entries of the AI are.
    case diaryLunch = "diary-lunch"
    /// The offer of the four plans.
    case diaryPlans = "diary-plans"
    /// A new account: the card "Your daily target".
    case diaryBegin = "diary-begin"
    /// Yesterday, one tap on the arrow away: "Today" at the top, the arrows next to the calendar.
    case diaryYesterday = "diary-yesterday"
    /// The first day with "≥" and "≈" on this iPhone: the line that says what they mean. The other screens have it closed.
    case diarySigns = "diary-signs"
    case dayDetails = "day-details"
    /// No network, one entry waits for it.
    case diaryOffline = "diary-offline"
    /// One entry the server has refused.
    case diaryRefused = "diary-refused"
    /// The lunch with the dish Claude logged by its ingredients, which are open.
    case diaryDish = "diary-dish"
    case rejected, entry, calendar, add, scan
    /// The sheet of the dish: its ingredients under the weight.
    case entryDish = "entry-dish"
    /// Foods found by a word, with their usual portions.
    case addSearch = "add-search"
    /// What comes after a scan: the sheet of the product.
    case scanProduct = "scan-product"
    /// The sheet of a food with its card open: the score, the whole composition, the source.
    case foodCard = "food-card"
    /// A phrase taken apart into foods.
    case addPhrase = "add-phrase"
    /// The form with the numbers of a nutrition label.
    case addLabel = "add-label"
    case addQuick = "add-quick"
    case addFood = "add-food"
    case recipes, recipe
    /// A recipe with its score and composition open; what only some ingredients know has "≥". Scrolled down by the test that takes the picture.
    case recipeFacts = "recipe-facts"
    case recipeEditor = "recipe-editor"
    case progress, profile
    /// "Progress" scrolled to the body and the workouts of the week.
    case progressBody = "progress-body"
    /// "What fills the gaps" over the diary.
    case gaps
    case profileTargets = "profile-targets"
    case profileHealth = "profile-health"
    case profileConnections = "profile-connections"
    case profileSignIn = "profile-sign-in"
    case profileDeletion = "profile-deletion"
    /// All vitamins and minerals of the day.
    case nutrients
    /// The widgets in their real sizes: the simulator cannot put them on the Home Screen by itself.
    case widgets
    case signIn = "sign-in"
    case consent, update

    var state: DemoState {
        switch self {
        case .signIn: .newcomer
        case .diaryEmpty: .emptyDay
        case .diaryPlans: .noMacros
        case .diaryBegin: .newAccount
        case .diaryRefused, .rejected: .refused
        case .consent: .consent
        case .update: .oldVersion
        case .diaryOffline: .offline
        default: .usual
        }
    }
}

/// An `AppModel` with its own server in memory.
@MainActor
struct Demo {
    let app: AppModel
    let state: DemoState
    let server: DemoServer

    /// 10 December 2026, 19:04 in Vilnius: the evening of the design, before dinner.
    static let evening = Date(timeIntervalSince1970: 1_796_922_240)
    /// The same day at 7:26.
    static let morning = evening.addingTimeInterval(-41_880)

    /// - Parameters:
    ///   - clock: a clock that moves, for tests; nil: it stands at `now`.
    ///   - phoneZone: the time zone of the iPhone; nil: that of the diary, wherever the simulator is.
    ///   - settings: what an earlier start has left, for tests.
    init(_ state: DemoState = .usual, now: Date? = nil, clock: (@Sendable () -> Date)? = nil, phoneZone: (@Sendable () -> TimeZone)? = nil,
         settings: AppSettings? = nil, configure: (inout PlatformServices) -> Void = { _ in }) {
        self.state = state
        let isMorning = state == .emptyDay || state == .newAccount
        let moment = now ?? clock?() ?? (isMorning ? Self.morning : Self.evening), zone = TimeZone(identifier: "Europe/Vilnius") ?? .current
        server = DemoServer(DemoData(language: .app, today: DiaryDate(moment, in: zone)), needsConsent: state == .consent || state == .newcomer,
                            isNewDay: state == .emptyDay, isNewAccount: state == .newAccount, hasMacroGoals: state != .noMacros,
                            minIOSVersion: state == .oldVersion ? "99.0" : nil)
        let tokens = MemoryTokenStore(state == .signedOut || state == .newcomer ? nil : "demo")
        var platform = PlatformServices.preview
        platform.tokens = tokens
        platform.labels = TextReaderStandIn(answer: DemoData(language: .app, today: DiaryDate(moment, in: zone)).label)
        // The sheet of Google answers at once, to a sign-in and to linking.
        platform.google = GoogleSignInStandIn(answer: URL(string: "nutri://auth?login=demo&google_link=demo"))
        configure(&platform)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("demo-" + UUID().uuidString, isDirectory: true)
        let info = AppInfo(version: "1.0", build: "1", system: "iOS")
        // A folder for temporary files that cannot be written: nothing to show, and nobody but a developer sees it.
        let storage = try! LocalStorage(root: folder)
        let session = NutriSession(configuration: .init(baseURL: URL(string: "https://example.com")!, app: info, language: .app), transport: server,
                                   tokens: tokens, storage: storage, now: clock ?? { moment })
        let settings = settings ?? AppSettings(UserDefaults(suiteName: "demo-" + UUID().uuidString) ?? .standard)
        app = AppModel(session: session, platform: platform, settings: settings, isDemo: true, now: clock ?? { moment }, phoneZone: phoneZone ?? { zone })
    }

    /// Opens the account of the demo and shows one screen.
    func start(_ screen: DemoScreen = .diary) async {
        // Said once on a phone: not on every picture of the diary.
        if screen != .diarySigns { app.settings.isMarksHintClosed = true }
        await app.start()
        guard app.phase == .ready else { return }
        await app.refresh()
        if state == .offline { await goOffline() }
        if state == .refused { await beRefused() }
        switch screen {
        case .diary, .diaryEmpty, .diaryPlans, .diaryBegin, .diaryOffline, .diarySigns, .signIn, .consent, .update, .widgets: break
        case .diaryYesterday: await app.turnDay(by: -1)
        case .diaryLunch: app.router.mealToShow = .lunch
        case .dayDetails: app.router.sheet = .dayDetails
        case .diaryRefused: app.router.mealToShow = .dinner
        case .rejected: app.router.sheet = .rejected
        case .entry: app.router.sheet = app.day?.day.entries.first.map { .entry($0) }
        case .diaryDish: app.router.mealToShow = .lunch
        case .entryDish: app.router.sheet = app.day?.day.entries.first(where: \.isDish).map { .entry($0) }
        case .calendar: app.router.sheet = .calendar
        case .gaps: app.router.sheet = .gaps
        case .add: app.openAdd()
        case .scan: app.openAdd(action: .scan)
        // A code nobody knows goes into the search field, and a word is no code.
        case .addSearch: app.openAdd(action: .product(barcode: DemoData(language: .app, today: app.today).searchWord))
        case .scanProduct: app.openAdd(action: .product(barcode: DemoData.barcode))
        case .foodCard: app.openAdd(action: .product(barcode: DemoData.cardCode))
        case .addPhrase: app.openAdd(action: .phrase(DemoData(language: .app, today: app.today).phrase))
        // The stand-in for the reader does not look at the photo.
        case .addLabel: app.openAdd(action: .label(photo: Data()))
        case .addQuick: app.openAdd(action: .quick)
        case .addFood: app.openAdd(action: .ownFood)
        case .recipes: app.go(.recipes)
        case .recipe, .recipeFacts: app.go(.recipe(id: DemoData.recipeID("bowl")))
        case .recipeEditor:
            app.router.tab = .recipes
            app.router.recipes.append(RecipeLink(id: DemoData.recipeID("bowl"), isEditing: true))
        case .progress, .progressBody: app.go(.progress)
        case .profile: app.go(.profile)
        case .profileTargets: app.openProfile(.targets)
        case .profileHealth: app.openProfile(.health)
        case .profileConnections: app.openProfile(.connections)
        case .profileSignIn: app.openProfile(.signIn)
        case .profileDeletion: app.openProfile(.deletion)
        case .nutrients: app.router.sheet = .nutrients(.day)
        }
    }
    private func beRefused() async {
        await server.refuseEntries()
        await app.log([.quick(name: app.day?.day.entries.first?.name ?? "", kcal: 320, date: app.date, meal: .dinner)])
        for _ in 0..<200 where app.rejected.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
        app.notice = nil
    }
    /// What the screens show without a network was loaded before; one entry waits.
    private func goOffline() async {
        guard let store = app.store else { return }
        _ = try? await store.refreshRecentFoods()
        _ = try? await store.refreshRecipes()
        _ = try? await store.refreshProgress()
        _ = try? await store.refreshStats(days: ProgressPeriod.week.rawValue)
        _ = try? await store.nutrientCatalogue()
        _ = try? await store.refreshSeries(.weight, WeightPeriod.quarter.series)
        await server.setOffline(true)
        if let food = await store.recentFoods()?.value.first(where: { $0.id == "food-salmon" }) {
            await app.log([.food(food, grams: 160, date: app.date, meal: .dinner)])
        }
        await app.refresh()
        app.notice = nil
    }
}

/// What the app was started with.
@MainActor
enum DemoLaunch {
    private static let arguments = ProcessInfo.processInfo.arguments
    static let isOn = arguments.contains("-UITestDemo")
    static let screen = value("-UITestScreen").flatMap { DemoScreen(rawValue: $0) } ?? .diary
    static let demo: Demo = {
        let demo = Demo(screen.state, now: value("-UITestNow").flatMap { ISO8601DateFormatter().date(from: $0) })
        if arguments.contains("-UITestDark") { demo.app.settings.appearance = .dark }
        if arguments.contains("-UITestSlow") { UndoNotice.seconds = 30 }
        return demo
    }()

    /// For the pictures of the store: scrolls `proxy` to `id` when the app was started on one of `screens`. A list that has just appeared, or
    /// whose rows are still being measured, does not always scroll on the first try (12.12.2026: two of 56 frames were not scrolled), so it
    /// tries again for three seconds; shoot.sh takes the picture after five.
    static func scroll(_ proxy: ScrollViewProxy, to id: some Hashable, anchor: UnitPoint, on screens: DemoScreen...) async {
        guard isOn, screens.contains(screen) else { return }
        for wait in [300, 400, 500, 800, 1000] {
            try? await Task.sleep(for: .milliseconds(wait))
            if Task.isCancelled { return }
            proxy.scrollTo(id, anchor: anchor)
        }
    }

    private static func value(_ name: String) -> String? {
        guard let i = arguments.firstIndex(of: name), i + 1 < arguments.count else { return nil }
        return arguments[i + 1]
    }
}

extension View {
    /// Puts a working `AppModel` with the data of the demo around a screen. For previews.
    func demo(_ state: DemoState = .usual) -> some View { DemoHost(demo: Demo(state), content: self) }
}

private struct DemoHost<Content: View>: View {
    @State var demo: Demo
    let content: Content

    var body: some View {
        Group {
            if demo.app.phase == .starting { ProgressView() } else { content }
        }
        .appEnvironment(demo.app)
        .task { await demo.start() }
    }
}
#else
import SwiftUI

// Xcode compiles `#Preview` in the release build too, so the names of the previews have to exist there.
enum DemoState: Hashable { case usual, emptyDay, noMacros, newAccount, offline, refused, signedOut, newcomer, consent, oldVersion }
extension View {
    func demo(_ state: DemoState = .usual) -> some View { self }
}
#endif
