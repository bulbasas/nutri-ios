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

    /// The card of the first day: every field is needed, and what is wrong is named.
    func testTheFirstTargetSaysWhatIsWrong() throws {
        var draft = BeginDraft(nil, weight: nil)
        XCTAssertEqual(draft.person.activity, ActivityLevel.light.rawValue, "light, as in the profile")
        for field in BeginDraft.Field.allCases {
            XCTAssertEqual(draft.problem(field, thisYear: 2026), .missing, "\(field)")
            XCTAssertNotNil(draft.message(field, thisYear: 2026))
        }
        XCTAssertNil(draft.calculation(thisYear: 2026))
        draft.person.sex = .female
        XCTAssertNil(draft.problem(.sex, thisYear: 2026))

        draft.person.height = "1,75"
        XCTAssertEqual(draft.problem(.height, thisYear: 2026), .metres)
        draft.person.height = "1.75"
        XCTAssertEqual(draft.problem(.height, thisYear: 2026), .metres)
        draft.person.height = "17"
        XCTAssertEqual(draft.problem(.height, thisYear: 2026), .outOfRange)
        draft.person.height = "abc"
        XCTAssertEqual(draft.problem(.height, thisYear: 2026), .notANumber)
        draft.person.height = "175,5"
        XCTAssertNil(draft.problem(.height, thisYear: 2026))

        let years: [String: BeginDraft.Problem?] = ["2027": .futureYear, "2009": .underAge, "2008": nil, "85": .notAYear, "1985,5": .notAYear,
                                                     "1899": .notAYear, "year": .notAYear, "1985": nil]
        for (year, problem) in years {
            draft.person.birthYear = year
            XCTAssertEqual(draft.problem(.birthYear, thisYear: 2026), problem, year)
        }
        draft.person.birthYear = "2027"
        let future = draft.message(.birthYear, thisYear: 2026)
        draft.person.birthYear = "2010"
        XCTAssertNotEqual(draft.message(.birthYear, thisYear: 2026), future, "a child and a year to come are told apart")
        draft.person.birthYear = "1985"

        draft.weight = "650"
        XCTAssertEqual(draft.problem(.weight, thisYear: 2026), .outOfRange)
        XCTAssertNil(draft.calculation(thisYear: 2026))
        draft.weight = "65,5"
        let calculation = try XCTUnwrap(draft.calculation(thisYear: 2026))
        XCTAssertEqual(calculation.weightKg, 65.5)
        XCTAssertEqual(calculation.heightCm, 175.5)
        XCTAssertEqual(calculation.weeklyRatePercent, 0, "keeping the weight")
        XCTAssertEqual(draft.weightToLog, 65.5)
    }
    /// The same data give the profile and the card the same calculation, so the same number.
    func testTheCardCalculatesAsTheProfile() throws {
        let user = DemoData(language: .en, today: DiaryDate("2026-12-10")!).me.user
        let card = BeginDraft(user, weight: 66)
        XCTAssertNil(card.weightToLog, "the diary has this weight already")
        XCTAssertEqual(card.calculation(thisYear: 2026), PersonDraft(user).calculation(weight: 66, pace: .keep))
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
