// The addresses inside the app: widgets, controls, Siri and links of the service make or open them. No SwiftUI here: tested on Linux.
import Foundation
import NutriKit

/// A place in the app.
///
///     widgetURL(Route.add(meal: nil).url)          // nutri://add
///     Link(destination: Route.recipe(id: id).url)  // nutri://recipes/<id>
enum Route: Hashable, Sendable {
    /// nil: today.
    case diary(DiaryDate?)
    /// nil: the meal of this hour.
    case add(meal: Meal?)
    case scan(meal: Meal?)
    case recipes
    case recipe(id: String)
    case progress
    /// Progress with the form for today's weight.
    case weigh
    case profile
    /// A one-time link from an email: set a password and sign in. It comes only from https://<host>/welcome.
    case welcome(token: String)

    static let scheme = "nutri"

    /// `host`: the address of the service, for its https links. nil: not a link of ours, or the answer of a sign-in page (nutri://auth).
    init?(_ url: URL, host: String?) {
        switch AppLink(url, host: host) {
        case .welcome(let token): self = .welcome(token: token); return
        case .recipe(let id): self = .recipe(id: id); return
        case nil: break
        }
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false), c.scheme?.lowercased() == Self.scheme else { return nil }
        func value(_ name: String) -> String? { c.queryItems?.first { $0.name == name }?.value }
        let meal = value("meal").flatMap(Meal.init(rawValue:))
        let path = c.path.split(separator: "/").map(String.init)
        switch c.host?.lowercased() {
        case "diary": self = .diary(value("date").flatMap { DiaryDate($0) })
        case "add": self = .add(meal: meal)
        case "scan": self = .scan(meal: meal)
        case "recipes": self = path.first.map { .recipe(id: $0) } ?? .recipes
        case "progress": self = .progress
        case "weigh": self = .weigh
        case "profile": self = .profile
        default: return nil
        }
    }

    var url: URL {
        var c = URLComponents()
        c.scheme = Self.scheme
        func query(_ name: String, _ value: String?) { if let value { c.queryItems = [URLQueryItem(name: name, value: value)] } }
        switch self {
        case .diary(let date): c.host = "diary"; query("date", date?.description)
        case .add(let meal): c.host = "add"; query("meal", meal?.rawValue)
        case .scan(let meal): c.host = "scan"; query("meal", meal?.rawValue)
        case .recipes: c.host = "recipes"
        case .recipe(let id): c.host = "recipes"; c.path = "/" + id
        case .progress: c.host = "progress"
        case .weigh: c.host = "weigh"
        case .profile: c.host = "profile"
        // A secret never goes into an address other apps can see.
        case .welcome: c.host = "diary"
        }
        return c.url ?? URL(fileURLWithPath: "/")
    }
}
