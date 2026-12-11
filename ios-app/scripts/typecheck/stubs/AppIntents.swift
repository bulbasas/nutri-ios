// AppIntents, with its buttons for SwiftUI and WidgetKit (there they are cross-import overlays), for scripts/typecheck/check.sh.
// See SwiftUI.swift for how to add to it. Xcode also reads the intents to make their metadata: literals in `title`, `phrases` and the
// display representations, \(.applicationName) in every phrase. That is not checked here.
@_exported import FoundationExtras
import SwiftUI
import WidgetKit

public protocol _IntentValue {}
extension String: _IntentValue {}
extension Int: _IntentValue {}
extension Double: _IntentValue {}
extension Bool: _IntentValue {}
extension Date: _IntentValue {}
extension URL: _IntentValue {}
extension Optional: _IntentValue where Wrapped: _IntentValue {}
extension Array: _IntentValue where Element: _IntentValue {}
extension Never: _IntentValue {}

public struct TypeDisplayRepresentation: Sendable, ExpressibleByStringInterpolation { public init(name: LocalizedStringResource, numericFormat: LocalizedStringResource? = nil) {}; public init(stringLiteral: String) {} }
public struct DisplayRepresentation: Sendable, ExpressibleByStringInterpolation {
    public struct Image: Sendable { public init(systemName: String, isTemplate: Bool? = nil) {}; public init(named: String, isTemplate: Bool? = nil) {} }
    public init(title: LocalizedStringResource, subtitle: LocalizedStringResource? = nil, image: Image? = nil) {}
    public init(stringLiteral: String) {}
}
public protocol TypeDisplayRepresentable { static var typeDisplayRepresentation: TypeDisplayRepresentation { get } }
public protocol InstanceDisplayRepresentable { var displayRepresentation: DisplayRepresentation { get } }
public protocol AppEnum: _IntentValue, TypeDisplayRepresentable, Hashable, Sendable, CaseIterable, RawRepresentable where RawValue: LosslessStringConvertible { static var caseDisplayRepresentations: [Self: DisplayRepresentation] { get } }
public protocol AppEntity: _IntentValue, TypeDisplayRepresentable, InstanceDisplayRepresentable, Identifiable, Sendable where ID: Sendable { associatedtype DefaultQuery: EntityQuery where DefaultQuery.Entity == Self; static var defaultQuery: DefaultQuery { get } }
public protocol EntityQuery: Sendable { associatedtype Entity: AppEntity; init(); func entities(for identifiers: [Entity.ID]) async throws -> [Entity]; func suggestedEntities() async throws -> [Entity] }
extension EntityQuery { public func suggestedEntities() async throws -> [Entity] { [] } }
public protocol EntityStringQuery: EntityQuery { func entities(matching string: String) async throws -> [Entity] }

public struct IntentDescription: Sendable, ExpressibleByStringInterpolation { public init(_ text: LocalizedStringResource, categoryName: LocalizedStringResource? = nil, searchKeywords: [LocalizedStringResource] = []) {}; public init(stringLiteral: String) {} }
public struct IntentDialog: Sendable, ExpressibleByStringInterpolation {
    public typealias StringInterpolation = LocalizedStringResource.StringInterpolation
    public init(_ text: LocalizedStringResource) {}
    public init(full: LocalizedStringResource, supporting: LocalizedStringResource) {}
    public init(stringLiteral: String) {}
    public init(stringInterpolation: StringInterpolation) {}
}
@propertyWrapper public final class IntentParameter<Value: _IntentValue>: @unchecked Sendable {
    public init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil) {}
    public init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default: Value, requestValueDialog: IntentDialog? = nil) {}
    /// Real: `inclusiveRange` only for Int, Double, Measurement and the like.
    public init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, inclusiveRange: (Value, Value), requestValueDialog: IntentDialog? = nil) {}
    public var wrappedValue: Value { get { fatalError() } set {} }
    public var projectedValue: IntentParameter<Value> { self }
    public func requestValue(_ dialog: IntentDialog? = nil) async throws -> Value { fatalError() }
    public func needsValueError(_ dialog: IntentDialog? = nil) -> _NeedsValueError { .init() }
    public func requestDisambiguation(among: [Value], dialog: IntentDialog? = nil) async throws -> Value { fatalError() }
    public func requestConfirmation(for value: Value, dialog: IntentDialog? = nil) async throws -> Bool { true }
}
/// DOUBT: the real type of the error is not written here; `throw $x.needsValueError(...)` is what it is for.
public struct _NeedsValueError: Error {}

public protocol IntentResult: Sendable { associatedtype Value: _IntentValue = Never }
public protocol ReturnsValue<Value>: IntentResult { var value: Value? { get } }
public protocol ProvidesDialog: IntentResult {}
public protocol ShowsSnippetView: IntentResult {}
public protocol OpensIntent: IntentResult {}
public struct _Result: IntentResult {}
public struct _ValueResult<Value: _IntentValue>: ReturnsValue, @unchecked Sendable { public var value: Value? { nil } }
public struct _DialogResult: ProvidesDialog {}
public struct _ValueDialogResult<Value: _IntentValue>: ReturnsValue, ProvidesDialog, @unchecked Sendable { public var value: Value? { nil } }
public struct _SnippetResult: ProvidesDialog, ShowsSnippetView {}
public struct _ValueSnippetResult<Value: _IntentValue>: ReturnsValue, ProvidesDialog, ShowsSnippetView, @unchecked Sendable { public var value: Value? { nil } }
public struct _OpensResult: OpensIntent {}
extension IntentResult where Self == _Result { public static func result() -> Self { .init() } }
extension IntentResult where Self == _DialogResult { public static func result(dialog: IntentDialog) -> Self { .init() } }
extension IntentResult where Self == _SnippetResult {
    public static func result<V: View>(dialog: IntentDialog, view: V) -> Self { .init() }
    public static func result<V: View>(dialog: IntentDialog, @ViewBuilder content: () -> V) -> Self { .init() }
}
extension IntentResult where Self == _OpensResult { public static func result<I: AppIntent>(opensIntent: I) -> Self { .init() } }
extension IntentResult {
    public static func result<V>(value: V) -> Self where Self == _ValueResult<V> { .init() }
    public static func result<V>(value: V, dialog: IntentDialog) -> Self where Self == _ValueDialogResult<V> { .init() }
    public static func result<V, C: View>(value: V, dialog: IntentDialog, view: C) -> Self where Self == _ValueSnippetResult<V> { .init() }
}

public enum IntentAuthenticationPolicy: Sendable { case alwaysAllowed, requiresAuthentication, requiresLocalDeviceAuthentication }
public protocol ParameterSummary {}
public struct IntentParameterSummary<Intent: AppIntent>: ParameterSummary, ExpressibleByStringInterpolation {
    public init(_ summary: IntentParameterSummary<Intent>, table: String? = nil) {}
    public init(stringLiteral: String) {}
    public init(stringInterpolation: StringInterpolation) {}
    public struct StringInterpolation: StringInterpolationProtocol { public init(literalCapacity: Int, interpolationCount: Int) {}; public mutating func appendLiteral(_ l: String) {}
        public mutating func appendInterpolation<V>(_ k: KeyPath<Intent, IntentParameter<V>>) {} }
}
public struct _NoSummary: ParameterSummary {}
public protocol AppIntent: Sendable {
    associatedtype PerformResult: IntentResult
    associatedtype SummaryContent: ParameterSummary = _NoSummary
    static var title: LocalizedStringResource { get }
    static var description: IntentDescription? { get }
    static var openAppWhenRun: Bool { get }
    static var isDiscoverable: Bool { get }
    static var authenticationPolicy: IntentAuthenticationPolicy { get }
    static var parameterSummary: SummaryContent { get }
    init()
    func perform() async throws -> PerformResult
}
extension AppIntent {
    public typealias Parameter = IntentParameter
    public typealias Summary = IntentParameterSummary<Self>
    public typealias Dependency = AppDependency
    public static var description: IntentDescription? { nil }
    public static var openAppWhenRun: Bool { false }
    public static var isDiscoverable: Bool { true }
    public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
    public func requestConfirmation() async throws {}
    public func requestConfirmation(actionName: ConfirmationActionName = .continue, dialog: IntentDialog) async throws {}
    public func requestConfirmation<V: View>(actionName: ConfirmationActionName = .continue, snippetContent: () -> V) async throws {}
}
extension AppIntent where SummaryContent == _NoSummary { public static var parameterSummary: _NoSummary { .init() } }
public struct ConfirmationActionName: Sendable { public static let `continue` = ConfirmationActionName(), add = ConfirmationActionName(), log = ConfirmationActionName(), `do` = ConfirmationActionName() }
public protocol SetValueIntent: AppIntent { associatedtype ValueType; var value: ValueType { get set } }
public protocol OpenIntent: AppIntent { associatedtype Value; var target: Value { get set } }
public struct OpenURLIntent: AppIntent { public static let title: LocalizedStringResource = ""; public init() {}; public init(_ url: URL) {}; public func perform() async throws -> some IntentResult { .result() } }
@propertyWrapper public struct AppDependency<Value: Sendable>: @unchecked Sendable { public init(key: AnyHashable? = nil) {}; public var wrappedValue: Value { fatalError() } }
public final class AppDependencyManager: @unchecked Sendable { public static let shared = AppDependencyManager(); public func add<D: Sendable>(key: AnyHashable? = nil, dependency: @autoclosure @escaping @Sendable () -> D) {} }

public struct AppShortcutPhraseToken: Sendable { public static var applicationName: AppShortcutPhraseToken { .init() } }
public struct AppShortcutPhrase<Intent: AppIntent>: ExpressibleByStringInterpolation, Sendable {
    public init(stringLiteral: String) {}
    public init(stringInterpolation: StringInterpolation) {}
    public struct StringInterpolation: StringInterpolationProtocol { public init(literalCapacity: Int, interpolationCount: Int) {}; public mutating func appendLiteral(_ l: String) {}
        public mutating func appendInterpolation(_ t: AppShortcutPhraseToken) {}
        public mutating func appendInterpolation<V>(_ k: KeyPath<Intent, IntentParameter<V>>) {} }
}
public struct AppShortcut: Sendable { public init<I: AppIntent>(intent: I, phrases: [AppShortcutPhrase<I>], shortTitle: LocalizedStringResource, systemImageName: String) {} }
@resultBuilder public struct AppShortcutsBuilder { public static func buildBlock(_ c: AppShortcut...) -> [AppShortcut] { c } }
public struct ShortcutTileColor: Sendable { public static let yellow = ShortcutTileColor(), lime = ShortcutTileColor(), orange = ShortcutTileColor(), grayBlue = ShortcutTileColor() }
public protocol AppShortcutsProvider { @AppShortcutsBuilder static var appShortcuts: [AppShortcut] { get }; static var shortcutTileColor: ShortcutTileColor { get } }
extension AppShortcutsProvider { public static var shortcutTileColor: ShortcutTileColor { .yellow }; public static func updateAppShortcutParameters() {} }

// MARK: With SwiftUI and WidgetKit

extension Button { public init<I: AppIntent>(intent: I, @ViewBuilder label: () -> L) { fatalError() } }
extension Toggle { public init<I: AppIntent>(isOn: Bool, intent: I, @ViewBuilder label: () -> L) { fatalError() } }
@resultBuilder public struct ControlWidgetTemplateBuilder { public static func buildBlock<C: ControlWidgetTemplate>(_ c: C) -> C { c } }
public struct StaticControlConfiguration<Content: ControlWidgetTemplate>: ControlWidgetConfiguration { public init(kind: String, @ControlWidgetTemplateBuilder content: @escaping () -> Content) {} }
public struct ControlWidgetButton<Label: View, Action: AppIntent>: ControlWidgetTemplate { public init(action: Action, @ViewBuilder label: @escaping () -> Label) {} }
extension ControlWidgetTemplate { public func tint(_ c: Color?) -> some ControlWidgetTemplate { self } }
public protocol WidgetConfigurationIntent: AppIntent {}
public protocol AppIntentTimelineProvider {
    associatedtype Entry: TimelineEntry
    associatedtype Intent: WidgetConfigurationIntent
    typealias Context = TimelineProviderContext
    func placeholder(in context: Context) -> Entry
    func snapshot(for configuration: Intent, in context: Context) async -> Entry
    func timeline(for configuration: Intent, in context: Context) async -> Timeline<Entry>
}
public struct AppIntentConfiguration<Intent: WidgetConfigurationIntent, Content: View>: WidgetConfiguration { public init<P: AppIntentTimelineProvider>(kind: String, intent: Intent.Type = Intent.self, provider: P, @ViewBuilder content: @escaping (P.Entry) -> Content) where P.Intent == Intent {} }
