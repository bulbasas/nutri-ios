// A stub for checking types without a Mac: only what Nutri/Platform, Nutri/Intents and the widgets use, written by hand from the declarations in
// Apple's documentation (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import SwiftUI
import AppIntents
public final class WidgetCenter: @unchecked Sendable { public static let shared = WidgetCenter(); public func reloadAllTimelines() {}; public func reloadTimelines(ofKind kind: String) {} }
public enum WidgetFamily: Int, Sendable, CaseIterable { case systemSmall, systemMedium, systemLarge, systemExtraLarge, accessoryCircular, accessoryRectangular, accessoryInline }
public struct WidgetRenderingMode: Equatable, Sendable { let r: Int; public static let fullColor = Self(r: 0), accented = Self(r: 1), vibrant = Self(r: 2) }
extension EnvironmentValues { public var widgetFamily: WidgetFamily { .systemSmall }; public var widgetRenderingMode: WidgetRenderingMode { get { .fullColor } set {} } }
public protocol TimelineEntry { var date: Date { get } }
public struct TimelineReloadPolicy: Equatable, Sendable { public static let atEnd = Self(), never = Self(); public static func after(_ date: Date) -> Self { Self() } }
public struct Timeline<EntryType: TimelineEntry> { public let entries: [EntryType]; public let policy: TimelineReloadPolicy; public init(entries: [EntryType], policy: TimelineReloadPolicy) { self.entries = entries; self.policy = policy } }
extension Timeline: Sendable where EntryType: Sendable {}
public struct TimelineProviderContext: Sendable { public let isPreview: Bool; public let family: WidgetFamily }
public protocol TimelineProvider {
    associatedtype Entry: TimelineEntry
    typealias Context = TimelineProviderContext
    func placeholder(in context: Context) -> Entry
    @preconcurrency func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void)
    @preconcurrency func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void)
}
@MainActor @preconcurrency public protocol WidgetConfiguration {}
struct AnyWidgetConfiguration: WidgetConfiguration { nonisolated init() {} }
extension WidgetConfiguration {
    public func configurationDisplayName(_ displayName: LocalizedStringResource) -> some WidgetConfiguration { AnyWidgetConfiguration() }
    public func description(_ description: LocalizedStringResource) -> some WidgetConfiguration { AnyWidgetConfiguration() }
    public func supportedFamilies(_ families: [WidgetFamily]) -> some WidgetConfiguration { AnyWidgetConfiguration() }
}
@MainActor @preconcurrency public struct StaticConfiguration<Content: View>: WidgetConfiguration { public init<Provider: TimelineProvider>(kind: String, provider: Provider, @ViewBuilder content: @escaping (Provider.Entry) -> Content) {} }
@MainActor @preconcurrency public protocol Widget { associatedtype Body: WidgetConfiguration; init(); var body: Body { get } }
@MainActor @preconcurrency public protocol ControlWidgetConfiguration {}
struct AnyControlConfiguration: ControlWidgetConfiguration { nonisolated init() {} }
extension ControlWidgetConfiguration {
    public func displayName(_ displayName: LocalizedStringResource) -> some ControlWidgetConfiguration { AnyControlConfiguration() }
    public func description(_ description: LocalizedStringResource) -> some ControlWidgetConfiguration { AnyControlConfiguration() }
}
@MainActor @preconcurrency public protocol ControlWidget { associatedtype Body: ControlWidgetConfiguration; init(); var body: Body { get } }
@MainActor @preconcurrency public protocol ControlWidgetTemplate {}
@MainActor @preconcurrency public struct StaticControlConfiguration<Content: ControlWidgetTemplate>: ControlWidgetConfiguration { public init(kind: String, content: @escaping () -> Content) {} }
public struct ControlWidgetButtonDefaultActionLabel: View { public var body: Never { fatalError() } }
@MainActor @preconcurrency public struct ControlWidgetButton<Label: View, ActionLabel: View, Action>: ControlWidgetTemplate {
    public init(action: Action, @ViewBuilder label: @escaping () -> Label) where ActionLabel == ControlWidgetButtonDefaultActionLabel, Action: AppIntent {}
}
public struct AnyBundledWidget { init() {} }
@resultBuilder public struct WidgetBundleBuilder {
    @MainActor public static func buildExpression<W: Widget>(_ w: W) -> AnyBundledWidget { AnyBundledWidget() }
    @MainActor public static func buildExpression<W: ControlWidget>(_ w: W) -> AnyBundledWidget { AnyBundledWidget() }
    @MainActor public static func buildBlock(_ w: AnyBundledWidget...) -> some Widget { BundledWidgets() }
}
struct BundledWidgets: Widget { nonisolated init() {}; var body: some WidgetConfiguration { AnyWidgetConfiguration() } }
@MainActor @preconcurrency public protocol WidgetBundle { associatedtype Body: Widget; init(); @WidgetBundleBuilder var body: Body { get } }
extension WidgetBundle { public static func main() {} }
public struct AccessoryWidgetBackground: View { public init() {}; public var body: Never { fatalError() } }
extension View { public func widgetURL(_ url: URL?) -> some View { self }; public func widgetAccentable(_ accentable: Bool = true) -> some View { self } }
