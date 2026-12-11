// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import Foundation
public enum UNAuthorizationStatus: Int, Sendable { case notDetermined, denied, authorized, provisional, ephemeral }
open class UNNotificationSettings: NSObject, @unchecked Sendable { public var authorizationStatus: UNAuthorizationStatus { .denied } }
public struct UNAuthorizationOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let alert = Self(rawValue: 1), sound = Self(rawValue: 2) }
open class UNNotificationContent: NSObject, @unchecked Sendable { public var categoryIdentifier: String { get { "" } set {} }; public var userInfo: [AnyHashable: Any] { get { [:] } set {} } }
open class UNNotificationSound: NSObject, @unchecked Sendable { public class var `default`: UNNotificationSound { UNNotificationSound() } }
open class UNMutableNotificationContent: UNNotificationContent, @unchecked Sendable { public var title = "", body = ""; public var sound: UNNotificationSound? }
open class UNNotificationTrigger: NSObject, @unchecked Sendable {}
open class UNCalendarNotificationTrigger: UNNotificationTrigger, @unchecked Sendable { public init(dateMatching: DateComponents, repeats: Bool) {} }
open class UNNotificationRequest: NSObject, @unchecked Sendable { public init(identifier: String, content: UNNotificationContent, trigger: UNNotificationTrigger?) {}; public var identifier: String { "" }; public var content: UNNotificationContent { fatalError() } }
open class UNNotification: NSObject, @unchecked Sendable { public var request: UNNotificationRequest { fatalError() } }
open class UNNotificationResponse: NSObject, @unchecked Sendable { public var notification: UNNotification { fatalError() }; public var actionIdentifier: String { "" } }
public let UNNotificationDismissActionIdentifier = "dismiss", UNNotificationDefaultActionIdentifier = "default"
public struct UNNotificationPresentationOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue } }
public struct UNNotificationActionOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let foreground = Self(rawValue: 4) }
public struct UNNotificationCategoryOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue } }
open class UNNotificationAction: NSObject { public init(identifier: String, title: String, options: UNNotificationActionOptions = []) {} }
open class UNNotificationCategory: NSObject { public init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String], options: UNNotificationCategoryOptions = []) {} }
public protocol UNUserNotificationCenterDelegate: NSObjectProtocol {
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping @Sendable () -> Void)
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void)
}
open class UNUserNotificationCenter: NSObject, @unchecked Sendable {
    public class func current() -> UNUserNotificationCenter { UNUserNotificationCenter() }
    public weak var delegate: (any UNUserNotificationCenterDelegate)?
    public func notificationSettings() async -> UNNotificationSettings { UNNotificationSettings() }
    public func requestAuthorization(options: UNAuthorizationOptions = []) async throws -> Bool { false }
    public func pendingNotificationRequests() async -> [UNNotificationRequest] { [] }
    public func add(_ r: UNNotificationRequest) async throws {}
    public func removePendingNotificationRequests(withIdentifiers: [String]) {}
    public func removeDeliveredNotifications(withIdentifiers: [String]) {}
    public func removeAllPendingNotificationRequests() {}
    public func removeAllDeliveredNotifications() {}
    public func setNotificationCategories(_ c: Set<UNNotificationCategory>) {}
}
