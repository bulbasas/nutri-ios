import Foundation
import NutriKit

// What the forms of "Profile" decide. No SwiftUI here: tested on Linux.

/// A number typed into a field: empty is "not set", never 0.
enum ProfileInput: Hashable, Sendable {
    case empty
    case wrong
    case good(Double)

    init(_ text: String, in allowed: ClosedRange<Double>) {
        if text.trimmingCharacters(in: .whitespaces).isEmpty { self = .empty; return }
        guard let value = NumberText.parse(text), allowed.contains(value) else { self = .wrong; return }
        self = .good(value)
    }
    var value: Double? { if case .good(let value) = self { value } else { nil } }
    /// What stands in a field for a saved number. Without a mark between the thousands: "1,200" would be read back as 1.2.
    static func text(_ value: Double?, digits: Int = 0) -> String {
        guard let value else { return "" }
        let scale = pow(10, Double(digits)), rounded = (value * scale).rounded() / scale
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(rounded).replacingOccurrences(of: ".", with: AppLanguage.app.locale.decimalSeparator ?? ".")
    }
}

/// The targets while they are typed.
struct GoalDraft: Hashable, Sendable {
    static let fields: [Nutrient] = [.kcal, .protein, .fat, .carbs, .fiber]
    /// The limits of the server.
    static func allowed(_ nutrient: Nutrient) -> ClosedRange<Double> {
        switch nutrient {
        case .kcal: 1000...8000
        case .carbs: 0...1200
        case .fiber: 0...150
        default: 0...500
        }
    }
    var texts: [Nutrient: String] = [:]

    init(_ goals: Goals?) {
        for field in Self.fields { texts[field] = ProfileInput.text(goals?[field]) }
    }
    func input(_ nutrient: Nutrient) -> ProfileInput { ProfileInput(texts[nutrient] ?? "", in: Self.allowed(nutrient)) }

    /// nil while something is wrong or the calories are missing. An empty field is a nutrient without a target.
    var goals: Goals? {
        guard !Self.fields.contains(where: { input($0) == .wrong }) else { return nil }
        let goals = Goals(kcal: input(.kcal).value, protein: input(.protein).value, fat: input(.fat).value, carbs: input(.carbs).value, fiber: input(.fiber).value)
        return goals.canSave ? goals : nil
    }
    /// Can be saved, but the screen has to say that it is very little.
    var isVeryLow: Bool { Goals(kcal: input(.kcal).value).isVeryLow }
    /// The plan these targets are, to the gram.
    var plan: MacroPlan? { MacroPlan(matching: goals) }
    /// Puts the grams of a plan into the fields. Nothing is saved yet, and fibre stays as it was.
    mutating func take(_ plan: MacroPlan) {
        guard let kcal = input(.kcal).value else { return }
        let goals = plan.goals(kcal: kcal)
        for field in [Nutrient.protein, .fat, .carbs] { texts[field] = ProfileInput.text(goals[field]) }
    }
    /// What protein, fat and carbs give together; nil while one of them is not set.
    var kcalFromMacros: Double? {
        guard let protein = input(.protein).value, let fat = input(.fat).value, let carbs = input(.carbs).value else { return nil }
        return protein * 4 + fat * 9 + carbs * 4
    }
}

/// The data about the person while they are typed. Every one may stay empty.
struct PersonDraft: Hashable, Sendable {
    static let years: ClosedRange<Double> = 1900...2020
    static let heights: ClosedRange<Double> = 100...250
    static let goalWeights: ClosedRange<Double> = 20...400

    var sex: Sex?
    var birthYear = ""
    var height = ""
    var activity: Double?
    var goalWeight = ""

    init(_ user: UserProfile?) {
        sex = user?.sex
        birthYear = user?.birthYear.map(String.init) ?? ""
        height = ProfileInput.text(user?.heightCm, digits: 1)
        activity = user?.activity
        goalWeight = ProfileInput.text(user?.goalWeightKg, digits: 1)
    }
    var yearInput: ProfileInput { ProfileInput(birthYear, in: Self.years) }
    var heightInput: ProfileInput { ProfileInput(height, in: Self.heights) }
    var goalWeightInput: ProfileInput { ProfileInput(goalWeight, in: Self.goalWeights) }
    var isValid: Bool { yearInput != .wrong && heightInput != .wrong && goalWeightInput != .wrong }

    /// Only what differs from the account. nil when nothing does.
    func change(from user: UserProfile) -> ProfileChange? {
        func field<T: Equatable>(_ new: T?, _ old: T?) -> FieldChange<T> { new == old ? .keep : new.map { .set($0) } ?? .clear }
        let change = ProfileChange(sex: field(sex, user.sex), birthYear: field(yearInput.value.map { Int($0) }, user.birthYear),
                                   heightCm: field(heightInput.value, user.heightCm), activity: field(activity, user.activity),
                                   goalWeightKg: field(goalWeightInput.value, user.goalWeightKg))
        return change == ProfileChange() ? nil : change
    }

    /// What the calculation needs. nil while something is missing.
    func calculation(weight: Double?, pace: GoalPace) -> GoalCalculation? {
        guard let sex, let year = yearInput.value, let height = heightInput.value, let weight else { return nil }
        return GoalCalculation(sex: sex, birthYear: Int(year), heightCm: height, weightKg: weight, activity: activity ?? ActivityLevel.light.rawValue,
                               weeklyRatePercent: pace.rawValue)
    }
}

enum ActivityLevel: Double, CaseIterable, Identifiable, Sendable {
    /// 1.2 is under what FAO/WHO/UNU give for everyday life (from 1.40): it is offered only to those who have it already.
    case sedentary = 1.2, light = 1.4, moderate = 1.55, high = 1.7

    var id: Double { rawValue }
    var title: String {
        switch self {
        case .sedentary: String(localized: "Sedentary")
        case .light: String(localized: "Light")
        case .moderate: String(localized: "Moderate")
        case .high: String(localized: "High activity")
        }
    }
    static func choices(current: Double?) -> [ActivityLevel] { current == sedentary.rawValue ? allCases : [.light, .moderate, .high] }
}

/// Weekly change in percent of the weight.
enum GoalPace: Double, CaseIterable, Identifiable, Sendable {
    case lose = -0.5, keep = 0, gain = 0.25

    var id: Double { rawValue }
    var title: String {
        switch self {
        case .lose: String(localized: "Lose 0.5% a week")
        case .keep: String(localized: "Maintain")
        case .gain: String(localized: "Gain 0.25% a week")
        }
    }
}

/// The ways into the account.
struct SignInWays: Hashable, Sendable {
    let hasPassword: Bool
    let hasGoogle: Bool
    let hasApple: Bool

    init(hasPassword: Bool, hasGoogle: Bool, hasApple: Bool) {
        self.hasPassword = hasPassword; self.hasGoogle = hasGoogle; self.hasApple = hasApple
    }
    init(_ me: Me) { self.init(hasPassword: me.hasPassword, hasGoogle: me.user.googleLinked, hasApple: me.user.appleLinked) }

    /// Never the last way in. The server refuses it too.
    var canUnlinkApple: Bool { hasApple && (hasPassword || hasGoogle) }
    var canUnlinkGoogle: Bool { hasGoogle && (hasPassword || hasApple) }
    var names: String {
        [hasPassword ? String(localized: "Password") : nil, hasApple ? "Apple" : nil, hasGoogle ? "Google" : nil].compactMap { $0 }.joined(separator: ", ")
    }
}

/// Apple or Google, linked to the account.
enum SignInService: Sendable {
    case apple, google

    /// Why it was not linked or unlinked; nil: the request was cancelled, there is nothing to say.
    func failure(_ error: any Error) -> String? {
        switch ((error as? APIError)?.code, self) {
        case (.appleTaken, _): String(localized: "This Apple account is linked to another nutri account.")
        case (.googleTaken, _): String(localized: "This Google account is linked to another nutri account.")
        case (.alreadyLinked, .apple): String(localized: "Another Apple account is linked already. Unlink it first.")
        case (.alreadyLinked, .google): String(localized: "Another Google account is linked already. Unlink it first.")
        case (.lastSignIn, _): String(localized: "This is the only way into the account. Set a password first.")
        case (.notFound, .google): String(localized: "Sign-in with Google is turned off now.")
        case (.failed, .google): String(localized: "Google was not linked. Please try again.")
        default: ErrorText.optional(error)
        }
    }
}

/// A new password, by the server's rule of 10 to 200 characters.
struct PasswordDraft: Hashable, Sendable {
    var current = ""
    var new = ""
    var again = ""

    var isMismatch: Bool { !again.isEmpty && again.count >= new.count && again != new }
    func canSave(needsCurrent: Bool) -> Bool { (10...200).contains(new.count) && new == again && (!needsCurrent || !current.isEmpty) }
}

extension AuditAction {
    /// What the AI has done. An action this version does not know is shown as the server names it.
    var title: String {
        switch action {
        case "log_food": String(localized: "Logged food")
        case "update_entry": String(localized: "Changed an entry")
        case "delete_entry": String(localized: "Deleted an entry")
        case "copy_meal": String(localized: "Copied a meal")
        case "save_food": String(localized: "Saved a food")
        case "upload_photo": String(localized: "Added a photo")
        case "save_recipe": String(localized: "Saved a recipe")
        case "set_goals": String(localized: "Changed the targets")
        case "log_weight": String(localized: "Logged the weight")
        case "connect_ai": String(localized: "AI connected")
        case "consent_given": String(localized: "Consent given")
        case "consent_revoked": String(localized: "Consent withdrawn")
        default: action
        }
    }
}

/// Moments of the account ("last used") in the person's language and time zone.
enum ProfileDate {
    static func moment(_ date: Date, in zone: TimeZone) -> String {
        date.formatted(Date.FormatStyle(locale: AppLanguage.app.locale, timeZone: zone).day().month(.abbreviated).year().hour().minute())
    }
    static func day(_ date: Date, in zone: TimeZone) -> String { ProgressDate.withYear(DiaryDate(date, in: zone)) }
}
