// SwiftUI for scripts/typecheck/check.sh: declarations without behaviour, after developer.apple.com (apple.mjs prints them, verify.mjs
// compares names and labels). Only what nutri uses or is likely to use. "No such member" may mean "not here yet": look it up with apple.mjs
// and add it. Newer than iOS 18: `@available(*, deprecated, message: "iOS 26.0")`, check.sh then asks for `#available` around it.
// DOUBT: a comment at the declarations the documentation does not settle.
@_exported import Observation
@_exported import UIKit

@MainActor @preconcurrency public protocol View {
    associatedtype Body: View
    @ViewBuilder @MainActor @preconcurrency var body: Self.Body { get }
}
extension Never: View { public typealias Body = Never; public var body: Never { fatalError() } }
public protocol _Primitive: View where Body == Never {}
extension _Primitive { public var body: Never { fatalError() } }

public struct EmptyView: _Primitive { public init() {} }
public struct TupleView<T>: _Primitive { init(_ t: T) {} }
public struct AnyView: _Primitive { public init<V: View>(_ v: V) {} }
public struct _ConditionalContent<A, B>: _Primitive {}
extension Optional: View where Wrapped: View { public typealias Body = Never; public var body: Never { fatalError() } }
public struct Group<Content: View>: _Primitive { public init(@ViewBuilder content: () -> Content) {} }

@resultBuilder public struct ViewBuilder {
    public static func buildExpression<C: View>(_ c: C) -> C { c }
    public static func buildBlock() -> EmptyView { EmptyView() }
    public static func buildBlock<C: View>(_ c: C) -> C { c }
    public static func buildBlock<each C: View>(_ c: repeat each C) -> TupleView<(repeat each C)> { TupleView((repeat each c)) }
    public static func buildIf<C: View>(_ c: C?) -> C? { c }
    public static func buildEither<A: View, B: View>(first: A) -> _ConditionalContent<A, B> { fatalError() }
    public static func buildEither<A: View, B: View>(second: B) -> _ConditionalContent<A, B> { fatalError() }
    public static func buildLimitedAvailability<C: View>(_ c: C) -> AnyView { AnyView(c) }
}

@MainActor @preconcurrency public protocol ViewModifier {
    associatedtype Body: View
    typealias Content = _ViewModifier_Content<Self>
    @ViewBuilder @MainActor @preconcurrency func body(content: Self.Content) -> Self.Body
}
public struct _ViewModifier_Content<M>: _Primitive {}
public struct ModifiedContent<C, M>: _Primitive {}

// MARK: State

public protocol DynamicProperty {}
public struct Transaction { public init() {}; public init(animation: Animation?) {}; public var disablesAnimations: Bool { get { false } set {} } }
public func withTransaction<R>(_ t: Transaction, _ body: () throws -> R) rethrows -> R { try body() }
@propertyWrapper public struct Namespace: DynamicProperty { public init() {}; public struct ID: Hashable, Sendable {}; public var wrappedValue: ID { ID() } }
@propertyWrapper public struct GestureState<Value>: DynamicProperty { public init(wrappedValue: Value) {}; public var wrappedValue: Value { fatalError() }; public var projectedValue: GestureState<Value> { self } }
@dynamicMemberLookup @propertyWrapper public struct Binding<Value> {
    public subscript<S>(dynamicMember k: WritableKeyPath<Value, S>) -> Binding<S> { fatalError() }
    public var wrappedValue: Value { get { fatalError() } nonmutating set {} }
    public var projectedValue: Binding<Value> { self }
    public init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {}
    public static func constant(_ v: Value) -> Binding<Value> { fatalError() }
    public init(projectedValue: Binding<Value>) {}
    public init<V>(_ base: Binding<V>) where Value == V? {}
    public init?(_ base: Binding<Value?>) {}
    public func animation(_ a: Animation? = .default) -> Binding<Value> { self }
}
@propertyWrapper public struct State<Value>: DynamicProperty {
    public init(wrappedValue: Value) {}
    public init(initialValue: Value) {}
    public var wrappedValue: Value { get { fatalError() } nonmutating set {} }
    public var projectedValue: Binding<Value> { fatalError() }
}
extension State where Value: ExpressibleByNilLiteral { public init() { self.init(wrappedValue: nil) } }
@dynamicMemberLookup @propertyWrapper public struct Bindable<Value> {
    public var wrappedValue: Value
    public var projectedValue: Bindable<Value> { self }
    public init(wrappedValue: Value) where Value: AnyObject & Observable { self.wrappedValue = wrappedValue }
    public init(_ wrappedValue: Value) where Value: AnyObject & Observable { self.wrappedValue = wrappedValue }
    public subscript<S>(dynamicMember k: ReferenceWritableKeyPath<Value, S>) -> Binding<S> { fatalError() }
}
@propertyWrapper public struct Environment<Value>: DynamicProperty {
    public init(_ k: KeyPath<EnvironmentValues, Value>) {}
    public init(_ t: Value.Type) where Value: AnyObject & Observable {}
    public init<T: AnyObject & Observable>(_ t: T.Type) where Value == T? {}
    public var wrappedValue: Value { fatalError() }
}
@propertyWrapper public struct ScaledMetric<Value: BinaryFloatingPoint>: DynamicProperty {
    public init(wrappedValue: Value, relativeTo: Font.TextStyle) {}
    public init(wrappedValue: Value) {}
    public var wrappedValue: Value { fatalError() }
}
@propertyWrapper public struct FocusState<Value: Hashable>: DynamicProperty {
    public init() where Value == Bool {}
    public init<T: Hashable>() where Value == T? {}
    public var wrappedValue: Value { get { fatalError() } nonmutating set {} }
    public var projectedValue: Binding { fatalError() }
    @propertyWrapper public struct Binding { public init() {}; public var wrappedValue: Value { get { fatalError() } nonmutating set {} }; public var projectedValue: Binding { self } }
}
@propertyWrapper public struct AppStorage<Value>: DynamicProperty {
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Bool {}
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Int {}
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Double {}
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == String {}
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == String {}
    public var wrappedValue: Value { get { fatalError() } nonmutating set {} }
    public var projectedValue: Binding<Value> { fatalError() }
}

public protocol EnvironmentKey { associatedtype Value; static var defaultValue: Value { get } }
@MainActor @preconcurrency public struct OpenURLAction: Sendable {
    public struct Result: Sendable { public static let handled = Result(), discarded = Result(), systemAction = Result() }
    public init(handler: @escaping (URL) -> Result) {}
    public func callAsFunction(_ url: URL) {}
    public func callAsFunction(_ url: URL, completion: @escaping (_ accepted: Bool) -> Void) {}
}
@MainActor @preconcurrency public struct DismissAction { public func callAsFunction() {} }
@MainActor @preconcurrency public struct DismissSearchAction { public func callAsFunction() {} }
@MainActor @preconcurrency public struct RefreshAction: Sendable { public func callAsFunction() async {} }
public struct RedactionReasons: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
    public static let placeholder = RedactionReasons(rawValue: 1), privacy = RedactionReasons(rawValue: 2), invalidated = RedactionReasons(rawValue: 4) }
public enum ScenePhase: Comparable { case background, inactive, active }
public enum ColorSchemeContrast { case standard, increased }
public struct EnvironmentValues {
    public var defaultMinListRowHeight: CGFloat { get { 0 } set {} }
    public init() {}
    public subscript<K: EnvironmentKey>(k: K.Type) -> K.Value { get { fatalError() } set {} }
    public var dynamicTypeSize: DynamicTypeSize { get { fatalError() } set {} }
    public var isEnabled: Bool { get { true } set {} }
    public var colorScheme: ColorScheme { get { fatalError() } set {} }
    public var accessibilityReduceMotion: Bool { true }
    public var accessibilityVoiceOverEnabled: Bool { true }
    public var accessibilityDifferentiateWithoutColor: Bool { true }
    public var accessibilityReduceTransparency: Bool { true }
    public var accessibilityShowButtonShapes: Bool { true }
    public var colorSchemeContrast: ColorSchemeContrast { .standard }
    public var legibilityWeight: LegibilityWeight? { get { nil } set {} }
    public var layoutDirection: LayoutDirection { get { fatalError() } set {} }
    public var displayScale: CGFloat { get { 1 } set {} }
    public var isSearching: Bool { false }
    public var dismissSearch: DismissSearchAction { fatalError() }
    public var refresh: RefreshAction? { nil }
    public var isPresented: Bool { true }
    public var redactionReasons: RedactionReasons { get { [] } set {} }
    public var isLuminanceReduced: Bool { get { false } set {} }
    public var openURL: OpenURLAction { get { fatalError() } set {} }
    public var dismiss: DismissAction { fatalError() }
    public var scenePhase: ScenePhase { get { fatalError() } set {} }
    public var locale: Locale { get { fatalError() } set {} }
    public var calendar: Calendar { get { fatalError() } set {} }
    public var timeZone: TimeZone { get { fatalError() } set {} }
}

public enum LegibilityWeight: Hashable, Sendable { case regular, bold }
public enum LayoutDirection: Hashable, CaseIterable, Sendable { case leftToRight, rightToLeft }

// MARK: Values

public struct Animation: Equatable, Sendable {
    public static let `default` = Animation()
    public static func spring(response: Double = 0.5, dampingFraction: Double = 0.825, blendDuration: Double = 0) -> Animation { Animation() }
    public static func easeOut(duration: Double) -> Animation { Animation() }
    public static func easeInOut(duration: Double) -> Animation { Animation() }
    public static func linear(duration: Double) -> Animation { Animation() }
    public static func smooth(duration: Double = 0.5, extraBounce: Double = 0.0) -> Animation { Animation() }
    public static func snappy(duration: Double = 0.5, extraBounce: Double = 0.0) -> Animation { Animation() }
    public static let linear = Animation(), easeIn = Animation(), easeOut = Animation(), easeInOut = Animation(), smooth = Animation(), snappy = Animation(), spring = Animation()
    public func delay(_ d: Double) -> Animation { self }
    public func repeatForever(autoreverses: Bool = true) -> Animation { self }
}
@discardableResult public func withAnimation<R>(_ a: Animation? = .default, _ body: () throws -> R) rethrows -> R { try body() }
public struct AnyTransition: Sendable {
    public static let opacity = AnyTransition(), identity = AnyTransition()
    public static func move(edge: Edge) -> AnyTransition { AnyTransition() }
    public func combined(with: AnyTransition) -> AnyTransition { self }
}
public struct ContentTransition: Sendable { public static let opacity = ContentTransition(), identity = ContentTransition(); public static func numericText(countsDown: Bool = false) -> ContentTransition { .opacity } }
public protocol VectorArithmetic: AdditiveArithmetic { mutating func scale(by: Double); var magnitudeSquared: Double { get } }
extension Double: VectorArithmetic { public mutating func scale(by r: Double) { self *= r }; public var magnitudeSquared: Double { self * self } }
public protocol Animatable { associatedtype AnimatableData: VectorArithmetic; var animatableData: AnimatableData { get set } }

public enum Edge: Int8, CaseIterable, Sendable { case top, leading, bottom, trailing; public struct Set: OptionSet, Sendable { public let rawValue: Int8; public init(rawValue: Int8) { self.rawValue = rawValue }
    public static let top = Set(rawValue: 1), leading = Set(rawValue: 2), bottom = Set(rawValue: 4), trailing = Set(rawValue: 8), all = Set(rawValue: 15), horizontal = Set(rawValue: 10), vertical = Set(rawValue: 5) } }
public enum HorizontalEdge { case leading, trailing }
public enum VerticalEdge { case top, bottom }
public struct EdgeInsets: Equatable, Sendable { public var top: CGFloat = 0, leading: CGFloat = 0, bottom: CGFloat = 0, trailing: CGFloat = 0; public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {}; public init() {} }
public struct HorizontalAlignment: Equatable, Sendable { public static let leading = HorizontalAlignment(), center = HorizontalAlignment(), trailing = HorizontalAlignment() }
public struct VerticalAlignment: Equatable, Sendable { public static let top = VerticalAlignment(), center = VerticalAlignment(), bottom = VerticalAlignment(), firstTextBaseline = VerticalAlignment(), lastTextBaseline = VerticalAlignment() }
public struct Alignment: Equatable, Sendable { public static let leading = Alignment(), center = Alignment(), trailing = Alignment(), top = Alignment(), bottom = Alignment(), topLeading = Alignment(), topTrailing = Alignment(), bottomLeading = Alignment(), bottomTrailing = Alignment() }
public enum TextAlignment { case leading, center, trailing }
public struct UnitPoint: Hashable, Sendable { public init() {}; public init(x: CGFloat, y: CGFloat) {}
    public static let zero = UnitPoint(), center = UnitPoint(), top = UnitPoint(), bottom = UnitPoint(), leading = UnitPoint(), trailing = UnitPoint(), topLeading = UnitPoint(), topTrailing = UnitPoint(), bottomLeading = UnitPoint(), bottomTrailing = UnitPoint() }
@frozen public enum Axis: Int8, CaseIterable, Sendable { case horizontal, vertical; public struct Set: OptionSet, Sendable { public let rawValue: Int8; public init(rawValue: Int8) { self.rawValue = rawValue }; public static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2) } }
public enum Visibility { case automatic, visible, hidden }
public enum ColorScheme { case light, dark }
public enum DynamicTypeSize: Comparable, Hashable, CaseIterable { case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5; public var isAccessibilitySize: Bool { self >= .accessibility1 } }

public struct Font: Hashable, Sendable {
    public struct Weight: Hashable, Sendable { public static let regular = Weight(), medium = Weight(), semibold = Weight(), bold = Weight(), heavy = Weight() }
    public struct Width: Hashable, Sendable { public static let condensed = Width(), standard = Width(), compressed = Width() }
    public enum Design: Hashable, Sendable { case `default`, rounded, monospaced, serif }
    public enum TextStyle: CaseIterable, Sendable { case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2 }
    public static let largeTitle = Font(), title = Font(), title2 = Font(), title3 = Font(), headline = Font(), subheadline = Font(), body = Font(), callout = Font(), footnote = Font(), caption = Font(), caption2 = Font()
    public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font { Font() }
    public static func system(_ s: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font { Font() }
    public func weight(_ w: Weight) -> Font { self }
    public func width(_ w: Width) -> Font { self }
    public func monospacedDigit() -> Font { self }
    public func bold() -> Font { self }
}

// MARK: Styles and shapes

public protocol ShapeStyle: Sendable {}
public struct Color: ShapeStyle, Hashable, _Primitive, Sendable {
    public init(_ name: String, bundle: Bundle? = nil) {}
    public static let primary = Color(""), secondary = Color(""), clear = Color(""), white = Color(""), black = Color("")
    public func opacity(_ o: Double) -> Color { self }
}
extension ShapeStyle where Self == Color { public static var clear: Color { .init("") }; public static var white: Color { .init("") }; public static var black: Color { .init("") } }
public struct HierarchicalShapeStyle: ShapeStyle {}
public struct LinearGradient: ShapeStyle, _Primitive, Sendable { public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {} }
public struct TintShapeStyle: ShapeStyle {}
extension ShapeStyle where Self == TintShapeStyle { public static var tint: TintShapeStyle { .init() } }
extension ShapeStyle where Self == HierarchicalShapeStyle { public static var tertiary: HierarchicalShapeStyle { .init() }; public static var quaternary: HierarchicalShapeStyle { .init() }; public static var primary: HierarchicalShapeStyle { .init() }; public static var secondary: HierarchicalShapeStyle { .init() } }
public struct Material: ShapeStyle {}
extension ShapeStyle where Self == Material { public static var ultraThinMaterial: Material { .init() }; public static var thickMaterial: Material { .init() }; public static var regularMaterial: Material { .init() }; public static var bar: Material { .init() }; public static var thinMaterial: Material { .init() } }
public enum CGLineCap: Int32, Sendable { case butt, round, square }
public enum CGLineJoin: Int32, Sendable { case miter, round, bevel }
public struct StrokeStyle: Equatable, Sendable { public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter, miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) {} }
public struct FillStyle: Equatable, Sendable { public init(eoFill: Bool = false, antialiased: Bool = true) {} }
public enum RoundedCornerStyle: Sendable { case circular, continuous }
public struct Path: Equatable, Shape, Sendable {
    nonisolated public init() {}
    nonisolated public init(_ r: CGRect) {}
    nonisolated public init(roundedRect r: CGRect, cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {}
    nonisolated public mutating func move(to: CGPoint) {}
    nonisolated public mutating func addLine(to: CGPoint) {}
    nonisolated public mutating func addRect(_ rect: CGRect) {}
    nonisolated public mutating func addEllipse(in rect: CGRect) {}
    nonisolated public mutating func addPath(_ path: Path) {}
    nonisolated public mutating func addRelativeArc(center: CGPoint, radius: CGFloat, startAngle: Angle, delta: Angle, transform: CGAffineTransform = .identity) {}
    nonisolated public mutating func closeSubpath() {}
    nonisolated public func path(in rect: CGRect) -> Path { self }
}
public protocol Shape: Sendable, View { nonisolated func path(in rect: CGRect) -> Path }
extension Shape { public var body: Never { fatalError() } }
extension Shape {
    public func fill<S: ShapeStyle>(_ s: S = .primary, style: FillStyle = FillStyle()) -> some View { EmptyView() }
    public func stroke<S: ShapeStyle>(_ s: S, style: StrokeStyle) -> some View { EmptyView() }
    public func stroke<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1) -> some View { EmptyView() }
    nonisolated public func trim(from startFraction: CGFloat = 0, to endFraction: CGFloat = 1) -> some Shape { Path() }
}
public protocol InsettableShape: Shape {}
extension InsettableShape { public func strokeBorder<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View { EmptyView() }
    public func strokeBorder<S: ShapeStyle>(_ s: S, style: StrokeStyle, antialiased: Bool = true) -> some View { EmptyView() } }
public struct Rectangle: InsettableShape { nonisolated public init() {}; nonisolated public func path(in rect: CGRect) -> Path { Path() } }
public struct Circle: InsettableShape { nonisolated public init() {}; nonisolated public func path(in rect: CGRect) -> Path { Path() } }
public struct Capsule: InsettableShape { nonisolated public init(style: RoundedCornerStyle = .continuous) {}; nonisolated public func path(in rect: CGRect) -> Path { Path() } }
public struct RoundedRectangle: InsettableShape { nonisolated public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {}; nonisolated public func path(in rect: CGRect) -> Path { Path() } }
public struct UnevenRoundedRectangle: InsettableShape { nonisolated public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) {}; nonisolated public func path(in rect: CGRect) -> Path { Path() } }
extension Shape where Self == Capsule { public static var capsule: Capsule { Capsule() } }
extension Shape where Self == Circle { public static var circle: Circle { Circle() } }
extension Shape where Self == Rectangle { public static var rect: Rectangle { Rectangle() } }
extension Shape where Self == RoundedRectangle { public static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius) } }

// MARK: Canvas

public struct GraphicsContext {
    public struct Shading: Sendable { public static func color(_ c: Color) -> Shading { Shading() } }
    public struct ResolvedText { public func measure(in: CGSize) -> CGSize { .zero } }
    public struct ClipOptions: OptionSet { public let rawValue: UInt32; public init(rawValue: UInt32) { self.rawValue = rawValue } }
    public func fill(_ p: Path, with: Shading, style: FillStyle = FillStyle()) {}
    public func stroke(_ p: Path, with: Shading, style: StrokeStyle) {}
    public func stroke(_ p: Path, with: Shading, lineWidth: CGFloat = 1) {}
    public mutating func clip(to: Path, style: FillStyle = FillStyle(), options: ClipOptions = ClipOptions()) {}
    public func resolve(_ t: Text) -> ResolvedText { ResolvedText() }
    public func draw(_ t: ResolvedText, at: CGPoint, anchor: UnitPoint = .center) {}
    public func draw(_ t: Text, at: CGPoint, anchor: UnitPoint = .center) {}
}
public struct Canvas<Symbols: View>: _Primitive {}
extension Canvas where Symbols == EmptyView { public init(opaque: Bool = false, rendersAsynchronously: Bool = false, renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {} }

// MARK: Text

public struct LocalizedStringKey: Equatable, ExpressibleByStringInterpolation, Sendable {
    public init(_ s: String) {}
    public init(stringLiteral: String) {}
    public init(stringInterpolation: StringInterpolation) {}
    public struct StringInterpolation: StringInterpolationProtocol {
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ s: String) {}
        public mutating func appendInterpolation(_ s: String) {}
        public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {}
        public mutating func appendInterpolation(_ resource: LocalizedStringResource) {}
        public mutating func appendInterpolation(_ date: Date, style: Text.DateStyle) {}
        public mutating func appendInterpolation(_ s: Int) {}
        public mutating func appendInterpolation(_ s: Text) {}
        public mutating func appendInterpolation(_ s: Image) {}
    }
}
public struct Text: _Primitive, Equatable, Sendable {
    public init(verbatim: String) {}
    @_disfavoredOverload public init<S: StringProtocol>(_ s: S) {}
    public init(_ k: LocalizedStringKey, tableName: String? = nil, bundle: Bundle? = nil, comment: StaticString? = nil) {}
    public init(_ a: AttributedString) {}
    @_disfavoredOverload public init(_ resource: LocalizedStringResource) {}
    public init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {}
    public init(_ dates: ClosedRange<Date>) {}
    public init(_ image: Image) {}
    public static func + (a: Text, b: Text) -> Text { a }
    public func italic() -> Text { self }
    public func strikethrough(_ on: Bool = true, color: Color? = nil) -> Text { self }
    public func baselineOffset(_ o: CGFloat) -> Text { self }
    public func kerning(_ k: CGFloat) -> Text { self }
    public struct DateStyle: Sendable { public static let time = DateStyle(), date = DateStyle(), relative = DateStyle(), offset = DateStyle(), timer = DateStyle() }
    public init(_ d: Date, style: DateStyle) {}
    public func font(_ f: Font?) -> Text { self }
    public func fontWeight(_ w: Font.Weight?) -> Text { self }
    public func foregroundStyle<S: ShapeStyle>(_ s: S) -> Text { self }
    public func monospacedDigit() -> Text { self }
    public func underline(_ on: Bool = true, color: Color? = nil) -> Text { self }
    public func bold() -> Text { self }
}
public struct Image: _Primitive, Equatable, Sendable {
    public enum Scale: Hashable, Sendable { case small, medium, large }
    public enum TemplateRenderingMode: Sendable { case template, original }
    public func renderingMode(_ m: TemplateRenderingMode?) -> Image { self }
    public init(decorative: String, bundle: Bundle? = nil) {}
    public init(systemName: String) {}
    public init(_ name: String, bundle: Bundle? = nil) {}
    public init(uiImage: UIImage) {}
    public func resizable() -> Image { self }
}
public struct Label<Title: View, Icon: View>: _Primitive { public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) {} }
extension Label where Title == Text, Icon == Image {
    public init(_ k: LocalizedStringKey, systemImage: String) {}
    @_disfavoredOverload public init<S: StringProtocol>(_ k: S, systemImage: String) {}
}

// MARK: Containers, controls, navigation

public struct HStack<C: View>: _Primitive { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct VStack<C: View>: _Primitive { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct ZStack<C: View>: _Primitive { public init(alignment: Alignment = .center, @ViewBuilder content: () -> C) {} }
public struct PinnedScrollableViews: OptionSet, Sendable { public let rawValue: UInt32; public init(rawValue: UInt32) { self.rawValue = rawValue }; public static let sectionHeaders = PinnedScrollableViews(rawValue: 1), sectionFooters = PinnedScrollableViews(rawValue: 2) }
public struct LazyVStack<C: View>: _Primitive { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> C) {} }
public struct LazyHStack<C: View>: _Primitive { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> C) {} }
public struct GridItem: Sendable { public enum Size: Sendable { case fixed(CGFloat), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }
    public init(_ size: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {} }
public struct LazyVGrid<C: View>: _Primitive { public init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> C) {} }
public protocol TimelineSchedule {}
public struct PeriodicTimelineSchedule: TimelineSchedule {}; public struct EveryMinuteTimelineSchedule: TimelineSchedule {}
extension TimelineSchedule where Self == PeriodicTimelineSchedule { public static func periodic(from: Date, by: TimeInterval) -> PeriodicTimelineSchedule { .init() } }
extension TimelineSchedule where Self == EveryMinuteTimelineSchedule { public static var everyMinute: EveryMinuteTimelineSchedule { .init() } }
public struct TimelineView<S: TimelineSchedule, C>: _Primitive { public struct Context { public let date: Date } }
extension TimelineView where C: View { public init(_ s: S, @ViewBuilder content: @escaping (Context) -> C) {} }
public struct Grid<C: View>: _Primitive { public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct GridRow<C: View>: _Primitive { public init(alignment: VerticalAlignment? = nil, @ViewBuilder content: () -> C) {} }
public struct Spacer: _Primitive { public init(minLength: CGFloat? = nil) {} }
public struct Divider: _Primitive { public init() {} }
public struct ViewThatFits<C: View>: _Primitive { public init(in: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> C) {} }
public struct ScrollView<C: View>: _Primitive { public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> C) {} }
public struct ScrollViewProxy { public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {} }
public struct ScrollViewReader<C: View>: _Primitive { public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> C) {} }
public struct ScrollGeometry: Equatable, Sendable { public var contentOffset: CGPoint, contentSize: CGSize, contentInsets: EdgeInsets, containerSize: CGSize; public var bounds: CGRect { .zero }; public var visibleRect: CGRect { .zero } }
public protocol CoordinateSpaceProtocol {}
public struct GlobalCoordinateSpace: CoordinateSpaceProtocol {}; public struct LocalCoordinateSpace: CoordinateSpaceProtocol {}; public struct NamedCoordinateSpace: CoordinateSpaceProtocol, Equatable {}
extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace { public static var global: GlobalCoordinateSpace { .init() } }
extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace { public static var local: LocalCoordinateSpace { .init() } }
extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace { public static func named(_ name: some Hashable) -> NamedCoordinateSpace { .init() } }
public struct GeometryProxy { public var size: CGSize { .zero }; public var safeAreaInsets: EdgeInsets { EdgeInsets() }; public func frame(in: some CoordinateSpaceProtocol) -> CGRect { .zero } }
public struct GeometryReader<C: View>: _Primitive { public init(@ViewBuilder content: @escaping (GeometryProxy) -> C) {} }
public struct List<Sel, C: View>: _Primitive {}
extension List where Sel == Never {
    public init(@ViewBuilder content: () -> C) {}
    public init<Data: RandomAccessCollection, Row: View>(_ d: Data, @ViewBuilder rowContent: @escaping (Data.Element) -> Row) where C == ForEach<Data, Data.Element.ID, Row>, Data.Element: Identifiable {}
    public init<Data: RandomAccessCollection, ID: Hashable, Row: View>(_ d: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder rowContent: @escaping (Data.Element) -> Row) where C == ForEach<Data, ID, Row> {}
}
public struct Form<C: View>: _Primitive { public init(@ViewBuilder content: () -> C) {} }
public struct Section<P: View, C: View, F: View>: _Primitive {
    public init(@ViewBuilder content: () -> C, @ViewBuilder header: () -> P, @ViewBuilder footer: () -> F) {}
}
extension Section where P == EmptyView { public init(@ViewBuilder content: () -> C, @ViewBuilder footer: () -> F) {} }
extension Section where F == EmptyView { public init(@ViewBuilder content: () -> C, @ViewBuilder header: () -> P) {} }
extension Section where P == EmptyView, F == EmptyView { public init(@ViewBuilder content: () -> C) {} }
extension Section where P == Text, F == EmptyView { public init(_ t: LocalizedStringKey, @ViewBuilder content: () -> C) {}
    @_disfavoredOverload public init<S: StringProtocol>(_ t: S, @ViewBuilder content: () -> C) {} }
public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content> { init(_stub: Void) {} }
extension ForEach: View where Content: View { public typealias Body = Never; public var body: Never { fatalError() }
    // Real: DynamicViewContent.onDelete and onMove.
    public func onDelete(perform: ((IndexSet) -> Void)?) -> some View { EmptyView() }
    public func onMove(perform: ((IndexSet, Int) -> Void)?) -> some View { EmptyView() }
}
extension ForEach where Content: View {
    public init<C>(_ d: Binding<C>, @ViewBuilder content: @escaping (Binding<C.Element>) -> Content) where Data == LazyMapSequence<C.Indices, (C.Index, ID)>, C: MutableCollection, C: RandomAccessCollection, C.Element: Identifiable, C.Index: Hashable, ID == C.Element.ID {}
}
extension ForEach where Content: View {
    public init(_ d: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder content: @escaping (Data.Element) -> Content) {}
}
extension ForEach where Content: View, Data.Element: Identifiable, ID == Data.Element.ID {
    public init(_ d: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) {}
}
extension ForEach where Content: View, Data == Range<Int>, ID == Int { public init(_ d: Range<Int>, @ViewBuilder content: @escaping (Int) -> Content) {} }

public struct ButtonRole: Equatable, Sendable { public static let destructive = ButtonRole(), cancel = ButtonRole()
    @available(*, deprecated, message: "iOS 26.0") public static let close = ButtonRole()
    @available(*, deprecated, message: "iOS 26.0") public static let confirm = ButtonRole() }
public struct Button<L: View>: _Primitive {
    public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {}
    public init(role: ButtonRole?, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {}
}
extension Button where L == Text {
    public init(_ k: LocalizedStringKey, action: @escaping @MainActor () -> Void) {}
    public init(_ k: LocalizedStringKey, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload public init<S: StringProtocol>(_ k: S, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload public init<S: StringProtocol>(_ k: S, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
}
extension Button where L == Label<Text, Image> {
    public init(_ k: LocalizedStringKey, systemImage: String, action: @escaping @MainActor () -> Void) {}
    public init(_ k: LocalizedStringKey, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
}
@MainActor @preconcurrency public protocol ButtonStyle { associatedtype Body: View; typealias Configuration = ButtonStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body }
public struct ButtonBorderShape: Equatable, Sendable { public static let automatic = ButtonBorderShape(), capsule = ButtonBorderShape(), roundedRectangle = ButtonBorderShape(), circle = ButtonBorderShape() }
public struct ButtonStyleConfiguration { public struct Label: _Primitive {}; public let label: Label; public let isPressed: Bool; public let role: ButtonRole? }
@MainActor public protocol PrimitiveButtonStyle {}
public struct PlainButtonStyle: PrimitiveButtonStyle {}; public struct BorderedButtonStyle: PrimitiveButtonStyle {}; public struct BorderedProminentButtonStyle: PrimitiveButtonStyle {}; public struct BorderlessButtonStyle: PrimitiveButtonStyle {}
public struct GlassButtonStyle: PrimitiveButtonStyle {}
public struct GlassProminentButtonStyle: PrimitiveButtonStyle {}
extension PrimitiveButtonStyle where Self == GlassButtonStyle { @available(*, deprecated, message: "iOS 26.0") public static var glass: GlassButtonStyle { .init() } }
extension PrimitiveButtonStyle where Self == GlassProminentButtonStyle { @available(*, deprecated, message: "iOS 26.0") public static var glassProminent: GlassProminentButtonStyle { .init() } }
extension PrimitiveButtonStyle where Self == PlainButtonStyle { public static var plain: PlainButtonStyle { .init() } }
extension PrimitiveButtonStyle where Self == BorderedButtonStyle { public static var bordered: BorderedButtonStyle { .init() } }
extension PrimitiveButtonStyle where Self == BorderedProminentButtonStyle { public static var borderedProminent: BorderedProminentButtonStyle { .init() } }
extension PrimitiveButtonStyle where Self == BorderlessButtonStyle { public static var borderless: BorderlessButtonStyle { .init() } }

public struct Menu<L: View, C: View>: _Primitive { public init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {} }
extension Menu where L == Text { public init(_ k: LocalizedStringKey, @ViewBuilder content: () -> C) {} }
extension Menu where L == Label<Text, Image> { public init(_ k: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> C) {} }
public struct ControlGroup<C: View>: _Primitive { public init(@ViewBuilder content: () -> C) {} }
public struct Toggle<L: View>: _Primitive { public init(isOn: Binding<Bool>, @ViewBuilder label: () -> L) {} }
extension Toggle where L == Label<Text, Image> { public init(_ k: LocalizedStringKey, systemImage: String, isOn: Binding<Bool>) {} }
public struct Stepper<L: View>: _Primitive {}
extension Stepper { public init<V: Strideable>(value: Binding<V>, in: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> L, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {}
    public init(@ViewBuilder label: () -> L, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {} }
extension Stepper where L == Text { public init<V: Strideable>(_ k: LocalizedStringKey, value: Binding<V>, in: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {} }
public struct Slider<L: View, V: View>: _Primitive {}
extension Slider where L == EmptyView, V == EmptyView { public init<N: BinaryFloatingPoint>(value: Binding<N>, in: ClosedRange<N> = 0...1, step: N.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where N.Stride: BinaryFloatingPoint {} }
public struct Gauge<L: View, C: View, B: View, M: View>: _Primitive {}
extension Gauge where B == EmptyView, M == EmptyView { public init<V: BinaryFloatingPoint>(value: V, in: ClosedRange<V> = 0...1, @ViewBuilder label: () -> L, @ViewBuilder currentValueLabel: () -> C) {} }
extension Gauge where M == EmptyView { public init<V: BinaryFloatingPoint>(value: V, in: ClosedRange<V> = 0...1, @ViewBuilder label: () -> L, @ViewBuilder currentValueLabel: () -> C, @ViewBuilder minimumValueLabel: () -> B, @ViewBuilder maximumValueLabel: () -> B) {} }
extension Gauge where C == EmptyView, B == EmptyView, M == EmptyView { public init<V: BinaryFloatingPoint>(value: V, in: ClosedRange<V> = 0...1, @ViewBuilder label: () -> L) {} }
extension Toggle where L == Text { public init(_ k: LocalizedStringKey, isOn: Binding<Bool>) {} }
public struct Picker<L: View, V: Hashable, C: View>: _Primitive { public init(selection: Binding<V>, @ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {} }
extension Picker where L == Text { @_disfavoredOverload public init<S: StringProtocol>(_ k: S, selection: Binding<V>, @ViewBuilder content: () -> C) {}; public init(_ k: LocalizedStringKey, selection: Binding<V>, @ViewBuilder content: () -> C) {} }
public struct DatePickerComponents: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let hourAndMinute = DatePickerComponents(rawValue: 1), date = DatePickerComponents(rawValue: 2) }
public struct DatePicker<L: View>: _Primitive { public typealias Components = DatePickerComponents }
extension DatePicker where L == Text {
    public init(_ k: LocalizedStringKey, selection: Binding<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {}
    public init(_ k: LocalizedStringKey, selection: Binding<Date>, in: ClosedRange<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {}
    public init(_ k: LocalizedStringKey, selection: Binding<Date>, in: PartialRangeThrough<Date>, displayedComponents: Components = [.hourAndMinute, .date]) {}
}
public struct TextField<L: View>: _Primitive {}
extension TextField where L == Text {
    public init(_ k: LocalizedStringKey, text: Binding<String>, axis: Axis) {}
    public init(_ k: LocalizedStringKey, text: Binding<String>, prompt: Text?, axis: Axis) {}
    public init<F: ParseableFormatStyle>(_ k: LocalizedStringKey, value: Binding<F.FormatInput>, format: F, prompt: Text? = nil) where F.FormatOutput == String {}
    public init<F: ParseableFormatStyle>(_ k: LocalizedStringKey, value: Binding<F.FormatInput?>, format: F, prompt: Text? = nil) where F.FormatOutput == String {}
    public init(_ k: LocalizedStringKey, text: Binding<String>) {}
    public init(_ k: LocalizedStringKey, text: Binding<String>, prompt: Text?) {}
    @_disfavoredOverload public init<S: StringProtocol>(_ k: S, text: Binding<String>) {} }
public struct SecureField<L: View>: _Primitive {}
public struct TextEditor: _Primitive { public init(text: Binding<String>) {} }
extension SecureField where L == Text { public init(_ k: LocalizedStringKey, text: Binding<String>, prompt: Text?) {}; public init(_ k: LocalizedStringKey, text: Binding<String>) {} }
public struct ProgressView<L: View, V: View>: _Primitive {}
extension ProgressView where L == EmptyView, V == EmptyView { public init() {} }
extension ProgressView where L == Text, V == EmptyView { public init(_ k: LocalizedStringKey) {} }
extension ProgressView where L == EmptyView, V == EmptyView { public init<N: BinaryFloatingPoint>(value: N?, total: N = 1.0) {} }
public struct Link<L: View>: _Primitive { public init(destination: URL, @ViewBuilder label: () -> L) {} }
extension Link where L == Text { public init(_ k: LocalizedStringKey, destination: URL) {} }
/// Real: <Data, PreviewImage, PreviewIcon, Label>. The app never writes the generic parameters out.
public struct ShareLink<L: View>: _Primitive {}
extension ShareLink where L == Label<Text, Image> { public init(item: URL, subject: Text? = nil, message: Text? = nil) {}; public init(_ k: LocalizedStringKey, item: URL, subject: Text? = nil, message: Text? = nil) {}
    public init(item: String, subject: Text? = nil, message: Text? = nil) {}; public init(_ k: LocalizedStringKey, item: String, subject: Text? = nil, message: Text? = nil) {} }
extension ShareLink { public init(item: URL, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> L) {} }
public struct LabeledContent<L: View, C: View>: _Primitive { public init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {} }
extension LabeledContent where L == Text { public init(_ k: LocalizedStringKey, @ViewBuilder content: () -> C) {} }
extension LabeledContent where L == Text, C == Text { public init<S: StringProtocol>(_ k: LocalizedStringKey, value: S) {} }
public struct ContentUnavailableView<L: View, D: View, A: View>: _Primitive {
    public init(@ViewBuilder label: () -> L, @ViewBuilder description: () -> D = { EmptyView() }, @ViewBuilder actions: () -> A = { EmptyView() }) {}
}
public struct DisclosureGroup<L: View, C: View>: _Primitive {}
extension DisclosureGroup where L == Text { public init(_ k: LocalizedStringKey, @ViewBuilder content: @escaping () -> C) {} }

// Navigation and tabs.
public struct NavigationPath: Equatable { var all: [AnyHashable] = []; public init() {}; public mutating func append<V: Hashable>(_ v: V) { all.append(v) }; public mutating func removeLast(_ k: Int = 1) { all.removeLast(k) }; public var isEmpty: Bool { all.isEmpty }; public var count: Int { all.count } }
public struct NavigationStack<Data, Root: View>: _Primitive {}
extension NavigationStack where Data == NavigationPath { public init(@ViewBuilder root: () -> Root) {}; public init(path: Binding<NavigationPath>, @ViewBuilder root: () -> Root) {} }
extension NavigationStack { public init(path: Binding<Data>, @ViewBuilder root: () -> Root) where Data: MutableCollection, Data: RandomAccessCollection, Data: RangeReplaceableCollection, Data.Element: Hashable {} }
public struct NavigationLink<L: View, D: View>: _Primitive { public init(@ViewBuilder destination: () -> D, @ViewBuilder label: () -> L) {} }
extension NavigationLink where L == Text { public init(_ k: LocalizedStringKey, @ViewBuilder destination: () -> D) {} }
extension NavigationLink where L == Text, D == Never { public init<P: Hashable>(_ k: LocalizedStringKey, value: P?) {} }
extension NavigationLink where D == Never { public init<P: Hashable>(value: P?, @ViewBuilder label: () -> L) {} }
public struct TabRole: Hashable, Sendable { public static var search: TabRole { TabRole() } }
/// Real `Tab` is a `TabContent`; the builder here takes only `Tab`.
public struct Tab<Value, Content, Label> {}
public struct DefaultTabLabel: _Primitive {}
@resultBuilder public struct TabContentBuilder<TabValue: Hashable> {
    public static func buildExpression<C, L>(_ c: Tab<TabValue, C, L>) -> Int { 0 }
    public static func buildBlock(_ c: Int...) -> Int { 0 }
}
extension Tab where Value: Hashable, Content: View, Label == DefaultTabLabel {
    public init(_ k: LocalizedStringKey, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {}
    public init(_ k: LocalizedStringKey, systemImage: String, value: Value, role: TabRole?, @ViewBuilder content: () -> Content) {}
}
public struct TabView<Sel: Hashable, Content>: _Primitive { public init(selection: Binding<Sel>, @TabContentBuilder<Sel> content: () -> Content) {} }
public struct TabBarMinimizeBehavior: Hashable, Sendable { public static let onScrollDown = TabBarMinimizeBehavior(), automatic = TabBarMinimizeBehavior() }

// Toolbars.
public struct ToolbarItemPlacement { public static let bottomBar = ToolbarItemPlacement(), primaryAction = ToolbarItemPlacement(), destructiveAction = ToolbarItemPlacement(), status = ToolbarItemPlacement(), navigation = ToolbarItemPlacement(); public static let topBarTrailing = ToolbarItemPlacement(), topBarLeading = ToolbarItemPlacement(), cancellationAction = ToolbarItemPlacement(), confirmationAction = ToolbarItemPlacement(), principal = ToolbarItemPlacement(), keyboard = ToolbarItemPlacement(), automatic = ToolbarItemPlacement() }
public struct ToolbarPlacement { public static var navigationBar: ToolbarPlacement { .init() }; public static var tabBar: ToolbarPlacement { .init() } }
@MainActor @preconcurrency public protocol ToolbarContent {}
@MainActor @preconcurrency public protocol CustomizableToolbarContent: ToolbarContent {}
public struct ToolbarItem<ID, C: View>: ToolbarContent {}
extension ToolbarItem where ID == () { public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> C) {} }
extension ToolbarItem where ID == String { public init(id: String, placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> C) {} }
extension ToolbarItem: CustomizableToolbarContent where ID == String {}
// DOUBT: the documentation lists no Optional among the conforming types, but `buildIf` gives one back.
extension Optional: ToolbarContent where Wrapped: ToolbarContent {}
extension Optional: CustomizableToolbarContent where Wrapped: CustomizableToolbarContent {}
public struct ToolbarItemGroup<C: View>: ToolbarContent { public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> C) {} }
public struct _TBC: ToolbarContent {}
public struct ToolbarSpacer: ToolbarContent { @available(*, deprecated, message: "iOS 26.0") public init(_ sizing: SpacerSizing = .flexible, placement: ToolbarItemPlacement = .automatic) {} }
public struct SpacerSizing: Hashable, Sendable { public static var flexible: SpacerSizing { .init() }; public static var fixed: SpacerSizing { .init() } }
@resultBuilder public struct ToolbarContentBuilder {
    public static func buildExpression<C: ToolbarContent>(_ c: C) -> C { c }
    public static func buildBlock<C: ToolbarContent>(_ c: C) -> C { c }
    public static func buildBlock<A: ToolbarContent, B: ToolbarContent>(_ a: A, _ b: B) -> _TBC { _TBC() }
    public static func buildBlock<A: ToolbarContent, B: ToolbarContent, C: ToolbarContent>(_ a: A, _ b: B, _ c: C) -> _TBC { _TBC() }
    /// Only items with an id: a `ToolbarItem(placement:)` under `if` does not compile.
    public static func buildIf<C: CustomizableToolbarContent>(_ c: C?) -> C? { c }
    public static func buildEither<A: ToolbarContent>(first: A) -> _TBC { _TBC() }
    public static func buildEither<B: ToolbarContent>(second: B) -> _TBC { _TBC() }
    public static func buildLimitedAvailability<C: ToolbarContent>(_ c: C) -> _TBC { _TBC() }
}
public struct PresentationDetent: Hashable, Sendable { public static let medium = PresentationDetent(), large = PresentationDetent(); public static func height(_ h: CGFloat) -> PresentationDetent { .medium }; public static func fraction(_ h: CGFloat) -> PresentationDetent { .medium } }

// App.
@MainActor @preconcurrency public protocol Scene {}
@MainActor @preconcurrency public protocol App { associatedtype Body: Scene; @SceneBuilder var body: Body { get }; init() }
extension App { public static func main() {} }
@resultBuilder public struct SceneBuilder { public static func buildBlock<C: Scene>(_ c: C) -> C { c } }
public struct WindowGroup<C: View>: Scene { public init(@ViewBuilder content: @escaping () -> C) {} }
public struct BackgroundTask<Request, Response>: Sendable { public static func appRefresh(_ id: String) -> BackgroundTask<Void, Void> where Request == Void, Response == Void { .init() } }
extension Scene {
    public func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping (V, V) -> Void) -> some Scene { self }
    public func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping () -> Void) -> some Scene { self }
    public func backgroundTask<D: Sendable, R: Sendable>(_ t: BackgroundTask<D, R>, action: @escaping @Sendable (D) async -> R) -> some Scene { self }
    public func environment<T: AnyObject & Observable>(_ o: T?) -> some Scene { self }
}
public struct SensoryFeedback: Equatable, Sendable {
    public struct Weight: Equatable, Sendable { public static let light = Weight(), medium = Weight(), heavy = Weight() }
    public static let success = SensoryFeedback(), error = SensoryFeedback(), warning = SensoryFeedback(), selection = SensoryFeedback()
    public static let increase = SensoryFeedback(), decrease = SensoryFeedback(), alignment = SensoryFeedback(), levelChange = SensoryFeedback(), start = SensoryFeedback(), stop = SensoryFeedback(), impact = SensoryFeedback()
    public static func impact(weight: Weight = .medium, intensity: Double = 1.0) -> SensoryFeedback { .success }
}
public struct AccessibilityTraits: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
    public static let isStaticText = AccessibilityTraits(rawValue: 16), isImage = AccessibilityTraits(rawValue: 32), isLink = AccessibilityTraits(rawValue: 64), isModal = AccessibilityTraits(rawValue: 128), isToggle = AccessibilityTraits(rawValue: 256), isSummaryElement = AccessibilityTraits(rawValue: 512), isHeader = AccessibilityTraits(rawValue: 1), isButton = AccessibilityTraits(rawValue: 2), updatesFrequently = AccessibilityTraits(rawValue: 4), isSelected = AccessibilityTraits(rawValue: 8) }
public struct AccessibilityChildBehavior: Hashable { public static let ignore = AccessibilityChildBehavior(), combine = AccessibilityChildBehavior(), contain = AccessibilityChildBehavior() }
public enum AccessibilityNotification { public struct Announcement { public init(_ s: String) {}; public func post() {} } }
public struct SubmitLabel { public static var search: SubmitLabel { .init() }; public static var send: SubmitLabel { .init() }; public static var `continue`: SubmitLabel { .init() }; public static var go: SubmitLabel { .init() }; public static var next: SubmitLabel { .init() }; public static var done: SubmitLabel { .init() } }
public struct Glass: Equatable, Sendable { public static var regular: Glass { .init() }; public func interactive(_ on: Bool = true) -> Glass { self }; public func tint(_ c: Color?) -> Glass { self } }
public struct GlassEffectContainer<C: View>: _Primitive { @available(*, deprecated, message: "iOS 26.0") public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }

// MARK: Modifiers. Everything returns `some View`: the arguments are what is checked.

// Styles are protocols with one type each in SwiftUI; here one type with their short names is enough.
public struct ListStyleStub { public static let plain = ListStyleStub(), insetGrouped = ListStyleStub(), grouped = ListStyleStub(), inset = ListStyleStub(), sidebar = ListStyleStub(), automatic = ListStyleStub() }
public struct PickerStyleStub { public static let menu = PickerStyleStub(), wheel = PickerStyleStub(), navigationLink = PickerStyleStub(), palette = PickerStyleStub(), automatic = PickerStyleStub(), segmented = PickerStyleStub(), inline = PickerStyleStub() }
public struct DatePickerStyleStub { public static let graphical = DatePickerStyleStub(), wheel = DatePickerStyleStub(), automatic = DatePickerStyleStub(), compact = DatePickerStyleStub() }
public struct TextFieldStyleStub { public static let plain = TextFieldStyleStub(), roundedBorder = TextFieldStyleStub() }
@MainActor @preconcurrency public protocol LabelStyle { associatedtype Body: View; typealias Configuration = LabelStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body }
public struct LabelStyleConfiguration { public struct Title: _Primitive {}; public struct Icon: _Primitive {}
    public var title: Title { Title() }; public var icon: Icon { Icon() } }
extension Label where Title == LabelStyleConfiguration.Title, Icon == LabelStyleConfiguration.Icon { public init(_ configuration: LabelStyleConfiguration) {} }
public struct IconOnlyLabelStyle: LabelStyle { public func makeBody(configuration: Configuration) -> some View { Label(configuration) } }
public struct TitleOnlyLabelStyle: LabelStyle { public func makeBody(configuration: Configuration) -> some View { Label(configuration) } }
public struct TitleAndIconLabelStyle: LabelStyle { public func makeBody(configuration: Configuration) -> some View { Label(configuration) } }
extension LabelStyle where Self == IconOnlyLabelStyle { public static var iconOnly: IconOnlyLabelStyle { .init() } }
extension LabelStyle where Self == TitleOnlyLabelStyle { public static var titleOnly: TitleOnlyLabelStyle { .init() } }
extension LabelStyle where Self == TitleAndIconLabelStyle { public static var titleAndIcon: TitleAndIconLabelStyle { .init() } }
public struct ToggleStyleStub { public static let `switch` = ToggleStyleStub(), button = ToggleStyleStub(), automatic = ToggleStyleStub() }
public struct ProgressViewStyleStub { public static let linear = ProgressViewStyleStub(), circular = ProgressViewStyleStub(), automatic = ProgressViewStyleStub() }
public struct GaugeStyleStub { public static let accessoryCircular = GaugeStyleStub(), accessoryCircularCapacity = GaugeStyleStub(), accessoryLinear = GaugeStyleStub(), accessoryLinearCapacity = GaugeStyleStub(), linearCapacity = GaugeStyleStub() }
public struct FormStyleStub { public static let grouped = FormStyleStub(), columns = FormStyleStub(), automatic = FormStyleStub() }
public struct TabViewStyleStub { public static let page = TabViewStyleStub(), automatic = TabViewStyleStub(); public static func page(indexDisplayMode: PageIndexDisplayModeStub) -> TabViewStyleStub { .page } }
public struct PageIndexDisplayModeStub { public static let automatic = PageIndexDisplayModeStub(), always = PageIndexDisplayModeStub(), never = PageIndexDisplayModeStub() }
public struct ScrollTargetBehaviorStub { public static let viewAligned = ScrollTargetBehaviorStub(), paging = ScrollTargetBehaviorStub() }
public struct SearchFieldPlacement: Sendable { public static let automatic = SearchFieldPlacement(), toolbar = SearchFieldPlacement(), sidebar = SearchFieldPlacement(), navigationBarDrawer = SearchFieldPlacement()
    public static func navigationBarDrawer(displayMode: NavigationBarDrawerDisplayMode) -> SearchFieldPlacement { .automatic }
    public struct NavigationBarDrawerDisplayMode: Sendable { public static let automatic = NavigationBarDrawerDisplayMode(), always = NavigationBarDrawerDisplayMode() } }
public struct PresentationBackgroundInteraction: Sendable { public static var automatic: Self { .init() }; public static var enabled: Self { .init() }; public static var disabled: Self { .init() }; public static func enabled(upThrough: PresentationDetent) -> Self { .init() } }
public struct PresentationAdaptation: Sendable { public static var automatic: PresentationAdaptation { .init() }; public static var none: PresentationAdaptation { .init() }; public static var popover: PresentationAdaptation { .init() }; public static var sheet: PresentationAdaptation { .init() }; public static var fullScreenCover: PresentationAdaptation { .init() } }
public struct NavigationTransitionStub { public static var automatic: Self { .init() }; public static func zoom(sourceID: some Hashable, in: Namespace.ID) -> Self { .init() } }
// DOUBT: SwiftUI wraps every step of a chain in its own type (GestureStateGesture, _ChangedGesture, _EndedGesture); here the chain stays a
// DragGesture, which is enough for names, labels and closures.
public protocol Gesture<Value> { associatedtype Value }
public struct DragGesture: Gesture { public struct Value: Equatable, Sendable { public var translation: CGSize, location: CGPoint, startLocation: CGPoint, predictedEndTranslation: CGSize }
    public init(minimumDistance: CGFloat = 10, coordinateSpace: some CoordinateSpaceProtocol = .local) {}
    public func onChanged(_ a: @escaping (Value) -> Void) -> DragGesture { self }; public func onEnded(_ a: @escaping (Value) -> Void) -> DragGesture { self }
    public func updating<State>(_ state: GestureState<State>, body: @escaping (Value, inout State, inout Transaction) -> Void) -> DragGesture { self } }
@frozen public struct GestureMask: OptionSet, Sendable { public let rawValue: UInt8; public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let none = GestureMask([]), gesture = GestureMask(rawValue: 1), subviews = GestureMask(rawValue: 2), all = GestureMask(rawValue: 3) }
public struct AccessibilityActionKind: Equatable, Sendable { public static let `default` = AccessibilityActionKind(), escape = AccessibilityActionKind(), magicTap = AccessibilityActionKind() }
public enum AccessibilityAdjustmentDirection: Sendable { case increment, decrement }
public enum AccessibilityHeadingLevel: UInt { case unspecified, h1, h2, h3, h4, h5, h6 }
public struct TextInputAutocapitalization: Sendable { public static var never: TextInputAutocapitalization { .init() }; public static var words: TextInputAutocapitalization { .init() }; public static var sentences: TextInputAutocapitalization { .init() }; public static var characters: TextInputAutocapitalization { .init() } }
extension Text { public enum Case: Hashable, Sendable { case uppercase, lowercase }; public enum TruncationMode: Sendable { case head, middle, tail } }
public enum TextSelectabilityStub { case enabled, disabled }
public enum ContentMode: Hashable, CaseIterable, Sendable { case fit, fill }
public struct ListSectionSpacing: Sendable { public static let compact = ListSectionSpacing(), `default` = ListSectionSpacing(); public static func custom(_ s: CGFloat) -> ListSectionSpacing { .compact } }
public enum NavigationBarItem { public enum TitleDisplayMode { case automatic, inline, large } }
public struct ContentMarginPlacement { public static var scrollContent: ContentMarginPlacement { .init() }; public static var automatic: ContentMarginPlacement { .init() } }
public enum ScrollDismissesKeyboardMode { case automatic, immediately, interactively, never }
public struct SubmitTriggers: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let text = SubmitTriggers(rawValue: 1), search = SubmitTriggers(rawValue: 2) }

extension View {
    private var out: some View { EmptyView() }
    public func modifier<M: ViewModifier>(_ m: M) -> some View { out }
    // Text
    public func font(_ f: Font?) -> some View { out }
    public func fontWeight(_ w: Font.Weight?) -> some View { out }
    public func foregroundStyle<S: ShapeStyle>(_ s: S) -> some View { out }
    public func tint<S: ShapeStyle>(_ s: S?) -> some View { out }
    public func tint(_ s: Color?) -> some View { out }
    public func lineLimit(_ n: Int?) -> some View { out }
    public func minimumScaleFactor(_ f: CGFloat) -> some View { out }
    public func multilineTextAlignment(_ a: TextAlignment) -> some View { out }
    public func monospacedDigit() -> some View { out }
    public func underline(_ on: Bool = true, color: Color? = nil) -> some View { out }
    public func textCase(_ c: Text.Case?) -> some View { out }
    public func textSelection(_ c: TextSelectabilityStub) -> some View { out }
    public func truncationMode(_ m: Text.TruncationMode) -> some View { out }
    public func lineSpacing(_ s: CGFloat) -> some View { out }
    public func lineLimit(_ r: ClosedRange<Int>) -> some View { out }
    public func lineLimit(_ r: PartialRangeFrom<Int>) -> some View { out }
    public func lineLimit(_ n: Int, reservesSpace: Bool) -> some View { out }
    public func bold(_ on: Bool = true) -> some View { out }
    public func allowsTightening(_ f: Bool) -> some View { out }
    public func symbolVariant(_ v: SymbolVariants) -> some View { out }
    public func symbolRenderingMode(_ m: SymbolRenderingMode?) -> some View { out }
    public func redacted(reason: RedactionReasons) -> some View { out }
    public func unredacted() -> some View { out }
    public func dynamicTypeSize(_ s: DynamicTypeSize) -> some View { out }
    public func dynamicTypeSize<R: RangeExpression>(_ s: R) -> some View where R.Bound == DynamicTypeSize { out }
    // Layout
    public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { out }
    public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { out }
    public func padding(_ e: Edge.Set = .all, _ l: CGFloat? = nil) -> some View { out }
    public func padding(_ l: CGFloat) -> some View { out }
    public func padding(_ l: EdgeInsets) -> some View { out }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { out }
    public func fixedSize() -> some View { out }
    public func fixedSize(horizontal: Bool, vertical: Bool) -> some View { out }
    public func layoutPriority(_ d: Double) -> some View { out }
    public func alignmentGuide(_ a: VerticalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View { out }
    public func alignmentGuide(_ a: HorizontalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View { out }
    public func aspectRatio(_ r: CGFloat? = nil, contentMode: ContentMode) -> some View { out }
    public func containerRelativeFrame(_ a: Axis.Set, alignment: Alignment = .center) -> some View { out }
    public func position(x: CGFloat = 0, y: CGFloat = 0) -> some View { out }
    public func zIndex(_ v: Double) -> some View { out }
    public func gridCellColumns(_ n: Int) -> some View { out }
    public func gridColumnAlignment(_ a: HorizontalAlignment) -> some View { out }
    public func compositingGroup() -> some View { out }
    public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { out }
    public func rotationEffect(_ a: Angle, anchor: UnitPoint = .center) -> some View { out }
    public func mask<M: View>(alignment: Alignment = .center, @ViewBuilder _ m: () -> M) -> some View { out }
    public func overlay<S: ShapeStyle, T: Shape>(_ s: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View { out }
    public func allowsHitTesting(_ e: Bool) -> some View { out }
    public func onGeometryChange<T: Equatable & Sendable>(for: T.Type, of: @escaping @Sendable (GeometryProxy) -> T, action: @escaping (T) -> Void) -> some View { out }
    public func coordinateSpace(_ n: NamedCoordinateSpace) -> some View { out }
    public func matchedGeometryEffect<ID: Hashable>(id: ID, in: Namespace.ID, isSource: Bool = true) -> some View { out }
    public func gesture(_ g: DragGesture) -> some View { out }
    public func simultaneousGesture<T: Gesture>(_ gesture: T, including mask: GestureMask = .all) -> some View { out }
    public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, perform: @escaping () -> Void, onPressingChanged: ((Bool) -> Void)? = nil) -> some View { out }
    public func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { out }
    public func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { out }
    public func background<S: ShapeStyle>(_ s: S, ignoresSafeAreaEdges: Edge.Set = .all) -> some View { out }
    public func background<S: ShapeStyle, T: InsettableShape>(_ s: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View { out }
    public func clipShape<S: Shape>(_ s: S, style: FillStyle = FillStyle()) -> some View { out }
    public func clipped(antialiased: Bool = false) -> some View { out }
    public func contentShape<S: Shape>(_ s: S, eoFill: Bool = false) -> some View { out }
    public func opacity(_ o: Double) -> some View { out }
    public func shadow(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { out }
    public func scaledToFill() -> some View { out }
    public func scaledToFit() -> some View { out }
    public func imageScale(_ s: Image.Scale) -> some View { out }
    public func ignoresSafeArea(edges: Edge.Set = .all) -> some View { out }
    public func safeAreaInset<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { out }
    public func safeAreaPadding(_ e: Edge.Set = .all, _ l: CGFloat? = nil) -> some View { out }
    public func hidden() -> some View { out }
    public func id<ID: Hashable>(_ id: ID) -> some View { out }
    public func tag<V: Hashable>(_ v: V) -> some View { out }
    // Lists
    public func listStyle(_ s: ListStyleStub) -> some View { out }
    public func listRowInsets(_ i: EdgeInsets?) -> some View { out }
    public func listRowBackground<V: View>(_ v: V?) -> some View { out }
    public func listRowSeparator(_ v: Visibility, edges: Edge.Set = .all) -> some View { out }
    public func listRowSpacing(_ s: CGFloat?) -> some View { out }
    public func listSectionSpacing(_ s: CGFloat) -> some View { out }
    public func listSectionSpacing(_ s: ListSectionSpacing) -> some View { out }
    public func listRowSeparatorTint(_ c: Color?, edges: Edge.Set = .all) -> some View { out }
    public func listItemTint(_ c: Color?) -> some View { out }
    public func headerProminence(_ p: Prominence) -> some View { out }
    public func badge(_ n: Int) -> some View { out }
    public func badge(_ t: Text?) -> some View { out }
    public func deleteDisabled(_ d: Bool) -> some View { out }
    public func scrollDisabled(_ d: Bool) -> some View { out }
    public func scrollIndicators(_ v: ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View { out }
    public func scrollBounceBehavior(_ b: ScrollBounceBehavior, axes: Axis.Set = [.vertical]) -> some View { out }
    public func scrollTargetLayout(isEnabled: Bool = true) -> some View { out }
    public func scrollTargetBehavior(_ b: ScrollTargetBehaviorStub) -> some View { out }
    public func scrollPosition(id: Binding<(some Hashable)?>, anchor: UnitPoint? = nil) -> some View { out }
    public func listSectionSeparator(_ v: Visibility, edges: Edge.Set = .all) -> some View { out }
    public func scrollContentBackground(_ v: Visibility) -> some View { out }
    public func contentMargins(_ e: Edge.Set = .all, _ l: CGFloat?, for p: ContentMarginPlacement = .automatic) -> some View { out }
    public func scrollDismissesKeyboard(_ m: ScrollDismissesKeyboardMode) -> some View { out }
    public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View { out }
    public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> some View { out }
    public func refreshable(action: @escaping @Sendable () async -> Void) -> some View { out }
    public func onScrollGeometryChange<T: Equatable>(for: T.Type, of: @escaping (ScrollGeometry) -> T, action: @escaping (T, T) -> Void) -> some View { out }
    // Controls
    public func buttonStyle<S: ButtonStyle>(_ s: S) -> some View { out }
    public func buttonStyle<S: PrimitiveButtonStyle>(_ s: S) -> some View { out }
    public func disabled(_ d: Bool) -> some View { out }
    public func pickerStyle(_ s: PickerStyleStub) -> some View { out }
    public func datePickerStyle(_ s: DatePickerStyleStub) -> some View { out }
    public func textFieldStyle(_ s: TextFieldStyleStub) -> some View { out }
    public func labelStyle<S: LabelStyle>(_ s: S) -> some View { out }
    public func labelsHidden() -> some View { out }
    public func toggleStyle(_ s: ToggleStyleStub) -> some View { out }
    public func progressViewStyle(_ s: ProgressViewStyleStub) -> some View { out }
    public func gaugeStyle(_ s: GaugeStyleStub) -> some View { out }
    public func formStyle(_ s: FormStyleStub) -> some View { out }
    public func tabViewStyle(_ s: TabViewStyleStub) -> some View { out }
    public func controlSize(_ s: ControlSize) -> some View { out }
    public func buttonBorderShape(_ s: ButtonBorderShape) -> some View { out }
    public func menuOrder(_ o: MenuOrder) -> some View { out }
    public func keyboardType(_ t: UIKeyboardType) -> some View { out }
    public func textContentType(_ t: UITextContentType?) -> some View { out }
    public func searchFocused(_ b: FocusState<Bool>.Binding) -> some View { out }
    public func defaultFocus<V: Hashable>(_ b: FocusState<V>.Binding, _ v: V) -> some View { out }
    public func autocorrectionDisabled(_ d: Bool = true) -> some View { out }
    public func textInputAutocapitalization(_ a: TextInputAutocapitalization?) -> some View { out }
    public func submitLabel(_ l: SubmitLabel) -> some View { out }
    public func onSubmit(of t: SubmitTriggers = .text, _ a: @escaping () -> Void) -> some View { out }
    public func focused(_ b: FocusState<Bool>.Binding) -> some View { out }
    public func focused<V: Hashable>(_ b: FocusState<V>.Binding, equals: V) -> some View { out }
    // Presentation
    public func sheet<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { out }
    public func sheet<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { out }
    public func fullScreenCover<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { out }
    public func confirmationDialog<A: View, M: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { out }
    public func confirmationDialog<A: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View { out }
    public func alert<A: View, M: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { out }
    public func confirmationDialog<A: View, T>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting: T?, @ViewBuilder actions: (T) -> A) -> some View { out }
    public func confirmationDialog<A: View, M: View, T>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { out }
    public func alert<A: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View { out }
    public func popover<C: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> C) -> some View { out }
    public func fullScreenCover<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { out }
    public func presentationDetents(_ d: Set<PresentationDetent>) -> some View { out }
    public func presentationDetents(_ d: Set<PresentationDetent>, selection: Binding<PresentationDetent>) -> some View { out }
    public func presentationBackground<S: ShapeStyle>(_ s: S) -> some View { out }
    public func presentationCornerRadius(_ r: CGFloat?) -> some View { out }
    public func presentationBackgroundInteraction(_ i: PresentationBackgroundInteraction) -> some View { out }
    public func presentationCompactAdaptation(_ adaptation: PresentationAdaptation) -> some View { out }
    public func matchedTransitionSource(id: some Hashable, in: Namespace.ID) -> some View { out }
    public func navigationTransition(_ t: NavigationTransitionStub) -> some View { out }
    public func presentationDragIndicator(_ v: Visibility) -> some View { out }
    public func interactiveDismissDisabled(_ d: Bool = true) -> some View { out }
    public func navigationTitle(_ k: LocalizedStringKey) -> some View { out }
    public func navigationTitle(_ t: Text) -> some View { out }
    @_disfavoredOverload public func navigationTitle<S: StringProtocol>(_ k: S) -> some View { out }
    public func navigationBarTitleDisplayMode(_ m: NavigationBarItem.TitleDisplayMode) -> some View { out }
    public func navigationDestination<D: Hashable, C: View>(for: D.Type, @ViewBuilder destination: @escaping (D) -> C) -> some View { out }
    public func toolbar<C: ToolbarContent>(@ToolbarContentBuilder content: () -> C) -> some View { out }
    public func toolbarBackgroundVisibility(_ v: Visibility, for: ToolbarPlacement...) -> some View { out }
    public func toolbar<C: View>(@ViewBuilder content: () -> C) -> some View { out }
    public func toolbar(_ v: Visibility, for: ToolbarPlacement...) -> some View { out }
    public func toolbarBackground<S: ShapeStyle>(_ s: S, for: ToolbarPlacement...) -> some View { out }
    public func toolbarTitleDisplayMode(_ m: ToolbarTitleDisplayMode) -> some View { out }
    public func navigationBarBackButtonHidden(_ h: Bool = true) -> some View { out }
    public func navigationDestination<V: View>(isPresented: Binding<Bool>, @ViewBuilder destination: () -> V) -> some View { out }
    public func navigationDestination<D: Hashable, C: View>(item: Binding<D?>, @ViewBuilder destination: @escaping (D) -> C) -> some View { out }
    public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View { out }
    public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View { out }
    public func searchable(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View { out }
    public func searchable(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View { out }
    public func searchSuggestions<S: View>(@ViewBuilder _ s: () -> S) -> some View { out }
    public func searchPresentationToolbarBehavior(_ b: SearchPresentationToolbarBehavior) -> some View { out }
    // Life
    public func onAppear(perform: (() -> Void)? = nil) -> some View { out }
    public func onDisappear(perform: (() -> Void)? = nil) -> some View { out }
    public func onTapGesture(count: Int = 1, perform: @escaping () -> Void) -> some View { out }
    public func onOpenURL(perform: @escaping (URL) -> Void) -> some View { out }
    /// Real: any Publisher that never fails.
    public func onReceive(_ p: NotificationCenter.Publisher, perform: @escaping (Notification) -> Void) -> some View { out }
    public func task(priority: TaskPriority = .userInitiated, @_inheritActorContext _ a: @escaping @Sendable () async -> Void) -> some View { out }
    public func task<T: Equatable>(id: T, priority: TaskPriority = .userInitiated, @_inheritActorContext _ a: @escaping @Sendable () async -> Void) -> some View { out }
    public func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping (V, V) -> Void) -> some View { out }
    public func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping () -> Void) -> some View { out }
    public func environment<V>(_ k: WritableKeyPath<EnvironmentValues, V>, _ v: V) -> some View { out }
    public func environment<T: AnyObject & Observable>(_ o: T?) -> some View { out }
    public func preferredColorScheme(_ c: ColorScheme?) -> some View { out }
    // Movement
    public func animation<V: Equatable>(_ a: Animation?, value: V) -> some View { out }
    public func transition(_ t: AnyTransition) -> some View { out }
    public func contentTransition(_ t: ContentTransition) -> some View { out }
    public func sensoryFeedback<T: Equatable>(_ f: SensoryFeedback, trigger: T) -> some View { out }
    public func sensoryFeedback<T: Equatable>(trigger: T, _ f: @escaping (T, T) -> SensoryFeedback?) -> some View { out }
    // Accessibility
    public func accessibilityHidden(_ h: Bool) -> some View { out }
    public func accessibilityLabel(_ t: Text) -> some View { out }
    public func accessibilityLabel(_ t: LocalizedStringKey) -> some View { out }
    @_disfavoredOverload public func accessibilityLabel<S: StringProtocol>(_ t: S) -> some View { out }
    public func accessibilityLabel<V: View>(@ViewBuilder content: (_ label: PlaceholderContentView) -> V) -> some View { out }
    public func accessibilityValue(_ t: Text) -> some View { out }
    public func accessibilityValue(_ t: LocalizedStringKey) -> some View { out }
    @_disfavoredOverload public func accessibilityValue<S: StringProtocol>(_ t: S) -> some View { out }
    public func accessibilityHint(_ t: Text) -> some View { out }
    public func accessibilityHint(_ t: LocalizedStringKey) -> some View { out }
    public func accessibilityInputLabels(_ l: [LocalizedStringKey]) -> some View { out }
    public func accessibilityRemoveTraits(_ t: AccessibilityTraits) -> some View { out }
    public func accessibilityHeading(_ l: AccessibilityHeadingLevel) -> some View { out }
    public func accessibilitySortPriority(_ p: Double) -> some View { out }
    public func accessibilityAdjustableAction(_ h: @escaping (AccessibilityAdjustmentDirection) -> Void) -> some View { out }
    public func accessibilityRepresentation<V: View>(@ViewBuilder representation: () -> V) -> some View { out }
    public func accessibilityShowsLargeContentViewer() -> some View { out }
    public func accessibilityIgnoresInvertColors(_ a: Bool = true) -> some View { out }
    public func accessibilityAddTraits(_ t: AccessibilityTraits) -> some View { out }
    public func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { out }
    public func accessibilityAction(named: LocalizedStringKey, _ h: @escaping () -> Void) -> some View { out }
    public func accessibilityAction(_ k: AccessibilityActionKind = .default, _ h: @escaping () -> Void) -> some View { out }
    public func accessibilityAction(named: Text, _ h: @escaping () -> Void) -> some View { out }
    public func accessibilityActions<C: View>(@ViewBuilder _ c: () -> C) -> some View { out }
    public func accessibilityIdentifier(_ s: String) -> some View { out }
    public func privacySensitive(_ s: Bool = true) -> some View { out }
    // iOS 26
    @available(*, deprecated, message: "iOS 26.0") public func glassEffect<S: Shape>(_ g: Glass = .regular, in s: S) -> some View { out }
    @available(*, deprecated, message: "iOS 26.0") public func tabBarMinimizeBehavior(_ b: TabBarMinimizeBehavior) -> some View { out }
    @available(*, deprecated, message: "iOS 26.0") public func tabViewBottomAccessory<C: View>(@ViewBuilder content: () -> C) -> some View { out }
    @available(*, deprecated, message: "iOS 26.1") public func tabViewBottomAccessory<C: View>(isEnabled: Bool, @ViewBuilder content: () -> C) -> some View { out }
    @available(*, deprecated, message: "iOS 26.0") public func navigationSubtitle(_ t: Text) -> some View { out }
    @available(*, deprecated, message: "iOS 26.0") @_disfavoredOverload public func navigationSubtitle<S: StringProtocol>(_ t: S) -> some View { out }
}

public struct ViewDimensions { public var width: CGFloat { 0 }; public var height: CGFloat { 0 }; public subscript(g: HorizontalAlignment) -> CGFloat { 0 }; public subscript(g: VerticalAlignment) -> CGFloat { 0 } }
public struct Angle: Hashable, Sendable { public static func degrees(_ d: Double) -> Angle { Angle() }; public static func radians(_ d: Double) -> Angle { Angle() }; public static let zero = Angle() }
public struct SymbolVariants: Hashable, Sendable { public static let none = SymbolVariants(), fill = SymbolVariants(), circle = SymbolVariants(), slash = SymbolVariants() }
public struct SymbolRenderingMode: Sendable { public static let monochrome = SymbolRenderingMode(), hierarchical = SymbolRenderingMode(), palette = SymbolRenderingMode(), multicolor = SymbolRenderingMode() }
public enum Prominence: Sendable { case standard, increased }
public struct ScrollIndicatorVisibility: Equatable { public static var automatic: Self { .init() }; public static var visible: Self { .init() }; public static var hidden: Self { .init() }; public static var never: Self { .init() } }
public struct ScrollBounceBehavior: Sendable { public static var automatic: Self { .init() }; public static var always: Self { .init() }; public static var basedOnSize: Self { .init() } }
public enum ControlSize: CaseIterable, Sendable { case mini, small, regular, large, extraLarge }
public struct MenuOrder: Equatable, Hashable, Sendable { public static let automatic = MenuOrder(), priority = MenuOrder(), fixed = MenuOrder() }
public struct ToolbarTitleDisplayMode { public static var automatic: Self { .init() }; public static var large: Self { .init() }; public static var inlineLarge: Self { .init() }; public static var inline: Self { .init() } }
public struct SearchPresentationToolbarBehavior { public static var automatic: Self { .init() }; public static var avoidHidingContent: Self { .init() } }
public struct PlaceholderContentView: _Primitive {}

// MARK: UIKit inside SwiftUI

@MainActor @preconcurrency public protocol UIViewRepresentable: View where Body == Never {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Void
    typealias Context = UIViewRepresentableContext<Self>
    func makeUIView(context: Context) -> UIViewType
    func updateUIView(_ uiView: UIViewType, context: Context)
    func makeCoordinator() -> Coordinator
}
extension UIViewRepresentable { public var body: Never { fatalError() } }
extension UIViewRepresentable where Coordinator == Void { public func makeCoordinator() {} }
@MainActor @preconcurrency public struct UIViewRepresentableContext<R: UIViewRepresentable> { public let coordinator: R.Coordinator }
@MainActor @preconcurrency public protocol UIViewControllerRepresentable: View where Body == Never {
    associatedtype UIViewControllerType: UIViewController
    associatedtype Coordinator = Void
    typealias Context = UIViewControllerRepresentableContext<Self>
    func makeUIViewController(context: Context) -> UIViewControllerType
    func updateUIViewController(_ c: UIViewControllerType, context: Context)
    static func dismantleUIViewController(_ c: UIViewControllerType, coordinator: Coordinator)
    func makeCoordinator() -> Coordinator
}
extension UIViewControllerRepresentable { public static func dismantleUIViewController(_ c: UIViewControllerType, coordinator: Coordinator) {}; public var body: Never { fatalError() } }
extension UIViewControllerRepresentable where Coordinator == Void { public func makeCoordinator() {} }
@MainActor @preconcurrency public struct UIViewControllerRepresentableContext<R: UIViewControllerRepresentable> { public let coordinator: R.Coordinator }
extension RangeReplaceableCollection where Self: MutableCollection { public mutating func remove(atOffsets offsets: IndexSet) {} }
extension MutableCollection { public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {} }
