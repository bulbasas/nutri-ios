import NutriKit
import SwiftUI

enum AppTab: String, Hashable, Sendable { case diary, recipes, progress, add }

/// A sheet over everything, opened by `router.sheet = ...`. A sheet that only one screen needs stays in that screen.
enum AppSheet: Hashable, Identifiable {
    case profile
    case entry(DiaryEntry)
    case dayDetails
    case nutrients(NutrientRange)
    case calendar
    /// "What fills the gaps" of today.
    case gaps
    /// Changes the server has refused.
    case rejected
    /// A link from an invitation or a password reset. It is also shown before signing in.
    case setPassword(token: String)

    var id: String {
        switch self {
        case .profile: "profile"
        case .entry(let entry): "entry " + entry.id
        case .dayDetails: "day"
        case .nutrients: "nutrients"
        case .calendar: "calendar"
        case .gaps: "gaps"
        case .rejected: "rejected"
        case .setPassword: "password"
        }
    }
}

/// Where the next food goes.
struct AddTarget: Hashable, Sendable {
    var date: DiaryDate
    var meal: Meal
}
/// What "Add" has to open by itself.
enum AddAction: Hashable, Sendable {
    case scan, quick, ownFood
    /// With a text it is taken apart at once.
    case phrase(String = "")
    /// With a photo it is read at once, without the camera.
    case label(photo: Data? = nil)
    /// As if this code had just been scanned.
    case product(barcode: String)
}

/// A page inside the profile another screen leads to: "Set a target", "Connect".
enum ProfilePage: Hashable, Sendable { case targets, person, connections, health, signIn, deletion }

/// For `navigationDestination(for: RecipeLink.self)` of the recipes.
struct RecipeLink: Hashable, Sendable {
    var id: String
    /// Opens the editor over the recipe.
    var isEditing = false
}

/// What is open. `AppModel.router`; screens change it, `MainTabs` shows it.
@MainActor @Observable
final class Router {
    /// The tab bar. To open "Add" call `AppModel.openAdd`: it also sets where the food goes.
    var tab: AppTab = .diary
    var sheet: AppSheet?

    /// The way inside "Recipes". Append `RecipeLink` or any Hashable value the recipes have a destination for.
    var recipes = NavigationPath()

    /// "Add" does it when it appears or when this changes, and sets nil.
    var addAction: AddAction?
    /// The profile opens this page when it appears and sets nil. Set it with `AppModel.openProfile`.
    var profilePage: ProfilePage?
    /// "Progress" opens the form for today's weight and sets false.
    var isWeighing = false
    /// The diary scrolls to this meal and sets nil.
    var mealToShow: Meal?

    func reset() {
        tab = .diary
        sheet = nil
        recipes = NavigationPath()
        addAction = nil
        profilePage = nil
        isWeighing = false
        mealToShow = nil
    }
}
