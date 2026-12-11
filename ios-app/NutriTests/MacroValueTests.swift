import NutriKit
import XCTest
@testable import Nutri

// Pure code only (Shared/MacroValue.swift, Shared/Wording.swift): runs in Xcode and, in a temporary package, on Linux.

final class MacroValueTests: XCTestCase {
    private func rest(_ eaten: Double?, of goal: Double?) -> MacroValue.Rest? { MacroValue(.protein, eaten, goal: goal).rest }

    /// The same numbers as on the site: scale.tsx, MacroBars.
    func testWhatIsLeft() {
        XCTAssertEqual(rest(72, of: 173), .toGo(101))
        XCTAssertEqual(rest(0, of: 173), .toGo(173))
        XCTAssertEqual(rest(172.4, of: 173), .toGo(1))
        XCTAssertEqual(rest(172.6, of: 173), .met, "counted from the rounded numbers")
        XCTAssertEqual(rest(173, of: 173), .met)
        XCTAssertEqual(rest(190, of: 173), .met, "a tenth over is still the target")
        XCTAssertEqual(rest(191, of: 173), .over(18))
        XCTAssertNil(rest(72, of: nil))
        XCTAssertNil(rest(72, of: 0))
        XCTAssertNil(rest(nil, of: 173), "unknown is not zero")
    }

    func testTenthsOnlyInSmallNumbers() {
        XCTAssertEqual(MacroValue(.fat, 46.4).eaten.digits, "46")
        XCTAssertTrue(["0.5", "0,5"].contains(MacroValue(.fat, 0.5).eaten.digits))
    }

    func testShareAndPercent() {
        XCTAssertEqual(MacroValue(.fat, 50, goal: 100).share, 0.5)
        XCTAssertEqual(MacroValue(.fat, 250, goal: 100).share, 1)
        XCTAssertEqual(MacroValue(.fat, nil, goal: 100).share, 0)
        XCTAssertEqual(MacroValue(.fat, 91, goal: 100).percentText, "91\u{A0}%")
        XCTAssertNil(MacroValue(.fat, nil, goal: 100).percentText)
        XCTAssertNil(MacroValue(.fat, 91).percentText)
    }

    func testUnknown() {
        XCTAssertTrue(MacroValue(.carbs, nil, goal: 100).hasUnknown)
        XCTAssertTrue(MacroValue(.carbs, 10, goal: 100, isIncomplete: true).hasUnknown)
        XCTAssertFalse(MacroValue(.carbs, 10, goal: 100).hasUnknown)
    }
}
