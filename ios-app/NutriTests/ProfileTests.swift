import NutriKit
import XCTest
@testable import Nutri

/// What the forms of "Profile" accept and what they send.
final class ProfileFormTests: XCTestCase {
    func testEmptyIsNotZero() {
        XCTAssertEqual(ProfileInput(" ", in: 0...500), .empty)
        XCTAssertEqual(ProfileInput("0", in: 0...500), .good(0))
        XCTAssertEqual(ProfileInput("12,5", in: 0...500), .good(12.5))
        XCTAssertEqual(ProfileInput("501", in: 0...500), .wrong)
        XCTAssertEqual(ProfileInput("a", in: 0...500), .wrong)
        XCTAssertEqual(ProfileInput.text(nil), "")
    }
    func testSavedNumbersCanBeReadBack() {
        for value in [1200.0, 2300, 8000] { XCTAssertEqual(ProfileInput(ProfileInput.text(value), in: 1000...8000), .good(value)) }
        XCTAssertEqual(ProfileInput(ProfileInput.text(178.5, digits: 1), in: 100...250), .good(178.5))
    }
    func testGoals() throws {
        var draft = GoalDraft(Goals(kcal: 2300, protein: 130, fat: 75, carbs: 260))
        XCTAssertEqual(draft.texts[.fiber], "")
        // 130 x 4 + 75 x 9 + 260 x 4
        XCTAssertEqual(draft.kcalFromMacros, 2235.0)
        let goals = try XCTUnwrap(draft.goals)
        XCTAssertEqual(goals.kcal, 2300)
        XCTAssertNil(goals.fiber, "an empty field is no target, not 0")
        XCTAssertFalse(draft.isVeryLow)
        draft.texts[.kcal] = "1199"
        XCTAssertTrue(draft.isVeryLow)
        XCTAssertNotNil(draft.goals, "said, not forbidden")
        draft.texts[.kcal] = "999"
        XCTAssertNil(draft.goals)
        draft.texts[.kcal] = ""
        XCTAssertNil(draft.goals)
        draft.texts[.kcal] = "1800"
        draft.texts[.fat] = ""
        XCTAssertNotNil(draft.goals)
        XCTAssertNil(draft.kcalFromMacros)
        draft.texts[.protein] = "501"
        XCTAssertNil(draft.goals)
    }
    func testAPlanFillsTheFields() {
        var draft = GoalDraft(Goals(kcal: 2300, fiber: 30))
        XCTAssertNil(draft.plan)
        draft.take(.protein)
        XCTAssertEqual(draft.goals, Goals(kcal: 2300, protein: 173, fat: 77, carbs: 230, fiber: 30))
        XCTAssertEqual(draft.plan, .protein)
        draft.texts[.carbs] = "231"
        XCTAssertNil(draft.plan, "grams of one's own")
        // More calories: the grams are those of 2300, and no plan is chosen until a tap.
        draft.take(.keto)
        draft.texts[.kcal] = "2400"
        XCTAssertNil(draft.plan)
        draft.texts[.kcal] = ""
        draft.take(.balanced)
        XCTAssertEqual(draft.texts[.protein], "144", "nothing to share without calories")
    }
    func testPasswords() {
        var draft = PasswordDraft(current: "", new: "0123456789", again: "0123456789")
        XCTAssertTrue(draft.canSave(needsCurrent: false))
        XCTAssertFalse(draft.canSave(needsCurrent: true))
        draft.again = "012345"
        XCTAssertFalse(draft.isMismatch, "still typing")
        draft.again = "0123456780"
        XCTAssertTrue(draft.isMismatch)
        draft = PasswordDraft(current: "a", new: "short", again: "short")
        XCTAssertFalse(draft.canSave(needsCurrent: true))
    }
    func testTheLastWayInStays() {
        XCTAssertFalse(SignInWays(hasPassword: false, hasGoogle: false, hasApple: true).canUnlinkApple)
        XCTAssertTrue(SignInWays(hasPassword: true, hasGoogle: false, hasApple: true).canUnlinkApple)
        XCTAssertTrue(SignInWays(hasPassword: false, hasGoogle: true, hasApple: true).canUnlinkApple)
        XCTAssertFalse(SignInWays(hasPassword: true, hasGoogle: true, hasApple: false).canUnlinkApple)
        XCTAssertFalse(SignInWays(hasPassword: false, hasGoogle: true, hasApple: false).canUnlinkGoogle)
        XCTAssertTrue(SignInWays(hasPassword: false, hasGoogle: true, hasApple: true).canUnlinkGoogle)
        XCTAssertFalse(SignInWays(hasPassword: true, hasGoogle: false, hasApple: true).canUnlinkGoogle)
    }
    func testWhyASignInIsNotLinked() {
        func words(_ service: SignInService, _ code: String) -> String? { service.failure(APIError(status: 409, code: APIError.Code(rawValue: code))) }
        XCTAssertNotEqual(words(.google, "already_linked"), words(.apple, "already_linked"))
        XCTAssertEqual(words(.google, "last_sign_in"), words(.apple, "last_sign_in"))
        XCTAssertNotEqual(words(.google, "not_found"), ErrorText.text(APIError(status: 404, code: .notFound)), "not a lost thing: Google is turned off")
        XCTAssertNotNil(words(.google, "google_taken"))
        XCTAssertNil(SignInService.google.failure(CancellationError()))
    }
    func testActivityUnderTheMinimumIsNotOffered() {
        XCTAssertFalse(ActivityLevel.choices(current: nil).contains(.sedentary))
        XCTAssertTrue(ActivityLevel.choices(current: 1.2).contains(.sedentary))
    }
}

/// The forms against the account of the demo.
@MainActor
final class ProfileAccountTests: XCTestCase {
    private func user() async throws -> UserProfile {
        let demo = Demo(.usual)
        await demo.start(.diary)
        return try XCTUnwrap(demo.app.me?.user)
    }
    func testOnlyWhatDiffersIsSent() async throws {
        let user = try await user()
        var draft = PersonDraft(user)
        XCTAssertNil(draft.change(from: user), "nothing is changed by opening the form")
        draft.birthYear = ""
        draft.height = "181,5"
        let change = try XCTUnwrap(draft.change(from: user))
        XCTAssertEqual(change.birthYear, user.birthYear == nil ? .keep : .clear)
        XCTAssertEqual(change.heightCm, .set(181.5))
        XCTAssertEqual(change.sex, .keep)
        draft.height = "18"
        XCTAssertFalse(draft.isValid)
    }
    func testCalculationNeedsEverything() async throws {
        var draft = PersonDraft(nil)
        draft.sex = .male
        draft.birthYear = "1985"
        XCTAssertNil(draft.calculation(weight: 82, pace: .keep))
        draft.height = "180"
        XCTAssertNil(draft.calculation(weight: nil, pace: .keep))
        let calculation = try XCTUnwrap(draft.calculation(weight: 82, pace: .lose))
        XCTAssertEqual(calculation.activity, 1.4)
        XCTAssertEqual(calculation.weeklyRatePercent, -0.5)
        XCTAssertEqual(calculation.birthYear, 1985)
    }
}
