import Foundation
import NutriKit
import UserNotifications

enum ReminderPermission: Sendable, Hashable { case notAsked, allowed, denied }

/// What the person chose on a notification.
enum ReminderAction: Hashable, Sendable {
    case log(Meal), scan(Meal), weigh
}

protocol ReminderScheduling: Sendable {
    func permission() async -> ReminderPermission
    /// Shows the system question; call it when the person turns the first reminder on.
    func requestPermission() async -> ReminderPermission
    /// Puts the waiting notifications in line with the settings and with what is logged today. Call it after every change of either,
    /// when the app opens and from the background refresh. Also takes away a reminder already on screen for a meal that is logged now.
    func plan(_ settings: ReminderSettings, today: ReminderToday?) async
    /// On sign-out.
    func cancelAll() async
}

/// Local notifications only: nothing goes through a push server, and the texts say nothing about what the person eats or weighs.
actor Reminders: ReminderScheduling {
    private nonisolated var center: UNUserNotificationCenter { .current() }
    private var last: Task<Void, Never>?

    func permission() async -> ReminderPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }
    func requestPermission() async -> ReminderPermission {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        return await permission()
    }

    /// One plan after another: an older one must not finish later and bring back the reminder of a meal logged in between.
    func plan(_ settings: ReminderSettings, today: ReminderToday?) async {
        await inTurn { await $0.apply(settings, today: today) }
    }
    func cancelAll() async {
        await inTurn {
            $0.center.removeAllPendingNotificationRequests()
            $0.center.removeAllDeliveredNotifications()
        }
    }
    private func inTurn(_ work: @escaping @Sendable (Reminders) async -> Void) async {
        let earlier = last
        let mine = Task {
            await earlier?.value
            await work(self)
        }
        last = mine
        await mine.value
    }

    private func apply(_ settings: ReminderSettings, today: ReminderToday?) async {
        guard await permission() == .allowed else { return }
        let wanted = ReminderPlan.items(settings, today: today, now: Date())
        let ids = Set(wanted.map(\.id))
        let waiting = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("nutri.") && !ids.contains($0) }
        center.removePendingNotificationRequests(withIdentifiers: waiting)
        // Adding a request with the id of a waiting one replaces it.
        for item in wanted { try? await center.add(request(item)) }
        if settings.skipsLogged, let today {
            let done = today.loggedMeals.map { ReminderPlan.Kind.meal($0) } + (today.hasWeight ? [.weight] : [])
            center.removeDeliveredNotifications(withIdentifiers: done.map { ReminderPlan.Item(kind: $0, day: today.day, hour: 0, minute: 0).id })
        }
    }
    private nonisolated func request(_ item: ReminderPlan.Item) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        switch item.kind {
        case .meal(let meal):
            content.title = meal.title
            content.body = String(localized: "Log it?")
            content.categoryIdentifier = ReminderCenter.mealCategory
            content.userInfo = [ReminderCenter.mealKey: meal.rawValue]
        case .weight:
            content.title = String(localized: "Weight")
            content.body = String(localized: "Time to weigh yourself.")
            content.categoryIdentifier = ReminderCenter.weightCategory
        }
        content.sound = .default
        // No time zone in the components: 13:00 stays 13:00 after a flight.
        let when = DateComponents(year: item.day.year, month: item.day.month, day: item.day.day, hour: item.hour, minute: item.minute)
        return UNNotificationRequest(identifier: item.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
    }
}

/// Receives the answers to notifications. Make it and call `start` while the app launches (App.init or the app delegate):
/// an answer that launched the app comes right after that.
@MainActor
final class ReminderCenter: NSObject, UNUserNotificationCenterDelegate {
    nonisolated static let mealCategory = "nutri.meal"
    nonisolated static let weightCategory = "nutri.weight"
    nonisolated static let mealKey = "meal"
    nonisolated private static let logAction = "log"
    nonisolated private static let scanAction = "scan"

    private var onAction: (ReminderAction) -> Void = { _ in }

    func start(_ onAction: @escaping (ReminderAction) -> Void) {
        self.onAction = onAction
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let log = UNNotificationAction(identifier: Self.logAction, title: String(localized: "Log"), options: [.foreground])
        let scan = UNNotificationAction(identifier: Self.scanAction, title: String(localized: "Scan"), options: [.foreground])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.mealCategory, actions: [log, scan], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: Self.weightCategory, actions: [log], intentIdentifiers: [], options: []),
        ])
    }

    /// nil: swiped away, or not ours.
    nonisolated static func action(category: String, action: String, meal: String?) -> ReminderAction? {
        guard action != UNNotificationDismissActionIdentifier else { return nil }
        switch category {
        case mealCategory:
            let meal = meal.flatMap(Meal.init(rawValue:)) ?? .snack
            return action == scanAction ? .scan(meal) : .log(meal)
        case weightCategory: return .weigh
        default: return nil
        }
    }

    // With completion handlers, not `async`: the async forms are known to finish on a background thread, where UIKit may stop the app.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping @Sendable () -> Void) {
        let content = response.notification.request.content
        let action = Self.action(category: content.categoryIdentifier, action: response.actionIdentifier, meal: content.userInfo[Self.mealKey] as? String)
        Task { @MainActor in
            if let action { self.onAction(action) }
            completionHandler()
        }
    }
    /// The app is open: the person is already in the diary, a banner would only cover it.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void) {
        completionHandler([])
    }
}

/// For previews and tests.
actor RemindersStandIn: ReminderScheduling {
    private var state: ReminderPermission
    private let answer: ReminderPermission
    private(set) var planned: [ReminderPlan.Item] = []

    init(_ state: ReminderPermission = .notAsked, answer: ReminderPermission = .allowed) { self.state = state; self.answer = answer }
    func permission() -> ReminderPermission { state }
    func requestPermission() -> ReminderPermission {
        if state == .notAsked { state = answer }
        return state
    }
    func plan(_ settings: ReminderSettings, today: ReminderToday?) { planned = ReminderPlan.items(settings, today: today, now: Date()) }
    func cancelAll() { planned = [] }
}
