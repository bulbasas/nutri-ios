import BackgroundTasks
import Foundation

/// A short run in the background, when iOS finds it convenient (usually a few times a day, never promised). It is worth having because
/// entries can be added without the phone, through Claude or the web: without it the widgets show an old day until the app is opened,
/// reminders ask about a meal that is already logged, and changes made offline wait for the next opening.
///
/// In the app: `.backgroundTask(.appRefresh(BackgroundRefresh.id)) { ... }` on the scene; the body sends the queue, loads today, writes the
/// widget snapshot, plans the reminders again and calls `schedule()`. About 30 seconds are given. Call `schedule()` also when the app goes
/// to the background. The id is listed in Info.plist (project.yml).
enum BackgroundRefresh {
    static let id = "lt.impulsera.nutri.refresh"

    /// One request is enough: a new one replaces the old one. It fails on the simulator and when the person has turned the refresh off in
    /// Settings; both are fine, everything is then done when the app opens.
    static func schedule(after delay: TimeInterval = 2 * 3600) {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date(timeIntervalSinceNow: delay)
        try? BGTaskScheduler.shared.submit(request)
    }
    /// On sign-out.
    static func cancel() { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: id) }
}
