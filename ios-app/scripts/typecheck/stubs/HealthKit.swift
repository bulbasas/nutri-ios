// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import Foundation
open class HKObjectType: NSObject, @unchecked Sendable {}
open class HKSampleType: HKObjectType, @unchecked Sendable {}
public struct HKQuantityTypeIdentifier: Hashable, Sendable { let r: Int
    public static let dietaryEnergyConsumed = Self(r: 1), dietaryProtein = Self(r: 2), dietaryFatTotal = Self(r: 3), dietaryFatSaturated = Self(r: 4), dietaryCarbohydrates = Self(r: 5), dietarySugar = Self(r: 6), dietaryFiber = Self(r: 7), dietarySodium = Self(r: 8), bodyMass = Self(r: 9), stepCount = Self(r: 10), activeEnergyBurned = Self(r: 11) }
public struct HKCorrelationTypeIdentifier: Sendable { public static let food = Self() }
public final class HKQuantityType: HKSampleType, @unchecked Sendable { public init(_ i: HKQuantityTypeIdentifier) {} }
public final class HKCorrelationType: HKSampleType, @unchecked Sendable { public init(_ i: HKCorrelationTypeIdentifier) {} }
public enum HKMetricPrefix: Int { case none, milli, kilo }
public final class HKUnit: NSObject, @unchecked Sendable {
    public class func gram() -> Self { fatalError() }
    public class func gramUnit(with: HKMetricPrefix) -> Self { fatalError() }
    public class func kilocalorie() -> Self { fatalError() }
    public class func count() -> Self { fatalError() }
}
open class HKQuantity: NSObject, @unchecked Sendable { public init(unit: HKUnit, doubleValue: Double) {}; public func doubleValue(for: HKUnit) -> Double { 0 } }
open class HKSource: NSObject { public class func `default`() -> HKSource { HKSource() }; public var bundleIdentifier: String { "" } }
open class HKSourceRevision: NSObject { public var source: HKSource { HKSource() } }
open class HKObject: NSObject, @unchecked Sendable { public var uuid: UUID { UUID() }; public var metadata: [String: Any]? { nil }; public var sourceRevision: HKSourceRevision { HKSourceRevision() } }
open class HKSample: HKObject, @unchecked Sendable { public var startDate: Date { Date() } }
public final class HKDeletedObject: NSObject, @unchecked Sendable { public var uuid: UUID { UUID() } }
open class HKQuantitySample: HKSample, @unchecked Sendable { public convenience init(type: HKQuantityType, quantity: HKQuantity, start: Date, end: Date, metadata: [String: Any]?) { self.init() }; public var quantity: HKQuantity { fatalError() } }
open class HKCorrelation: HKSample, @unchecked Sendable { public convenience init(type: HKCorrelationType, start: Date, end: Date, objects: Set<HKSample>, metadata: [String: Any]?) { self.init() } }
public let HKMetadataKeySyncIdentifier = "", HKMetadataKeySyncVersion = "", HKMetadataKeyWasUserEntered = "", HKMetadataKeyFoodType = ""
public struct HKQueryOptions: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let strictStartDate = Self(rawValue: 1) }
open class HKQuery: NSObject {
    public class func predicateForObjects(withMetadataKey: String, allowedValues: [Any]) -> NSPredicate { fatalError() }
    public class func predicateForObjects(from source: HKSource) -> NSPredicate { fatalError() }
    public class func predicateForSamples(withStart: Date?, end: Date?, options: HKQueryOptions = []) -> NSPredicate { fatalError() }
}
public struct HKSamplePredicate<S: HKSample>: Sendable { }
extension HKSamplePredicate where S == HKQuantitySample { public static func quantitySample(type: HKQuantityType, predicate: NSPredicate? = nil) -> Self { Self() } }
extension HKSamplePredicate where S == HKCorrelation { public static func correlation(type: HKCorrelationType, predicate: NSPredicate? = nil) -> Self { Self() } }
public struct HKStatisticsOptions: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let cumulativeSum = Self(rawValue: 1) }
open class HKStatistics: NSObject, @unchecked Sendable { public func sumQuantity() -> HKQuantity? { nil } }
public struct HKStatisticsQueryDescriptor { public init(predicate: HKSamplePredicate<HKQuantitySample>, options: HKStatisticsOptions) {}; public func result(for: HKHealthStore) async throws -> HKStatistics? { nil } }
public struct HKSampleQueryDescriptor<S: HKSample> { public init(predicates: [HKSamplePredicate<S>], sortDescriptors: [SortDescriptor<S>], limit: Int? = nil) {}; public func result(for: HKHealthStore) async throws -> [S] { [] } }
public final class HKQueryAnchor: NSObject, NSSecureCoding, @unchecked Sendable { public static var supportsSecureCoding: Bool { true }; public func encode(with: NSCoder) {}; public init?(coder: NSCoder) { nil } }
public struct HKAnchoredObjectQueryDescriptor<S: HKSample>: Sendable { public init(predicates: [HKSamplePredicate<S>], anchor: HKQueryAnchor?, limit: Int? = nil) {}
    public struct Result: Sendable { public let addedSamples: [S]; public let deletedObjects: [HKDeletedObject]; public let newAnchor: HKQueryAnchor }
    public struct Results: AsyncSequence { public typealias Element = Result; public struct AsyncIterator: AsyncIteratorProtocol { public mutating func next() async throws -> Result? { nil } }; public func makeAsyncIterator() -> AsyncIterator { AsyncIterator() } }
    public func results(for: HKHealthStore) -> Results { Results() } }
public enum HKAuthorizationStatus: Int, Sendable { case notDetermined, sharingDenied, sharingAuthorized }
public enum HKAuthorizationRequestStatus: Int, Sendable { case unknown, shouldRequest, unnecessary }
public struct HKError: Error { public enum Code: Int, Sendable { case unknownError, errorHealthDataUnavailable, errorHealthDataRestricted, errorInvalidArgument, errorAuthorizationDenied, errorAuthorizationNotDetermined, errorDatabaseInaccessible, errorNoData }; public var code: Code { .unknownError } }
open class HKHealthStore: NSObject, @unchecked Sendable {
    public class func isHealthDataAvailable() -> Bool { false }
    public func authorizationStatus(for: HKObjectType) -> HKAuthorizationStatus { .notDetermined }
    public func statusForAuthorizationRequest(toShare: Set<HKSampleType>, read: Set<HKObjectType>) async throws -> HKAuthorizationRequestStatus { .unknown }
    public func requestAuthorization(toShare: Set<HKSampleType>, read: Set<HKObjectType>) async throws {}
    public func save(_ o: [HKObject]) async throws {}
    public func save(_ o: HKObject) async throws {}
    public func delete(_ o: [HKObject]) async throws {}
    public func deleteObjects(of: HKObjectType, predicate: NSPredicate) async throws -> Int { 0 }
}
