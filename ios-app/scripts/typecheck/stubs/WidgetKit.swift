// WidgetKit, and the part of SwiftUI that only widgets use, for scripts/typecheck/check.sh. See SwiftUI.swift for how to add to it.
@_exported import SwiftUI

public enum WidgetFamily: Int, CaseIterable, Sendable { case systemSmall, systemMedium, systemLarge, systemExtraLarge, accessoryCircular, accessoryRectangular, accessoryInline }
public struct WidgetRenderingMode: Equatable, Sendable { public static var fullColor: Self { .init() }; public static var accented: Self { .init() }; public static var vibrant: Self { .init() } }
public struct WidgetInfo: Sendable { public let kind: String, family: WidgetFamily }
public final class WidgetCenter: @unchecked Sendable {
    public static let shared = WidgetCenter()
    public func reloadAllTimelines() {}
    public func reloadTimelines(ofKind: String) {}
    public func getCurrentConfigurations(_ completion: @escaping (Result<[WidgetInfo], any Error>) -> Void) {}
}
public final class ControlCenter: @unchecked Sendable { public static let shared = ControlCenter(); public func reloadAllControls() {}; public func reloadControls(ofKind: String) {} }

public struct TimelineEntryRelevance: Codable, Hashable, Sendable { public init(score: Float, duration: TimeInterval = 0) {} }
public protocol TimelineEntry { var date: Date { get }; var relevance: TimelineEntryRelevance? { get } }
extension TimelineEntry { public var relevance: TimelineEntryRelevance? { nil } }
public struct TimelineReloadPolicy: Equatable, Sendable { public static let atEnd = TimelineReloadPolicy(), never = TimelineReloadPolicy(); public static func after(_ d: Date) -> TimelineReloadPolicy { .never } }
public struct Timeline<EntryType: TimelineEntry> { public let entries: [EntryType]; public let policy: TimelineReloadPolicy; public init(entries: [EntryType], policy: TimelineReloadPolicy) { self.entries = entries; self.policy = policy } }
extension Timeline: Sendable where EntryType: Sendable {}
public struct TimelineProviderContext { public let family: WidgetFamily, isPreview: Bool, displaySize: CGSize }
public protocol TimelineProvider {
    associatedtype Entry: TimelineEntry
    typealias Context = TimelineProviderContext
    func placeholder(in context: Context) -> Entry
    @preconcurrency func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void)
    @preconcurrency func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void)
}

@MainActor @preconcurrency public protocol WidgetConfiguration {}
@MainActor @preconcurrency public protocol Widget { associatedtype Body: WidgetConfiguration; init(); var body: Body { get } }
public struct _Widgets: Widget { public init() {}; public var body: _NoConfiguration { _NoConfiguration() } }
public struct _NoConfiguration: WidgetConfiguration {}
@resultBuilder public struct WidgetBundleBuilder {
    public static func buildExpression<C: Widget>(_ c: C) -> _Widgets { _Widgets() }
    public static func buildExpression<C: ControlWidget>(_ c: C) -> _Widgets { _Widgets() }
    public static func buildBlock(_ c: _Widgets...) -> _Widgets { _Widgets() }
}
@MainActor @preconcurrency public protocol WidgetBundle { associatedtype Body: Widget; init(); @WidgetBundleBuilder var body: Body { get } }
extension WidgetBundle { public static func main() {} }
extension Widget { public static func main() {} }
public struct StaticConfiguration<Content: View>: WidgetConfiguration { public init<P: TimelineProvider>(kind: String, provider: P, @ViewBuilder content: @escaping (P.Entry) -> Content) {} }
extension WidgetConfiguration {
    public func configurationDisplayName(_ k: LocalizedStringKey) -> some WidgetConfiguration { self }
    @_disfavoredOverload public func configurationDisplayName(_ r: LocalizedStringResource) -> some WidgetConfiguration { self }
    public func description(_ k: LocalizedStringKey) -> some WidgetConfiguration { self }
    @_disfavoredOverload public func description(_ r: LocalizedStringResource) -> some WidgetConfiguration { self }
    public func supportedFamilies(_ f: [WidgetFamily]) -> some WidgetConfiguration { self }
    public func contentMarginsDisabled() -> some WidgetConfiguration { self }
    public func containerBackgroundRemovable(_ r: Bool = true) -> some WidgetConfiguration { self }
}
public struct AccessoryWidgetBackground: View { public init() {}; public var body: Never { fatalError() } }
public struct ContainerBackgroundPlacement: Hashable, Sendable { public static let widget = ContainerBackgroundPlacement() }
extension View {
    public func containerBackground<S: ShapeStyle>(_ s: S, for: ContainerBackgroundPlacement) -> some View { EmptyView() }
    public func containerBackground<V: View>(for: ContainerBackgroundPlacement, alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { EmptyView() }
    public func widgetURL(_ url: URL?) -> some View { EmptyView() }
    public func widgetAccentable(_ a: Bool = true) -> some View { EmptyView() }
    public func widgetLabel(_ k: LocalizedStringKey) -> some View { EmptyView() }
    public func widgetLabel<L: View>(@ViewBuilder label: () -> L) -> some View { EmptyView() }
    public func invalidatableContent(_ i: Bool = true) -> some View { EmptyView() }
}
extension EnvironmentValues {
    /// The real one can also be written since iOS 17, for previews.
    public var widgetFamily: WidgetFamily { .systemSmall }
    public var widgetRenderingMode: WidgetRenderingMode { get { .fullColor } set {} }
    public var showsWidgetContainerBackground: Bool { true }
    public var widgetContentMargins: EdgeInsets { EdgeInsets() }
}

// Controls (Control Centre, the Lock Screen, the Action button). iOS 18. Their configurations need an intent: AppIntents.swift.
@MainActor @preconcurrency public protocol ControlWidgetConfiguration {}
@MainActor @preconcurrency public protocol ControlWidget { associatedtype Body: ControlWidgetConfiguration; init(); var body: Body { get } }
@MainActor @preconcurrency public protocol ControlWidgetTemplate {}
extension ControlWidgetConfiguration {
    public func displayName(_ r: LocalizedStringResource) -> some ControlWidgetConfiguration { self }
    public func description(_ r: LocalizedStringResource) -> some ControlWidgetConfiguration { self }
}
