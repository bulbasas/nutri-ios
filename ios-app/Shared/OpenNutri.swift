// In the app and in the widgets: iOS opens the app from a control only when both targets have the intent.
// https://developer.apple.com/documentation/widgetkit/creating-controls-to-perform-actions-across-the-system
import AppIntents
import Foundation

/// The places Siri, Shortcuts and the control can open.
enum NutriScreen: String, AppEnum {
    case diary, add, scan

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Screen")
    static let caseDisplayRepresentations: [NutriScreen: DisplayRepresentation] = [
        .diary: DisplayRepresentation(title: "Diary"),
        .add: DisplayRepresentation(title: "Log food"),
        .scan: DisplayRepresentation(title: "Scan"),
    ]

    var route: Route {
        switch self {
        case .diary: .diary(nil)
        case .add: .add(meal: nil)
        case .scan: .scan(meal: nil)
        }
    }
}

/// "Open nutri: Log food". iOS brings the app to the front and runs `perform` there, never in the widgets.
struct OpenNutri: OpenIntent {
    static let title: LocalizedStringResource = "Open nutri"
    static let description: IntentDescription? = IntentDescription("Opens the diary, the food search or the barcode scanner.")

    @Parameter(title: "Screen")
    var target: NutriScreen

    init() {}
    init(_ screen: NutriScreen) { target = screen }

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentRoutes.shared.open(target.route)
        return .result()
    }
}

/// Hands the place over to the app. An intent may come before the app is ready: the last place waits.
@MainActor
final class IntentRoutes {
    static let shared = IntentRoutes()
    private var handler: ((Route) -> Void)?
    private var waiting: Route?

    /// Call once, when the model of the app is made.
    func start(_ handler: @escaping (Route) -> Void) {
        self.handler = handler
        if let waiting { handler(waiting) }
        waiting = nil
    }
    func open(_ route: Route) {
        if let handler { handler(route) } else { waiting = route }
    }
}
