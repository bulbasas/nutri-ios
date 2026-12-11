import NutriKit
import SwiftUI
import WidgetKit

/// Everything the app needs from the iPhone itself, in one place. Screens take it from the environment:
///
///     @Environment(\.platform) private var platform
///
/// Previews and UI tests put `.preview` there: no Keychain, no Health, no camera, no system questions.
struct PlatformServices: Sendable {
    var tokens: any TokenStore
    var apple: any AppleSigningIn
    var google: any GoogleSigningIn
    var health: any HealthServing
    var camera: any CameraAccessing
    var labels: any TextRecognizer
    var phrases: any PhraseInterpreter
    var reminders: any ReminderScheduling
    var network: any NetworkWatching
    var widgets: any WidgetReloading

    static let live = PlatformServices(
        tokens: SessionKeychain(), apple: AppleSignIn(), google: GoogleSignIn(), health: HealthService(), camera: Camera(), labels: LabelReader(),
        phrases: PhraseDrafter(), reminders: Reminders(), network: NetworkMonitor(), widgets: Widgets())

    static let preview = PlatformServices(
        tokens: MemoryTokenStore(), apple: AppleSignInStandIn(), google: GoogleSignInStandIn(), health: HealthStandIn(), camera: CameraStandIn(),
        labels: TextReaderStandIn(), phrases: PhraseDrafterStandIn(), reminders: RemindersStandIn(), network: NetworkStandIn(), widgets: WidgetsStandIn())
}

extension EnvironmentValues {
    @Entry var platform: PlatformServices = .live
}

protocol WidgetReloading: Sendable {
    /// Call after the snapshot in the App Group has changed, not on every refresh: iOS counts the reloads of an app in the background.
    func reloadWidgets()
}
struct Widgets: WidgetReloading {
    func reloadWidgets() { WidgetCenter.shared.reloadAllTimelines() }
}
struct WidgetsStandIn: WidgetReloading {
    func reloadWidgets() {}
}
