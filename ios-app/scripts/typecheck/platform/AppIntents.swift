// A stub for checking types without a Mac: only what Nutri/Platform, Nutri/Intents and the widgets use, written by hand from the declarations in
// Apple's documentation (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import FoundationMissing
public protocol PersistentlyIdentifiable { static var persistentIdentifier: String { get } }
extension PersistentlyIdentifiable { public static var persistentIdentifier: String { "" } }
public protocol _IntentValue {}
extension Never: _IntentValue {}
public protocol TypeDisplayRepresentable { static var typeDisplayRepresentation: TypeDisplayRepresentation { get } }
public protocol CaseDisplayRepresentable: Hashable { static var caseDisplayRepresentations: [Self: DisplayRepresentation] { get } }
public protocol AppValue: PersistentlyIdentifiable, TypeDisplayRepresentable, _IntentValue, Sendable {}
public protocol AppEnum: AppValue, CaseDisplayRepresentable, RawRepresentable where RawValue: LosslessStringConvertible {}
public struct TypeDisplayRepresentation: Sendable { public init(name: LocalizedStringResource, numericFormat: LocalizedStringResource? = nil) {} }
public struct DisplayRepresentation: Sendable { public struct Image: Sendable {}; public init(title: LocalizedStringResource, subtitle: LocalizedStringResource? = nil, image: Image? = nil) {} }
public struct IntentDescription: Sendable { public init(_ descriptionText: LocalizedStringResource, categoryName: LocalizedStringResource? = nil, searchKeywords: [LocalizedStringResource] = []) {} }
public struct IntentDialog: Sendable { public init(_ string: LocalizedStringResource) {}; public init(full: LocalizedStringResource, supporting: LocalizedStringResource) {} }
public enum IntentAuthenticationPolicy: Sendable { case alwaysAllowed, requiresAuthentication, requiresLocalDeviceAuthentication }
public protocol AppIntent: PersistentlyIdentifiable, Sendable {
    associatedtype PerformResult: IntentResult
    static var title: LocalizedStringResource { get }
    static var description: IntentDescription? { get }
    static var authenticationPolicy: IntentAuthenticationPolicy { get }
    init()
    func perform() async throws -> PerformResult
}
extension AppIntent { public static var description: IntentDescription? { nil }; public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed } }
extension Never: AppIntent { public static var title: LocalizedStringResource { "" }; public init() { fatalError() }; public func perform() async throws -> IntentResultContainer<Never, Never, Never, Never> { .result() } }
public protocol SystemIntent: AppIntent {}
public protocol OpenIntent: SystemIntent { associatedtype Value: AppValue; var target: Value { get set } }
public protocol IntentResult: Sendable { associatedtype Dialog }
public protocol ProvidesDialog: IntentResult where Dialog == IntentDialog {}
public struct IntentResultContainer<Value, OpensAppIntent, Snippet, Dialog>: IntentResult, @unchecked Sendable where Value: _IntentValue, OpensAppIntent: AppIntent { init(x: Int) {} }
extension IntentResultContainer: ProvidesDialog where Dialog == IntentDialog {}
extension IntentResult {
    public static func result() -> Self where Self == IntentResultContainer<Never, Never, Never, Never> { Self(x: 0) }
    public static func result(dialog: IntentDialog) -> Self where Self == IntentResultContainer<Never, Never, Never, IntentDialog> { Self(x: 0) }
}
@propertyWrapper public final class IntentParameter<Value: _IntentValue & Sendable>: @unchecked Sendable {
    private var value: Value?
    public init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value? = nil, requestValueDialog: IntentDialog? = nil) { value = defaultValue }
    public var wrappedValue: Value { get { value! } set { value = newValue } }
}
extension AppIntent { public typealias Parameter = IntentParameter }
public enum AppShortcutPhraseToken: Sendable { case applicationName }
public struct AppShortcutPhrase<Intent: AppIntent>: ExpressibleByStringInterpolation, Sendable {
    public struct StringInterpolation: StringInterpolationProtocol { public init(literalCapacity: Int, interpolationCount: Int) {}; public mutating func appendLiteral(_ literal: String) {}; public mutating func appendInterpolation(_ token: AppShortcutPhraseToken) {} }
    public init(stringLiteral value: String) {}
    public init(stringInterpolation: StringInterpolation) {}
}
public struct AppShortcut: Sendable { public init<Intent: AppIntent>(intent: Intent, phrases: [AppShortcutPhrase<Intent>], shortTitle: LocalizedStringResource, systemImageName: String) {} }
@resultBuilder public struct AppShortcutsBuilder { public static func buildExpression(_ component: AppShortcut) -> AppShortcut { component }; public static func buildBlock(_ c: AppShortcut...) -> [AppShortcut] { c } }
public enum ShortcutTileColor: Sendable { case blue, grape, grayBlue, grayBrown, grayGreen, lightBlue, lime, navy, orange, pink, purple, red, tangerine, teal, yellow }
public protocol AppShortcutsProvider: Sendable { @AppShortcutsBuilder static var appShortcuts: [AppShortcut] { get }; static var shortcutTileColor: ShortcutTileColor { get } }
