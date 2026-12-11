import NutriKit
import XCTest
@testable import Nutri

final class RouteTests: XCTestCase {
    private func route(_ text: String) -> Route? { URL(string: text).flatMap { Route($0, host: "nutri.example.com") } }

    func testThereAndBack() {
        let all: [Route] = [.diary(nil), .diary(DiaryDate("2026-12-09")), .add(meal: nil), .add(meal: .lunch), .scan(meal: nil), .scan(meal: .snack), .recipes,
                            .recipe(id: "00000000-0000-4000-8000-000000000001"), .progress, .weigh, .profile]
        for r in all { XCTAssertEqual(Route(r.url, host: nil), r, r.url.absoluteString) }
        XCTAssertEqual(Route.add(meal: nil).url.absoluteString, "nutri://add")
    }
    func testOthersAreNotOurs() {
        XCTAssertNil(route("nutri://auth?code=1"), "the answer of the Google page belongs to the sign-in")
        XCTAssertNil(route("nutri://auth?google_link=1"), "another app cannot link its Google to the open account")
        XCTAssertNil(route("nutri://unknown"))
        XCTAssertNil(route("https://example.com/add"))
        XCTAssertEqual(route("nutri://add?meal=brunch"), .add(meal: nil), "an unknown meal is the meal of the hour")
        XCTAssertEqual(route("nutri://diary?date=yesterday"), .diary(nil))
    }
    func testSecretStaysInside() { XCTAssertFalse(Route.welcome(token: "secret").url.absoluteString.contains("secret")) }
}
