import HealthKit
import ImageIO
import NutriKit
import UIKit
import XCTest
@testable import Nutri

/// The parts of Nutri/Platform that decide something. What only a real iPhone can do is checked by hand.
final class PlatformLogicTests: XCTestCase {
    // MARK: Barcodes

    func testCodesOfOneProductBecomeOne() {
        XCTAssertEqual(RetailCode.checked("4770123456789"), nil, "wrong check digit")
        XCTAssertEqual(RetailCode.checked("4006381333931"), "4006381333931")
        XCTAssertEqual(RetailCode.checked("96385074"), "96385074")
        XCTAssertEqual(RetailCode.checked("036000291452"), "0036000291452", "UPC-A is EAN-13 with a zero")
        XCTAssertEqual(RetailCode.checked("0036000291452"), "0036000291452")
    }
    func testUPCEIsExpanded() {
        XCTAssertEqual(RetailCode.expandUPCE("04252614"), "0042100005264")
        XCTAssertEqual(RetailCode.expandUPCE("425261"), "0042100005264", "without the number system and the check digit")
        XCTAssertEqual(RetailCode.expandUPCE("01234565"), "0012345000065")
        XCTAssertNil(RetailCode.expandUPCE("04252615"), "wrong check digit")
        XCTAssertNil(RetailCode.expandUPCE("abc"))
    }

    // MARK: Health

    func testHealthUnits() {
        let meal = HealthFoodSample(id: "a", version: 1, name: "Soup", moment: Date(), nutrients: Nutrients(kcal: 250, protein: 10, salt: 2.5))
        func quantity(_ nutrient: Nutrient) -> HKQuantity? { meal.values.first { $0.nutrient == nutrient }.map(HealthService.quantity) }
        XCTAssertEqual(quantity(.kcal)?.doubleValue(for: .kilocalorie()) ?? 0, 250, accuracy: 1e-9)
        XCTAssertEqual(quantity(.protein)?.doubleValue(for: .gram()) ?? 0, 10, accuracy: 1e-9)
        XCTAssertEqual(quantity(.salt)?.doubleValue(for: .gramUnit(with: .milli)) ?? 0, 1000, accuracy: 1e-6, "2.5 g of salt is 1 g of sodium")
        XCTAssertNil(quantity(.fat), "unknown is not zero")
    }
    func testHealthTypesAreDifferent() {
        XCTAssertEqual(Set(Nutrient.allCases.map(HealthService.healthType)).count, Nutrient.allCases.count)
    }
    func testStandInKeepsNoMealWithoutCalories() async {
        let health = HealthStandIn()
        let meal = HealthFoodSample(id: "1", version: 1, name: "Soup", moment: Date(), nutrients: Nutrients(kcal: 100))
        await health.save([meal])
        var count = await health.meals.count
        XCTAssertEqual(count, 1)
        var unknown = meal
        unknown.nutrients.kcal = nil
        await health.save([unknown])
        count = await health.meals.count
        XCTAssertEqual(count, 0)
    }

    // MARK: Labels and phrases

    func testSecondLookAddsOnlyMissingLines() {
        func line(_ text: String, _ y: Double, width: Double = 0.5) -> OCRLine { OCRLine(text: text, box: CGRect(x: 0.1, y: y, width: width, height: 0.05), confidence: 1) }
        let first = [line("Fat 5 g", 0.1), line("Salt 1 g", 0.5)]
        let merged = LabelReader.merged(first, with: [line("Fat 5g", 0.105, width: 0.45), line("Carbs 20 g", 0.3)])
        XCTAssertEqual(merged.map(\.text), ["Fat 5 g", "Salt 1 g", "Carbs 20 g"])
        XCTAssertEqual(LabelReader.merged([], with: first), first)
    }
    func testInventedAmountsAreDropped() {
        func item(_ amount: Double?, _ unit: String?, _ phrase: String) -> PhraseInterpretation.Item? { PhraseDrafter.checked(name: " cottage cheese ", amount: amount, unit: unit, in: phrase, .en) }
        XCTAssertEqual(item(200, "G", "200g of cottage cheese"), PhraseInterpretation.Item(name: "cottage cheese", amount: 200, unit: "g"))
        XCTAssertEqual(item(1.5, "cup", "1,5 cups of cottage cheese"), PhraseInterpretation.Item(name: "cottage cheese", amount: 1.5, unit: "cup"))
        XCTAssertEqual(item(3, nil, "three cottage cheese"), PhraseInterpretation.Item(name: "cottage cheese", amount: 3, unit: "piece"))
        XCTAssertEqual(item(150, "g", "cottage cheese"), PhraseInterpretation.Item(name: "cottage cheese"))
        XCTAssertNil(PhraseDrafter.checked(name: "  ", amount: 1, unit: nil, in: "", .en))
    }
    func testModelIsNotOfferedForRussianAndLithuanian() async {
        for language in [AppLanguage.ru, .lt] {
            let state = PhraseDrafter().state(for: language)
            XCTAssertTrue(state == .language || state == .notSupported, "Apple's model has learned \(language.rawValue): update the screen")
        }
    }

    // MARK: Photos

    func testPhotoIsSmallUprightAndWithoutPlaceOrDate() throws {
        // A wide picture that says "turn me": on the screen it is 1500 x 3000.
        let size = CGSize(width: 3000, height: 1500)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { UIColor.orange.setFill(); $0.fill(CGRect(origin: .zero, size: size)) }
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(image.cgImage), [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 54.7, kCGImagePropertyGPSLatitudeRef: "N"],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:12:10 12:00:00"],
        ] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let ready = try PhotoProcessor.jpeg(from: data as Data)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(ready as CFData, nil))
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, 800)
        XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, 1600)
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary])
        XCTAssertNil((properties[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifDateTimeOriginal])
        XCTAssertThrowsError(try PhotoProcessor.jpeg(from: Data("not a picture".utf8)))
    }

    // MARK: Keychain and files (the simulator has both)

    func testTokenIsKeptReplacedAndForgotten() async throws {
        let keychain = SessionKeychain(service: "lt.impulsera.nutri.tests")
        try await keychain.setToken(nil)
        var token = try await keychain.token()
        XCTAssertNil(token)
        try await keychain.setToken("one")
        try await keychain.setToken("two")
        token = try await keychain.token()
        XCTAssertEqual(token, "two")
        try await keychain.setToken(nil)
        token = try await keychain.token()
        XCTAssertNil(token)
    }
    func testFolderIsOutOfBackups() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nutri-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let made = try StorageFolders.protected(folder)
        XCTAssertEqual(try made.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    // MARK: Settings of the build

    func testInfoPlist() {
        let info = Bundle.main.infoDictionary ?? [:]
        for key in ["NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription", "NSCameraUsageDescription"] { XCTAssertNotNil(info[key] as? String, key) }
        XCTAssertEqual(info["BGTaskSchedulerPermittedIdentifiers"] as? [String], [BackgroundRefresh.id])
        XCTAssertEqual((info["NutriServer"] as? String).flatMap(URL.init(string:))?.scheme, "https")
        XCTAssertNotNil(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        XCTAssertEqual(Set(Bundle.main.localizations).intersection(["en", "ru", "lt"]).count, 3)
        for name in ["bg", "surface", "ink", "yolk", "line", "onAction"] { XCTAssertNotNil(UIColor(named: name), name) }
    }
}
